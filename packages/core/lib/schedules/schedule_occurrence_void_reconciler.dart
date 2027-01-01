// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../utils/schedule_template.dart';

/// Proportional split output for [ScheduleOccurrenceVoidReconciler.splitPartialOccurrence].
class PartialOccurrenceSplitResult {
  final int? paidPrincipalMinor;
  final int? paidInterestMinor;
  final int? paidFeeMinor;
  final int? remainingPrincipalMinor;
  final int? remainingInterestMinor;
  final int? remainingFeeMinor;

  const PartialOccurrenceSplitResult({
    this.paidPrincipalMinor,
    this.paidInterestMinor,
    this.paidFeeMinor,
    this.remainingPrincipalMinor,
    this.remainingInterestMinor,
    this.remainingFeeMinor,
  });
}

/// Pure-Dart mutation plan produced when voiding or replacing a posted
/// [LedgerEntry] linked to one or more [ScheduleOccurrence] rows.
class ScheduleOccurrenceVoidPlan {
  final List<ScheduleOccurrence> updatedOccurrences;
  final List<ScheduleOccurrence> softDeletedOccurrences;
  final List<LedgerSchedule> updatedSchedules;

  const ScheduleOccurrenceVoidPlan({
    this.updatedOccurrences = const [],
    this.softDeletedOccurrences = const [],
    this.updatedSchedules = const [],
  });

  static const empty = ScheduleOccurrenceVoidPlan();

  bool get isEmpty =>
      updatedOccurrences.isEmpty &&
      softDeletedOccurrences.isEmpty &&
      updatedSchedules.isEmpty;
}

/// Pure-Dart, Drift-free reconciler that handles:
/// 1. Proportional principal / interest / fee splitting for partial payments.
/// 2. Full rollback, partial-split merge-back (with soft-delete tombstones),
///    paid-sibling safety, and Paid-Off parent schedule reactivation on pure void.
/// 3. `linkedEntryUuid` re-linking (with rollback fallback) on edit / repost.
abstract final class ScheduleOccurrenceVoidReconciler {
  /// Splits an occurrence's optional `principalMinor`, `interestMinor`, and
  /// `feeMinor` proportionally across [paidAmountMinor] and [remainingAmountMinor].
  static PartialOccurrenceSplitResult splitPartialOccurrence({
    required int totalAmountMinor,
    int? principalMinor,
    int? interestMinor,
    int? feeMinor,
    required int paidAmountMinor,
    required int remainingAmountMinor,
  }) {
    final hasAnySplit =
        principalMinor != null || interestMinor != null || feeMinor != null;
    if (!hasAnySplit || totalAmountMinor <= 0) {
      return const PartialOccurrenceSplitResult();
    }

    final origFee = feeMinor ?? 0;
    final origInterest = interestMinor ?? 0;
    final origPrincipal =
        principalMinor ?? (totalAmountMinor - origInterest - origFee);

    var paidPrincipal = ((origPrincipal * paidAmountMinor) / totalAmountMinor)
        .round()
        .clamp(0, math.min(origPrincipal, paidAmountMinor))
        .toInt();
    var remPrincipal = origPrincipal - paidPrincipal;
    if (remPrincipal > remainingAmountMinor) {
      final excess = remPrincipal - remainingAmountMinor;
      remPrincipal = remainingAmountMinor;
      paidPrincipal = (paidPrincipal + excess).clamp(0, paidAmountMinor).toInt();
    }

    final paidFinance = paidAmountMinor - paidPrincipal;
    final remFinance = remainingAmountMinor - remPrincipal;
    final origFinance = origInterest + origFee;

    int paidFee;
    int remFee;
    if (origFinance > 0) {
      paidFee = ((origFee * paidFinance) / origFinance)
          .round()
          .clamp(0, math.min(origFee, paidFinance))
          .toInt();
      remFee = origFee - paidFee;
      if (remFee > remFinance) {
        final excessFee = remFee - remFinance;
        remFee = remFinance;
        paidFee = (paidFee + excessFee).clamp(0, paidFinance).toInt();
      }
    } else {
      paidFee = 0;
      remFee = 0;
    }

    final paidInterest = paidFinance - paidFee;
    final remInterest = remFinance - remFee;

    return PartialOccurrenceSplitResult(
      paidPrincipalMinor: paidPrincipal,
      paidInterestMinor:
          interestMinor == null && paidInterest == 0 ? null : paidInterest,
      paidFeeMinor: feeMinor == null && paidFee == 0 ? null : paidFee,
      remainingPrincipalMinor: remPrincipal,
      remainingInterestMinor:
          interestMinor == null && remInterest == 0 ? null : remInterest,
      remainingFeeMinor: feeMinor == null && remFee == 0 ? null : remFee,
    );
  }

