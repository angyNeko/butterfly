// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import '../models/derived_models.dart';
import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../repos/repositories.dart';
import '../utils/schedule_template.dart';
import '../utils/uuid_v7.dart';
import 'credit_payment_allocator.dart';

/// A candidate unpaid `Bills & Dues` occurrence (or next static `cardPayment`
/// run date) that can be settled alongside a credit-card, credit-line, or
/// BNPL/loan payment without double-logging.
class CreditDueSettlementCandidate {
  final String scheduleUuid;
  final String scheduleName;
  final ScheduleKind scheduleKind;

  /// `null` for static `ScheduleKind.cardPayment` schedules that do not yet
  /// have a materialized child `schedule_occurrences` row.
  final String? occurrenceUuid;
  final int sequence;

  /// ISO `YYYY-MM-DD`.
  final String dueDate;
  final int amountMinor;
  final int principalMinor;
  final int financeChargeMinor;
  final String currencyCode;
  final bool isCloseAmountMatch;
  final bool isStaticSchedule;

  const CreditDueSettlementCandidate({
    required this.scheduleUuid,
    required this.scheduleName,
    required this.scheduleKind,
    this.occurrenceUuid,
    required this.sequence,
    required this.dueDate,
    required this.amountMinor,
    required this.principalMinor,
    this.financeChargeMinor = 0,
    required this.currencyCode,
    this.isCloseAmountMatch = false,
    this.isStaticSchedule = false,
  });

  /// Stable UI selection key distinguishing child occurrences from static dues.
  String get selectionKey => occurrenceUuid ?? 'static:$scheduleUuid:$dueDate';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CreditDueSettlementCandidate &&
          scheduleUuid == other.scheduleUuid &&
          occurrenceUuid == other.occurrenceUuid &&
          dueDate == other.dueDate &&
          amountMinor == other.amountMinor &&
          principalMinor == other.principalMinor &&
          financeChargeMinor == other.financeChargeMinor &&
          currencyCode == other.currencyCode &&
          isCloseAmountMatch == other.isCloseAmountMatch &&
          isStaticSchedule == other.isStaticSchedule;

  @override
  int get hashCode => Object.hash(
        scheduleUuid,
        occurrenceUuid,
        dueDate,
        amountMinor,
        principalMinor,
        financeChargeMinor,
        currencyCode,
        isCloseAmountMatch,
        isStaticSchedule,
      );
}

/// User selection specifying which `Bills & Dues` item a payment settles.
class CreditDueSettlementSelection {
  final String scheduleUuid;
  final String? occurrenceUuid;

  /// ISO `YYYY-MM-DD` due date of the target occurrence / static run date.
  final String dueDate;

  /// When `true` and `paidTotalMinor < occ.amountMinor`, splits the unpaid
  /// remainder into a new unpaid occurrence via
  /// [ScheduleRepository.recordPartialOccurrencePayment].
  final bool splitRemaining;

  /// Optional ISO `YYYY-MM-DD` due date for the unpaid remainder slice.
  final String? remainingDueDate;

  const CreditDueSettlementSelection({
    required this.scheduleUuid,
    this.occurrenceUuid,
    required this.dueDate,
    this.splitRemaining = true,
    this.remainingDueDate,
  });
}

/// Result of ranking unpaid scheduled dues for a liability account payment.
class CreditCandidateDuesResult {
  final List<CreditDueSettlementCandidate> candidates;
  final CreditDueSettlementCandidate? defaultSelected;
  final bool isRevolvingCreditCard;

  const CreditCandidateDuesResult({
    this.candidates = const [],
    this.defaultSelected,
    this.isRevolvingCreditCard = false,
  });
}

/// An already-posted `EntryKind.transfer` debiting a liability account from an
/// asset wallet that is NOT yet linked to any `ScheduleOccurrence`.
class UnlinkedPostedDebtPayment {
  final String entryUuid;

  /// ISO `YYYY-MM-DD`.
  final String date;
  final int principalMinor;
  final int totalOutflowMinor;
  final String currencyCode;
  final String fromWalletUuid;
  final String fromWalletName;
  final String liabilityAccountUuid;
  final String? memo;

  /// `totalOutflowMinor - targetAmountMinor` (`0` for exact match).
  final int amountDifferenceMinor;

  const UnlinkedPostedDebtPayment({
    required this.entryUuid,
    required this.date,
    required this.principalMinor,
    required this.totalOutflowMinor,
    required this.currencyCode,
    required this.fromWalletUuid,
    required this.fromWalletName,
    required this.liabilityAccountUuid,
    this.memo,
    this.amountDifferenceMinor = 0,
  });
}

