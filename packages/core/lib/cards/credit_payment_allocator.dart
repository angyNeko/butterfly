// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import '../models/derived_models.dart';
import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../utils/schedule_template.dart';
import 'credit_card_cycle_calculator.dart';

/// Itemized progress for a single installment plan attached to a liability account.
class CreditInstallmentLineItem {
  final LedgerSchedule schedule;
  final int totalScheduledMinor;
  final int allocatedMinor;
  final int remainingMinor;
  final int remainingPrincipalMinor;
  final int unpaidOccurrenceCount;
  final String? nextDueDate;

  const CreditInstallmentLineItem({
    required this.schedule,
    required this.totalScheduledMinor,
    required this.allocatedMinor,
    required this.remainingMinor,
    required this.remainingPrincipalMinor,
    required this.unpaidOccurrenceCount,
    this.nextDueDate,
  });
}

/// Dynamic, derived credit/BNPL facility summary (no frozen statement table).
class CreditFacilitySummary {
  final LedgerAccount account;
  final CreditProfile? profile;
  final int currentBalanceMinor;
  final int currentUsageMinor;
  final int pastDueMinor;
  final int currentCycleInstallmentsDueMinor;
  final int unpaidBilledRevolvingMinor;
  final int currentDueMinor;
  final int totalCreditLockedMinor;
  final int? availableCreditMinor;
  final String? lastStatementDate;
  final String? dueDate;
  final List<CreditInstallmentLineItem> installmentPlans;

  const CreditFacilitySummary({
    required this.account,
    this.profile,
    required this.currentBalanceMinor,
    required this.currentUsageMinor,
    required this.pastDueMinor,
    required this.currentCycleInstallmentsDueMinor,
    required this.unpaidBilledRevolvingMinor,
    required this.currentDueMinor,
    required this.totalCreditLockedMinor,
    this.availableCreditMinor,
    this.lastStatementDate,
    this.dueDate,
    this.installmentPlans = const [],
  });
}

/// Planned allocation slice for a single [ScheduleOccurrence].
class OccurrenceAllocationPlanItem {
  final ScheduleOccurrence occurrence;
  final String scheduleName;
  final int principalMinor;
  final int interestMinor;
  final int feeMinor;
  final bool isOverdue;
  final bool isFuturePrepay;

  const OccurrenceAllocationPlanItem({
    required this.occurrence,
    required this.scheduleName,
    required this.principalMinor,
    required this.interestMinor,
    required this.feeMinor,
    this.isOverdue = false,
    this.isFuturePrepay = false,
  });

  int get totalMinor => principalMinor + interestMinor + feeMinor;
}

/// Output of [CreditPaymentAllocator.planWaterfall] for any arbitrary payment.
class CreditWaterfallPlan {
  final int totalPaymentMinor;
  final List<OccurrenceAllocationPlanItem> occurrenceAllocations;
  final int billedRevolvingAppliedMinor;
  final int unbilledUsageOverflowMinor;

  const CreditWaterfallPlan({
    required this.totalPaymentMinor,
    required this.occurrenceAllocations,
    required this.billedRevolvingAppliedMinor,
    required this.unbilledUsageOverflowMinor,
  });

  int get totalPrincipalMinor =>
      occurrenceAllocations.fold<int>(0, (s, a) => s + a.principalMinor) +
      billedRevolvingAppliedMinor +
      unbilledUsageOverflowMinor;

  int get totalInterestMinor =>
      occurrenceAllocations.fold<int>(0, (s, a) => s + a.interestMinor);

  int get totalFeeMinor =>
      occurrenceAllocations.fold<int>(0, (s, a) => s + a.feeMinor);
}

/// Pure-Dart dynamic facility summary calculator.
abstract final class CreditFacilityCalculator {
  /// Returns the remaining unpaid amount for [occ] after subtracting all active
  /// [allocations] targeting `occ.uuid`.
  static int remainingOccurrenceMinor(
    ScheduleOccurrence occ,
    List<OccurrenceAllocation> allocations,
  ) {
    final allocated = allocations
        .where((a) => a.occurrenceUuid == occ.uuid && a.sync.deletedAt == null)
        .fold<int>(0, (s, a) => s + a.totalMinor);
    if (allocated > 0) {
      return math.max(0, occ.amountMinor - allocated);
    }
    if (occ.isPaid) return 0;
    return math.max(0, occ.amountMinor);
  }

