// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/utils/currency_catalog.dart';
import '../../accounts/models/account_model.dart';
import '../../categories/models/category_model.dart';
import '../../finance/models/transaction_model.dart';
import '../models/installment_plan_model.dart';

class InstallmentsController extends AsyncNotifier<List<InstallmentPlan>> {
  @override
  Future<List<InstallmentPlan>> build() async {
    ref.watch(dataRevisionProvider);
    return ref.watch(dbProvider).getAllInstallmentPlans();
  }

  /// Creates a new split-bill, installment, or standalone loan plan.
  ///
  /// - When [account] is `null`, creates a **standalone loan** (e.g. Home
  ///   Credit, GLoan, SB Salad, Maya Personal Loan) without requiring a
  ///   synthetic Credit Card account shell.
  /// - Already-ticked minis in [initiallyPaidIndices] are stored as paid
  ///   historically (no wallet debit, no daily spend spike).
  /// - When [account] is provided and [alreadyInCardBalance] is `false`, posts
  ///   an accounting `TransactionType.adjustment` for `-remainingUnpaidAmount`
  ///   on [account] so `Total Owed` & `Available Credit` immediately lock the
  ///   unpaid balance while today's Daily Spend stays clean.
  Future<InstallmentPlan> createPlan({
    Account? account,
    String? providerName,
    String? currency,
    required String title,
    required double totalAmount,
    required int termMonths,
    required DateTime firstDueDate,
    InstallmentFrequency frequency = InstallmentFrequency.monthly,
    Set<int> initiallyPaidIndices = const {},
    List<InstallmentMini>? customMinis,
    double excludedInterestRatio = 0.0,
    bool alreadyInCardBalance = false,
    String? categoryId,
    String? notes,
  }) async {
    final db = ref.read(dbProvider);
    final planId = const Uuid().v4();
    final isStandalone = account == null;
    final resolvedCurrency =
        account?.currency ??
        ((currency != null && currency.trim().isNotEmpty)
            ? currency.trim()
            : CurrencyCatalog.defaultSymbol);
    final effectiveAlreadyInCard = isStandalone ? false : alreadyInCardBalance;
    final resolvedCategoryId =
        (categoryId != null && categoryId.trim().isNotEmpty)
        ? categoryId.trim()
        : FinanceCategory.billsUtilitiesId;
    final List<InstallmentMini> minis;
    final int effectiveTermCount;
    final double effectiveTotalAmount;

    if (customMinis != null && customMinis.isNotEmpty) {
      minis = List<InstallmentMini>.generate(customMinis.length, (i) {
        final src = customMinis[i];
        final cleanAmt = double.parse(src.amount.toStringAsFixed(2));
        final due = DateTime(
          src.dueDate.year,
          src.dueDate.month,
          src.dueDate.day,
        );
        return InstallmentMini(
          index: i + 1,
          amount: cleanAmt,
          dueDate: due,
          paid: src.paid,
          paidDate: src.paid ? (src.paidDate ?? due) : null,
          paidAmount: src.paid ? cleanAmt : src.paidAmount,
          partialTxIds: src.paid ? const [] : src.partialTxIds,
        );
      });
      effectiveTermCount = minis.length;
      effectiveTotalAmount = double.parse(
        minis.fold<double>(0.0, (s, m) => s + m.amount).toStringAsFixed(2),
      );
    } else {
      minis = InstallmentPlan.generateMinis(
        totalAmount: totalAmount,
        termMonths: termMonths,
        firstDueDate: firstDueDate,
        frequency: frequency,
        initiallyPaidIndices: initiallyPaidIndices,
      );
      effectiveTermCount = termMonths;
      effectiveTotalAmount = double.parse(totalAmount.toStringAsFixed(2));
    }

    final remainingUnpaid = minis
        .where((m) => !m.paid)
        .fold<double>(0.0, (s, m) => s + m.remainingAmount);

    String? initialAdjTxId;
    if (!isStandalone && !effectiveAlreadyInCard && remainingUnpaid >= 0.005) {
      initialAdjTxId = const Uuid().v4();
      final cleanTitle = title.trim().isEmpty
          ? 'Installment Plan'
          : title.trim();
      final adjTx = FinanceTransaction(
        txId: initialAdjTxId,
        type: TransactionType.adjustment,
        amount: -remainingUnpaid,
        currency: resolvedCurrency,
        accountId: account.accountId,
        title: 'Installment: $cleanTitle',
        notes:
            '${minis.where((m) => !m.paid).length}/$effectiveTermCount unpaid minis locked on ${account.name}',
        date: DateTime.now(),
        linkedInstallmentPlanId: planId,
      );
      await db.saveTransaction(adjTx);
    }

    final plan = InstallmentPlan(
      planId: planId,
      accountId: account?.accountId,
      providerName: providerName,
      title: title.trim().isEmpty ? 'Installment Plan' : title.trim(),
      currency: resolvedCurrency,
      termMonths: effectiveTermCount,
      frequency: frequency,
      totalAmount: effectiveTotalAmount,
      excludedInterestRatio: isStandalone
          ? 0.0
          : excludedInterestRatio.clamp(0.0, 1.0),
      alreadyInCardBalance: effectiveAlreadyInCard,
      countsMiniPaymentAsSpending: isStandalone || !effectiveAlreadyInCard,
      initialAdjustmentTxId: initialAdjTxId,
      categoryId: resolvedCategoryId,
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
      minis: minis,
    );

    await db.saveInstallmentPlan(plan);
    ref.read(dataRevisionProvider.notifier).bump();
    return plan;
  }