  /// Computes the atomic occurrence and schedule mutations required when
  /// [originalEntryUuid] is voided (or replaced by [replacement] /
  /// [replacementEntryUuid]).
  static ScheduleOccurrenceVoidPlan plan({
    required String originalEntryUuid,
    required String originalEntryDate,
    required List<LedgerPosting> originalPostings,
    EntryDraft? replacement,
    String? replacementEntryUuid,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> liveOccurrences,
    required List<LedgerAccount> accounts,
    required int nowEpochMs,
  }) {
    final linked = liveOccurrences
        .where(
          (o) =>
              o.sync.deletedAt == null &&
              o.linkedEntryUuid == originalEntryUuid,
        )
        .toList()
      ..sort((a, b) {
        final bySched = a.scheduleUuid.compareTo(b.scheduleUuid);
        if (bySched != 0) return bySched;
        final bySeq = a.sequence.compareTo(b.sequence);
        if (bySeq != 0) return bySeq;
        final byDue = a.dueDate.compareTo(b.dueDate);
        if (byDue != 0) return byDue;
        return a.uuid.compareTo(b.uuid);
      });

    if (linked.isEmpty) {
      return ScheduleOccurrenceVoidPlan.empty;
    }

    var maxExistingTs = 0;
    for (final s in schedules) {
      if (s.sync.updatedAt > maxExistingTs) maxExistingTs = s.sync.updatedAt;
    }
    for (final o in liveOccurrences) {
      if (o.sync.updatedAt > maxExistingTs) maxExistingTs = o.sync.updatedAt;
    }
    final effectiveNow = math.max(nowEpochMs, maxExistingTs + 1);

    final schedById = {for (final s in schedules) s.uuid: s};
    final accById = {for (final a in accounts) a.uuid: a};

    final workingBySchedule = <String, Map<String, ScheduleOccurrence>>{};
    final prevUnpaidCountBySchedule = <String, int>{};
    for (final o in liveOccurrences) {
      if (o.sync.deletedAt != null) continue;
      workingBySchedule.putIfAbsent(o.scheduleUuid, () => {})[o.uuid] = o;
      if (o.status == ScheduleOccurrenceStatus.unpaid) {
        prevUnpaidCountBySchedule[o.scheduleUuid] =
            (prevUnpaidCountBySchedule[o.scheduleUuid] ?? 0) + 1;
      }
    }

    final updatedByUuid = <String, ScheduleOccurrence>{};
    final softDeletedByUuid = <String, ScheduleOccurrence>{};
    final rolledBackScheduleUuids = <String>{};

    for (final occ in linked) {
      final workingMap =
          workingBySchedule.putIfAbsent(occ.scheduleUuid, () => {});
      final currentOcc = workingMap[occ.uuid];
      if (currentOcc == null || currentOcc.sync.deletedAt != null) continue;
      final sched = schedById[currentOcc.scheduleUuid];

      final shouldRelink = replacement != null &&
          replacementEntryUuid != null &&
          _shouldRelinkReplacement(
            sched: sched,
            originalPostings: originalPostings,
            replacement: replacement,
            accounts: accounts,
            accById: accById,
          );

      if (shouldRelink) {
        final relinked = currentOcc.copyWith(
          linkedEntryUuid: replacementEntryUuid,
          paidDate: currentOcc.paidDate == originalEntryDate
              ? replacement.date
              : currentOcc.paidDate,
          sync: currentOcc.sync.copyWith(updatedAt: effectiveNow),
        );
        workingMap[currentOcc.uuid] = relinked;
        updatedByUuid[currentOcc.uuid] = relinked;
        continue;
      }

      // Rollback path: merge partial slice back into an unpaid sibling if one
      // exists; otherwise revert this occurrence itself to unpaid.
      final unpaidSiblings = workingMap.values
          .where(
            (s) =>
                s.uuid != currentOcc.uuid &&
                s.sequence == currentOcc.sequence &&
                s.status == ScheduleOccurrenceStatus.unpaid,
          )
          .toList()
        ..sort((a, b) {
          final byDue = a.dueDate.compareTo(b.dueDate);
          return byDue != 0 ? byDue : a.uuid.compareTo(b.uuid);
        });

      if (unpaidSiblings.isNotEmpty) {
        final sibling = unpaidSiblings.first;
        final mergedAmount = sibling.amountMinor + currentOcc.amountMinor;
        final hasPrincipal =
            sibling.principalMinor != null || currentOcc.principalMinor != null;
        final hasInterest =
            sibling.interestMinor != null || currentOcc.interestMinor != null;
        final hasFee = sibling.feeMinor != null || currentOcc.feeMinor != null;

        final mergedPrincipal = hasPrincipal
            ? (sibling.effectivePrincipalMinor +
                currentOcc.effectivePrincipalMinor)
            : null;
        final mergedInterest = hasInterest
            ? (sibling.effectiveInterestMinor +
                currentOcc.effectiveInterestMinor)
            : null;
        final mergedFee = hasFee
            ? (sibling.effectiveFeeMinor + currentOcc.effectiveFeeMinor)
            : null;

        workingMap.remove(currentOcc.uuid);
        updatedByUuid.remove(currentOcc.uuid);
        softDeletedByUuid[currentOcc.uuid] = currentOcc.copyWith(
          clearLinkedEntryUuid: true,
          sync: currentOcc.sync.copyWith(
            updatedAt: effectiveNow,
            deletedAt: effectiveNow,
          ),
        );

        final hasOtherLiveSibling = workingMap.values.any(
          (s) =>
              s.uuid != sibling.uuid && s.sequence == currentOcc.sequence,
        );
        String? nextMemo = sibling.memo;
        var clearMemo = false;
        if (!hasOtherLiveSibling &&
            sibling.memo == 'Remaining balance (#${currentOcc.sequence})') {
          final restored = _restoreBaseMemo(
            currentOcc.memo,
            currentOcc.sequence,
          );
          if (restored == null) {
            nextMemo = null;
            clearMemo = true;
          } else {
            nextMemo = restored;
          }
        }

        final mergedSibling = sibling.copyWith(
          amountMinor: mergedAmount,
          principalMinor: mergedPrincipal,
          clearPrincipalMinor: !hasPrincipal,
          interestMinor: mergedInterest,
          clearInterestMinor: !hasInterest,
          feeMinor: mergedFee,
          clearFeeMinor: !hasFee,
          memo: nextMemo,
          clearMemo: clearMemo,
          sync: sibling.sync.copyWith(updatedAt: effectiveNow),
        );
        workingMap[sibling.uuid] = mergedSibling;
        updatedByUuid[sibling.uuid] = mergedSibling;
      } else {
        final reverted = currentOcc.copyWith(
          status: ScheduleOccurrenceStatus.unpaid,
          clearPaidDate: true,
          clearLinkedEntryUuid: true,
          sync: currentOcc.sync.copyWith(updatedAt: effectiveNow),
        );
        workingMap[currentOcc.uuid] = reverted;
        updatedByUuid[currentOcc.uuid] = reverted;
      }

      rolledBackScheduleUuids.add(currentOcc.scheduleUuid);
    }

    final updatedSchedules = <LedgerSchedule>[];
    for (final schedUuid in rolledBackScheduleUuids) {
      final sched = schedById[schedUuid];
      if (sched == null || sched.sync.deletedAt != null) continue;

      final workingMap = workingBySchedule[schedUuid] ?? const {};
      final unpaid = workingMap.values
          .where((o) => o.status == ScheduleOccurrenceStatus.unpaid)
          .toList()
        ..sort((a, b) {
          final byDue = a.dueDate.compareTo(b.dueDate);
          return byDue != 0 ? byDue : a.sequence.compareTo(b.sequence);
        });
      final prevUnpaid = prevUnpaidCountBySchedule[schedUuid] ?? 0;

      if (sched.timingMode.usesExplicitOccurrences) {
        final wasPaidOff = !sched.active &&
            (prevUnpaid == 0 ||
                (sched.remainingCycles != null && sched.remainingCycles! <= 0));
        final nextActive = wasPaidOff
            ? unpaid.isNotEmpty
            : (sched.active ? unpaid.isNotEmpty : false);
        updatedSchedules.add(
          sched.copyWith(
            nextRunDate: unpaid.firstOrNull?.dueDate ?? sched.nextRunDate,
            remainingCycles: unpaid.length,
            active: nextActive,
            sync: sched.sync.copyWith(updatedAt: effectiveNow),
          ),
        );
      } else {
        if (!sched.active &&
            (sched.remainingCycles == null || sched.remainingCycles! <= 0)) {
          updatedSchedules.add(
            sched.copyWith(
              active: true,
              sync: sched.sync.copyWith(updatedAt: effectiveNow),
            ),
          );
        }
      }
    }

    return ScheduleOccurrenceVoidPlan(
      updatedOccurrences:
          List<ScheduleOccurrence>.unmodifiable(updatedByUuid.values),
      softDeletedOccurrences:
          List<ScheduleOccurrence>.unmodifiable(softDeletedByUuid.values),
      updatedSchedules: List<LedgerSchedule>.unmodifiable(updatedSchedules),
    );
  }

