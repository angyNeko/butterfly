// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../cards/credit_payment_reconciler.dart';
import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';
import '../utils/schedule_template.dart';
import '../utils/uuid_v7.dart';

/// Application-layer use cases for managing schedules and installment plans.
class ScheduleActions {
  final ScheduleRepository schedules;
  final LedgerRepository? ledger;
  final ScheduleCadenceRepository? cadences;
  final LedgerTagRepository? tags;

  const ScheduleActions({
    required this.schedules,
    this.ledger,
    this.cadences,
    this.tags,
  });

  /// Converts an already-booked liability purchase (e.g., a full BNPL or
  /// credit-card charge) into a monthly installment schedule linked to
  /// [liabilityAccountUuid].
  ///
  /// Posts **zero** ledger entries so the original purchase expense is never
  /// double-counted. Each generated occurrence splits [monthlyAmountMinor] into
  /// exact principal + interest when `monthlyAmountMinor * months >
  /// totalPrincipalMinor` (with the final occurrence absorbing any integer
  /// rounding remainder so `sum(principalMinor) == totalPrincipalMinor`).
  Future<String> convertLiabilityChargeToInstallment({
    required String name,
    required String liabilityAccountUuid,
    required int totalPrincipalMinor,
    required int months,
    required int monthlyAmountMinor,
    required String firstDueDate,
    required String currencyCode,
    String? paymentAccountUuid,
    String? expenseCategoryAccountUuid,
    String? interestExpenseAccountUuid,
    String? sourceEntryUuid,
    String? sourceEntryDate,
    String? merchantUuid,
    String? providerUuid,
    List<String> tagUuids = const [],
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Schedule name cannot be empty.');
    }
    if (totalPrincipalMinor <= 0) {
      throw ArgumentError('totalPrincipalMinor must be > 0.');
    }
    if (months < 1) {
      throw ArgumentError('months must be >= 1.');
    }
    if (monthlyAmountMinor <= 0) {
      throw ArgumentError('monthlyAmountMinor must be > 0.');
    }
    final start = parseIsoDate(firstDueDate);
    if (start == null) {
      throw ArgumentError('Invalid firstDueDate: $firstDueDate');
    }

    final totalPlanned = monthlyAmountMinor * months;
    final hasInterest = totalPlanned > totalPrincipalMinor;
    final isZeroPercentFloorSplit = !hasInterest &&
        totalPlanned < totalPrincipalMinor &&
        (totalPrincipalMinor - totalPlanned) < months;
    final basePrincipal = hasInterest ? (totalPrincipalMinor ~/ months) : 0;

    final drafts = <ScheduleOccurrenceDraft>[];
    for (var i = 0; i < months; i++) {
      final dueDt = clampCalendarDate(start.year, start.month + i, start.day);
      final isLast = i == months - 1;
      int occAmount = monthlyAmountMinor;
      int? occPrincipal;
      int? occInterest;

      if (hasInterest) {
        occPrincipal = isLast
            ? totalPrincipalMinor - basePrincipal * (months - 1)
            : basePrincipal;
        occInterest = (occAmount - occPrincipal).clamp(0, occAmount);
        // Ensure principal + interest == amountMinor even on rounding edges.
        occAmount = occPrincipal + occInterest;
      } else if (isZeroPercentFloorSplit) {
        // Absorb integer-division remainder (e.g. ₱0.01) into the final month
        // so sum(principalMinor) == totalPrincipalMinor with 0% interest.
        occAmount = isLast
            ? totalPrincipalMinor - monthlyAmountMinor * (months - 1)
            : monthlyAmountMinor;
        occPrincipal = occAmount;
        occInterest = 0;
      } else {
        occPrincipal = occAmount;
        occInterest = 0;
      }

      drafts.add(
        ScheduleOccurrenceDraft(
          sequence: i + 1,
          dueDate: formatIsoDate(dueDt),
          amountMinor: occAmount,
          principalMinor: occPrincipal,
          interestMinor: occInterest,
          feeMinor: 0,
          currencyCode: currencyCode,
          memo: '$trimmedName (#${i + 1}/$months)',
        ),
      );
    }

    final scheduleUuid = newUuidV7();
    final tpl = ScheduleTemplate(
      amountMinor: drafts.first.amountMinor,
      currencyCode: currencyCode,
      expenseOrIncomeAccountUuid: expenseCategoryAccountUuid,
      paymentOrDepositAccountUuid: paymentAccountUuid,
      liabilityAccountUuid: liabilityAccountUuid,
      interestExpenseAccountUuid: interestExpenseAccountUuid,
      sourceEntryUuid: sourceEntryUuid,
      sourceEntryDate: sourceEntryDate,
      tagUuids: tagUuids,
      memo: trimmedName,
    );

    await schedules.upsertWithOccurrences(
      LedgerSchedule(
        uuid: scheduleUuid,
        name: trimmedName,
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        cadenceUuid: null,
        providerUuid: providerUuid,
        merchantUuid: merchantUuid,
        accountUuid: paymentAccountUuid ?? liabilityAccountUuid,
        nextRunDate: drafts.first.dueDate,
        remainingCycles: drafts.length,
        templateJson: tpl.toJsonString(),
      ),
      drafts,
    );

    return scheduleUuid;
  }