  /// Updates an existing installment or standalone loan [plan] while keeping
  /// any card-backed initial liability adjustment and already-paid wallet
  /// payments balanced.
  Future<InstallmentPlan> updatePlan({
    Account? account,
    String? providerName,
    required InstallmentPlan existing,
    required String title,
    required List<InstallmentMini> minis,
    required InstallmentFrequency frequency,
    double excludedInterestRatio = 0.0,
    bool alreadyInCardBalance = false,
    String? categoryId,
    String? notes,
  }) async {
    final db = ref.read(dbProvider);
    final cleanTitle = title.trim().isEmpty ? 'Installment Plan' : title.trim();
    final isStandalone = account == null || existing.isStandaloneLoan;
    final effectiveAlreadyInCard = isStandalone ? false : alreadyInCardBalance;

    final normalizedMinis = List<InstallmentMini>.generate(minis.length, (i) {
      final src = minis[i];
      final cleanAmt = double.parse(src.amount.toStringAsFixed(2));
      final due = DateTime(
        src.dueDate.year,
        src.dueDate.month,
        src.dueDate.day,
      );
      final clampedPaidAmt = src.paid
          ? cleanAmt
          : src.paidAmount.clamp(0.0, cleanAmt);
      final isNowPaid =
          src.paid || (cleanAmt > 0.005 && clampedPaidAmt >= cleanAmt - 0.01);
      return InstallmentMini(
        index: i + 1,
        amount: cleanAmt,
        dueDate: due,
        paid: isNowPaid,
        paidDate: isNowPaid ? (src.paidDate ?? due) : null,
        paidTxId: isNowPaid ? src.paidTxId : null,
        paidAmount: isNowPaid ? cleanAmt : clampedPaidAmt,
        partialTxIds: isNowPaid ? const [] : src.partialTxIds,
      );
    });

    final effectiveTermCount = normalizedMinis.length;
    final effectiveTotalAmount = double.parse(
      normalizedMinis
          .fold<double>(0.0, (s, m) => s + m.amount)
          .toStringAsFixed(2),
    );
    final remainingUnpaid = normalizedMinis.fold<double>(
      0.0,
      (s, m) => s + m.remainingAmount,
    );

    var initialAdjTxId = existing.initialAdjustmentTxId;
    if (isStandalone || effectiveAlreadyInCard) {
      if (initialAdjTxId != null && initialAdjTxId.isNotEmpty) {
        await db.deleteTransaction(initialAdjTxId);
        initialAdjTxId = null;
      }
    } else {
      final allTxs = await db.getAllTransactions();
      final realTransfersTotal = allTxs
          .where(
            (t) =>
                t.linkedInstallmentPlanId == existing.planId &&
                t.txId != existing.initialAdjustmentTxId &&
                t.type == TransactionType.transfer,
          )
          .fold<double>(0.0, (s, t) => s + t.amount);
      final targetLockAmount = double.parse(
        (remainingUnpaid + realTransfersTotal).toStringAsFixed(2),
      );
      if (targetLockAmount >= 0.005) {
        final existingAdj = initialAdjTxId != null
            ? allTxs.where((t) => t.txId == initialAdjTxId).firstOrNull
            : null;
        final txId = initialAdjTxId ?? const Uuid().v4();
        initialAdjTxId = txId;
        final adjTx = FinanceTransaction(
          txId: txId,
          type: TransactionType.adjustment,
          amount: -targetLockAmount,
          currency: account.currency,
          accountId: account.accountId,
          title: 'Installment: $cleanTitle',
          notes:
              '${normalizedMinis.where((m) => !m.paid).length}/$effectiveTermCount unpaid minis locked on ${account.name}',
          date: existingAdj?.date ?? existing.createdAt,
          linkedInstallmentPlanId: existing.planId,
        );
        await db.saveTransaction(adjTx);
      } else if (initialAdjTxId != null && initialAdjTxId.isNotEmpty) {
        await db.deleteTransaction(initialAdjTxId);
        initialAdjTxId = null;
      }
    }

    final updated = InstallmentPlan(
      planId: existing.planId,
      accountId: existing.accountId,
      providerName: providerName ?? existing.providerName,
      title: cleanTitle,
      currency: existing.currency,
      termMonths: effectiveTermCount,
      frequency: frequency,
      totalAmount: effectiveTotalAmount,
      excludedInterestRatio: isStandalone
          ? 0.0
          : excludedInterestRatio.clamp(0.0, 1.0),
      alreadyInCardBalance: effectiveAlreadyInCard,
      countsMiniPaymentAsSpending: isStandalone || !effectiveAlreadyInCard,
      initialAdjustmentTxId: initialAdjTxId,
      categoryId: (categoryId != null && categoryId.trim().isNotEmpty)
          ? categoryId.trim()
          : (existing.categoryId ?? FinanceCategory.billsUtilitiesId),
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
      createdAt: existing.createdAt,
      minis: normalizedMinis,
    );

    await db.saveInstallmentPlan(updated);
    ref.read(dataRevisionProvider.notifier).bump();
    return updated;
  }

