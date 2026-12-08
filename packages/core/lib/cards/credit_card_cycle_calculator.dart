// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../models/derived_models.dart';
import '../models/enums.dart';
import '../models/masterdata_models.dart';
import '../utils/schedule_template.dart';

/// Pure-Dart credit card statement cycle, due date, and utilization snapshot.
class CreditCardStatementSummary {
  final LedgerAccount account;

  /// Current total owed (`> 0` owed, `< 0` overpaid credit).
  final int currentBalanceMinor;
  final int? creditLimitMinor;
  final int? availableCreditMinor;

  /// Most recently closed statement date (`statementDay` configured).
  final String? lastStatementDate;

  /// Next upcoming statement closing date (`statementDay` configured).
  final String? nextStatementDate;

  /// Active due date for the last closed statement (or next upcoming `dueDay`).
  final String? dueDate;

  /// Calendar days from `today` to [dueDate] (`< 0` means overdue).
  final int? daysUntilDue;

  /// Net balance owed on [lastStatementDate] (`>= 0`).
  final int statementBalanceMinor;

  /// Payments/refunds applied to this card strictly after [lastStatementDate].
  final int paymentsSinceStatementMinor;

  /// Remaining unpaid portion of [statementBalanceMinor], clamped to current
  /// total balance owed (`>= 0`).
  final int remainingStatementDueMinor;

  /// New charges/fees posted strictly after [lastStatementDate] (`>= 0`).
  final int unbilledChargesMinor;

  const CreditCardStatementSummary({
    required this.account,
    required this.currentBalanceMinor,
    required this.creditLimitMinor,
    required this.availableCreditMinor,
    required this.lastStatementDate,
    required this.nextStatementDate,
    required this.dueDate,
    required this.daysUntilDue,
    required this.statementBalanceMinor,
    required this.paymentsSinceStatementMinor,
    required this.remainingStatementDueMinor,
    required this.unbilledChargesMinor,
  });

  bool get hasCreditLimit => creditLimitMinor != null && creditLimitMinor! > 0;

  bool get hasStatementCycle => lastStatementDate != null;

  bool get hasDueDate => dueDate != null;

  bool get isOverpaid => currentBalanceMinor < 0;

  int get overpaidCreditMinor =>
      currentBalanceMinor < 0 ? -currentBalanceMinor : 0;

  double get utilizationRatio {
    if (!hasCreditLimit || currentBalanceMinor <= 0) return 0.0;
    return (currentBalanceMinor / creditLimitMinor!).clamp(0.0, 1.0);
  }

  int get utilizationPercent {
    if (!hasCreditLimit || currentBalanceMinor <= 0) return 0;
    return ((currentBalanceMinor / creditLimitMinor!) * 100).clamp(0, 999).round();
  }

  /// True when a statement closed with a positive balance and has since been
  /// fully covered by payments/refunds.
  bool get isStatementPaid =>
      hasStatementCycle &&
      statementBalanceMinor > 0 &&
      remainingStatementDueMinor == 0;

  /// True when an unpaid statement balance is past its [dueDate].
  bool get isOverdue =>
      remainingStatementDueMinor > 0 &&
      daysUntilDue != null &&
      daysUntilDue! < 0;

  /// Recommended payment amount when user opens "Pay Card":
  /// remaining statement due if positive, otherwise full owed balance.
  int get suggestedPaymentMinor {
    if (remainingStatementDueMinor > 0) return remainingStatementDueMinor;
    return currentBalanceMinor > 0 ? currentBalanceMinor : 0;
  }

  /// Fixed/default interest or service-fee rate in basis points (e.g. 500 = 5%).
  int? get interestRateBps => account.interestRateBps;

  bool get hasInterestRate => interestRateBps != null && interestRateBps! > 0;

  /// Estimated interest/service fee on the current principal owed (never reduces
  /// remaining credit limit — limit is strictly `creditLimit - principal`).
  int get estimatedInterestMinor {
    if (!hasInterestRate || currentBalanceMinor <= 0) return 0;
    return CreditCardCycleCalculator.computeInterestMinor(
      currentBalanceMinor,
      interestRateBps!,
    );
  }