  /// Links an already-posted debt payment entry to a scheduled due without
  /// posting a second ledger transaction.
  Future<void> linkExistingPaymentToDue({
    required String entryUuid,
    required int paidAmountMinor,
    required String paidDate,
    required String currencyCode,
    required CreditDueSettlementSelection selection,
  }) async {
    final schedList = await schedules.watchAll().first;
    final occList = await schedules.watchAllOccurrences().first;
    final cadenceList =
        cadences != null ? await cadences!.watchAll().first : const <ScheduleCadence>[];
    await CreditPaymentReconciler.applyOccurrenceSettlement(
      scheduleRepo: schedules,
      schedules: schedList,
      occurrences: occList,
      cadences: cadenceList,
      selection: selection,
      entryUuid: entryUuid,
      paidTotalMinor: paidAmountMinor,
      paidDate: paidDate,
      currencyCode: currencyCode,
    );
  }

  /// Marks historical unpaid occurrences as already paid during schedule-vs-
  /// ledger drift reconciliation without posting new ledger entries.
  Future<void> markPastOccurrencesPaidForReconciliation({
    required List<String> occurrenceUuids,
    required String paidDate,
  }) async {
    for (final occUuid in occurrenceUuids) {
      await schedules.markOccurrencePaid(
        occUuid,
        paidDate: paidDate,
        linkedEntryUuid: null,
      );
    }
  }

  /// Links an unlinked installment/card-payment [scheduleUuid] to
  /// [liabilityAccountUuid] without posting any ledger entry.
  Future<void> linkScheduleToLiability({
    required String scheduleUuid,
    required String liabilityAccountUuid,
  }) async {
    final sched = await schedules.getByUuid(scheduleUuid);
    if (sched == null) return;
    final tmpl = ScheduleTemplate.fromJsonString(sched.templateJson);
    final updatedTpl = ScheduleTemplate(
      amountMinor: tmpl.amountMinor,
      currencyCode: tmpl.currencyCode,
      expenseOrIncomeAccountUuid: tmpl.expenseOrIncomeAccountUuid,
      paymentOrDepositAccountUuid: tmpl.paymentOrDepositAccountUuid,
      liabilityAccountUuid: liabilityAccountUuid,
      interestExpenseAccountUuid: tmpl.interestExpenseAccountUuid,
      sourceEntryUuid: tmpl.sourceEntryUuid,
      sourceEntryDate: tmpl.sourceEntryDate,
      tagUuids: tmpl.tagUuids,
      memo: tmpl.memo,
      isVariableAmount: tmpl.isVariableAmount,
      useRollingAverage: tmpl.useRollingAverage,
    );
    await schedules.upsert(
      sched.copyWith(
        accountUuid: liabilityAccountUuid,
        templateJson: updatedTpl.toJsonString(),
      ),
    );
  }

  /// Books missing opening principal for an existing loan/BNPL schedule against
  /// `SYS_OPENING_EQUITY` via [LedgerRepository.postLoanOpeningBalance],
  /// optionally linking an unlinked installment schedule to
  /// [liabilityAccountUuid] first.
  Future<String> bookMissingLoanOpeningBalance({
    required String date,
    required String liabilityAccountUuid,
    required int unpaidPrincipalMinor,
    required String currencyCode,
    String? linkUnlinkedScheduleUuid,
    String? memo,
  }) async {
    if (ledger == null) {
      throw StateError(
        'ScheduleActions requires a LedgerRepository to book loan opening balance.',
      );
    }
    if (linkUnlinkedScheduleUuid != null &&
        linkUnlinkedScheduleUuid.isNotEmpty) {
      await linkScheduleToLiability(
        scheduleUuid: linkUnlinkedScheduleUuid,
        liabilityAccountUuid: liabilityAccountUuid,
      );
    }
    return ledger!.postLoanOpeningBalance(
      date: date,
      loanLiabilityAccountUuid: liabilityAccountUuid,
      unpaidPrincipalMinor: unpaidPrincipalMinor,
      currencyCode: currencyCode,
      memo: memo,
    );
  }