  /// Pays a specific mini ([miniIndex], 1-based) of [plan] (paying
  /// `mini.remainingAmount` if partial advance payments were made earlier).
  ///
  /// - For card-backed plans, posts a `TransactionType.transfer` to
  ///   `plan.accountId` (with optional [fromAccountId]) so `Total Owed` drops
  ///   and `Available Credit` restores in real time.
  /// - For standalone loans (`plan.isStandaloneLoan`), posts a
  ///   `TransactionType.expense` from [fromAccountId] directly without requiring
  ///   a synthetic Credit Card account shell.
  /// - Defaults to `excludeFromDailySpend = true` (`fixed_bill`) and
  ///   `categoryId = plan.categoryId ?? FinanceCategory.billsUtilitiesId`
  ///   (both user-overridable).
  Future<FinanceTransaction?> payMini({
    required InstallmentPlan plan,
    required int miniIndex,
    String? fromAccountId,
    DateTime? paidDate,
    bool excludeFromDailySpend = true,
    String? categoryId,
  }) async {
    final idx = plan.minis.indexWhere((m) => m.index == miniIndex);
    if (idx == -1) return null;
    final mini = plan.minis[idx];
    if (mini.paid) return null;

    final remaining = double.parse(mini.remainingAmount.toStringAsFixed(2));
    if (remaining <= 0.005) {
      // Auto-heal stale partial state if remaining is already zero.
      final effectiveDate = paidDate ?? DateTime.now();
      plan.minis[idx] = mini.copyWith(
        paid: true,
        paidAmount: mini.amount,
        paidDate: effectiveDate,
      );
      await ref.read(dbProvider).saveInstallmentPlan(plan);
      ref.read(dataRevisionProvider.notifier).bump();
      return null;
    }

    final db = ref.read(dbProvider);
    final effectiveDate = paidDate ?? DateTime.now();
    final txId = const Uuid().v4();
    final effectiveCategoryId =
        (categoryId != null && categoryId.trim().isNotEmpty)
        ? categoryId.trim()
        : (plan.categoryId ?? FinanceCategory.billsUtilitiesId);

    final tx = FinanceTransaction(
      txId: txId,
      type: plan.isStandaloneLoan
          ? TransactionType.expense
          : TransactionType.transfer,
      amount: remaining,
      currency: plan.currency,
      categoryId: effectiveCategoryId,
      accountId: (fromAccountId != null && fromAccountId.isNotEmpty)
          ? fromAccountId
          : null,
      toAccountId: plan.isStandaloneLoan ? null : plan.accountId,
      title: '${plan.title} (${mini.index}/${plan.termMonths})',
      notes: mini.hasPartialPayment
          ? 'Final balance for installment ${mini.index} of ${plan.termMonths}'
          : 'Installment ${mini.index} of ${plan.termMonths}',
      date: effectiveDate,
      linkedInstallmentPlanId: plan.planId,
      linkedInstallmentIndices: [mini.index],
      countsAsInstallmentSpending:
          plan.isStandaloneLoan || plan.countsMiniPaymentAsSpending,
      excludeFromDailySpend: excludeFromDailySpend,
    );

    plan.minis[idx] = mini.copyWith(
      paid: true,
      paidAmount: mini.amount,
      paidDate: effectiveDate,
      paidTxId: txId,
    );

    await db.saveTransaction(tx);
    await db.saveInstallmentPlan(plan);
    ref.read(dataRevisionProvider.notifier).bump();
    return tx;
  }

