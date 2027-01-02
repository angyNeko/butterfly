// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'enums.dart';

/// How projected discretionary spend is estimated for remaining/future days.
enum ReportProjectionBasis {
  /// Uses the rolling historical daily discretionary average.
  historicalDailyAvg('Daily Avg'),

  /// Uses the user's configured daily spend limit (`AppPreferences.dailySpendLimitMinor`).
  dailyLimit('Daily Limit');

  final String label;
  const ReportProjectionBasis(this.label);
}

/// Whether spending charts show all expenses or only daily-budget discretionary spend.
enum ReportSpendMode {
  /// All non-tax, non-rounding expenses (including fixed bills & installments).
  actual('All Spend'),

  /// Discretionary spend only (excludes `excludeFromDailyGauge` tags).
  discretionary('Daily Budget');

  final String label;
  const ReportSpendMode(this.label);
}

/// Temporal position of a report period relative to today.
enum ReportPeriodState {
  past,
  current,
  future,
}

/// Legacy combined synthetic category UUID for debt payments.
const String cardAndLoanPaymentsCategoryUuid = '__card_and_loan_payments__';

/// Synthetic category UUID used in **Cash Flow** mode for principal payments
/// made from liquid accounts toward revolving **Credit Card** accounts.
const String creditCardPaymentsCategoryUuid = '__credit_card_payments__';

/// Synthetic category UUID used in **Cash Flow** mode for principal payments
/// made from liquid accounts toward **BNPL & Loans** (non-card liabilities).
const String loansAndBnplPaymentsCategoryUuid = '__loans_and_bnpl_payments__';

/// Returns `true` when [uuid] is one of the synthetic Cash Flow debt-payment
/// category buckets (`Credit Card Payments`, `Loans & BNPL`, or legacy).
bool isDebtPaymentCategoryUuid(String uuid) =>
    uuid == creditCardPaymentsCategoryUuid ||
    uuid == loansAndBnplPaymentsCategoryUuid ||
    uuid == cardAndLoanPaymentsCategoryUuid;

/// Aggregated daily ledger fact row derived from posted/non-voided postings.
///
/// On mobile (`apps/mobile`), rows for completed past days (`date < today`) are
/// persisted in the local-only `daily_ledger_rollups` SQLite table so weekly
/// and 3/6/9/12-month reports do not recompute historical postings on every
/// view, while today is computed live and merged seamlessly.
class DailyRollupBucket {
  /// ISO calendar date `YYYY-MM-DD`.
  final String date;
  final String currencyCode;
  final String accountUuid;
  final String? merchantUuid;
  final String? paymentAccountUuid;

  /// `true` when the underlying posting carries a tag with
  /// `excludeFromDailyGauge = true` or belongs to a tax/statutory account.
  final bool excludedFromDaily;

  /// Net expense in minor units (`debit - credit`) for non-tax, non-rounding
  /// expense accounts.
  final int expenseMinor;

  /// Net income in minor units (`credit - debit`) for income accounts.
  final int incomeMinor;

  /// Net withholding tax in minor units (`debit - credit`) for
  /// `TaxTag.withholdingTax` accounts.
  final int taxWithholdingMinor;

  /// Net statutory deductions in minor units (`debit - credit`) for
  /// `TaxTag.statutory` accounts (SSS, PhilHealth, Pag-IBIG).
  final int statutoryMinor;

  /// Principal repaid from a liquid asset account (`paymentAccountUuid`) toward
  /// a liability account (`accountUuid` — Credit Card, BNPL, or Loan).
  final int debtPaymentMinor;

  /// Number of distinct posted entries contributing to this bucket.
  final int entryCount;

