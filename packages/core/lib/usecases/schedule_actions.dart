// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';
import '../utils/schedule_template.dart';
import '../utils/uuid_v7.dart';

/// Application-layer use cases for managing schedules and installment plans.
class ScheduleActions {
  final ScheduleRepository schedules;

  const ScheduleActions({required this.schedules});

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
}

final scheduleActionsProvider = Provider<ScheduleActions>(
  (ref) => ScheduleActions(
    schedules: ref.watch(scheduleRepositoryProvider),
  ),
);