  static bool _shouldRelinkReplacement({
    required LedgerSchedule? sched,
    required List<LedgerPosting> originalPostings,
    required EntryDraft replacement,
    required List<LedgerAccount> accounts,
    required Map<String, LedgerAccount> accById,
  }) {
    final expectedLiabilityUuids = _resolveExpectedLiabilityUuids(
      sched: sched,
      originalPostings: originalPostings,
      accounts: accounts,
      accById: accById,
    );

    if (expectedLiabilityUuids.isNotEmpty) {
      return expectedLiabilityUuids.every((id) {
        final origNetDebit = _netDebitForLedgerPostings(originalPostings, id);
        final replNetDebit = _netDebitForAccount(replacement.postings, id);
        return origNetDebit > 0 && replNetDebit == origNetDebit;
      });
    }
    if (sched?.kind == ScheduleKind.income) {
      return replacement.kind == EntryKind.income;
    }
    if (sched != null &&
        (sched.kind == ScheduleKind.installment ||
            sched.kind == ScheduleKind.cardPayment)) {
      return replacement.kind == EntryKind.transfer ||
          replacement.kind == EntryKind.expense;
    }
    return replacement.kind == EntryKind.expense ||
        replacement.kind == EntryKind.receipt;
  }

  static Set<String> _resolveExpectedLiabilityUuids({
    required LedgerSchedule? sched,
    required List<LedgerPosting> originalPostings,
    required List<LedgerAccount> accounts,
    required Map<String, LedgerAccount> accById,
  }) {
    bool isUserLiability(String? uuid) {
      if (uuid == null) return false;
      final acc = accById[uuid];
      return acc != null && !acc.isSystem && acc.nature == AccountNature.liability;
    }

    if (sched != null) {
      final tmpl = ScheduleTemplate.fromJsonString(sched.templateJson);
      if (isUserLiability(tmpl.liabilityAccountUuid)) {
        return {tmpl.liabilityAccountUuid!};
      }
      if (sched.kind == ScheduleKind.cardPayment &&
          isUserLiability(tmpl.expenseOrIncomeAccountUuid)) {
        return {tmpl.expenseOrIncomeAccountUuid!};
      }
      if (isUserLiability(sched.accountUuid)) {
        return {sched.accountUuid!};
      }
      if ((sched.kind == ScheduleKind.installment ||
              sched.kind == ScheduleKind.cardPayment) &&
          sched.providerUuid != null) {
        final matches = accounts
            .where(
              (a) =>
                  !a.isSystem &&
                  !a.archived &&
                  a.nature == AccountNature.liability &&
                  a.providerUuid == sched.providerUuid,
            )
            .toList(growable: false);
        if (matches.length == 1) {
          return {matches.single.uuid};
        }
      }
    }

    final netByAccount = <String, int>{};
    for (final p in originalPostings) {
      if (!isUserLiability(p.accountUuid)) continue;
      netByAccount[p.accountUuid] =
          (netByAccount[p.accountUuid] ?? 0) + (p.debitMinor - p.creditMinor);
    }
    return {
      for (final entry in netByAccount.entries)
        if (entry.value > 0) entry.key,
    };
  }

  static int _netDebitForLedgerPostings(
    List<LedgerPosting> postings,
    String accountUuid,
  ) {
    var total = 0;
    for (final p in postings) {
      if (p.accountUuid == accountUuid) {
        total += p.debitMinor - p.creditMinor;
      }
    }
    return total;
  }

  static int _netDebitForAccount(
    List<PostingDraft> postings,
    String accountUuid,
  ) {
    var total = 0;
    for (final p in postings) {
      if (p.accountUuid == accountUuid) {
        total += p.debitMinor - p.creditMinor;
      }
    }
    return total;
  }

  static String? _restoreBaseMemo(String? partialMemo, int sequence) {
    final trimmed = partialMemo?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final stripped = trimmed.endsWith(' (Partial)')
        ? trimmed.substring(0, trimmed.length - ' (Partial)'.length).trim()
        : trimmed;
    if (stripped.isEmpty || stripped == 'Payment #$sequence') {
      return null;
    }
    return stripped;
  }
}
