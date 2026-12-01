// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../core/utils/currency_totals.dart';
import '../../accounts/models/account_model.dart';
import '../../categories/models/category_model.dart';
import '../../receipts/models/receipt_model.dart';
import 'transaction_model.dart';

class DailySpendPoint {
  final DateTime date;
  final double amount;
  final bool isToday;

  const DailySpendPoint({
    required this.date,
    required this.amount,
    this.isToday = false,
  });
}

class MonthlyTrendPoint {
  final DateTime month;
  final double spending;
  final double income;
  final bool isSelected;

  const MonthlyTrendPoint({
    required this.month,
    required this.spending,
    required this.income,
    this.isSelected = false,
  });
}

class CategorySpend {
  final FinanceCategory category;
  final CurrencyTotals totals;
  final int entryCount;

  /// Share of total monthly spending in the primary currency (0.0 to 1.0).
  final double shareFraction;

  const CategorySpend({
    required this.category,
    required this.totals,
    required this.entryCount,
    required this.shareFraction,
  });
}

class StoreSpend {
  final String storeName;
  final CurrencyTotals totals;
  final int entryCount;

  const StoreSpend({
    required this.storeName,
    required this.totals,
    required this.entryCount,
  });
}

/// One grouped bill, debt payment, or paid installment line in
/// [BillsVsDailySummary].
class BillSpendItem {
  final String title;
  final double amount;
  final int count;
  final double shareOfBills;
  final bool isInstallment;

  const BillSpendItem({
    required this.title,
    required this.amount,
    required this.count,
    required this.shareOfBills,
    this.isInstallment = false,
  });
}

/// Monthly split comparing fixed **Bills & Debt Paid** (recurring bills, debt
/// deductions, utilities, advance bill payments, and paid BNPL minis) against
/// discretionary **Daily Spending**.
class BillsVsDailySummary {
  final double billsTotal;
  final double dailyTotal;
  final List<BillSpendItem> items;

  const BillsVsDailySummary({
    this.billsTotal = 0.0,
    this.dailyTotal = 0.0,
    this.items = const [],
  });

  double get combinedTotal => billsTotal + dailyTotal;

  double get billsShare => combinedTotal > 0.005
      ? (billsTotal / combinedTotal).clamp(0.0, 1.0)
      : 0.0;

  double get dailyShare => combinedTotal > 0.005
      ? (dailyTotal / combinedTotal).clamp(0.0, 1.0)
      : 0.0;

  bool get hasAny => combinedTotal > 0.005;
}

enum FinanceFeedKind {
  expense,
  income,
  collection,
  transfer,
  receipt,
  adjustment,
}

/// Unified activity row shown in the Finance tab's monthly feed.
class FinanceFeedItem {
  final String id;
  final FinanceFeedKind kind;
  final String title;
  final String subtitle;
  final DateTime date;
  final double amount;
  final String currency;
  final FinanceCategory? category;
  final Account? account;
  final Account? toAccount;
  final FinanceTransaction? transaction;
  final Receipt? receipt;

  const FinanceFeedItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.date,
    required this.amount,
    required this.currency,
    this.category,
    this.account,
    this.toAccount,
    this.transaction,
    this.receipt,
  });

  /// True for real money movements (payments, receipts, transfers, income),
  /// excluding non-movement ledger adjustments (e.g. Opening Balance or
  /// balance reconciliations).
  bool get isMovement => kind != FinanceFeedKind.adjustment;

  /// True when this movement is an outflow / negative balance change.
  bool get isNegative =>
      kind == FinanceFeedKind.expense ||
      kind == FinanceFeedKind.receipt ||
      (kind == FinanceFeedKind.adjustment && amount < 0);

  /// True when this movement is an inflow / positive balance change.
  bool get isPositive =>
      kind == FinanceFeedKind.income ||
      kind == FinanceFeedKind.collection ||
      (kind == FinanceFeedKind.adjustment && amount >= 0);
}

/// Monthly personal finance overview for [FinanceView].
class FinanceSummary {
  final DateTime month;
  final String primaryCurrency;
  final CurrencyTotals todaySpending;
  final double dailyAverage;
  final CurrencyTotals incomeTotals;
  final CurrencyTotals spendingTotals;
  final CurrencyTotals netTotals;
  final List<DailySpendPoint> last7Days;
  final List<MonthlyTrendPoint> sixMonthTrend;
  final BillsVsDailySummary billsVsDaily;
  final List<CategorySpend> categoryBreakdown;
  final List<StoreSpend> topStores;
  final List<FinanceFeedItem> feedItems;
  final int pendingCount;

  const FinanceSummary({
    required this.month,
    this.primaryCurrency = '₱',
    this.todaySpending = const CurrencyTotals.empty(),
    this.dailyAverage = 0.0,
    required this.incomeTotals,
    required this.spendingTotals,
    required this.netTotals,
    this.last7Days = const [],
    this.sixMonthTrend = const [],
    this.billsVsDaily = const BillsVsDailySummary(),
    required this.categoryBreakdown,
    required this.topStores,
    required this.feedItems,
    required this.pendingCount,
  });
}