/// Detected drift where active unpaid `ScheduleKind.installment` principal
/// exceeds the linked liability account's actual posted ledger balance (or an
/// active installment schedule has no linked liability account at all).
class CreditScheduleDriftItem {
  /// `null` when active installment schedule(s) are not yet linked to any
  /// liability account (e.g. legacy `XIAOMI Loan` before linking `Home Credit`).
  final String? liabilityAccountUuid;
  final String liabilityAccountName;
  /// Best-guess matching liability account for an unlinked installment schedule
  /// (e.g., `LazPayLater` schedule -> `LazPayLater` BNPL account), used for
  /// 1-tap linking and surfacing unlinked payments without mutating the DB.
  final String? suggestedLiabilityAccountUuid;
  final String? suggestedLiabilityAccountName;
  final bool isRevolvingCreditCard;
  final int ledgerBalanceMinor;
  final int scheduledUnpaidPrincipalMinor;
  final int excessScheduledPrincipalMinor;
  final List<LedgerSchedule> schedules;
  final List<ScheduleOccurrence> unpaidOccurrences;
  final List<UnlinkedPostedDebtPayment> unlinkedPayments;
  final String currencyCode;

  const CreditScheduleDriftItem({
    required this.liabilityAccountUuid,
    required this.liabilityAccountName,
    this.suggestedLiabilityAccountUuid,
    this.suggestedLiabilityAccountName,
    this.isRevolvingCreditCard = false,
    required this.ledgerBalanceMinor,
    required this.scheduledUnpaidPrincipalMinor,
    required this.excessScheduledPrincipalMinor,
    this.schedules = const [],
    this.unpaidOccurrences = const [],
    this.unlinkedPayments = const [],
    this.currencyCode = 'PHP',
  });

  bool get isUnlinkedSchedule => liabilityAccountUuid == null;

  /// True when the linked liability account has `₱0.00` ledger debt and no
  /// unlinked posted payments — strongly indicating its opening principal was
  /// never booked via `postLoanOpeningBalance`.
  bool get isMissingOpeningBalanceCandidate =>
      !isUnlinkedSchedule &&
      ledgerBalanceMinor == 0 &&
      unlinkedPayments.isEmpty;
}

/// Pure-Dart matching, settlement, and schedule-vs-ledger drift engine shared
/// across mobile, wide/desktop, web, and notification capture flows.
abstract final class CreditPaymentReconciler {
  /// Returns whether [schedule] targets [liability] directly via its template
  /// fields, header account, or (when unambiguous) matching `providerUuid`.
  static bool isScheduleLinkedToLiability({
    required LedgerSchedule schedule,
    required LedgerAccount liability,
    required List<LedgerAccount> allAccounts,
  }) {
    if (!schedule.active) return false;
    if (schedule.kind != ScheduleKind.installment &&
        schedule.kind != ScheduleKind.cardPayment) {
      return false;
    }
    final tmpl = ScheduleTemplate.fromJsonString(schedule.templateJson);
    if (tmpl.liabilityAccountUuid == liability.uuid) return true;
    if (schedule.kind == ScheduleKind.cardPayment &&
        tmpl.expenseOrIncomeAccountUuid == liability.uuid) {
      return true;
    }
    if (schedule.accountUuid == liability.uuid) return true;

    if (tmpl.liabilityAccountUuid == null &&
        tmpl.expenseOrIncomeAccountUuid == null &&
        schedule.providerUuid != null &&
        schedule.providerUuid == liability.providerUuid) {
      final matchingProviderLiabilities = allAccounts
          .where(
            (a) =>
                !a.isSystem &&
                !a.archived &&
                a.nature == AccountNature.liability &&
                a.providerUuid == liability.providerUuid,
          )
          .length;
      return matchingProviderLiabilities == 1;
    }
    return false;
  }

  /// Resolves the target liability account UUID for [schedule], or `null` if
  /// unlinked / ambiguous.
  static String? resolveScheduleLiabilityUuid({
    required LedgerSchedule schedule,
    required List<LedgerAccount> allAccounts,
  }) {
    if (!schedule.active) return null;
    if (schedule.kind != ScheduleKind.installment &&
        schedule.kind != ScheduleKind.cardPayment) {
      return null;
    }
    final accById = {for (final a in allAccounts) a.uuid: a};
    final tmpl = ScheduleTemplate.fromJsonString(schedule.templateJson);

    if (tmpl.liabilityAccountUuid != null) {
      final acc = accById[tmpl.liabilityAccountUuid!];
      if (acc != null &&
          !acc.isSystem &&
          !acc.archived &&
          acc.nature == AccountNature.liability) {
        return acc.uuid;
      }
    }
    if (schedule.kind == ScheduleKind.cardPayment &&
        tmpl.expenseOrIncomeAccountUuid != null) {
      final acc = accById[tmpl.expenseOrIncomeAccountUuid!];
      if (acc != null &&
          !acc.isSystem &&
          !acc.archived &&
          acc.nature == AccountNature.liability) {
        return acc.uuid;
      }
    }
    if (schedule.accountUuid != null) {
      final acc = accById[schedule.accountUuid!];
      if (acc != null &&
          !acc.isSystem &&
          !acc.archived &&
          acc.nature == AccountNature.liability) {
        return acc.uuid;
      }
    }
    if (schedule.providerUuid != null) {
      final matches = allAccounts
          .where(
            (a) =>
                !a.isSystem &&
                !a.archived &&
                a.nature == AccountNature.liability &&
                a.providerUuid == schedule.providerUuid,
          )
          .toList(growable: false);
      if (matches.length == 1) {
        return matches.first.uuid;
      }
    }
    return null;
  }