  /// Estimated total repayment (`principal + estimated interest/fee`).
  int get estimatedTotalPayoffMinor {
    if (currentBalanceMinor <= 0) return 0;
    return currentBalanceMinor + estimatedInterestMinor;
  }
}

/// Computes credit card statement cycle, remaining statement due, unbilled
/// spend, and due date countdown strictly from posted ledger entries.
abstract final class CreditCardCycleCalculator {
  /// Parses a human percentage string (e.g. `"5"`, `"6.99"`, `"5%"`) into
  /// integer basis points (`500`, `699`), or `null` if blank/invalid/negative.
  static int? parseInterestRateBps(String raw) {
    final cleaned = raw.trim().replaceAll('%', '').replaceAll(',', '');
    if (cleaned.isEmpty) return null;
    final pct = double.tryParse(cleaned);
    if (pct == null || !pct.isFinite || pct < 0 || pct > 1000) return null;
    return (pct * 100).round();
  }

  /// Formats basis points cleanly for UI display/editing (e.g. `500` -> `"5"`,
  /// `699` -> `"6.99"`, `550` -> `"5.5"`).
  static String formatInterestRatePercent(int bps) {
    final pct = bps / 100.0;
    final fixed = pct.toStringAsFixed(2);
    if (fixed.endsWith('.00')) return fixed.substring(0, fixed.length - 3);
    if (fixed.endsWith('0')) return fixed.substring(0, fixed.length - 1);
    return fixed;
  }

  /// Computes integer minor interest/fee for [principalMinor] at [rateBps].
  static int computeInterestMinor(int principalMinor, int rateBps) {
    if (principalMinor <= 0 || rateBps <= 0) return 0;
    return ((principalMinor * rateBps) / 10000).round();
  }

  /// Computes the implied interest rate in basis points from a principal and fee.
  static int? impliedInterestRateBps({
    required int principalMinor,
    required int feeMinor,
  }) {
    if (principalMinor <= 0 || feeMinor < 0) return null;
    return ((feeMinor * 10000) / principalMinor).round();
  }

  /// Splits a gross payment alert (e.g. ₱10,500 at 5% fee) into implied
  /// `(principalMinor, feeMinor)` (`₱10,000`, `₱500`).
  static ({int principalMinor, int feeMinor}) splitGrossPayment({
    required int grossMinor,
    required int rateBps,
  }) {
    if (grossMinor <= 0 || rateBps <= 0) {
      return (principalMinor: grossMinor > 0 ? grossMinor : 0, feeMinor: 0);
    }
    final principal = ((grossMinor * 10000) / (10000 + rateBps)).round();
    final clampedPrincipal = principal.clamp(0, grossMinor);
    return (
      principalMinor: clampedPrincipal,
      feeMinor: grossMinor - clampedPrincipal,
    );
  }

