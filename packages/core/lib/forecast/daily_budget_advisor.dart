// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import '../models/daily_budget_models.dart';
import '../models/derived_models.dart';
import '../models/forecast_models.dart';
import '../models/granular_forecast_models.dart';
import '../money/money.dart';
import '../reports/report_calculator.dart';
import '../utils/schedule_template.dart';

/// Projection-derived budget snapshot for a period (Weekly or Monthly).
class ProjectionPeriodBudget {
  final String label;
  final int budgetMinor;
  final int safeCeilingMinor;
  final int spentMinor;

  const ProjectionPeriodBudget({
    required this.label,
    required this.budgetMinor,
    required this.safeCeilingMinor,
    required this.spentMinor,
  });

  int get remainingMinor => budgetMinor - spentMinor;

  bool get isOverBudget => spentMinor > budgetMinor;

  double get usedFraction =>
      budgetMinor <= 0 ? (spentMinor > 0 ? 1.0 : 0.0) : spentMinor / budgetMinor;
}

/// Complete once-per-day (5:00 AM reset) projection-based Daily Limit
/// suggestion plus Weekly and Monthly projection-derived budgets and
/// per-weekday (`1 = Mon .. 7 = Sun`) safe caps.
class DailyBudgetSuggestion {
  /// Active budget-cycle calendar date (using `resetHour`, e.g. 5:00 AM).
  final DateTime cycleDate;
  final String cycleIsoDate;
  final int resetHour;

  /// True when local time is currently before [resetHour] (e.g. 00:00–04:59 OT
  /// window), meaning today's 5:00 AM check-in hasn't flipped yet.
  final bool isBeforeResetCutoff;

  /// True when the user has not yet confirmed (`Accept`, `Adjust`, or `Keep`)
  /// for [cycleIsoDate] and local time has passed [resetHour].
  final bool needsConfirmation;

  /// True when [cycleIsoDate] was already confirmed by the user.
  final bool isConfirmedForCycle;

  /// **Variable 1 — User Limit** for today's weekday (from
  /// `AppPreferences.weekdayBudgetCapsMinor` if configured, else
  /// `AppPreferences.dailySpendLimitMinor`). Never overwritten by daily
  /// suggestion approvals.
  final int userLimitTodayMinor;

  /// **Variable 3 — Actual Limit for the Day** currently active and logged for
  /// the Home gauge, widgets, and Overspend Report: equals the approved limit
  /// in `AppPreferences.approvedDailyLimitsByDate[cycleIsoDate]` if approved,
  /// otherwise falls back to [userLimitTodayMinor] (Variable 1).
  final int actualTodayLimitMinor;

  /// True when an explicit per-day limit has been approved/logged in
  /// `AppPreferences.approvedDailyLimitsByDate` for [cycleIsoDate].
  final bool hasApprovedLimitForToday;

  /// User's flat baseline daily limit (`AppPreferences.dailySpendLimitMinor`).
  final int currentDailyLimitMinor;

  /// Planned target for today's weekday before projection clamping.
  final int plannedTodayMinor;

  /// Maximum safe spend for today's weekday that keeps every single day across
  /// the forecast horizon >= 0 (respecting silent `0` weekdays).
  final int safeMaxTodayMinor;

  /// **Variable 2 — Suggested Limit** for today computed from the projection
  /// (`min(plannedTodayMinor, safeMaxTodayMinor)`, or `0` on silent days).
  final int suggestedTodayLimitMinor;

  /// True when today's weekday target is explicitly `0` (silent day, e.g. Mon/Sat).
  final bool isSilentDay;

  /// True when bills/loans alone dip negative even at ₱0 everyday spend.
  final bool hasUnrecoverableBillShortfall;

  /// True when the projection forced a trim below [plannedTodayMinor].
  final bool isTrimmedByProjection;

  /// Bottleneck ISO date driving [safeMaxTodayMinor] (if any).
  final String? bottleneckIsoDate;

  /// Effective planned targets (`1 = Mon .. 7 = Sun`) used as weekday weights.
  final Map<int, int> weekdayTargetsMinor;

  /// Projection-safe daily cap per weekday (`1 = Mon .. 7 = Sun`).
  final Map<int, int> weekdaySafeCapsMinor;