  /// Pays a partial / advance amount toward an unpaid [InstallmentMini]
  /// (e.g. paying part of a Lazada LazPayLater month early without paying the
  /// entire month).
  ///
  /// - Immediately deducts [fromAccountId] (and for card-backed plans, lowers
  ///   `Total Owed` and restores `Available Credit` by [amountPaid]).
  /// - Whenever `paidAmount + amountPaid >= mini.amount - 0.01`, strictly
  ///   transitions the mini to `paid = true`, `remainingAmount = 0.0`, and sets
  ///   `paidDate`.
  /// - Otherwise keeps the mini open with updated `paidAmount` & `partialTxIds`.
  Future<FinanceTransaction?> payMiniPartial({
    required InstallmentPlan plan,
    required int miniIndex,
    required double amountPaid,
    String? fromAccountId,
    DateTime? paidDate,
    bool excludeFromDailySpend = true,
    String? categoryId,
  }) async {
    if (amountPaid <= 0.005) return null;
    final idx = plan.minis.indexWhere((m) => m.index == miniIndex);
    if (idx == -1) return null;
    final mini = plan.minis[idx];
    if (mini.paid) return null;

    final cleanAmount = double.parse(amountPaid.toStringAsFixed(2));
    final newPaid = double.parse(
      (mini.paidAmount + cleanAmount).toStringAsFixed(2),
    );
    if (cleanAmount >= mini.remainingAmount - 0.01 ||
        newPaid >= mini.amount - 0.01) {
      return payMini(
        plan: plan,
        miniIndex: miniIndex,
        fromAccountId: fromAccountId,
        paidDate: paidDate,
        excludeFromDailySpend: excludeFromDailySpend,
        categoryId: categoryId,
      );
    }

    final db = ref.read(dbProvider);
    final effectiveDate = paidDate ?? DateTime.now();
    final txId = const Uuid().v4();
    final effectiveCategoryId =
        (categoryId != null && categoryId.trim().isNotEmpty)
        ? categoryId.trim()
        : (plan.categoryId ?? FinanceCategory.billsUtilitiesId);

    final tx = FinanceTransaction(
      txId: txId,
      type: plan.isStandaloneLoan
          ? TransactionType.expense
          : TransactionType.transfer,
      amount: cleanAmount,
      currency: plan.currency,
      categoryId: effectiveCategoryId,
      accountId: (fromAccountId != null && fromAccountId.isNotEmpty)
          ? fromAccountId
          : null,
      toAccountId: plan.isStandaloneLoan ? null : plan.accountId,
      title: '${plan.title} (${mini.index}/${plan.termMonths} · Advance)',
      notes:
          'Advance payment toward installment ${mini.index} of ${plan.termMonths}',
      date: effectiveDate,
      linkedInstallmentPlanId: plan.planId,
      linkedInstallmentIndices: [mini.index],
      countsAsInstallmentSpending:
          plan.isStandaloneLoan || plan.countsMiniPaymentAsSpending,
      excludeFromDailySpend: excludeFromDailySpend,
    );

    plan.minis[idx] = mini.copyWith(
      paid: false,
      paidAmount: newPaid,
      partialTxIds: [...mini.partialTxIds, txId],
    );

    await db.saveTransaction(tx);
    await db.saveInstallmentPlan(plan);
    ref.read(dataRevisionProvider.notifier).bump();
    return tx;
  }

