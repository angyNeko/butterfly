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

  const ScheduleActions({
    required this.schedules,
    this.ledger,
    this.cadences,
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
}

final scheduleActionsProvider = Provider<ScheduleActions>(
  (ref) => ScheduleActions(
    schedules: ref.watch(scheduleRepositoryProvider),
    ledger: ref.watch(ledgerRepositoryProvider),
    cadences: ref.watch(scheduleCadenceRepositoryProvider),
  ),
);
