// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../money/money.dart';
import 'forecast_models.dart';

/// Granularity toggle for the Weekly & Daily Cash Forecast report.
enum GranularForecastGranularity {
  weekly('Weekly'),
  daily('Daily');

  final String label;
  const GranularForecastGranularity(this.label);
}

/// Filter options for the Weekly & Daily breakdown lists.
enum GranularForecastFilter {
  all('All'),
  tightOrShort('Tight & Short'),
  shortfallOnly('Negative Only');

  final String label;
  const GranularForecastFilter(this.label);
}

/// Single projected calendar day inside a [GranularForecastResult].
class DailyForecastPoint {
  final DateTime date;
  final String isoDate;
  final String monthKey;
  final int weekday;
  final bool isBusyDay;
  final int regularIncomeMinor;
  final int whatIfInflowsMinor;
  final int fixedBillsMinor;
  final int loansInstallmentsMinor;
  final int cardBalancesDueMinor;
  final int whatIfOutflowsMinor;
  final int plannedVariableSpendMinor;
  final int monthlySafeVariableSpendMinor;
  final int weeklySafeVariableSpendMinor;
  final int dailySafeVariableSpendMinor;
  final int startingCashMinor;
  final int endingCashMinor;
  final int fixedOnlyEndingCashMinor;
  final int monthlySafeEndingCashMinor;
  final int weeklySafeEndingCashMinor;
  final int dailySafeEndingCashMinor;
  final int cumulativeDays;
  final int cumulativeHighDays;
  final int cumulativeLowDays;
  final List<ForecastLineItem> lineItems;

  const DailyForecastPoint({
    required this.date,
    required this.isoDate,
    required this.monthKey,
    required this.weekday,
    required this.isBusyDay,
    required this.regularIncomeMinor,
    required this.whatIfInflowsMinor,
    required this.fixedBillsMinor,
    required this.loansInstallmentsMinor,
    required this.cardBalancesDueMinor,
    required this.whatIfOutflowsMinor,
    required this.plannedVariableSpendMinor,
    required this.monthlySafeVariableSpendMinor,
    required this.weeklySafeVariableSpendMinor,
    required this.dailySafeVariableSpendMinor,
    required this.startingCashMinor,
    required this.endingCashMinor,
    required this.fixedOnlyEndingCashMinor,
    required this.monthlySafeEndingCashMinor,
    required this.weeklySafeEndingCashMinor,
    required this.dailySafeEndingCashMinor,
    required this.cumulativeDays,
    required this.cumulativeHighDays,
    required this.cumulativeLowDays,
    required this.lineItems,
  });

  int get totalInflowsMinor => regularIncomeMinor + whatIfInflowsMinor;

  int get cardAndLoanPaymentsMinor =>
      loansInstallmentsMinor + cardBalancesDueMinor;

  int get fixedOutflowsMinor =>
      fixedBillsMinor +
      loansInstallmentsMinor +
      cardBalancesDueMinor +
      whatIfOutflowsMinor;

  int get totalOutflowsMinor => fixedOutflowsMinor + plannedVariableSpendMinor;

  int get netFlowMinor => totalInflowsMinor - totalOutflowsMinor;

  bool get isNegative => endingCashMinor < 0;

  bool get isMonthlySafeNegative => monthlySafeEndingCashMinor < 0;

  bool get hasScheduledEvents => lineItems.isNotEmpty;

  bool get hasPayday =>
      lineItems.any((item) => item.kind == ForecastLineItemKind.income);

  /// Daily adjustment required vs. the current planned variable spend on this
  /// day (`dailySafe - planned`). Negative means trim daily spending.
  int get dailyDeltaVsPlanMinor =>
      dailySafeVariableSpendMinor - plannedVariableSpendMinor;