  /// Final suggested daily limit per weekday (`min(target, safeCap)`).
  final Map<int, int> weekdaySuggestedMinor;

  /// True when custom per-weekday budgets are explicitly saved in preferences.
  final bool hasCustomWeekdayBudgets;

  final ProjectionPeriodBudget weeklyBudget;
  final ProjectionPeriodBudget monthlyBudget;
  final int spentTodayMinor;
  final CurrencySpec currencySpec;

  const DailyBudgetSuggestion({
    required this.cycleDate,
    required this.cycleIsoDate,
    required this.resetHour,
    required this.isBeforeResetCutoff,
    required this.needsConfirmation,
    required this.isConfirmedForCycle,
    required this.userLimitTodayMinor,
    required this.actualTodayLimitMinor,
    required this.hasApprovedLimitForToday,
    required this.currentDailyLimitMinor,
    required this.plannedTodayMinor,
    required this.safeMaxTodayMinor,
    required this.suggestedTodayLimitMinor,
    required this.isSilentDay,
    required this.hasUnrecoverableBillShortfall,
    required this.isTrimmedByProjection,
    this.bottleneckIsoDate,
    required this.weekdayTargetsMinor,
    required this.weekdaySafeCapsMinor,
    required this.weekdaySuggestedMinor,
    required this.hasCustomWeekdayBudgets,
    required this.weeklyBudget,
    required this.monthlyBudget,
    required this.spentTodayMinor,
    required this.currencySpec,
  });

  /// Difference between **Variable 2 (Suggested)** and **Variable 1 (User Limit)**.
  int get deltaVsUserLimitMinor =>
      suggestedTodayLimitMinor - userLimitTodayMinor;

  int get deltaVsCurrentLimitMinor =>
      suggestedTodayLimitMinor - userLimitTodayMinor;

  int get deltaVsPlannedMinor => suggestedTodayLimitMinor - plannedTodayMinor;

  /// Count of silent (`0`) weekdays in [weekdayTargetsMinor].
  int get silentWeekdayCount {
    var count = 0;
    for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
      if ((weekdayTargetsMinor[wd] ?? 0) == 0) count++;
    }
    return count;
  }
}

/// Pure-Dart advisor that combines the granular Cash Forecast projection,
/// live liquid cash, per-weekday targets (supporting ₱0 silent days), and the
/// user's configurable 5:00 AM daily check-in cutoff.
abstract final class DailyBudgetAdvisor {
  /// Resolves the active budget cycle date for [now] using [resetHour].
  ///
  /// Between `00:00` and `[resetHour - 1]:59` (e.g. midnight–4:59 AM during OT),
  /// the active budget cycle remains yesterday so the user is not prompted
  /// before the morning 5:00 AM recalculation.
  static DateTime budgetCycleDate(DateTime now, {int resetHour = 5}) =>
      DailyBudgetDateKey.activeDate(now, resetHour: resetHour);

  /// Formats [budgetCycleDate] as ISO `YYYY-MM-DD`.
  static String budgetCycleIsoDate(DateTime now, {int resetHour = 5}) =>
      DailyBudgetDateKey.activeIso(now, resetHour: resetHour);

  /// Computes the next local [DateTime] strictly after [now] when the daily
  /// budget cycle will roll over at `resetHour:00:02`.
  static DateTime nextResetTime(DateTime now, {int resetHour = 5}) {
    final clampedHour = resetHour.clamp(0, 23);
    final todayReset = DateTime(
      now.year,
      now.month,
      now.day,
      clampedHour,
      0,
      2,
    );
    if (now.isBefore(todayReset)) return todayReset;
    return DateTime(
      now.year,
      now.month,
      now.day + 1,
      clampedHour,
      0,
      2,
    );
  }