  static CreditFacilitySummary compute({
    required LedgerAccount account,
    CreditProfile? profile,
    required int currentBalanceMinor,
    required List<EntryWithDetails> entries,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    List<OccurrenceAllocation> allocations = const [],
    DateTime? today,
  }) {
    final now = today ?? DateTime.now();
    final todayIso = formatIsoDate(DateTime(now.year, now.month, now.day));

    // Merge profile overrides onto account for cycle calculation.
    final effectiveAccount = profile == null
        ? account
        : LedgerAccount(
            uuid: account.uuid,
            parentUuid: account.parentUuid,
            providerUuid: account.providerUuid,
            accountGroupUuid: account.accountGroupUuid,
            currencyCode: account.currencyCode,
            code: account.code,
            name: account.name,
            nature: account.nature,
            accountSubtype: account.accountSubtype,
            taxTag: account.taxTag,
            creditLimitMinor: profile.creditLimitMinor ?? account.creditLimitMinor,
            statementDay: profile.statementDay ?? account.statementDay,
            dueDay: profile.dueDay ?? account.dueDay,
            interestRateBps: profile.interestRateBps ?? account.interestRateBps,
            lastFourDigits: account.lastFourDigits,
            matchKeywords: account.matchKeywords,
            archived: account.archived,
            isSystem: account.isSystem,
          );

    final cycleSummary = CreditCardCycleCalculator.compute(
      account: effectiveAccount,
      currentBalanceMinor: currentBalanceMinor,
      entries: entries,
      schedules: schedules,
      occurrences: occurrences,
      today: now,
    );

    final endOfMonthIso =
        formatIsoDate(DateTime(now.year, now.month + 1, 0));
    final cutoffDueIso = cycleSummary.dueDate ?? endOfMonthIso;
    final linkedSchedules = schedules.where((s) {
      if (!s.active || s.kind != ScheduleKind.installment) return false;
      final tmpl = ScheduleTemplate.fromJsonString(s.templateJson);
      return tmpl.liabilityAccountUuid == account.uuid ||
          tmpl.paymentOrDepositAccountUuid == account.uuid ||
          s.accountUuid == account.uuid;
    }).toList();

    var pastDueInstallments = 0;
    var currentCycleInstallments = 0;
    var totalUnpaidInstallmentPrincipal = 0;
    final lineItems = <CreditInstallmentLineItem>[];

    for (final sched in linkedSchedules) {
      final schedOccs = occurrences
          .where((o) => o.scheduleUuid == sched.uuid)
          .toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
      var totalSched = 0;
      var totalAlloc = 0;
      var remTotal = 0;
      var remPrin = 0;
      var unpaidCount = 0;
      String? nextDue;

      for (final occ in schedOccs) {
        totalSched += occ.amountMinor;
        final rem = remainingOccurrenceMinor(occ, allocations);
        totalAlloc += (occ.amountMinor - rem).clamp(0, occ.amountMinor);
        if (rem > 0) {
          remTotal += rem;
          final ratio = occ.amountMinor > 0 ? rem / occ.amountMinor : 1.0;
          final occRemPrin = (occ.effectivePrincipalMinor * ratio).round();
          remPrin += occRemPrin;
          totalUnpaidInstallmentPrincipal += occRemPrin;
          unpaidCount++;
          nextDue ??= occ.dueDate;
          if (occ.dueDate.compareTo(todayIso) < 0) {
            pastDueInstallments += rem;
          } else if (occ.dueDate.compareTo(cutoffDueIso) <= 0) {
            currentCycleInstallments += rem;
          }
        }
      }

      lineItems.add(
        CreditInstallmentLineItem(
          schedule: sched,
          totalScheduledMinor: totalSched,
          allocatedMinor: totalAlloc,
          remainingMinor: remTotal,
          remainingPrincipalMinor: remPrin,
          unpaidOccurrenceCount: unpaidCount,
          nextDueDate: nextDue,
        ),
      );
    }

    // Enforce invariant:
    // currentUsageMinor + unpaidBilledRevolvingMinor <= max(0, currentBalanceMinor - unpaidInstallmentPrincipal).
    final revolvingCap =
        math.max(0, currentBalanceMinor - totalUnpaidInstallmentPrincipal);
    final unpaidBilledRevolving =
        math.min(cycleSummary.remainingStatementDueMinor, revolvingCap);
    final currentUsage = math.min(
      cycleSummary.unbilledChargesMinor,
      math.max(0, revolvingCap - unpaidBilledRevolving),
    );
    final pastDue = pastDueInstallments;
    final currentDue =
        pastDue + currentCycleInstallments + unpaidBilledRevolving;
    final totalLocked = currentBalanceMinor;
    final limit = effectiveAccount.creditLimitMinor;
    final avail = limit != null ? math.max(0, limit - totalLocked) : null;

    return CreditFacilitySummary(
      account: effectiveAccount,
      profile: profile,
      currentBalanceMinor: currentBalanceMinor,
      currentUsageMinor: currentUsage,
      pastDueMinor: pastDue,
      currentCycleInstallmentsDueMinor: currentCycleInstallments,
      unpaidBilledRevolvingMinor: unpaidBilledRevolving,
      currentDueMinor: currentDue,
      totalCreditLockedMinor: totalLocked,
      availableCreditMinor: avail,
      lastStatementDate: cycleSummary.lastStatementDate,
      dueDate: cycleSummary.dueDate ?? endOfMonthIso,
      installmentPlans: List.unmodifiable(lineItems),
    );
  }
}