  /// Daily adjustment required vs. the monthly Cash Forecast safe spend on this
  /// day (`dailySafe - monthlySafe`). Negative means the monthly safe limit is
  /// too loose for intra-month bills.
  int get dailyDeltaVsMonthlySafeMinor =>
      dailySafeVariableSpendMinor - monthlySafeVariableSpendMinor;
}

/// Projected week bucket grouping consecutive [DailyForecastPoint]s aligned to
/// the user's configured week start day (`AppPreferences.weekStartDay`).
class WeeklyForecastBucket {
  final int weekIndex;
  final String weekKey;
  final DateTime startDate;
  final DateTime endDate;
  final String label;
  final String shortLabel;
  final String monthKey;
  final bool isPartialFirstWeek;
  final bool isPartialLastWeek;
  final int totalDays;
  final int highDays;
  final int lowDays;
  final Map<int, int> weekdayCounts;

  final int regularIncomeMinor;
  final int whatIfInflowsMinor;
  final int fixedBillsMinor;
  final int loansInstallmentsMinor;
  final int cardBalancesDueMinor;
  final int whatIfOutflowsMinor;
  final int variableSpendMinor;
  final int monthlySafeVariableSpendMinor;
  final int dailySafeVariableSpendMinor;

  final int startingCashMinor;
  final int endingCashMinor;
  final int lowestIntradayBalanceMinor;
  final String lowestIntradayIsoDate;
  final int fixedOnlyEndingCashMinor;
  final int lowestFixedOnlyMinor;
  final String lowestFixedOnlyIsoDate;
  final int monthlySafeEndingCashMinor;
  final int lowestMonthlySafeMinor;
  final String lowestMonthlySafeIsoDate;
  final int weeklySafeEndingCashMinor;
  final int dailySafeEndingCashMinor;

  /// Whether keeping every single day inside this week >= 0 is feasible under
  /// the active spending mode (e.g. holding quiet-day cap in weekdaySplit).
  final bool isWeekModeFeasible;

  /// Maximum mode-matched daily cap from forecast start through this week's
  /// tightest day so that no day inside this week dips below 0.
  /// Null if infeasible under the active spending mode.
  final int? weekSafeDailyCapMinor;

  /// Maximum uniform daily cap across all days from forecast start through
  /// this week's tightest day so no day inside this week dips below 0.
  /// Null only if even 0 everyday spend goes negative (`lowestFixedOnly < 0`).
  final int? weekUniformSafeDailyCapMinor;

  /// Weekly-equivalent spend (standard 7-day week) corresponding to
  /// [weekSafeDailyCapMinor], or null when infeasible.
  final int? weekSafeWeeklyTotalMinor;

  /// Daily adjustment vs. the monthly Cash Forecast safe daily cap
  /// (`weekSafeDailyCapMinor - monthlySafeDailyCapMinor`). Negative means this
  /// week requires a tighter cap than the monthly safe limit.
  final int? deltaDailyVsMonthlySafeMinor;

  /// Weekly adjustment (7-day equivalent) vs. the monthly Cash Forecast safe
  /// weekly spend.
  final int? deltaWeeklyVsMonthlySafeMinor;

  final List<DailyForecastPoint> days;
  final List<ForecastLineItem> lineItems;