  static String _normalizeLabel(String raw) =>
      raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  static const Map<String, List<String>> _bnplAliasGroups = {
    'lazpaylater': ['lazpaylater', 'lazada'],
    'lazada': ['lazpaylater', 'lazada'],
    'spaylater': ['spaylater', 'shopee'],
    'shopee': ['spaylater', 'shopee'],
    'gloan': ['gloan', 'gcashloan'],
    'ggives': ['ggives', 'gcashgives'],
    'billease': ['billease'],
    'atome': ['atome'],
    'homecredit': ['homecredit'],
  };

  /// Best-effort match from an active **unlinked** `ScheduleKind.installment`
  /// schedule to an active user liability account by normalized name,
  /// `matchKeywords`, or known BNPL aliases (e.g. `Lazada` ↔ `LazPayLater`).
  ///
  /// Returns `null` if [schedule] is already linked, inactive, not an
  /// installment, or has no confident name/keyword match.
  static LedgerAccount? suggestLiabilityForUnlinkedSchedule({
    required LedgerSchedule schedule,
    required List<LedgerAccount> allAccounts,
  }) {
    if (!schedule.active || schedule.kind != ScheduleKind.installment) {
      return null;
    }
    if (resolveScheduleLiabilityUuid(
          schedule: schedule,
          allAccounts: allAccounts,
        ) !=
        null) {
      return null;
    }

    final tmpl = ScheduleTemplate.fromJsonString(schedule.templateJson);
    final schedCcy = tmpl.currencyCode.trim().toUpperCase();
    final schedNorm = _normalizeLabel(schedule.name);
    if (schedNorm.length < 3) return null;

    final schedTokens = <String>{schedNorm};
    for (final entry in _bnplAliasGroups.entries) {
      if (schedNorm.contains(entry.key)) {
        schedTokens.addAll(entry.value);
      }
    }

    final candidates = allAccounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.liability &&
              (schedCcy.isEmpty ||
                  a.currencyCode.trim().toUpperCase() == schedCcy),
        )
        .toList(growable: false);

    LedgerAccount? best;
    var bestScore = 0;

