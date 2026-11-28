import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../accounts/models/account_model.dart';
import '../../finance/models/transaction_model.dart';
import '../models/installment_plan_model.dart';

class InstallmentsController extends AsyncNotifier<List<InstallmentPlan>> {
  @override
  Future<List<InstallmentPlan>> build() async {
    ref.watch(dataRevisionProvider);
    return ref.watch(dbProvider).getAllInstallmentPlans();
  }

  /// Creates a new split-bill / installment plan on [account].
  ///
  /// - Already-ticked minis in [initiallyPaidIndices] are stored as paid
  ///   historically (no wallet debit, no daily spend spike).
  /// - When [alreadyInCardBalance] is `false` (default for Atome / Luvit /
  ///   direct BNPL purchases), posts an accounting `TransactionType.adjustment`
  ///   for `-remainingUnpaidAmount` on [account] so `Total Owed` & `Available
  ///   Credit` immediately lock the unpaid balance while today's Daily Spend
  ///   stays clean (Option 1).
  Future<InstallmentPlan> createPlan({
    required Account account,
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
        .fold<double>(0.0, (s, m) => s + m.amount);

    String? initialAdjTxId;
    if (!alreadyInCardBalance && remainingUnpaid >= 0.005) {
      initialAdjTxId = const Uuid().v4();
      final cleanTitle = title.trim().isEmpty
          ? 'Installment Plan'
          : title.trim();
      final adjTx = FinanceTransaction(
        txId: initialAdjTxId,
        type: TransactionType.adjustment,
        amount: -remainingUnpaid,
        currency: account.currency,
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
      accountId: account.accountId,
      title: title.trim().isEmpty ? 'Installment Plan' : title.trim(),
      currency: account.currency,
      termMonths: effectiveTermCount,
      frequency: frequency,
      totalAmount: effectiveTotalAmount,
      excludedInterestRatio: excludedInterestRatio.clamp(0.0, 1.0),
      alreadyInCardBalance: alreadyInCardBalance,
      countsMiniPaymentAsSpending: !alreadyInCardBalance,
      initialAdjustmentTxId: initialAdjTxId,
      categoryId: categoryId,
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
      minis: minis,
    );

    await db.saveInstallmentPlan(plan);
    ref.read(dataRevisionProvider.notifier).bump();
    return plan;
  }

  /// Updates an existing installment [plan] (e.g., shifting due dates by ±1
  /// month, adjusting mini amounts, renaming, or changing interest exclusion)
  /// while keeping the card's initial liability adjustment and any already-paid
  /// wallet transfers balanced.
  Future<InstallmentPlan> updatePlan({
    required Account account,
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
      return InstallmentMini(
        index: i + 1,
        amount: cleanAmt,
        dueDate: due,
        paid: src.paid,
        paidDate: src.paid ? (src.paidDate ?? due) : null,
        paidTxId: src.paid ? src.paidTxId : null,
        paidAmount: clampedPaidAmt,
        partialTxIds: src.paid ? const [] : src.partialTxIds,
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

    final allTxs = await db.getAllTransactions();
    final realTransfersTotal = allTxs
        .where(
          (t) =>
              t.linkedInstallmentPlanId == existing.planId &&
              t.txId != existing.initialAdjustmentTxId &&
              t.type == TransactionType.transfer,
        )
        .fold<double>(0.0, (s, t) => s + t.amount);

    var initialAdjTxId = existing.initialAdjustmentTxId;
    if (alreadyInCardBalance) {
      if (initialAdjTxId != null && initialAdjTxId.isNotEmpty) {
        await db.deleteTransaction(initialAdjTxId);
        initialAdjTxId = null;
      }
    } else {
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
      title: cleanTitle,
      currency: existing.currency,
      termMonths: effectiveTermCount,
      frequency: frequency,
      totalAmount: effectiveTotalAmount,
      excludedInterestRatio: excludedInterestRatio.clamp(0.0, 1.0),
      alreadyInCardBalance: alreadyInCardBalance,
      countsMiniPaymentAsSpending: !alreadyInCardBalance,
      initialAdjustmentTxId: initialAdjTxId,
      categoryId: categoryId,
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
  /// - Always posts a `TransactionType.transfer` to `plan.accountId` (with
  ///   optional [fromAccountId] if paid from a tracked wallet like GCash/Maya)
  ///   so `Total Owed` drops and `Available Credit` restores in real time!
  /// - Sets `countsAsInstallmentSpending = plan.countsMiniPaymentAsSpending` so
  ///   Option 1 plans count this mini toward Monthly/Bills Spending (and
  ///   optionally Daily Spend unless [excludeFromDailySpend] is `true`).
  Future<FinanceTransaction?> payMini({
    required InstallmentPlan plan,
    required int miniIndex,
    String? fromAccountId,
    DateTime? paidDate,
    bool excludeFromDailySpend = false,
  }) async {
    final idx = plan.minis.indexWhere((m) => m.index == miniIndex);
    if (idx == -1) return null;
    final mini = plan.minis[idx];
    if (mini.paid) return null;

    final remaining = double.parse(mini.remainingAmount.toStringAsFixed(2));
    if (remaining <= 0.005) return null;

    final db = ref.read(dbProvider);
    final effectiveDate = paidDate ?? DateTime.now();
    final txId = const Uuid().v4();

    final tx = FinanceTransaction(
      txId: txId,
      type: TransactionType.transfer,
      amount: remaining,
      currency: plan.currency,
      categoryId: plan.countsMiniPaymentAsSpending ? plan.categoryId : null,
      accountId: (fromAccountId != null && fromAccountId.isNotEmpty)
          ? fromAccountId
          : null,
      toAccountId: plan.accountId,
      title: '${plan.title} (${mini.index}/${plan.termMonths})',
      notes: mini.hasPartialPayment
          ? 'Final balance for installment ${mini.index} of ${plan.termMonths}'
          : 'Installment ${mini.index} of ${plan.termMonths}',
      date: effectiveDate,
      linkedInstallmentPlanId: plan.planId,
      linkedInstallmentIndices: [mini.index],
      countsAsInstallmentSpending: plan.countsMiniPaymentAsSpending,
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
  /// - Immediately deducts [fromAccountId], lowers `Total Owed`, and restores
  ///   `Available Credit` by [amountPaid].
  /// - If [amountPaid] covers `mini.remainingAmount`, marks the mini fully paid.
  /// - Otherwise keeps the mini open with updated `paidAmount` & `partialTxIds`.
  Future<FinanceTransaction?> payMiniPartial({
    required InstallmentPlan plan,
    required int miniIndex,
    required double amountPaid,
    String? fromAccountId,
    DateTime? paidDate,
    bool excludeFromDailySpend = true,
  }) async {
    if (amountPaid <= 0.005) return null;
    final idx = plan.minis.indexWhere((m) => m.index == miniIndex);
    if (idx == -1) return null;
    final mini = plan.minis[idx];
    if (mini.paid) return null;

    if (amountPaid >= mini.remainingAmount - 0.005) {
      return payMini(
        plan: plan,
        miniIndex: miniIndex,
        fromAccountId: fromAccountId,
        paidDate: paidDate,
        excludeFromDailySpend: excludeFromDailySpend,
      );
    }

    final db = ref.read(dbProvider);
    final effectiveDate = paidDate ?? DateTime.now();
    final txId = const Uuid().v4();
    final cleanAmount = double.parse(amountPaid.toStringAsFixed(2));
    final newPaid = double.parse(
      (mini.paidAmount + cleanAmount).toStringAsFixed(2),
    );

    final tx = FinanceTransaction(
      txId: txId,
      type: TransactionType.transfer,
      amount: cleanAmount,
      currency: plan.currency,
      categoryId: plan.countsMiniPaymentAsSpending ? plan.categoryId : null,
      accountId: (fromAccountId != null && fromAccountId.isNotEmpty)
          ? fromAccountId
          : null,
      toAccountId: plan.accountId,
      title: '${plan.title} (${mini.index}/${plan.termMonths} · Advance)',
      notes:
          'Advance payment toward installment ${mini.index} of ${plan.termMonths}',
      date: effectiveDate,
      linkedInstallmentPlanId: plan.planId,
      linkedInstallmentIndices: [mini.index],
      countsAsInstallmentSpending: plan.countsMiniPaymentAsSpending,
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