  const WeeklyForecastBucket({
    required this.weekIndex,
    required this.weekKey,
    required this.startDate,
    required this.endDate,
    required this.label,
    required this.shortLabel,
    required this.monthKey,
    required this.isPartialFirstWeek,
    required this.isPartialLastWeek,
    required this.totalDays,
    required this.highDays,
    required this.lowDays,
    required this.weekdayCounts,
    required this.regularIncomeMinor,
    required this.whatIfInflowsMinor,
    required this.fixedBillsMinor,
    required this.loansInstallmentsMinor,
    required this.cardBalancesDueMinor,
    required this.whatIfOutflowsMinor,
    required this.variableSpendMinor,
    required this.monthlySafeVariableSpendMinor,
    required this.dailySafeVariableSpendMinor,
    required this.startingCashMinor,
    required this.endingCashMinor,
    required this.lowestIntradayBalanceMinor,
    required this.lowestIntradayIsoDate,
    required this.fixedOnlyEndingCashMinor,
    required this.lowestFixedOnlyMinor,
    required this.lowestFixedOnlyIsoDate,
    required this.monthlySafeEndingCashMinor,
    required this.lowestMonthlySafeMinor,
    required this.lowestMonthlySafeIsoDate,
    required this.weeklySafeEndingCashMinor,
    required this.dailySafeEndingCashMinor,
    required this.isWeekModeFeasible,
    this.weekSafeDailyCapMinor,
    this.weekUniformSafeDailyCapMinor,
    this.weekSafeWeeklyTotalMinor,
    this.deltaDailyVsMonthlySafeMinor,
    this.deltaWeeklyVsMonthlySafeMinor,
    required this.days,
    required this.lineItems,
  });

  int get totalInflowsMinor => regularIncomeMinor + whatIfInflowsMinor;

  int get cardAndLoanPaymentsMinor =>
      loansInstallmentsMinor + cardBalancesDueMinor;

  int get fixedOutflowsMinor =>
      fixedBillsMinor +
      loansInstallmentsMinor +
      cardBalancesDueMinor +
      whatIfOutflowsMinor;

  int get totalExpensesMinor => fixedOutflowsMinor + variableSpendMinor;

  int get netFlowMinor => totalInflowsMinor - totalExpensesMinor;

  /// True when any day in this week dips below 0 under the user's current plan.
  bool get hasShortfall => lowestIntradayBalanceMinor < 0;

  /// Shortfall depth (positive integer) under the user's current plan, or 0.
  int get shortfallMinor =>
      lowestIntradayBalanceMinor < 0 ? -lowestIntradayBalanceMinor : 0;

  /// True when this week STILL dips below 0 even if the user follows the
  /// Monthly Cash Forecast's safe limit.
  bool get breaksMonthlySafeLimit => lowestMonthlySafeMinor < 0;

  /// Shortfall depth (positive integer) under the Monthly Cash Forecast's safe
  /// limit, or 0.
  int get monthlySafeShortfallMinor =>
      lowestMonthlySafeMinor < 0 ? -lowestMonthlySafeMinor : 0;

  /// True when this week has a hidden intra-week dip (lowest balance inside
  /// the week is strictly lower than the week-ending balance).
  bool get hasIntraWeekDip => lowestIntradayBalanceMinor < endingCashMinor;

  /// True when a local shortfall exceeds this week's entire discretionary
  /// budget, meaning savings must be built up in earlier weeks too.
  bool get shortfallExceedsWeekBudget =>
      shortfallMinor > variableSpendMinor && shortfallMinor > 0;

  bool get hasPayday =>
      lineItems.any((item) => item.kind == ForecastLineItemKind.income);

  /// True when this week is either negative, breaks the monthly safe limit, or
  /// drops below 20% of its total outflows.
  bool get isTightOrShort =>
      hasShortfall ||
      breaksMonthlySafeLimit ||
      (totalExpensesMinor > 0 &&
          lowestIntradayBalanceMinor < (totalExpensesMinor * 0.25));
}

/// Side-by-side comparison of Monthly, Weekly, and Daily safe spending limits
/// plus exact per-day and per-week adjustments relative to the current monthly
/// Cash Forecast safe limit, the active forecast plan, and the app daily limit.
class ForecastLimitAdjustmentSummary {
  final VariableSpendMode variableMode;

  /// Primary planned daily cap under the active forecast scenario (e.g.
  /// busy-day budget for `weekdaySplit`, avg daily for `dayByDay` / `flatMonthly`).
  final int plannedDailyCapMinor;

  /// Standard 7-day weekly spend under the active forecast scenario.
  final int plannedWeeklySpendMinor;