    for (final acc in candidates) {
      final accNorm = _normalizeLabel(acc.name);
      if (accNorm.length < 3) continue;

      var score = 0;
      if (accNorm == schedNorm) {
        score = 1000 + accNorm.length;
      } else if (accNorm.length >= 4 && schedNorm.contains(accNorm)) {
        score = 600 + accNorm.length;
      } else if (schedNorm.length >= 4 && accNorm.contains(schedNorm)) {
        score = 500 + schedNorm.length;
      } else {
        for (final kw in acc.matchKeywords) {
          final kwNorm = _normalizeLabel(kw);
          if (kwNorm.length >= 4 && schedNorm.contains(kwNorm)) {
            score = math.max(score, 400 + kwNorm.length);
          }
        }
        if (score == 0) {
          for (final tok in schedTokens) {
            if (tok.length >= 4 && accNorm.contains(tok)) {
              score = math.max(score, 300 + tok.length);
            }
          }
        }
      }

      if (score > bestScore ||
          (score > 0 &&
              score == bestScore &&
              best != null &&
              acc.uuid.compareTo(best.uuid) < 0)) {
        best = acc;
        bestScore = score;
      }
    }
    return best;
  }

  /// Returns `true` when [liability] has at least one active unpaid child
  /// `ScheduleOccurrence` or an active static `ScheduleKind.installment`
  /// schedule with remaining cycles.
  ///
  /// When [includeMatchingUnlinkedInstallments] is `true` (default), also
  /// returns `true` if an active unlinked `ScheduleKind.installment` schedule
  /// with unpaid occurrences in the same currency matches [liability] by
  /// name/alias (preventing `forecastInputSnapshotProvider` from projecting a
  /// duplicate unscheduled BNPL balance on top of the active schedule).
  static bool hasActiveUnpaidOccurrencesForLiability({
    required LedgerAccount liability,
    required List<LedgerAccount> allAccounts,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    bool includeMatchingUnlinkedInstallments = true,
  }) {
    final targetCcy = liability.currencyCode.toUpperCase();
    final unpaidSchedUuids = <String>{
      for (final o in occurrences)
        if (o.status == ScheduleOccurrenceStatus.unpaid &&
            o.linkedEntryUuid == null &&
            o.currencyCode.toUpperCase() == targetCcy)
          o.scheduleUuid,
    };

    for (final sched in schedules) {
      final isDirectlyLinked = isScheduleLinkedToLiability(
        schedule: sched,
        liability: liability,
        allAccounts: allAccounts,
      );
      final isMatchingUnlinked = !isDirectlyLinked &&
          includeMatchingUnlinkedInstallments &&
          suggestLiabilityForUnlinkedSchedule(
                schedule: sched,
                allAccounts: allAccounts,
              )?.uuid ==
              liability.uuid;
      if (!isDirectlyLinked && !isMatchingUnlinked) {
        continue;
      }
      if (unpaidSchedUuids.contains(sched.uuid)) return true;
      if (sched.kind == ScheduleKind.installment &&
          sched.timingMode == ScheduleTimingMode.staticTiming &&
          (sched.remainingCycles == null || sched.remainingCycles! > 0)) {
        final tmpl = ScheduleTemplate.fromJsonString(sched.templateJson);
        if (tmpl.currencyCode.toUpperCase() == targetCcy) {
          return true;
        }
      }
    }
    return false;
  }

  /// Returns `true` when [paymentMinor] closely matches [targetMinor] or
  /// [principalMinor] (within `±2%`, clamped between `100` and `5000` minor
  /// units — i.e., ₱1.00 to ₱50.00).
  static bool isCloseInstallmentAmountMatch({
    required int paymentMinor,
    required int targetMinor,
    int? principalMinor,
  }) {
    if (paymentMinor <= 0) return false;
    int tol(int t) => math.max(100, (t * 0.02).round()).clamp(100, 5000);
    if (targetMinor > 0 && (paymentMinor - targetMinor).abs() <= tol(targetMinor)) {
      return true;
    }
    if (principalMinor != null &&
        principalMinor > 0 &&
        (paymentMinor - principalMinor).abs() <= tol(principalMinor)) {
      return true;
    }
    return false;
  }

  /// Ranks open scheduled dues for [liability] and computes the approved
  /// default selection:
  /// - Dedicated **Loan / BNPL** accounts: pre-selects the earliest matching
  ///   unpaid occurrence (or earliest unpaid due overall when none match).
  /// - Revolving **Credit Cards**: defaults to `null` ("Balance payment only")
  ///   unless [paymentAmountMinor] closely matches an unpaid CC installment.
  static CreditCandidateDuesResult findCandidateDuesForLiability({
    required LedgerAccount liability,
    required List<LedgerAccount> allAccounts,
    required Map<String, AccountGroup> groupById,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    List<OccurrenceAllocation> existingAllocations = const [],
    int paymentAmountMinor = 0,
  }) {
    final targetCcy = liability.currencyCode.toUpperCase();
    final isRevolvingCc = isRevolvingCreditCardAccount(liability, groupById);
    final candidates = <CreditDueSettlementCandidate>[];
    final allocatedByOcc = <String, int>{};
    for (final alloc in existingAllocations) {
      if (alloc.sync.deletedAt != null) continue;
      allocatedByOcc[alloc.occurrenceUuid] =
          (allocatedByOcc[alloc.occurrenceUuid] ?? 0) + alloc.totalMinor;
    }
    final occsBySchedule = <String, List<ScheduleOccurrence>>{};
    for (final occ in occurrences) {
      if (occ.status == ScheduleOccurrenceStatus.unpaid &&
          occ.linkedEntryUuid == null &&
          occ.currencyCode.toUpperCase() == targetCcy) {
        final rem = occ.amountMinor - (allocatedByOcc[occ.uuid] ?? 0);
        if (rem <= 0) continue;
        occsBySchedule.putIfAbsent(occ.scheduleUuid, () => []).add(occ);
      }
    }

    for (final sched in schedules) {
      if (!isScheduleLinkedToLiability(
        schedule: sched,
        liability: liability,
        allAccounts: allAccounts,
      )) {
        continue;
      }
      final unpaid = occsBySchedule[sched.uuid] ?? const <ScheduleOccurrence>[];
      if (unpaid.isNotEmpty) {
        for (final occ in unpaid) {
          final allocated = allocatedByOcc[occ.uuid] ?? 0;
          final remainingAmount =
              (occ.amountMinor - allocated).clamp(0, occ.amountMinor);
          final principal = occ.effectivePrincipalMinor;
          final remainingPrincipal =
              (principal - allocated).clamp(0, remainingAmount);
          final remainingFinance =
              (remainingAmount - remainingPrincipal).clamp(0, remainingAmount);
          candidates.add(
            CreditDueSettlementCandidate(
              scheduleUuid: sched.uuid,
              scheduleName: sched.name,
              scheduleKind: sched.kind,
              occurrenceUuid: occ.uuid,
              sequence: occ.sequence,
              dueDate: occ.dueDate,
              amountMinor: remainingAmount,
              principalMinor: remainingPrincipal,
              financeChargeMinor: remainingFinance,
              currencyCode: occ.currencyCode,
              isCloseAmountMatch: isCloseInstallmentAmountMatch(
                paymentMinor: paymentAmountMinor,
                targetMinor: remainingAmount,
                principalMinor: remainingPrincipal,
              ),
            ),
          );
        }
      } else if (sched.kind == ScheduleKind.cardPayment &&
          sched.timingMode == ScheduleTimingMode.staticTiming &&
          (sched.remainingCycles == null || sched.remainingCycles! > 0)) {
        final tmpl = ScheduleTemplate.fromJsonString(sched.templateJson);
        if (tmpl.currencyCode.toUpperCase() == targetCcy &&
            sched.nextRunDate.isNotEmpty) {
          candidates.add(
            CreditDueSettlementCandidate(
              scheduleUuid: sched.uuid,
              scheduleName: sched.name,
              scheduleKind: sched.kind,
              occurrenceUuid: null,
              sequence: 1,
              dueDate: sched.nextRunDate,
              amountMinor: tmpl.amountMinor,
              principalMinor: tmpl.amountMinor,
              financeChargeMinor: 0,
              currencyCode: tmpl.currencyCode,
              isCloseAmountMatch: isCloseInstallmentAmountMatch(
                paymentMinor: paymentAmountMinor,
                targetMinor: tmpl.amountMinor,
                principalMinor: tmpl.amountMinor,
              ),
              isStaticSchedule: true,
            ),
          );
        }
      }
    }

    candidates.sort((a, b) {
      final byDate = a.dueDate.compareTo(b.dueDate);
      if (byDate != 0) return byDate;
      return a.sequence.compareTo(b.sequence);
    });

    CreditDueSettlementCandidate? defaultSelected;
    if (isRevolvingCc) {
      for (final c in candidates) {
        if (c.scheduleKind == ScheduleKind.installment &&
            c.isCloseAmountMatch) {
          defaultSelected = c;
          break;
        }
      }
    } else if (candidates.isNotEmpty) {
      defaultSelected = candidates
              .where((c) => c.isCloseAmountMatch)
              .firstOrNull ??
          candidates.first;
    }

    return CreditCandidateDuesResult(
      candidates: List<CreditDueSettlementCandidate>.unmodifiable(candidates),
      defaultSelected: defaultSelected,
      isRevolvingCreditCard: isRevolvingCc,
    );
  }

  /// Applies a [CreditDueSettlementSelection] against [scheduleRepo] for an
  /// already-posted [entryUuid] (`0` new ledger entries created).
  static Future<void> applyOccurrenceSettlement({
    required ScheduleRepository scheduleRepo,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    required List<ScheduleCadence> cadences,
    required CreditDueSettlementSelection selection,
    required String entryUuid,
    required int paidTotalMinor,
    required String paidDate,
    required String currencyCode,
  }) async {
    final sched =
        schedules.where((s) => s.uuid == selection.scheduleUuid).firstOrNull;
    if (sched == null) return;

    if (selection.occurrenceUuid == null) {
      final cadence =
          cadences.where((c) => c.uuid == sched.cadenceUuid).firstOrNull;
      final nextDate = cadence != null
          ? advanceScheduleNextRunDate(selection.dueDate, cadence)
          : sched.nextRunDate;
      final nextRem = sched.remainingCycles == null
          ? null
          : (sched.remainingCycles! - 1).clamp(0, 9999);
      await scheduleRepo.markStaticOccurrencePaid(
        scheduleUuid: sched.uuid,
        dueDate: selection.dueDate,
        amountMinor: paidTotalMinor,
        currencyCode: currencyCode.toUpperCase(),
        paidDate: paidDate,
        linkedEntryUuid: entryUuid,
        nextRunDate: nextDate,
        remainingCycles: nextRem,
        memo: sched.name,
      );
      return;
    }

    final unpaid = occurrences
        .where(
          (o) =>
              o.scheduleUuid == sched.uuid &&
              o.status == ScheduleOccurrenceStatus.unpaid &&
              o.linkedEntryUuid == null,
        )
        .toList()
      ..sort((a, b) {
        final byDate = a.dueDate.compareTo(b.dueDate);
        return byDate != 0 ? byDate : a.sequence.compareTo(b.sequence);
      });

    final selectedIdx =
        unpaid.indexWhere((o) => o.uuid == selection.occurrenceUuid);
    if (selectedIdx < 0) return;
    final selected = unpaid[selectedIdx];

    if (paidTotalMinor <= 0) return;

    // Partial payment on the selected occurrence.
    if (selected.amountMinor > 0 && paidTotalMinor < selected.amountMinor) {
      if (selection.splitRemaining) {
        await scheduleRepo.recordPartialOccurrencePayment(
          selected.uuid,
          paidDate: paidDate,
          linkedEntryUuid: entryUuid,
          paidAmountMinor: paidTotalMinor,
          remainingAmountMinor: selected.amountMinor - paidTotalMinor,
          remainingDueDate: selection.remainingDueDate ?? selected.dueDate,
        );
      } else {
        await scheduleRepo.markOccurrencePaid(
          selected.uuid,
          paidDate: paidDate,
          linkedEntryUuid: entryUuid,
          paidAmountMinor: paidTotalMinor,
        );
      }
      return;
    }

    // Check whether the payment genuinely spans into the next unpaid occurrence.
    final hasNext = selectedIdx + 1 < unpaid.length;
    final nextOcc = hasNext ? unpaid[selectedIdx + 1] : null;
    final canWaterfall = selected.amountMinor > 0 &&
        nextOcc != null &&
        nextOcc.effectivePrincipalMinor > 0 &&
        paidTotalMinor >=
            selected.amountMinor + nextOcc.effectivePrincipalMinor;

    if (!canWaterfall) {
      await scheduleRepo.markOccurrencePaid(
        selected.uuid,
        paidDate: paidDate,
        linkedEntryUuid: entryUuid,
        paidAmountMinor: paidTotalMinor,
      );
      return;
    }

    // Waterfall across consecutive unpaid occurrences starting at `selected`.
    var remaining = paidTotalMinor;
    for (var i = selectedIdx; i < unpaid.length && remaining > 0; i++) {
      final occ = unpaid[i];
      if (occ.amountMinor <= 0) continue;
      if (remaining >= occ.amountMinor) {
        final isLastAvail = i == unpaid.length - 1;
        final next = !isLastAvail ? unpaid[i + 1] : null;
        final continueWaterfall = next != null &&
            next.effectivePrincipalMinor > 0 &&
            (remaining - occ.amountMinor) >= next.effectivePrincipalMinor;
        final appliedMinor = continueWaterfall ? occ.amountMinor : remaining;
        await scheduleRepo.markOccurrencePaid(
          occ.uuid,
          paidDate: paidDate,
          linkedEntryUuid: entryUuid,
          paidAmountMinor: appliedMinor,
        );
        remaining -= appliedMinor;
        if (!continueWaterfall) break;
      } else if (selection.splitRemaining) {
        await scheduleRepo.recordPartialOccurrencePayment(
          occ.uuid,
          paidDate: paidDate,
          linkedEntryUuid: entryUuid,
          paidAmountMinor: remaining,
          remainingAmountMinor: occ.amountMinor - remaining,
          remainingDueDate: occ.dueDate,
        );
        remaining = 0;
      } else {
        await scheduleRepo.markOccurrencePaid(
          occ.uuid,
          paidDate: paidDate,
          linkedEntryUuid: entryUuid,
          paidAmountMinor: remaining,
        );
        remaining = 0;
      }
    }
  }

  /// Persists a [CreditWaterfallPlan] as `occurrence_allocations` rows (zero
  /// occurrence row-splitting!) for a single payment [entryUuid], flipping each
  /// fully-allocated occurrence to `paid` and marking completed installment
  /// schedules inactive (`Paid Off`).
  static Future<void> applyWaterfallPayment({
    required OccurrenceAllocationRepository allocationRepo,
    required ScheduleRepository scheduleRepo,
    required CreditWaterfallPlan plan,
    required String entryUuid,
    required String paidDate,
  }) async {
    if (plan.occurrenceAllocations.isEmpty) return;
    for (final item in plan.occurrenceAllocations) {
      await allocationRepo.upsert(
        OccurrenceAllocation(
          uuid: newUuidV7(),
          occurrenceUuid: item.occurrence.uuid,
          entryUuid: entryUuid,
          allocationKind: OccurrenceAllocationKind.payment,
          principalMinor: item.principalMinor,
          interestMinor: item.interestMinor,
          feeMinor: item.feeMinor,
          allocatedAt: paidDate,
        ),
      );
      final allForOcc =
          await allocationRepo.getByOccurrenceUuid(item.occurrence.uuid);
      final totalAlloc = allForOcc
          .where((a) => a.sync.deletedAt == null)
          .fold<int>(0, (s, a) => s + a.totalMinor);
      if (totalAlloc >= item.occurrence.amountMinor) {
        await scheduleRepo.markOccurrencePaid(
          item.occurrence.uuid,
          paidDate: paidDate,
          linkedEntryUuid: entryUuid,
        );
      }
    }
  }

  /// Finds posted, non-reversed debt payment entries (`DR liabilityAccountUuid`
  /// and `CR assetWallet`) that are NOT already linked to any
  /// [ScheduleOccurrence].
  static List<UnlinkedPostedDebtPayment> findUnlinkedPostedDebtPayments({
    required String liabilityAccountUuid,
    required String currencyCode,
    required List<LedgerAccount> allAccounts,
    required List<EntryWithDetails> entries,
    required List<ScheduleOccurrence> allOccurrences,
    int? targetAmountMinor,
    String? referenceDateIso,
  }) {
    final upperCcy = currencyCode.toUpperCase();
    final accById = {for (final a in allAccounts) a.uuid: a};
    final linkedEntryUuids = <String>{
      for (final occ in allOccurrences)
        if (occ.linkedEntryUuid != null && occ.linkedEntryUuid!.isNotEmpty)
          occ.linkedEntryUuid!,
    };
    final refDt = referenceDateIso != null ? parseIsoDate(referenceDateIso) : null;
    final results = <UnlinkedPostedDebtPayment>[];

    for (final detail in entries) {
      final entry = detail.entry;
      if (entry.status != EntryStatus.posted ||
          entry.reversedEntryUuid != null ||
          entry.kind != EntryKind.transfer) {
        continue;
      }
      if (linkedEntryUuids.contains(entry.uuid)) continue;

      var liabDebit = 0;
      var assetCredit = 0;
      String? fromWalletUuid;
      String? fromWalletName;

      for (final p in detail.postings) {
        if (p.currencyCode.toUpperCase() != upperCcy) continue;
        if (p.accountUuid == liabilityAccountUuid && p.debitMinor > 0) {
          liabDebit += p.debitMinor;
        }
        final acc = accById[p.accountUuid];
        if (acc != null &&
            acc.nature == AccountNature.asset &&
            p.creditMinor > 0) {
          assetCredit += p.creditMinor;
          fromWalletUuid ??= acc.uuid;
          fromWalletName ??= acc.name;
        }
      }
      if (liabDebit <= 0 || assetCredit <= 0 || fromWalletUuid == null) {
        continue;
      }

      results.add(
        UnlinkedPostedDebtPayment(
          entryUuid: entry.uuid,
          date: entry.date,
          principalMinor: liabDebit,
          totalOutflowMinor: assetCredit,
          currencyCode: upperCcy,
          fromWalletUuid: fromWalletUuid,
          fromWalletName: fromWalletName ?? 'Wallet',
          liabilityAccountUuid: liabilityAccountUuid,
          memo: entry.memo,
          amountDifferenceMinor:
              targetAmountMinor != null ? (assetCredit - targetAmountMinor) : 0,
        ),
      );
    }

    results.sort((a, b) {
      if (targetAmountMinor != null) {
        final byDiff =
            a.amountDifferenceMinor.abs().compareTo(b.amountDifferenceMinor.abs());
        if (byDiff != 0) return byDiff;
      }
      if (refDt != null) {
        final dtA = parseIsoDate(a.date);
        final dtB = parseIsoDate(b.date);
        if (dtA != null && dtB != null) {
          final byProximity = dtA
              .difference(refDt)
              .inDays
              .abs()
              .compareTo(dtB.difference(refDt).inDays.abs());
          if (byProximity != 0) return byProximity;
        }
      }
      return b.date.compareTo(a.date);
    });
    return results;
  }

  /// Detects active `ScheduleKind.installment` schedules whose unpaid principal
  /// exceeds the linked liability account's actual ledger balance (by more than
  /// `max(₱100, 2%)`), plus active unlinked installment schedules that have no
  /// liability account assigned yet.
  static List<CreditScheduleDriftItem> detectScheduleLedgerDrift({
    required List<AccountBalance> balances,
    required Map<String, AccountGroup> groupById,
    required List<LedgerAccount> allAccounts,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    Map<String, List<UnlinkedPostedDebtPayment>> unlinkedPaymentsByLiability =
        const {},
  }) {
    final balByUuid = {for (final b in balances) b.account.uuid: b};
    final unpaidBySchedule = <String, List<ScheduleOccurrence>>{};
    for (final occ in occurrences) {
      if (occ.status == ScheduleOccurrenceStatus.unpaid &&
          occ.linkedEntryUuid == null) {
        unpaidBySchedule.putIfAbsent(occ.scheduleUuid, () => []).add(occ);
      }
    }

    final groupedSchedules = <String, List<LedgerSchedule>>{};
    final groupedOccs = <String, List<ScheduleOccurrence>>{};
    final unlinkedSchedules = <LedgerSchedule>[];
    final hasUserLiabilities = allAccounts.any(
      (a) =>
          !a.isSystem && !a.archived && a.nature == AccountNature.liability,
    );

    for (final sched in schedules) {
      if (!sched.active || sched.kind != ScheduleKind.installment) continue;
      final unpaid = unpaidBySchedule[sched.uuid] ?? const <ScheduleOccurrence>[];
      if (unpaid.isEmpty) continue;
      final liabUuid = resolveScheduleLiabilityUuid(
        schedule: sched,
        allAccounts: allAccounts,
      );
      if (liabUuid == null) {
        unlinkedSchedules.add(sched);
        continue;
      }
      groupedSchedules.putIfAbsent(liabUuid, () => []).add(sched);
      groupedOccs.putIfAbsent(liabUuid, () => []).addAll(unpaid);
    }

    final items = <CreditScheduleDriftItem>[];

    for (final entry in groupedSchedules.entries) {
      final liabUuid = entry.key;
      final bal = balByUuid[liabUuid];
      if (bal == null) continue;
      final targetCcy = bal.account.currencyCode.toUpperCase();
      final occs = (groupedOccs[liabUuid] ?? const <ScheduleOccurrence>[])
          .where((o) => o.currencyCode.toUpperCase() == targetCcy)
          .toList()
        ..sort((a, b) {
          final byDate = a.dueDate.compareTo(b.dueDate);
          return byDate != 0 ? byDate : a.sequence.compareTo(b.sequence);
        });
      if (occs.isEmpty) continue;

      final unpaidPrincipal = occs.fold<int>(
        0,
        (sum, o) => sum + o.effectivePrincipalMinor,
      );
      final owed = math.max(0, bal.balanceMinor);
      final excess = unpaidPrincipal - owed;
      final threshold = math.max(10000, (unpaidPrincipal * 0.02).round());
      if (excess <= threshold) continue;

      items.add(
        CreditScheduleDriftItem(
          liabilityAccountUuid: liabUuid,
          liabilityAccountName: bal.account.name,
          isRevolvingCreditCard:
              isRevolvingCreditCardAccount(bal.account, groupById),
          ledgerBalanceMinor: bal.balanceMinor,
          scheduledUnpaidPrincipalMinor: unpaidPrincipal,
          excessScheduledPrincipalMinor: excess,
          schedules: List<LedgerSchedule>.unmodifiable(entry.value),
          unpaidOccurrences: List<ScheduleOccurrence>.unmodifiable(occs),
          unlinkedPayments: List<UnlinkedPostedDebtPayment>.unmodifiable(
            unlinkedPaymentsByLiability[liabUuid] ?? const [],
          ),
          currencyCode: targetCcy,
        ),
      );
    }

    if (hasUserLiabilities) {
      for (final sched in unlinkedSchedules) {
        final occs = (unpaidBySchedule[sched.uuid] ?? const <ScheduleOccurrence>[])
            .toList()
          ..sort((a, b) {
            final byDate = a.dueDate.compareTo(b.dueDate);
            return byDate != 0 ? byDate : a.sequence.compareTo(b.sequence);
          });
        final unpaidPrincipal = occs.fold<int>(
          0,
          (sum, o) => sum + o.effectivePrincipalMinor,
        );
        if (unpaidPrincipal <= 0) continue;
        final ccy = occs.first.currencyCode.toUpperCase();
        final suggested = suggestLiabilityForUnlinkedSchedule(
          schedule: sched,
          allAccounts: allAccounts,
        );
        final suggestedBal =
            suggested != null ? (balByUuid[suggested.uuid]?.balanceMinor ?? 0) : 0;
        final suggestedUnlinkedPayments = suggested != null
            ? (unlinkedPaymentsByLiability[suggested.uuid] ?? const [])
            : const <UnlinkedPostedDebtPayment>[];
        items.add(
          CreditScheduleDriftItem(
            liabilityAccountUuid: null,
            liabilityAccountName: sched.name,
            suggestedLiabilityAccountUuid: suggested?.uuid,
            suggestedLiabilityAccountName: suggested?.name,
            isRevolvingCreditCard: suggested != null &&
                isRevolvingCreditCardAccount(suggested, groupById),
            ledgerBalanceMinor: suggestedBal,
            scheduledUnpaidPrincipalMinor: unpaidPrincipal,
            excessScheduledPrincipalMinor:
                math.max(0, unpaidPrincipal - math.max(0, suggestedBal)),
            schedules: List<LedgerSchedule>.unmodifiable([sched]),
            unpaidOccurrences: List<ScheduleOccurrence>.unmodifiable(occs),
            unlinkedPayments: List<UnlinkedPostedDebtPayment>.unmodifiable(
              suggestedUnlinkedPayments,
            ),
            currencyCode: ccy,
          ),
        );
      }
    }

    items.sort(
      (a, b) => b.excessScheduledPrincipalMinor
          .compareTo(a.excessScheduledPrincipalMinor),
    );
    return items;
  }
}