  const DailyRollupBucket({
    required this.date,
    required this.currencyCode,
    required this.accountUuid,
    this.merchantUuid,
    this.paymentAccountUuid,
    this.excludedFromDaily = false,
    this.expenseMinor = 0,
    this.incomeMinor = 0,
    this.taxWithholdingMinor = 0,
    this.statutoryMinor = 0,
    this.debtPaymentMinor = 0,
    this.entryCount = 0,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyRollupBucket &&
          date == other.date &&
          currencyCode == other.currencyCode &&
          accountUuid == other.accountUuid &&
          merchantUuid == other.merchantUuid &&
          paymentAccountUuid == other.paymentAccountUuid &&
          excludedFromDaily == other.excludedFromDaily &&
          expenseMinor == other.expenseMinor &&
          incomeMinor == other.incomeMinor &&
          taxWithholdingMinor == other.taxWithholdingMinor &&
          statutoryMinor == other.statutoryMinor &&
          debtPaymentMinor == other.debtPaymentMinor &&
          entryCount == other.entryCount;

  @override
  int get hashCode => Object.hash(
        date,
        currencyCode,
        accountUuid,
        merchantUuid,
        paymentAccountUuid,
        excludedFromDaily,
        expenseMinor,
        incomeMinor,
        taxWithholdingMinor,
        statutoryMinor,
        debtPaymentMinor,
        entryCount,
      );
}

/// A scheduled bill, installment, or recurring income item projected onto a
/// calendar date within a report window.
class ProjectedScheduleItem {
  final String id;
  final String title;

  /// ISO calendar date `YYYY-MM-DD`.
  final String date;
  final int amountMinor;
  final String currencyCode;
  final ScheduleKind kind;
  final bool isPaid;
  final bool isSkipped;
  final String scheduleUuid;
  final String? accountUuid;
  final String? merchantUuid;
  final bool isVariableAmount;

  const ProjectedScheduleItem({
    required this.id,
    required this.title,
    required this.date,
    required this.amountMinor,
    required this.currencyCode,
    required this.kind,
    this.isPaid = false,
    this.isSkipped = false,
    required this.scheduleUuid,
    this.accountUuid,
    this.merchantUuid,
    this.isVariableAmount = false,
  });

  bool get isOutflow =>
      kind == ScheduleKind.bill || kind == ScheduleKind.installment;
  bool get isInflow => kind == ScheduleKind.income;
  bool get isPending => !isPaid && !isSkipped;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProjectedScheduleItem &&
          id == other.id &&
          title == other.title &&
          date == other.date &&
          amountMinor == other.amountMinor &&
          currencyCode == other.currencyCode &&
          kind == other.kind &&
          isPaid == other.isPaid &&
          isSkipped == other.isSkipped &&
          scheduleUuid == other.scheduleUuid &&
          accountUuid == other.accountUuid &&
          merchantUuid == other.merchantUuid &&
          isVariableAmount == other.isVariableAmount;

  @override
  int get hashCode => Object.hash(
        id,
        title,
        date,
        amountMinor,
        currencyCode,
        kind,
        isPaid,
        isSkipped,
        scheduleUuid,
        accountUuid,
        merchantUuid,
        isVariableAmount,
      );
}

/// Category spending breakdown item with optional period-over-period delta.
class ReportCategorySlice {
  final String accountUuid;
  final String name;
  final String? colorHex;
  final int amountMinor;
  final int previousAmountMinor;
  final double shareFraction;
  final int entryCount;

  const ReportCategorySlice({
    required this.accountUuid,
    required this.name,
    this.colorHex,
    required this.amountMinor,
    this.previousAmountMinor = 0,
    required this.shareFraction,
    this.entryCount = 0,
  });

  int get deltaMinor => amountMinor - previousAmountMinor;

  double? get deltaPercent {
    if (previousAmountMinor <= 0) return null;
    return (deltaMinor / previousAmountMinor) * 100.0;
  }
}

/// Merchant spending rank row.
class ReportMerchantStat {
  final String? merchantUuid;
  final String name;
  final int amountMinor;
  final int entryCount;

  const ReportMerchantStat({
    this.merchantUuid,
    required this.name,
    required this.amountMinor,
    required this.entryCount,
  });
}

/// Payment source (wallet, bank, credit card, BNPL) spend summary.
class ReportPaymentSourceStat {
  final String accountUuid;
  final String name;
  final AccountNature nature;
  final String? colorHex;
  final int amountMinor;
  final double shareFraction;
  final int entryCount;

  const ReportPaymentSourceStat({
    required this.accountUuid,
    required this.name,
    required this.nature,
    this.colorHex,
    required this.amountMinor,
    required this.shareFraction,
    this.entryCount = 0,
  });

  bool get isLiability => nature == AccountNature.liability;
}

/// Single day point combining actual ledger spend/income and future projections.
class ReportDayPoint {
  final DateTime date;
  final String isoDate;
  final int actualDiscretionaryMinor;
  final int actualExcludedMinor;
  final int actualDebtPaymentsMinor;
  final int actualIncomeMinor;
  final int projectedDiscretionaryMinor;
  final int projectedBillsMinor;
  final int projectedIncomeMinor;

  /// Snapshotted projected daily discretionary spend persisted in
  /// `daily_projection_snapshots` (preserved even for past days for
  /// Projections vs. Actuals comparison).
  final int? snapshottedProjectedSpendMinor;

  /// Snapshotted projected ending liquid cash persisted in
  /// `daily_projection_snapshots`.
  final int? snapshottedProjectedEndingCashMinor;
  final bool isToday;
  final bool isFuture;

  const ReportDayPoint({
    required this.date,
    required this.isoDate,
    this.actualDiscretionaryMinor = 0,
    this.actualExcludedMinor = 0,
    this.actualDebtPaymentsMinor = 0,
    this.actualIncomeMinor = 0,
    this.projectedDiscretionaryMinor = 0,
    this.projectedBillsMinor = 0,
    this.projectedIncomeMinor = 0,
    this.snapshottedProjectedSpendMinor,
    this.snapshottedProjectedEndingCashMinor,
    this.isToday = false,
    this.isFuture = false,
  });

  int get actualTotalSpendMinor =>
      actualDiscretionaryMinor + actualExcludedMinor + actualDebtPaymentsMinor;

  int get projectedTotalSpendMinor =>
      projectedDiscretionaryMinor + projectedBillsMinor;

  int actualSpendFor(ReportSpendMode mode) =>
      mode == ReportSpendMode.discretionary
          ? actualDiscretionaryMinor
          : actualTotalSpendMinor;

  int projectedSpendFor(ReportSpendMode mode) =>
      mode == ReportSpendMode.discretionary
          ? projectedDiscretionaryMinor
          : projectedTotalSpendMinor;

  int totalCombinedSpendFor(ReportSpendMode mode) =>
      actualSpendFor(mode) + projectedSpendFor(mode);
}

/// Complete analytics & forecast payload for the Weekly Report page.
class WeeklyReportData {
  final DateTime weekStart;
  final DateTime weekEnd;
  final String currencyCode;
  final ReportPeriodState periodState;
  final ReportSpendMode spendMode;
  final ReportLedgerLens lens;
  final ReportProjectionBasis projectionBasis;

  /// Historical rolling daily discretionary baseline in minor units.
  final int historicalDailyAvgMinor;

  /// Active projection daily rate (either [historicalDailyAvgMinor] or [dailyLimitMinor]).
  final int projectionDailyRateMinor;
  final int dailyLimitMinor;

  // Actual totals recorded in this week
  final int actualDiscretionaryMinor;
  final int actualBillsMinor;
  final int actualDebtPaymentsMinor;
  final int actualIncomeMinor;

  // Projected totals for remaining/future days in this week
  final int projectedDiscretionaryMinor;
  final int projectedBillsMinor;
  final int projectedIncomeMinor;

  // Prior week totals for WoW comparison
  final int previousWeekSpendMinor;
  final int previousWeekIncomeMinor;

  // Day-level metrics
  final int elapsedDays;
  final int futureDays;
  final int daysOnTrack;
  final int daysOverLimit;
  final int noSpendDays;

  final List<ReportDayPoint> days;
  final List<ReportCategorySlice> categories;
  final List<ReportPaymentSourceStat> paymentSources;
  final List<ReportPaymentSourceStat> debtPaymentsByAccount;
  final List<ReportMerchantStat> topMerchants;
  final List<ProjectedScheduleItem> scheduledItems;
  final List<String> insights;

  const WeeklyReportData({
    required this.weekStart,
    required this.weekEnd,
    required this.currencyCode,
    required this.periodState,
    required this.spendMode,
    this.lens = ReportLedgerLens.combined,
    required this.projectionBasis,
    required this.historicalDailyAvgMinor,
    required this.projectionDailyRateMinor,
    required this.dailyLimitMinor,
    required this.actualDiscretionaryMinor,
    required this.actualBillsMinor,
    this.actualDebtPaymentsMinor = 0,
    required this.actualIncomeMinor,
    required this.projectedDiscretionaryMinor,
    required this.projectedBillsMinor,
    required this.projectedIncomeMinor,
    required this.previousWeekSpendMinor,
    required this.previousWeekIncomeMinor,
    required this.elapsedDays,
    required this.futureDays,
    required this.daysOnTrack,
    required this.daysOverLimit,
    required this.noSpendDays,
    required this.days,
    required this.categories,
    required this.paymentSources,
    this.debtPaymentsByAccount = const [],
    required this.topMerchants,
    required this.scheduledItems,
    required this.insights,
  });

  int get actualTotalSpendMinor =>
      actualDiscretionaryMinor + actualBillsMinor + actualDebtPaymentsMinor;
  int get projectedTotalSpendMinor =>
      projectedDiscretionaryMinor + projectedBillsMinor;

  int get actualHeadlineSpendMinor => spendMode == ReportSpendMode.discretionary
      ? actualDiscretionaryMinor
      : actualTotalSpendMinor;

  int get projectedHeadlineSpendMinor =>
      spendMode == ReportSpendMode.discretionary
          ? projectedDiscretionaryMinor
          : projectedTotalSpendMinor;

  int get forecastTotalSpendMinor =>
      actualHeadlineSpendMinor + projectedHeadlineSpendMinor;

  int get forecastTotalIncomeMinor => actualIncomeMinor + projectedIncomeMinor;

  int get forecastNetCashflowMinor =>
      forecastTotalIncomeMinor - (actualTotalSpendMinor + projectedTotalSpendMinor);

  int get actualDailyAverageMinor =>
      elapsedDays > 0 ? (actualHeadlineSpendMinor / elapsedDays).round() : 0;

  int get forecastDailyAverageMinor =>
      (forecastTotalSpendMinor / 7).round();

  int get totalBillsMinor => actualBillsMinor + projectedBillsMinor;

  int get totalDiscretionaryMinor =>
      actualDiscretionaryMinor + projectedDiscretionaryMinor;

  double get billsShareFraction {
    final total = totalBillsMinor + totalDiscretionaryMinor;
    if (total <= 0) return 0.0;
    return (totalBillsMinor / total).clamp(0.0, 1.0);
  }

  int get wowDeltaMinor => forecastTotalSpendMinor - previousWeekSpendMinor;

  double? get wowDeltaPercent {
    if (previousWeekSpendMinor <= 0) return null;
    return (wowDeltaMinor / previousWeekSpendMinor) * 100.0;
  }

  /// Display-safe WoW percentage that suppresses extreme sparse-history noise
  /// (e.g. >999% when the prior week had near-zero activity).
  double? get displayWowDeltaPercent {
    final pct = wowDeltaPercent;
    if (pct == null || pct.abs() > 999.0) return null;
    return pct;
  }

  bool get hasProjection => projectedTotalSpendMinor > 0 || projectedIncomeMinor > 0;
}

/// One month column in the 3/6/9/12-month cashflow & forecast series.
class MonthlyBucketPoint {
  final int year;
  final int month;
  final int actualDiscretionaryMinor;
  final int actualBillsMinor;
  final int actualDebtPaymentsMinor;
  final int actualIncomeMinor;
  final int projectedDiscretionaryMinor;
  final int projectedBillsMinor;
  final int projectedIncomeMinor;
  final int remainingFutureDays;
  final bool isCurrentMonth;
  final bool isFutureMonth;

  const MonthlyBucketPoint({
    required this.year,
    required this.month,
    this.actualDiscretionaryMinor = 0,
    this.actualBillsMinor = 0,
    this.actualDebtPaymentsMinor = 0,
    this.actualIncomeMinor = 0,
    this.projectedDiscretionaryMinor = 0,
    this.projectedBillsMinor = 0,
    this.projectedIncomeMinor = 0,
    this.remainingFutureDays = 0,
    this.isCurrentMonth = false,
    this.isFutureMonth = false,
  });

  int get actualTotalSpendMinor =>
      actualDiscretionaryMinor + actualBillsMinor + actualDebtPaymentsMinor;
  int get projectedTotalSpendMinor =>
      projectedDiscretionaryMinor + projectedBillsMinor;
  int get combinedBillsMinor => actualBillsMinor + projectedBillsMinor;
  int get combinedDiscretionaryMinor =>
      actualDiscretionaryMinor + projectedDiscretionaryMinor;
  int get combinedSpendMinor => actualTotalSpendMinor + projectedTotalSpendMinor;
  int get combinedIncomeMinor => actualIncomeMinor + projectedIncomeMinor;
  int get combinedNetMinor => combinedIncomeMinor - combinedSpendMinor;

  bool get hasProjection =>
      projectedTotalSpendMinor > 0 || projectedIncomeMinor > 0;

  bool get hasAnyActivity => combinedSpendMinor > 0 || combinedIncomeMinor > 0;

  double get billsShareFraction {
    if (combinedSpendMinor <= 0) return 0.0;
    return (combinedBillsMinor / combinedSpendMinor).clamp(0.0, 1.0);
  }

  double? get savingsRate {
    if (combinedIncomeMinor <= 0) return null;
    return (combinedNetMinor / combinedIncomeMinor) * 100.0;
  }

  int actualSpendFor(ReportSpendMode mode) =>
      mode == ReportSpendMode.discretionary
          ? actualDiscretionaryMinor
          : actualTotalSpendMinor;

  int projectedSpendFor(ReportSpendMode mode) =>
      mode == ReportSpendMode.discretionary
          ? projectedDiscretionaryMinor
          : projectedTotalSpendMinor;

  int combinedSpendFor(ReportSpendMode mode) =>
      actualSpendFor(mode) + projectedSpendFor(mode);
}

/// Day-of-week spending average (`weekday` 1 = Mon .. 7 = Sun).
class WeekdayAvgPoint {
  final int weekday;
  final int averageSpendMinor;
  final int totalSpendMinor;
  final int dayCount;

  const WeekdayAvgPoint({
    required this.weekday,
    required this.averageSpendMinor,
    required this.totalSpendMinor,
    required this.dayCount,
  });
}

/// Complete analytics & forecast payload for the Monthly Report page
/// supporting 3, 6, 9, and 12 month windows plus future projections.
class MonthlyReportData {
  /// Window length in months (`3`, `6`, `9`, or `12`).
  final int windowMonths;
  final DateTime windowStartMonth;
  final DateTime windowEndMonth;
  final DateTime focusedMonth;
  final String currencyCode;
  final ReportSpendMode spendMode;
  final ReportLedgerLens lens;
  final ReportProjectionBasis projectionBasis;

  final int historicalDailyAvgMinor;
  final int projectionDailyRateMinor;
  final int dailyLimitMinor;

  // Totals across the full 3/6/9/12-month window
  final int windowActualDiscretionaryMinor;
  final int windowActualBillsMinor;
  final int windowActualDebtPaymentsMinor;
  final int windowActualIncomeMinor;
  final int windowProjectedDiscretionaryMinor;
  final int windowProjectedBillsMinor;
  final int windowProjectedIncomeMinor;
  final int previousWindowSpendMinor;

  // Tax & statutory totals across the window
  final int taxWithholdingMinor;
  final int statutoryDeductionsMinor;

  // Monthly series (length == windowMonths)
  final List<MonthlyBucketPoint> months;

  // Focused month deep dive (calendar heatmap, cumulative pace, schedules)
  final MonthlyBucketPoint focusedMonthPoint;
  final List<ReportDayPoint> focusedMonthDays;
  final List<ProjectedScheduleItem> focusedMonthScheduledItems;
  final int focusedMonthNoSpendDays;
  final int focusedMonthDaysOnTrack;
  final int focusedMonthDaysOverLimit;

  // Window-wide breakdowns
  final List<ReportCategorySlice> categories;
  final List<ReportPaymentSourceStat> paymentSources;
  final List<ReportPaymentSourceStat> debtPaymentsByAccount;
  final List<ReportMerchantStat> topMerchants;
  final List<WeekdayAvgPoint> weekdayPattern;
  final List<ProjectedScheduleItem> windowScheduledItems;
  final List<ProjectedScheduleItem> upcomingWindowScheduledItems;
  final List<String> insights;

  const MonthlyReportData({
    required this.windowMonths,
    required this.windowStartMonth,
    required this.windowEndMonth,
    required this.focusedMonth,
    required this.currencyCode,
    required this.spendMode,
    this.lens = ReportLedgerLens.combined,
    required this.projectionBasis,
    required this.historicalDailyAvgMinor,
    required this.projectionDailyRateMinor,
    required this.dailyLimitMinor,
    required this.windowActualDiscretionaryMinor,
    required this.windowActualBillsMinor,
    this.windowActualDebtPaymentsMinor = 0,
    required this.windowActualIncomeMinor,
    required this.windowProjectedDiscretionaryMinor,
    required this.windowProjectedBillsMinor,
    required this.windowProjectedIncomeMinor,
    required this.previousWindowSpendMinor,
    required this.taxWithholdingMinor,
    required this.statutoryDeductionsMinor,
    required this.months,
    required this.focusedMonthPoint,
    required this.focusedMonthDays,
    required this.focusedMonthScheduledItems,
    required this.focusedMonthNoSpendDays,
    required this.focusedMonthDaysOnTrack,
    required this.focusedMonthDaysOverLimit,
    required this.categories,
    required this.paymentSources,
    this.debtPaymentsByAccount = const [],
    required this.topMerchants,
    required this.weekdayPattern,
    this.windowScheduledItems = const [],
    required this.upcomingWindowScheduledItems,
    required this.insights,
  });

  int get windowActualTotalSpendMinor =>
      windowActualDiscretionaryMinor +
      windowActualBillsMinor +
      windowActualDebtPaymentsMinor;

  int get windowProjectedTotalSpendMinor =>
      windowProjectedDiscretionaryMinor + windowProjectedBillsMinor;

  int get windowTotalBillsMinor =>
      windowActualBillsMinor + windowProjectedBillsMinor;

  int get windowTotalDiscretionaryMinor =>
      windowActualDiscretionaryMinor + windowProjectedDiscretionaryMinor;

  double get windowBillsShareFraction {
    final total = windowTotalBillsMinor + windowTotalDiscretionaryMinor;
    if (total <= 0) return 0.0;
    return (windowTotalBillsMinor / total).clamp(0.0, 1.0);
  }

  int get windowActualHeadlineSpendMinor =>
      spendMode == ReportSpendMode.discretionary
          ? windowActualDiscretionaryMinor
          : windowActualTotalSpendMinor;

  int get windowProjectedHeadlineSpendMinor =>
      spendMode == ReportSpendMode.discretionary
          ? windowProjectedDiscretionaryMinor
          : windowProjectedTotalSpendMinor;

  int get windowForecastSpendMinor =>
      windowActualHeadlineSpendMinor + windowProjectedHeadlineSpendMinor;

  int get windowForecastIncomeMinor =>
      windowActualIncomeMinor + windowProjectedIncomeMinor;

  int get windowForecastNetMinor =>
      windowForecastIncomeMinor -
      (windowActualTotalSpendMinor + windowProjectedTotalSpendMinor);

  int get windowRemainingFutureDays =>
      months.fold<int>(0, (s, m) => s + m.remainingFutureDays);

  /// Months in this window that have projected spend or income remaining.
  List<MonthlyBucketPoint> get projectedMonths =>
      months.where((m) => m.hasProjection).toList(growable: false);

  /// Number of months in the window that have recorded or projected activity
  /// (so sparse history like 2 tracked months inside a 6M window doesn't dilute
  /// the displayed monthly average).
  int get activeMonthCount {
    final active = months
        .where((m) => m.combinedSpendFor(spendMode) > 0 || m.combinedIncomeMinor > 0)
        .length;
    return active > 0 ? active : windowMonths;
  }

  double? get windowSavingsRate {
    if (windowForecastIncomeMinor <= 0) return null;
    return (windowForecastNetMinor / windowForecastIncomeMinor) * 100.0;
  }

  int get monthlyAverageSpendMinor =>
      windowMonths > 0 ? (windowForecastSpendMinor / windowMonths).round() : 0;

  int get activeMonthlyAverageSpendMinor =>
      activeMonthCount > 0
          ? (windowForecastSpendMinor / activeMonthCount).round()
          : 0;

  int get windowDeltaMinor =>
      windowForecastSpendMinor - previousWindowSpendMinor;

  double? get windowDeltaPercent {
    if (previousWindowSpendMinor <= 0) return null;
    return (windowDeltaMinor / previousWindowSpendMinor) * 100.0;
  }

  /// Display-safe period-over-period percentage that suppresses noisy spikes
  /// (e.g. `+18148%` when the prior window had only a tiny baseline).
  double? get displayDeltaPercent {
    final pct = windowDeltaPercent;
    if (pct == null || pct.abs() > 999.0) return null;
    return pct;
  }

  int get netTakeHomeMinor =>
      windowActualIncomeMinor - taxWithholdingMinor - statutoryDeductionsMinor;

  bool get hasProjection =>
      windowProjectedTotalSpendMinor > 0 || windowProjectedIncomeMinor > 0;
}

/// Complete analytics & forecast payload for the Daily Report page.
class DailyReportData {
  final DateTime date;
  final String isoDate;
  final String currencyCode;
  final ReportPeriodState periodState;
  final ReportSpendMode spendMode;
  final ReportLedgerLens lens;
  final ReportProjectionBasis projectionBasis;

  final int dailyLimitMinor;
  final int historicalDailyAvgMinor;
  final int projectionDailyRateMinor;
  final int sameWeekdayAvgMinor;

  // Actual totals recorded on [date]
  final int actualDiscretionaryMinor;
  final int actualBillsMinor;
  final int actualDebtPaymentsMinor;
  final int actualIncomeMinor;
  final int entryCount;

  // Projected totals on [date] (today's unpaid bills / future day projection)
  final int projectedDiscretionaryMinor;
  final int projectedBillsMinor;
  final int projectedIncomeMinor;

  /// Snapshotted projected daily discretionary spend persisted in
  /// `daily_projection_snapshots` (preserved for Projections vs. Actuals).
  final int? snapshottedProjectedSpendMinor;

  /// Snapshotted projected ending liquid cash persisted in
  /// `daily_projection_snapshots`.
  final int? snapshottedProjectedEndingCashMinor;

  // Yesterday totals for day-over-day comparison
  final int previousDaySpendMinor;
  final int previousDayIncomeMinor;

  /// 7-day trend ending on [date] (for daily context bar chart).
  final List<ReportDayPoint> contextDays;

  /// 30-day daily activity series ending on [date].
  final List<ReportDayPoint> last30Days;
  final List<ReportCategorySlice> categories;
  final List<ReportPaymentSourceStat> paymentSources;
  final List<ReportPaymentSourceStat> debtPaymentsByAccount;
  final List<ReportMerchantStat> topMerchants;
  final List<ProjectedScheduleItem> scheduledItems;
  final List<String> insights;

  const DailyReportData({
    required this.date,
    required this.isoDate,
    required this.currencyCode,
    required this.periodState,
    required this.spendMode,
    this.lens = ReportLedgerLens.combined,
    required this.projectionBasis,
    required this.dailyLimitMinor,
    required this.historicalDailyAvgMinor,
    required this.projectionDailyRateMinor,
    required this.sameWeekdayAvgMinor,
    required this.actualDiscretionaryMinor,
    required this.actualBillsMinor,
    this.actualDebtPaymentsMinor = 0,
    required this.actualIncomeMinor,
    required this.entryCount,
    required this.projectedDiscretionaryMinor,
    required this.projectedBillsMinor,
    required this.projectedIncomeMinor,
    this.snapshottedProjectedSpendMinor,
    this.snapshottedProjectedEndingCashMinor,
    required this.previousDaySpendMinor,
    required this.previousDayIncomeMinor,
    required this.contextDays,
    this.last30Days = const [],
    required this.categories,
    required this.paymentSources,
    this.debtPaymentsByAccount = const [],
    required this.topMerchants,
    required this.scheduledItems,
    required this.insights,
  });

  int get actualTotalSpendMinor =>
      actualDiscretionaryMinor + actualBillsMinor + actualDebtPaymentsMinor;
  int get projectedTotalSpendMinor =>
      projectedDiscretionaryMinor + projectedBillsMinor;

  int get actualHeadlineSpendMinor => spendMode == ReportSpendMode.discretionary
      ? actualDiscretionaryMinor
      : actualTotalSpendMinor;

  int get projectedHeadlineSpendMinor =>
      spendMode == ReportSpendMode.discretionary
          ? projectedDiscretionaryMinor
          : projectedTotalSpendMinor;

  int get forecastTotalSpendMinor =>
      actualHeadlineSpendMinor + projectedHeadlineSpendMinor;

  int get forecastTotalIncomeMinor => actualIncomeMinor + projectedIncomeMinor;

  int get forecastNetCashflowMinor =>
      forecastTotalIncomeMinor -
      (actualTotalSpendMinor + projectedTotalSpendMinor);

  int get combinedDiscretionaryMinor =>
      actualDiscretionaryMinor + projectedDiscretionaryMinor;

  int get dailyBudgetRemainingMinor =>
      dailyLimitMinor - combinedDiscretionaryMinor;

  double get dailyBudgetUsedFraction {
    if (dailyLimitMinor <= 0) return 0.0;
    return (combinedDiscretionaryMinor / dailyLimitMinor).clamp(0.0, 1.5);
  }

  bool get isOverDailyLimit =>
      dailyLimitMinor > 0 && combinedDiscretionaryMinor > dailyLimitMinor;

  int get dayOverDayDeltaMinor =>
      forecastTotalSpendMinor - previousDaySpendMinor;

  double? get dayOverDayDeltaPercent {
    if (previousDaySpendMinor <= 0) return null;
    return (dayOverDayDeltaMinor / previousDaySpendMinor) * 100.0;
  }

  double? get displayDayOverDayPercent {
    final pct = dayOverDayDeltaPercent;
    if (pct == null || pct.abs() > 999.0) return null;
    return pct;
  }

  int get vsDailyAvgDeltaMinor =>
      forecastTotalSpendMinor - historicalDailyAvgMinor;

  double? get vsDailyAvgDeltaPercent {
    if (historicalDailyAvgMinor <= 0) return null;
    final pct = (vsDailyAvgDeltaMinor / historicalDailyAvgMinor) * 100.0;
    if (pct.abs() > 999.0) return null;
    return pct;
  }

  bool get hasProjection =>
      projectedTotalSpendMinor > 0 || projectedIncomeMinor > 0;
}

/// Per-day evaluation of discretionary spending against the daily limit that
/// was effective on that date.
class DailyLimitDayStatus {
  final DateTime date;
  final String isoDate;

  /// Daily-budget (discretionary) spend recorded on this date.
  final int spentMinor;

  /// Effective daily spend limit on this date (from history or current limit).
  final int limitMinor;

  /// `spentMinor - limitMinor`: positive = overspent, negative = under limit.
  int get varianceMinor => spentMinor - limitMinor;

  /// Positive amount overspent on this date (`0` if on track).
  /// Supports `limitMinor == 0` silent days: any spend > 0 on a ₱0 day counts
  /// as overspend.
  int get overspendMinor =>
      limitMinor >= 0 && spentMinor > limitMinor ? spentMinor - limitMinor : 0;

  /// Positive amount saved under limit on this date (`0` if over limit).
  int get savedMinor =>
      limitMinor > 0 && spentMinor < limitMinor ? limitMinor - spentMinor : 0;

  bool get isOverLimit => limitMinor >= 0 && spentMinor > limitMinor;
  bool get isOnTrack => !isOverLimit;
  bool get isNoSpend => spentMinor == 0;

  double get usedFraction => limitMinor > 0
      ? (spentMinor / limitMinor).clamp(0.0, 2.0)
      : (spentMinor > 0 ? 2.0 : 0.0);

  const DailyLimitDayStatus({
    required this.date,
    required this.isoDate,
    required this.spentMinor,
    required this.limitMinor,
  });
}

/// Recorded effective-dated daily limit change for the limit history timeline.
class DailyLimitChangeEntry {
  final String effectiveIsoDate;
  final int limitMinor;
  final bool isInitialBaseline;

  const DailyLimitChangeEntry({
    required this.effectiveIsoDate,
    required this.limitMinor,
    this.isInitialBaseline = false,
  });
}

/// Complete historical Daily Limit Adherence & Overspend report over a window
/// of past days (e.g. 7D, 14D, 30D, 90D).
class DailyLimitAdherenceReportData {
  final DateTime startDate;
  final DateTime endDate;
  final int windowDays;
  final String currencyCode;

  /// Chronological daily statuses (oldest -> newest).
  final List<DailyLimitDayStatus> days;

  /// Recorded limit changes (newest -> oldest), excluding synthetic `'1970-01-01'`
  /// unless it's the only baseline.
  final List<DailyLimitChangeEntry> limitChanges;

  final int totalSpentMinor;
  final int totalBudgetMinor;
  final int totalOverspendMinor;
  final int totalSavedMinor;
  final int daysOnTrack;
  final int daysOverLimit;
  final int noSpendDays;
  final int longestOnTrackStreak;
  final int currentOnTrackStreak;
  final DailyLimitDayStatus? worstOverspendDay;

  const DailyLimitAdherenceReportData({
    required this.startDate,
    required this.endDate,
    required this.windowDays,
    required this.currencyCode,
    required this.days,
    required this.limitChanges,
    required this.totalSpentMinor,
    required this.totalBudgetMinor,
    required this.totalOverspendMinor,
    required this.totalSavedMinor,
    required this.daysOnTrack,
    required this.daysOverLimit,
    required this.noSpendDays,
    required this.longestOnTrackStreak,
    required this.currentOnTrackStreak,
    this.worstOverspendDay,
  });

  /// `totalSpentMinor - totalBudgetMinor` (negative = net under budget,
  /// positive = net overspent across the window).
  int get netVarianceMinor => totalSpentMinor - totalBudgetMinor;

  double get adherenceFraction =>
      days.isEmpty ? 1.0 : (daysOnTrack / days.length).clamp(0.0, 1.0);

  int get averageOverspendOnOverDaysMinor =>
      daysOverLimit > 0 ? (totalOverspendMinor / daysOverLimit).round() : 0;
}

/// Per-card / BNPL / loan activity summary for the Credit & BNPL lens.
class CreditAccountPeriodSummary {
  final String accountUuid;
  final String name;
  final String? colorHex;
  final int chargedMinor;
  final int repaidMinor;
  final int interestFeesMinor;
  final int currentOwedMinor;
  final int? creditLimitMinor;
  final int? availableCreditMinor;
  final int chargeCount;
  final int paymentCount;

  const CreditAccountPeriodSummary({
    required this.accountUuid,
    required this.name,
    this.colorHex,
    this.chargedMinor = 0,
    this.repaidMinor = 0,
    this.interestFeesMinor = 0,
    this.currentOwedMinor = 0,
    this.creditLimitMinor,
    this.availableCreditMinor,
    this.chargeCount = 0,
    this.paymentCount = 0,
  });

  /// Positive means balance owed grew; negative means paid down more than charged.
  int get netDebtChangeMinor => chargedMinor - repaidMinor;

  double? get utilizationFraction {
    final limit = creditLimitMinor;
    if (limit == null || limit <= 0) return null;
    return (currentOwedMinor / limit).clamp(0.0, 1.5);
  }
}

/// Single day or month point in a Credit & BNPL activity series.
class CreditPeriodPoint {
  final String label;
  final String isoKey;
  final int chargedMinor;
  final int repaidMinor;

  const CreditPeriodPoint({
    required this.label,
    required this.isoKey,
    this.chargedMinor = 0,
    this.repaidMinor = 0,
  });

  int get netDebtChangeMinor => chargedMinor - repaidMinor;
}

/// Complete analytics payload for System 2: Credit Cards, BNPL & Loans.
class CreditActivityReportData {
  final String startDate;
  final String endDate;
  final String currencyCode;
  final int totalChargedMinor;
  final int totalRepaidMinor;
  final int totalInterestFeesMinor;
  final int totalCurrentOwedMinor;
  final int totalCreditLimitMinor;
  final int totalAvailableCreditMinor;
  final List<CreditAccountPeriodSummary> byAccount;
  final List<ReportCategorySlice> categories;
  final List<ReportMerchantStat> topMerchants;
  final List<CreditPeriodPoint> series;
  final List<String> insights;

  const CreditActivityReportData({
    required this.startDate,
    required this.endDate,
    required this.currencyCode,
    required this.totalChargedMinor,
    required this.totalRepaidMinor,
    this.totalInterestFeesMinor = 0,
    this.totalCurrentOwedMinor = 0,
    this.totalCreditLimitMinor = 0,
    this.totalAvailableCreditMinor = 0,
    this.byAccount = const [],
    this.categories = const [],
    this.topMerchants = const [],
    this.series = const [],
    this.insights = const [],
  });

  /// Positive means total credit/BNPL debt grew; negative means debt decreased.
  int get netDebtChangeMinor => totalChargedMinor - totalRepaidMinor;

  double? get overallUtilizationFraction {
    if (totalCreditLimitMinor <= 0) return null;
    return (totalCurrentOwedMinor / totalCreditLimitMinor).clamp(0.0, 1.5);
  }
}