  /// Originates a new installment plan under **Option A (Accrual)** accounting:
  /// - When [isPreExisting] is `false` (new purchase): posts
  ///   `DR expenseCategoryAccountUuid / CR liabilityAccountUuid` once on
  ///   [purchaseDate] and auto-attaches a tag with `excludeFromDailyGauge = true`
  ///   so Day 1's Daily Limit Gauge does not spike.
  /// - When [isPreExisting] is `true` (migrated / pre-existing loan): posts
  ///   `DR SYS_OPENING_EQUITY / CR liabilityAccountUuid` (never `DR Expense`).
  /// Then creates the linked `ScheduleKind.installment` schedule and its
  /// monthly occurrences.
  Future<({String entryUuid, String scheduleUuid, String? excludedTagUuid})>
      originateInstallmentPlan({
    required String name,
    required String liabilityAccountUuid,
    required int totalPrincipalMinor,
    required int months,
    required int monthlyAmountMinor,
    required String purchaseDate,
    required String firstDueDate,
    required String currencyCode,
    required bool isPreExisting,
    String? expenseCategoryAccountUuid,
    String? paymentAccountUuid,
    String? interestExpenseAccountUuid,
    String? merchantUuid,
    String? providerUuid,
    List<String> tagUuids = const [],
  }) async {
    if (ledger == null) {
      throw StateError(
        'ScheduleActions requires a LedgerRepository to originate an installment plan.',
      );
    }

    String entryUuid;
    String? autoExcludedTagUuid;
    final effectiveTags = List<String>.from(tagUuids);

    if (isPreExisting) {
      entryUuid = await ledger!.postLoanOpeningBalance(
        date: purchaseDate,
        loanLiabilityAccountUuid: liabilityAccountUuid,
        unpaidPrincipalMinor: totalPrincipalMinor,
        currencyCode: currencyCode,
        memo: 'Opening balance · $name',
      );
    } else {
      if (expenseCategoryAccountUuid == null ||
          expenseCategoryAccountUuid.isEmpty) {
        throw ArgumentError(
          'expenseCategoryAccountUuid is required for a new purchase installment.',
        );
      }
      if (tags != null) {
        final existingTags = await tags!.watchAll().first;
        final hit = existingTags
            .where((t) => t.excludeFromDailyGauge && t.active)
            .firstOrNull;
        if (hit != null) {
          autoExcludedTagUuid = hit.uuid;
        } else {
          autoExcludedTagUuid = newUuidV7();
          await tags!.upsert(
            LedgerTag(
              uuid: autoExcludedTagUuid,
              name: 'Installment (Accrual)',
              scope: TagScope.posting,
              excludeFromDailyGauge: true,
              active: true,
            ),
          );
        }
        if (!effectiveTags.contains(autoExcludedTagUuid)) {
          effectiveTags.add(autoExcludedTagUuid);
        }
      }
      entryUuid = await ledger!.postEntry(
        EntryDraft(
          date: purchaseDate,
          kind: EntryKind.expense,
          merchantUuid: merchantUuid,
          memo: name.trim(),
          postings: [
            PostingDraft.debit(
              accountUuid: expenseCategoryAccountUuid,
              amountMinor: totalPrincipalMinor,
              currencyCode: currencyCode,
              tagUuids: effectiveTags,
            ),
            PostingDraft.credit(
              accountUuid: liabilityAccountUuid,
              amountMinor: totalPrincipalMinor,
              currencyCode: currencyCode,
              tagUuids: effectiveTags,
            ),
          ],
        ),
      );
    }

    final scheduleUuid = await convertLiabilityChargeToInstallment(
      name: name,
      liabilityAccountUuid: liabilityAccountUuid,
      totalPrincipalMinor: totalPrincipalMinor,
      months: months,
      monthlyAmountMinor: monthlyAmountMinor,
      firstDueDate: firstDueDate,
      currencyCode: currencyCode,
      paymentAccountUuid: paymentAccountUuid,
      expenseCategoryAccountUuid: expenseCategoryAccountUuid,
      interestExpenseAccountUuid: interestExpenseAccountUuid,
      sourceEntryUuid: entryUuid,
      sourceEntryDate: purchaseDate,
      merchantUuid: merchantUuid,
      providerUuid: providerUuid,
      tagUuids: effectiveTags,
    );

    return (
      entryUuid: entryUuid,
      scheduleUuid: scheduleUuid,
      excludedTagUuid: autoExcludedTagUuid,
    );
  }
}

final scheduleActionsProvider = Provider<ScheduleActions>(
  (ref) => ScheduleActions(
    schedules: ref.watch(scheduleRepositoryProvider),
    ledger: ref.watch(ledgerRepositoryProvider),
    cadences: ref.watch(scheduleCadenceRepositoryProvider),
    tags: ref.watch(ledgerTagRepositoryProvider),
  ),
);