/// Pure-Dart ad-hoc partial payment waterfall allocator.
abstract final class CreditPaymentAllocator {
  /// Allocates [paymentMinor] across overdue installments, current-cycle
  /// installments, billed revolving balance, and unbilled current usage.
  ///
  /// Never auto-prepays future-month installments unless
  /// [prepayFutureInstallments] is explicitly `true`.
  static CreditWaterfallPlan planWaterfall({
    required int paymentMinor,
    required CreditFacilitySummary summary,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    List<OccurrenceAllocation> existingAllocations = const [],
    bool prepayFutureInstallments = false,
    DateTime? today,
  }) {
    if (paymentMinor <= 0) {
      return const CreditWaterfallPlan(
        totalPaymentMinor: 0,
        occurrenceAllocations: [],
        billedRevolvingAppliedMinor: 0,
        unbilledUsageOverflowMinor: 0,
      );
    }

    final now = today ?? DateTime.now();
    final todayIso = formatIsoDate(DateTime(now.year, now.month, now.day));
    final endOfMonthIso =
        formatIsoDate(DateTime(now.year, now.month + 1, 0));
    final cutoffDueIso = summary.dueDate ?? endOfMonthIso;
    final schedNameByUuid = {for (final s in schedules) s.uuid: s.name};
    final linkedSchedUuids =
        summary.installmentPlans.map((p) => p.schedule.uuid).toSet();

    final overdue = <ScheduleOccurrence>[];
    final currentCycle = <ScheduleOccurrence>[];
    final future = <ScheduleOccurrence>[];

    for (final occ in occurrences) {
      if (!linkedSchedUuids.contains(occ.scheduleUuid)) continue;
      final rem = CreditFacilityCalculator.remainingOccurrenceMinor(
        occ,
        existingAllocations,
      );
      if (rem <= 0) continue;
      if (occ.dueDate.compareTo(todayIso) < 0) {
        overdue.add(occ);
      } else if (occ.dueDate.compareTo(cutoffDueIso) <= 0) {
        currentCycle.add(occ);
      } else {
        future.add(occ);
      }
    }

    int byDue(ScheduleOccurrence a, ScheduleOccurrence b) {
      final c = a.dueDate.compareTo(b.dueDate);
      return c != 0 ? c : a.sequence.compareTo(b.sequence);
    }

    overdue.sort(byDue);
    currentCycle.sort(byDue);
    future.sort(byDue);

    var remaining = paymentMinor;
    final planned = <OccurrenceAllocationPlanItem>[];

    void allocateBucket(
      List<ScheduleOccurrence> bucket, {
      required bool isOverdue,
      required bool isFuture,
    }) {
      for (final occ in bucket) {
        if (remaining <= 0) break;
        final occRem = CreditFacilityCalculator.remainingOccurrenceMinor(
          occ,
          existingAllocations,
        );
        if (occRem <= 0) continue;
        final apply = math.min(remaining, occRem);
        final split = _splitSlice(occ, apply);
        planned.add(
          OccurrenceAllocationPlanItem(
            occurrence: occ,
            scheduleName: schedNameByUuid[occ.scheduleUuid] ?? 'Installment',
            principalMinor: split.principal,
            interestMinor: split.interest,
            feeMinor: split.fee,
            isOverdue: isOverdue,
            isFuturePrepay: isFuture,
          ),
        );
        remaining -= apply;
      }
    }

    // 1. Overdue installments (oldest due_date first)
    allocateBucket(overdue, isOverdue: true, isFuture: false);
    // 2. Current-cycle installments
    allocateBucket(currentCycle, isOverdue: false, isFuture: false);

    // 3. Billed revolving balance
    final billedApplied =
        math.min(remaining, math.max(0, summary.unpaidBilledRevolvingMinor));
    remaining -= billedApplied;

    // 4. Optional future installment prepay (ONLY when explicitly toggled)
    if (prepayFutureInstallments && remaining > 0) {
      allocateBucket(future, isOverdue: false, isFuture: true);
    }

    // 5. Overflow stays unallocated on ledger (reduces currentUsageMinor)
    final overflow = remaining;

    return CreditWaterfallPlan(
      totalPaymentMinor: paymentMinor,
      occurrenceAllocations: List.unmodifiable(planned),
      billedRevolvingAppliedMinor: billedApplied,
      unbilledUsageOverflowMinor: overflow,
    );
  }

  static ({int principal, int interest, int fee}) _splitSlice(
    ScheduleOccurrence occ,
    int applyMinor,
  ) {
    final total = occ.amountMinor;
    if (total <= 0) {
      return (principal: applyMinor, interest: 0, fee: 0);
    }
    final occFee = (occ.feeMinor ?? 0).clamp(0, total);
    final occInt = (occ.interestMinor ?? 0).clamp(0, total - occFee);
    final occPrin = (occ.principalMinor ?? (total - occInt - occFee))
        .clamp(0, total);
    if (applyMinor >= total) {
      return (principal: occPrin, interest: occInt, fee: occFee);
    }
    final ratio = applyMinor / total;
    final fee = (occFee * ratio).round().clamp(0, applyMinor);
    final interest = (occInt * ratio).round().clamp(0, applyMinor - fee);
    final principal = (applyMinor - fee - interest).clamp(0, applyMinor);
    return (principal: principal, interest: interest, fee: fee);
  }
}