  /// Resolves the effective Mon–Sun (`1..7`) planned weekday budget targets in
  /// minor units from [prefs] (highest priority) or [granular.scenario].
  static Map<int, int> resolveWeekdayTargets({
    required AppPreferences prefs,
    required GranularForecastResult granular,
  }) {
    if (prefs.weekdayBudgetCapsMinor.isNotEmpty) {
      return Map<int, int>.unmodifiable({
        for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++)
          wd: math.max(0, prefs.weekdayBudgetCapsMinor[wd] ?? 0),
      });
    }
    final scenario = granular.scenario;
    switch (scenario.variableMode) {
      case VariableSpendMode.dayByDay:
        return Map<int, int>.unmodifiable({
          for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++)
            wd: math.max(
              0,
              granular.monthly.effectiveWeekdayRatesMinor[wd] ??
                  prefs.dailySpendLimitMinor,
            ),
        });
      case VariableSpendMode.weekdaySplit:
        return Map<int, int>.unmodifiable({
          for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++)
            wd: scenario.highSpendWeekdays.contains(wd)
                ? math.max(0, scenario.highDayCapMinor)
                : math.max(0, scenario.lowDayCapMinor),
        });
      case VariableSpendMode.flatDaily:
        final cap = math.max(0, scenario.flatDailyCapMinor);
        return Map<int, int>.unmodifiable({
          for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: cap,
        });
      case VariableSpendMode.flatMonthly:
        final cap = math.max(0, (scenario.flatMonthlyCapMinor / 30).round());
        return Map<int, int>.unmodifiable({
          for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: cap,
        });
      case VariableSpendMode.historicalPace:
        final cap = math.max(0, granular.monthly.dailyRunRateMinor);
        return Map<int, int>.unmodifiable({
          for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: cap,
        });
    }
  }

  /// Computes today's suggested daily limit, per-weekday safe caps, and
  /// Weekly & Monthly projection-based budgets.
  static DailyBudgetSuggestion compute({
    required GranularForecastResult granular,
    required AppPreferences prefs,
    required DateTime now,
    required int spentTodayMinor,
    required int spentThisWeekMinor,
    required int spentThisMonthMinor,
    DailyBudgetDay? todayRecord,
  }) {
    final resetHour = prefs.dailyLimitResetHour.clamp(0, 23);
    final isBeforeCutoff = now.hour < resetHour;
    final cycleDt = DailyBudgetDateKey.activeDate(now, resetHour: resetHour);
    final cycleIso = DailyBudgetDateKey.calendarIso(cycleDt);
    final hasExplicitTodayRecord =
        todayRecord != null && todayRecord.isExplicitOverride;
    final isConfirmed = prefs.lastDailyLimitConfirmedCycleDate == cycleIso ||
        hasExplicitTodayRecord;
    final needsConfirmation = !isConfirmed && !isBeforeCutoff;

    final targets = resolveWeekdayTargets(prefs: prefs, granular: granular);
    final hasCustomWeekdays = prefs.weekdayBudgetCapsMinor.isNotEmpty;
    final targetSum =
        targets.values.fold<int>(0, (sum, v) => sum + math.max(0, v));

    // Include the active cycle day as Day 0 (adding `spentTodayMinor` back to
    // opening cash so today's suggested limit stays stable as you spend
    // throughout the day, while tomorrow's 5 AM check-in permanently bakes in
    // yesterday's spend!).
    final safeSpentToday = math.max(0, spentTodayMinor);
    final openingBeforeTodaySpend = granular.openingCashMinor + safeSpentToday;
    final lockedOverrides = granular.monthly.dailyBudgetOverridesMinor;

    final checkpoints = <_DayWeightCheckpoint>[];
    final runningCounts = <int, int>{
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
    };

    // Day 0 = active cycle date
    runningCounts[cycleDt.weekday] = 1;
    var cumUnlockedDays = 1;
    var cumLockedFutureSpend = 0;
    checkpoints.add(
      _DayWeightCheckpoint(
        isoDate: cycleIso,
        fixedOnlyCashMinor: openingBeforeTodaySpend,
        cumDays: cumUnlockedDays,
        cumWeekdayCounts: Map<int, int>.unmodifiable(runningCounts),
      ),
    );

    // Days 1..N = future projected days from granular forecast
    for (var i = 0; i < granular.days.length; i++) {
      final d = granular.days[i];
      final lockedMinor = lockedOverrides[d.isoDate];
      if (lockedMinor != null) {
        cumLockedFutureSpend += lockedMinor;
      } else {
        cumUnlockedDays++;
        runningCounts[d.weekday] = (runningCounts[d.weekday] ?? 0) + 1;
      }
      checkpoints.add(
        _DayWeightCheckpoint(
          isoDate: d.isoDate,
          fixedOnlyCashMinor:
              d.fixedOnlyEndingCashMinor + safeSpentToday - cumLockedFutureSpend,
          cumDays: cumUnlockedDays,
          cumWeekdayCounts: Map<int, int>.unmodifiable(runningCounts),
        ),
      );
    }

    final solved = _solveWeightedDailySafeCaps(
      checkpoints: checkpoints,
      weekdayTargetsMinor: targets,
    );

    final todayWd = cycleDt.weekday;
    final plannedToday = targets[todayWd] ?? 0;
    final isSilentDay = plannedToday == 0 && targetSum > 0;
    final safeMaxToday = solved.hasBillShortfall
        ? 0
        : (solved.weekdaySafeCapsMinor[todayWd] ?? 0);

    final int suggestedToday;
    if (solved.hasBillShortfall) {
      suggestedToday = 0;
    } else if (isSilentDay) {
      suggestedToday = 0;
    } else if (targetSum == 0) {
      suggestedToday = safeMaxToday;
    } else {
      suggestedToday = math.min(plannedToday, safeMaxToday);
    }

    final weekdaySuggested = <int, int>{};
    for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
      final t = targets[wd] ?? 0;
      final s = solved.hasBillShortfall
          ? 0
          : (solved.weekdaySafeCapsMinor[wd] ?? 0);
      weekdaySuggested[wd] =
          targetSum == 0 ? s : (t == 0 ? 0 : math.min(t, s));
    }

    // Current week budget (respecting `prefs.weekStartDay`).
    final weekStart = ReportCalculator.startOfWeek(
      cycleDt,
      weekStartDay: prefs.weekStartDay,
    );
    var weekBudget = 0;
    var weekSafeCeiling = 0;
    for (var i = 0; i < 7; i++) {
      final wd = addCalendarDays(weekStart, i).weekday;
      weekBudget += weekdaySuggested[wd] ?? 0;
      weekSafeCeiling += solved.hasBillShortfall
          ? 0
          : (solved.weekdaySafeCapsMinor[wd] ?? 0);
    }

    // Current calendar month budget.
    final monthEnd = DateTime(cycleDt.year, cycleDt.month + 1, 0);
    var monthBudget = 0;
    var monthSafeCeiling = 0;
    for (var day = 1; day <= monthEnd.day; day++) {
      final wd = DateTime(cycleDt.year, cycleDt.month, day).weekday;
      monthBudget += weekdaySuggested[wd] ?? 0;
      monthSafeCeiling += solved.hasBillShortfall
          ? 0
          : (solved.weekdaySafeCapsMinor[wd] ?? 0);
    }

    final userLimitToday = prefs.userDailyLimitForDate(cycleDt);
    final persistedTodayBudget = todayRecord?.budgetMinor;
    final approvedToday =
        persistedTodayBudget ?? prefs.approvedDailyLimitsByDate[cycleIso];
    final hasApprovedToday = hasExplicitTodayRecord ||
        prefs.approvedDailyLimitsByDate.containsKey(cycleIso);
    final actualLimitToday = approvedToday ?? userLimitToday;

    return DailyBudgetSuggestion(
      cycleDate: cycleDt,
      cycleIsoDate: cycleIso,
      resetHour: resetHour,
      isBeforeResetCutoff: isBeforeCutoff,
      needsConfirmation: needsConfirmation,
      isConfirmedForCycle: isConfirmed,
      userLimitTodayMinor: userLimitToday,
      actualTodayLimitMinor: actualLimitToday,
      hasApprovedLimitForToday: hasApprovedToday,
      currentDailyLimitMinor: prefs.dailySpendLimitMinor,
      plannedTodayMinor: plannedToday,
      safeMaxTodayMinor: safeMaxToday,
      suggestedTodayLimitMinor: suggestedToday,
      isSilentDay: isSilentDay,
      hasUnrecoverableBillShortfall: solved.hasBillShortfall,
      isTrimmedByProjection:
          !isSilentDay && !solved.hasBillShortfall && suggestedToday < plannedToday,
      bottleneckIsoDate: solved.bottleneckIsoDate,
      weekdayTargetsMinor: targets,
      weekdaySafeCapsMinor: Map<int, int>.unmodifiable(
        solved.weekdaySafeCapsMinor,
      ),
      weekdaySuggestedMinor: Map<int, int>.unmodifiable(weekdaySuggested),
      hasCustomWeekdayBudgets: hasCustomWeekdays,
      weeklyBudget: ProjectionPeriodBudget(
        label: 'This Week',
        budgetMinor: weekBudget,
        safeCeilingMinor: weekSafeCeiling,
        spentMinor: math.max(0, spentThisWeekMinor),
      ),
      monthlyBudget: ProjectionPeriodBudget(
        label: 'This Month',
        budgetMinor: monthBudget,
        safeCeilingMinor: monthSafeCeiling,
        spentMinor: math.max(0, spentThisMonthMinor),
      ),
      spentTodayMinor: safeSpentToday,
      currencySpec: granular.currencySpec,
    );
  }

  /// Solves the proportional weekday safe caps so EVERY checkpoint day stays
  /// >= 0 while silent (`0`) weekdays remain strictly `0`.
  static ({
    bool hasBillShortfall,
    Map<int, int> weekdaySafeCapsMinor,
    String? bottleneckIsoDate,
  }) _solveWeightedDailySafeCaps({
    required List<_DayWeightCheckpoint> checkpoints,
    required Map<int, int> weekdayTargetsMinor,
  }) {
    const zeroMap = <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0, 7: 0};
    if (checkpoints.isEmpty) {
      return (
        hasBillShortfall: false,
        weekdaySafeCapsMinor: zeroMap,
        bottleneckIsoDate: null,
      );
    }

    double? minK;
    String? bottleneckIso;
    int? uniformCap;
    String? uniformBottleneckIso;

    for (final cp in checkpoints) {
      if (cp.fixedOnlyCashMinor < 0) {
        return (
          hasBillShortfall: true,
          weekdaySafeCapsMinor: zeroMap,
          bottleneckIsoDate: cp.isoDate,
        );
      }
      if (cp.cumDays > 0) {
        final uCap = cp.fixedOnlyCashMinor ~/ cp.cumDays;
        if (uniformCap == null || uCap < uniformCap) {
          uniformCap = uCap;
          uniformBottleneckIso = cp.isoDate;
        }
      }
      final baseSpend = _sumWeighted(cp.cumWeekdayCounts, weekdayTargetsMinor);
      if (baseSpend > 0) {
        final k = cp.fixedOnlyCashMinor / baseSpend;
        if (minK == null || k < minK) {
          minK = k;
          bottleneckIso = cp.isoDate;
        }
      }
    }

    // All 7 weekday targets are 0 -> fall back to uniform safe cap.
    if (minK == null) {
      final cap = uniformCap ?? 0;
      return (
        hasBillShortfall: false,
        weekdaySafeCapsMinor: {
          for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: cap,
        },
        bottleneckIsoDate: uniformBottleneckIso,
      );
    }

    bool fits(double k) {
      final scaled = _scale(weekdayTargetsMinor, k);
      for (final cp in checkpoints) {
        if (_sumWeighted(cp.cumWeekdayCounts, scaled) > cp.fixedOnlyCashMinor) {
          return false;
        }
      }
      return true;
    }

    var resolvedK = minK;
    if (!fits(resolvedK)) {
      var lo = 0.0;
      var hi = resolvedK;
      for (var iter = 0; iter < 48; iter++) {
        final mid = (lo + hi) * 0.5;
        if (fits(mid)) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      resolvedK = lo;
    }

    return (
      hasBillShortfall: false,
      weekdaySafeCapsMinor: _scale(weekdayTargetsMinor, resolvedK),
      bottleneckIsoDate: bottleneckIso,
    );
  }

  static Map<int, int> _scale(Map<int, int> weights, double k) {
    final safeK = math.max(0.0, k);
    return {
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++)
        wd: (weights[wd] ?? 0) == 0 ? 0 : ((weights[wd] ?? 0) * safeK).round(),
    };
  }

  static int _sumWeighted(Map<int, int> counts, Map<int, int> rates) {
    var total = 0;
    for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
      total += (counts[wd] ?? 0) * (rates[wd] ?? 0);
    }
    return total;
  }
}

class _DayWeightCheckpoint {
  final String isoDate;
  final int fixedOnlyCashMinor;
  final int cumDays;
  final Map<int, int> cumWeekdayCounts;

  const _DayWeightCheckpoint({
    required this.isoDate,
    required this.fixedOnlyCashMinor,
    required this.cumDays,
    required this.cumWeekdayCounts,
  });
}