  /// User's configured app-wide daily limit (`AppPreferences.dailySpendLimitMinor`).
  final int appDailyLimitMinor;

  /// Baseline safe limit from the existing Month-by-Month Cash Forecast.
  final BreakEvenSolution monthlySafe;
  final int monthlySafeWeeklyMinor;

  /// Safe limit keeping every week-end >= 0 across the horizon.
  final BreakEvenSolution weeklySafe;
  final int weeklySafeWeeklyMinor;
  final String? weeklyBottleneckWeekKey;
  final String? weeklyBottleneckLabel;

  /// True safe limit keeping every single calendar day >= 0 across the horizon.
  final BreakEvenSolution dailySafe;
  final int dailySafeWeeklyMinor;
  final String? dailyBottleneckIsoDate;
  final String? dailyBottleneckWeekKey;

  /// Fallback uniform daily cap (and 7-day weekly total) across ALL days when
  /// the active spending mode (e.g. `weekdaySplit` with a high quiet-day cap)
  /// is infeasible even though bills themselves are coverable.
  final int? dailyUniformFallbackCapMinor;
  final int? weeklyUniformFallbackCapMinor;

  /// Lowest balance if spending follows the Monthly Cash Forecast's safe limit.
  /// Negative whenever intra-month bills cause a hidden mid-month dip!
  final int monthlySafeLowestDailyCashMinor;
  final String? monthlySafeLowestIsoDate;

  /// Lowest balance even with 0 everyday spending (bills & loans only).
  final int lowestFixedOnlyCashMinor;
  final String? lowestFixedOnlyIsoDate;

  const ForecastLimitAdjustmentSummary({
    required this.variableMode,
    required this.plannedDailyCapMinor,
    required this.plannedWeeklySpendMinor,
    required this.appDailyLimitMinor,
    required this.monthlySafe,
    required this.monthlySafeWeeklyMinor,
    required this.weeklySafe,
    required this.weeklySafeWeeklyMinor,
    this.weeklyBottleneckWeekKey,
    this.weeklyBottleneckLabel,
    required this.dailySafe,
    required this.dailySafeWeeklyMinor,
    this.dailyBottleneckIsoDate,
    this.dailyBottleneckWeekKey,
    this.dailyUniformFallbackCapMinor,
    this.weeklyUniformFallbackCapMinor,
    required this.monthlySafeLowestDailyCashMinor,
    this.monthlySafeLowestIsoDate,
    required this.lowestFixedOnlyCashMinor,
    this.lowestFixedOnlyIsoDate,
  });

  /// True when the Monthly Cash Forecast's safe limit still dips below 0 on at
  /// least one day mid-month!
  bool get monthlySafeHasHiddenMidMonthDip =>
      monthlySafe.isFeasible && monthlySafeLowestDailyCashMinor < 0;

  /// Effective recommended daily cap (mode-matched when feasible, else uniform
  /// fallback when bills are coverable, else 0).
  int get recommendedDailyCapMinor {
    if (dailySafe.isFeasible) return dailySafe.dailyCapMinor;
    return dailyUniformFallbackCapMinor ?? 0;
  }

  /// Effective recommended 7-day weekly spend.
  int get recommendedWeeklySpendMinor {
    if (dailySafe.isFeasible) return dailySafeWeeklyMinor;
    final fallback = dailyUniformFallbackCapMinor;
    return fallback != null ? fallback * 7 : 0;
  }

  /// True when bills & loans alone stay >= 0 on every single day (so some
  /// non-negative daily limit exists).
  bool get hasFeasibleUniformDailyCap => lowestFixedOnlyCashMinor >= 0;

  /// True when `weekdaySplit` is infeasible at the current quiet-day cap, yet
  /// lowering both busy & quiet days to [dailyUniformFallbackCapMinor] works.
  bool get needsUniformFallback =>
      !dailySafe.isFeasible && hasFeasibleUniformDailyCap;