  static CreditCardStatementSummary compute({
    required LedgerAccount account,
    required int currentBalanceMinor,
    required List<EntryWithDetails> entries,
    DateTime? today,
  }) {
    final now = today ?? DateTime.now();
    final todayMidnight = DateTime(now.year, now.month, now.day);
    final limit = account.creditLimitMinor;
    final avail = (limit != null && account.nature == AccountNature.liability)
        ? limit - currentBalanceMinor
        : null;

    final stmtDay = _validDay(account.statementDay);
    final dueDay = _validDay(account.dueDay);

    if (stmtDay == null) {
      String? dueIso;
      int? daysUntilDue;
      if (dueDay != null) {
        final thisMonthDue =
            clampCalendarDate(todayMidnight.year, todayMidnight.month, dueDay);
        final nextDue = thisMonthDue.isBefore(todayMidnight)
            ? clampCalendarDate(
                todayMidnight.year,
                todayMidnight.month + 1,
                dueDay,
              )
            : thisMonthDue;
        dueIso = formatIsoDate(nextDue);
        daysUntilDue = nextDue.difference(todayMidnight).inDays;
      }
      return CreditCardStatementSummary(
        account: account,
        currentBalanceMinor: currentBalanceMinor,
        creditLimitMinor: limit,
        availableCreditMinor: avail,
        lastStatementDate: null,
        nextStatementDate: null,
        dueDate: dueIso,
        daysUntilDue: daysUntilDue,
        statementBalanceMinor: 0,
        paymentsSinceStatementMinor: 0,
        remainingStatementDueMinor: 0,
        unbilledChargesMinor: currentBalanceMinor > 0 ? currentBalanceMinor : 0,
      );
    }

    // Determine last closed statement date & next statement closing date.
    final thisMonthStmt =
        clampCalendarDate(todayMidnight.year, todayMidnight.month, stmtDay);
    final DateTime lastStmtDt;
    final DateTime nextStmtDt;
    if (!todayMidnight.isBefore(thisMonthStmt)) {
      lastStmtDt = thisMonthStmt;
      nextStmtDt = clampCalendarDate(
        todayMidnight.year,
        todayMidnight.month + 1,
        stmtDay,
      );
    } else {
      lastStmtDt = clampCalendarDate(
        todayMidnight.year,
        todayMidnight.month - 1,
        stmtDay,
      );
      nextStmtDt = thisMonthStmt;
    }

    final lastStmtIso = formatIsoDate(lastStmtDt);
    final nextStmtIso = formatIsoDate(nextStmtDt);

    // Determine the due date corresponding to [lastStmtDt].
    // If dueDay > statementDay, it falls in the same calendar month as lastStmtDt;
    // otherwise (e.g. statement day 15, due day 5), it falls in the next month.
    DateTime? dueDt;
    if (dueDay != null) {
      final sameMonth = dueDay > stmtDay;
      dueDt = clampCalendarDate(
        lastStmtDt.year,
        sameMonth ? lastStmtDt.month : lastStmtDt.month + 1,
        dueDay,
      );
    }

    final targetCcy = account.currencyCode.toUpperCase();
    var balanceAtLastStmt = 0;
    var unbilledCharges = 0;
    var paymentsSinceStmt = 0;

    for (final detail in entries) {
      if (detail.entry.status != EntryStatus.posted ||
          detail.entry.reversedEntryUuid != null) {
        continue;
      }
      final isAfterLastStmt = detail.entry.date.compareTo(lastStmtIso) > 0;
      for (final p in detail.postings) {
        if (p.accountUuid != account.uuid) continue;
        if (p.currencyCode.toUpperCase() != targetCcy) continue;
        if (!isAfterLastStmt) {
          balanceAtLastStmt += p.creditMinor - p.debitMinor;
        } else {
          unbilledCharges += p.creditMinor;
          paymentsSinceStmt += p.debitMinor;
        }
      }
    }

    final stmtBalPositive = balanceAtLastStmt > 0 ? balanceAtLastStmt : 0;
    final maxPayable = currentBalanceMinor > 0 ? currentBalanceMinor : 0;
    final rawRemainingDue = stmtBalPositive - paymentsSinceStmt;
    final remainingDue = rawRemainingDue <= 0
        ? 0
        : (rawRemainingDue > maxPayable ? maxPayable : rawRemainingDue);

    // If the closed statement is already fully paid (or had 0 balance) and its
    // due date has already passed, show the upcoming cycle's due date instead.
    if (dueDt != null &&
        remainingDue == 0 &&
        dueDt.isBefore(todayMidnight) &&
        dueDay != null) {
      final sameMonth = dueDay > stmtDay;
      dueDt = clampCalendarDate(
        nextStmtDt.year,
        sameMonth ? nextStmtDt.month : nextStmtDt.month + 1,
        dueDay,
      );
    }

    return CreditCardStatementSummary(
      account: account,
      currentBalanceMinor: currentBalanceMinor,
      creditLimitMinor: limit,
      availableCreditMinor: avail,
      lastStatementDate: lastStmtIso,
      nextStatementDate: nextStmtIso,
      dueDate: dueDt != null ? formatIsoDate(dueDt) : null,
      daysUntilDue: dueDt?.difference(todayMidnight).inDays,
      statementBalanceMinor: stmtBalPositive,
      paymentsSinceStatementMinor: paymentsSinceStmt,
      remainingStatementDueMinor: remainingDue,
      unbilledChargesMinor: unbilledCharges,
    );
  }

  static int? _validDay(int? d) => (d != null && d >= 1 && d <= 31) ? d : null;
}
