// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../core/utils/currency_totals.dart';
import '../../finance/models/finance_summary.dart';
import '../../finance/models/transaction_model.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../people/models/person_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../../recurring/models/recurring_rule_model.dart';

class DashboardSummary {
  final List<Person> people;
  final Map<String, CurrencyTotals> balancesByPerson;
  final Map<String, int> unpaidItemCountsByPerson;
  final CurrencyTotals grandTotal;
  final CurrencyTotals youOweTotal;
  final CurrencyTotals myShare;
  final CurrencyTotals todaySpending;
  final CurrencyTotals thisMonthSpending;
  final List<DailySpendPoint> last7Days;
  final double sevenDayAverage;
  final String primaryCurrency;
  final List<Receipt> recentReceipts;
  final Map<String, double> receiptTotals;
  final Map<String, int> receiptItemCounts;
  final Map<String, int> receiptUntaggedCounts;
  final int untaggedCount;

  const DashboardSummary({
    required this.people,
    required this.balancesByPerson,
    required this.unpaidItemCountsByPerson,
    required this.grandTotal,
    this.youOweTotal = const CurrencyTotals.empty(),
    required this.myShare,
    this.todaySpending = const CurrencyTotals.empty(),
    this.thisMonthSpending = const CurrencyTotals.empty(),
    this.last7Days = const [],
    this.sevenDayAverage = 0.0,
    this.primaryCurrency = '₱',
    required this.recentReceipts,
    required this.receiptTotals,
    required this.receiptItemCounts,
    required this.receiptUntaggedCounts,
    required this.untaggedCount,
  });

  CurrencyTotals balanceFor(String personId) =>
      balancesByPerson[personId] ?? const CurrencyTotals.empty();

  int unpaidItemCountFor(String personId) =>
      unpaidItemCountsByPerson[personId] ?? 0;

  double totalForReceipt(String receiptId) => receiptTotals[receiptId] ?? 0.0;

  int itemCountForReceipt(String receiptId) =>
      receiptItemCounts[receiptId] ?? 0;

  int untaggedCountForReceipt(String receiptId) =>
      receiptUntaggedCounts[receiptId] ?? 0;
}

/// Summary of bills & splits owed strictly for the current calendar month,
/// so the Home KPI card stays calm and actionable instead of surfacing
/// multi-month total debt.
class MonthlyDueSummary {
  final double totalForMonth;
  final double paidForMonth;
  final double remainingDue;
  final int totalBillsCount;
  final int paidBillsCount;
  final int unpaidBillsCount;
  final double splitsYouOwe;

  const MonthlyDueSummary({
    required this.totalForMonth,
    required this.paidForMonth,
    required this.remainingDue,
    required this.totalBillsCount,
    required this.paidBillsCount,
    required this.unpaidBillsCount,
    required this.splitsYouOwe,
  });

  double get paidProgress {
    if (totalForMonth <= 0.005) {
      return remainingDue <= 0.005 ? 1.0 : 0.0;
    }
    return (paidForMonth / totalForMonth).clamp(0.0, 1.0);
  }

  static MonthlyDueSummary compute({
    required List<InstallmentPlan> installmentPlans,
    required List<RecurringRule> recurringRules,
    required double splitsYouOwe,
    required String currency,
    DateTime? now,
  }) {
    final refDate = now ?? DateTime.now();
    var total = 0.0;
    var paid = 0.0;
    var remaining = 0.0;
    var totalCount = 0;
    var paidCount = 0;
    var unpaidCount = 0;

    for (final plan in installmentPlans) {
      if (plan.currency != currency) continue;
      for (final mini in plan.minis) {
        if (mini.dueDate.year != refDate.year ||
            mini.dueDate.month != refDate.month) {
          continue;
        }
        totalCount++;
        total += mini.amount;
        paid += mini.effectivePaidAmount;
        if (mini.paid || mini.remainingAmount <= 0.005) {
          paidCount++;
        } else {
          unpaidCount++;
          remaining += mini.remainingAmount;
        }
      }
    }

    for (final rule in recurringRules) {
      if (!rule.active ||
          rule.type != TransactionType.expense ||
          rule.currency != currency) {
        continue;
      }
      if (rule.nextDueDate.year != refDate.year ||
          rule.nextDueDate.month != refDate.month) {
        continue;
      }
      totalCount++;
      total += rule.amount;
      paid += rule.paidThisCycle.clamp(0.0, rule.amount);
      if (rule.remainingThisCycle <= 0.005) {
        paidCount++;
      } else {
        unpaidCount++;
        remaining += rule.remainingThisCycle;
      }
    }

    final cleanSplits = splitsYouOwe > 0.005 ? splitsYouOwe : 0.0;
    return MonthlyDueSummary(
      totalForMonth: total + cleanSplits,
      paidForMonth: paid,
      remainingDue: remaining + cleanSplits,
      totalBillsCount: totalCount,
      paidBillsCount: paidCount,
      unpaidBillsCount: unpaidCount,
      splitsYouOwe: cleanSplits,
    );
  }
}