  /// Per-day change from Monthly Safe Limit to True Daily Safe Limit
  /// (`dailySafe - monthlySafe`). Negative means tighten below monthly safe cap.
  int get dailyDeltaVsMonthlySafeMinor =>
      recommendedDailyCapMinor - monthlySafe.dailyCapMinor;

  /// Per-week change from Monthly Safe Weekly Spend to True Daily Safe Weekly
  /// Spend.
  int get weeklyDeltaVsMonthlySafeMinor =>
      recommendedWeeklySpendMinor - monthlySafeWeeklyMinor;

  /// Per-day change from Monthly Safe Limit to Weekly-End Safe Limit.
  int get weeklyEndDeltaDailyVsMonthlySafeMinor {
    final cap = weeklySafe.isFeasible
        ? weeklySafe.dailyCapMinor
        : (weeklyUniformFallbackCapMinor ?? 0);
    return cap - monthlySafe.dailyCapMinor;
  }

  /// Per-week change from Monthly Safe Weekly Spend to Weekly-End Safe Weekly.
  int get weeklyEndDeltaWeeklyVsMonthlySafeMinor {
    final wk = weeklySafe.isFeasible
        ? weeklySafeWeeklyMinor
        : ((weeklyUniformFallbackCapMinor ?? 0) * 7);
    return wk - monthlySafeWeeklyMinor;
  }

  /// Per-day change from current forecast plan to True Daily Safe Limit.
  int get dailyDeltaVsPlanMinor =>
      recommendedDailyCapMinor - plannedDailyCapMinor;

  /// Per-week change from current forecast plan to True Daily Safe Limit.
  int get weeklyDeltaVsPlanMinor =>
      recommendedWeeklySpendMinor - plannedWeeklySpendMinor;

  /// Per-day change from user's configured App Daily Limit (`AppPreferences`)
  /// to the recommended uniform / daily-safe cap.
  int get dailyDeltaVsAppLimitMinor =>
      recommendedDailyCapMinor - appDailyLimitMinor;

  /// Per-week change (7x) from user's configured App Daily Limit.
  int get weeklyDeltaVsAppLimitMinor =>
      (recommendedDailyCapMinor - appDailyLimitMinor) * 7;
}

/// Complete synchronously computed Weekly & Daily Cash Forecast result.
class GranularForecastResult {
  final ForecastResult monthly;
  final ProjectionScenario scenario;
  final int weekStartDay;
  final List<DailyForecastPoint> days;
  final List<WeeklyForecastBucket> weeks;
  final DailyForecastPoint? lowestDay;
  final WeeklyForecastBucket? lowestWeek;
  final ForecastLimitAdjustmentSummary limitAdjustment;
  final CurrencySpec currencySpec;

  const GranularForecastResult({
    required this.monthly,
    required this.scenario,
    required this.weekStartDay,
    required this.days,
    required this.weeks,
    required this.lowestDay,
    required this.lowestWeek,
    required this.limitAdjustment,
    required this.currencySpec,
  });

  int get openingCashMinor => monthly.openingCashMinor;

  int get horizonEndingCashMinor =>
      days.isEmpty ? monthly.horizonEndingCashMinor : days.last.endingCashMinor;

  int get negativeDayCount => days.where((d) => d.isNegative).length;

  int get negativeWeekCount => weeks.where((w) => w.hasShortfall).length;

  int get monthlySafeNegativeDayCount =>
      days.where((d) => d.isMonthlySafeNegative).length;

  int get monthlySafeNegativeWeekCount =>
      weeks.where((w) => w.breaksMonthlySafeLimit).length;

  bool get hasNegativeDay => lowestDay != null && lowestDay!.endingCashMinor < 0;

  bool get hasHiddenMidMonthDip =>
      limitAdjustment.monthlySafeHasHiddenMidMonthDip;
}