  /// Marks a paid (or partially paid) mini back as unpaid. Deletes linked
  /// repayment transaction(s) that only covered this mini so wallet balance,
  /// credit limit, and spending revert cleanly.
  Future<void> unmarkMiniPaid({
    required InstallmentPlan plan,
    required int miniIndex,
  }) async {
    final idx = plan.minis.indexWhere((m) => m.index == miniIndex);
    if (idx == -1) return;
    final mini = plan.minis[idx];
    if (!mini.paid && !mini.hasPartialPayment) return;

    final db = ref.read(dbProvider);
    final allTxs = await db.getAllTransactions();
    final txIdsToRevert = <String>{
      if (mini.paidTxId != null && mini.paidTxId!.isNotEmpty) mini.paidTxId!,
      ...mini.partialTxIds,
    };

    for (final txId in txIdsToRevert) {
      final linkedTx = allTxs.where((t) => t.txId == txId).firstOrNull;
      if (linkedTx != null) {
        if (linkedTx.linkedInstallmentIndices.length <= 1) {
          await db.deleteTransaction(txId);
        } else {
          linkedTx.linkedInstallmentIndices = linkedTx.linkedInstallmentIndices
              .where((i) => i != miniIndex)
              .toList();
          await db.saveTransaction(linkedTx);
        }
      }
    }

    plan.minis[idx] = mini.copyWith(
      paid: false,
      paidAmount: 0.0,
      partialTxIds: const [],
      clearPaidDate: true,
      clearPaidTxId: true,
    );
    await db.saveInstallmentPlan(plan);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  /// Deletes an installment plan and its initial balance-lock adjustment (if
  /// any). Leaves any already-recorded real wallet transfers untouched unless
  /// [deleteLinkedPayments] is true.
  Future<void> deletePlan(
    InstallmentPlan plan, {
    bool deleteLinkedPayments = false,
  }) async {
    final db = ref.read(dbProvider);
    if (plan.initialAdjustmentTxId != null &&
        plan.initialAdjustmentTxId!.isNotEmpty) {
      await db.deleteTransaction(plan.initialAdjustmentTxId!);
    }
    if (deleteLinkedPayments) {
      for (final mini in plan.minis) {
        if (mini.paidTxId != null && mini.paidTxId!.isNotEmpty) {
          await db.deleteTransaction(mini.paidTxId!);
        }
      }
    }
    await db.deleteInstallmentPlan(plan.planId);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }
}

final installmentsControllerProvider =
    AsyncNotifierProvider<InstallmentsController, List<InstallmentPlan>>(
      InstallmentsController.new,
    );

/// Active and completed installment plans for a specific [accountId].
final accountInstallmentsProvider =
    FutureProvider.family<List<InstallmentPlan>, String>((
      ref,
      accountId,
    ) async {
      ref.watch(dataRevisionProvider);
      final plans = await ref
          .watch(dbProvider)
          .getInstallmentPlansForAccount(accountId);
      // Active plans first, then completed plans.
      plans.sort((a, b) {
        if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
        return b.createdAt.compareTo(a.createdAt);
      });
      return plans;
    });

/// Standalone loan plans (`accountId == null`) sorted active-first by next due
/// date, surfaced in the unified Bills & Plans section.
final standaloneLoansProvider = Provider<List<InstallmentPlan>>((ref) {
  final all =
      ref.watch(installmentsControllerProvider).asData?.value ?? const [];
  final loans = all.where((p) => p.isStandaloneLoan).toList()
    ..sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      final da = a.nextUnpaidMini?.dueDate ?? a.createdAt;
      final db = b.nextUnpaidMini?.dueDate ?? b.createdAt;
      return da.compareTo(db);
    });
  return loans;
});
