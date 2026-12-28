// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import '../models/forecast_models.dart';
import '../models/granular_forecast_models.dart';
import '../reports/report_calculator.dart';
import '../utils/schedule_template.dart';

/// Pure-Dart Weekly & Daily Cash Forecast engine derived directly from a
/// [ForecastResult] and its [ProjectionScenario].
///
/// Guarantees exact centavo-level reconciliation with every
/// [MonthlyForecastBucket] at month-end while exposing intra-month cash dips,
/// true weekly/daily break-even caps, and per-week / per-day limit adjustments
/// relative to the monthly Cash Forecast's safe limit.
abstract final class GranularCashForecastProjector {
  static const List<String> _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Projects day-by-day and week-by-week cash balances and solves true
  /// intra-month safe limits from [monthly] + [scenario].
  static GranularForecastResult projectFromMonthly({
    required ForecastResult monthly,
    required ProjectionScenario scenario,
    int weekStartDay = DateTime.monday,
    int appDailyLimitMinor = 0,
  }) {
    final normalizedWeekStart =
        weekStartDay.clamp(DateTime.monday, DateTime.sunday);
    final rawDays = _buildRawDailyTimeline(
      monthly: monthly,
      scenario: scenario,
    );

    if (rawDays.isEmpty) {
      final emptySummary = ForecastLimitAdjustmentSummary(
        variableMode: scenario.variableMode,
        plannedDailyCapMinor: _plannedPrimaryDailyCap(monthly, scenario),
        plannedWeeklySpendMinor: _plannedWeeklySpend(monthly, scenario),
        appDailyLimitMinor: appDailyLimitMinor,
        monthlySafe: monthly.breakEven,
        monthlySafeWeeklyMinor:
            _weeklySpendForBreakEven(monthly.breakEven, scenario),
        weeklySafe: monthly.breakEven,
        weeklySafeWeeklyMinor:
            _weeklySpendForBreakEven(monthly.breakEven, scenario),
        dailySafe: monthly.breakEven,
        dailySafeWeeklyMinor:
            _weeklySpendForBreakEven(monthly.breakEven, scenario),
        monthlySafeLowestDailyCashMinor: monthly.openingCashMinor,
        lowestFixedOnlyCashMinor: monthly.openingCashMinor,
      );
      return GranularForecastResult(
        monthly: monthly,
        scenario: scenario,
        weekStartDay: normalizedWeekStart,
        days: const [],
        weeks: const [],
        lowestDay: null,
        lowestWeek: null,
        limitAdjustment: emptySummary,
        currencySpec: monthly.currencySpec,
      );
    }

    // Group raw days into week slices aligned to `weekStartDay`.
    final weekRanges = <({int startIdx, int endIdx, DateTime weekStart})>[];
    var cursor = 0;
    while (cursor < rawDays.length) {
      final startDt = rawDays[cursor].date;
      final calWeekStart = ReportCalculator.startOfWeek(
        startDt,
        weekStartDay: normalizedWeekStart,
      );
      var endIdx = cursor;
      while (endIdx + 1 < rawDays.length) {
        final nextWeekStart = ReportCalculator.startOfWeek(
          rawDays[endIdx + 1].date,
          weekStartDay: normalizedWeekStart,
        );
        if (nextWeekStart != calWeekStart) break;
        endIdx++;
      }
      weekRanges.add((
        startIdx: cursor,
        endIdx: endIdx,
        weekStart: calWeekStart,
      ));
      cursor = endIdx + 1;
    }

    // Map each day index to its week key for bottleneck reporting.
    final dayWeekKeys = List<String>.filled(rawDays.length, '');
    final weekKeys = <String>[];
    final weekLabels = <String>[];
    for (var w = 0; w < weekRanges.length; w++) {
      final r = weekRanges[w];
      final startDt = rawDays[r.startIdx].date;
      final endDt = rawDays[r.endIdx].date;
      final key = formatIsoDate(r.weekStart);
      final label = _formatWeekLabel(startDt, endDt);
      weekKeys.add(key);
      weekLabels.add(label);
      for (var i = r.startIdx; i <= r.endIdx; i++) {
        dayWeekKeys[i] = key;
      }
    }

    // 1. Solve Daily Break-Even across EVERY single calendar day checkpoint
    //    (deducting locked future override commitments so only unlocked days
    //    are scaled).
    final dailyCheckpoints = <_BreakEvenCheckpoint>[
      for (var i = 0; i < rawDays.length; i++)
        _BreakEvenCheckpoint(
          key: rawDays[i].isoDate,
          fixedOnlyCashMinor:
              rawDays[i].fixedOnlyEndingCashMinor - rawDays[i].cumLockedVarMinor,
          cumDays: rawDays[i].cumUnlockedDays,
          cumHighDays: rawDays[i].cumUnlockedHighDays,
          cumLowDays: rawDays[i].cumUnlockedLowDays,
          cumWeekdayCounts: rawDays[i].cumUnlockedWeekdayCounts,
        ),
    ];
    final dailySolved = _solveBreakEvenCheckpoints(
      scenario: scenario,
      checkpoints: dailyCheckpoints,
      effectiveWeekdayRatesMinor: monthly.effectiveWeekdayRatesMinor,
    );

    // 2. Solve Weekly-End Break-Even across every week-end checkpoint.
    final weeklyCheckpoints = <_BreakEvenCheckpoint>[
      for (var w = 0; w < weekRanges.length; w++)
        _BreakEvenCheckpoint(
          key: weekKeys[w],
          fixedOnlyCashMinor:
              rawDays[weekRanges[w].endIdx].fixedOnlyEndingCashMinor -
                  rawDays[weekRanges[w].endIdx].cumLockedVarMinor,
          cumDays: rawDays[weekRanges[w].endIdx].cumUnlockedDays,
          cumHighDays: rawDays[weekRanges[w].endIdx].cumUnlockedHighDays,
          cumLowDays: rawDays[weekRanges[w].endIdx].cumUnlockedLowDays,
          cumWeekdayCounts:
              rawDays[weekRanges[w].endIdx].cumUnlockedWeekdayCounts,
        ),
    ];
    final weeklySolved = _solveBreakEvenCheckpoints(
      scenario: scenario,
      checkpoints: weeklyCheckpoints,
      effectiveWeekdayRatesMinor: monthly.effectiveWeekdayRatesMinor,
    );

    final dailyUniformFallback = _solveUniformDailyCap(dailyCheckpoints);
    final weeklyUniformFallback = _solveUniformDailyCap(weeklyCheckpoints);

    // 3. Reconstruct final DailyForecastPoints with all 3 safe-limit curves
    //    (Monthly Safe, Weekly Safe, Daily Safe).
    var runningMonthlySafe = monthly.openingCashMinor;
    var runningWeeklySafe = monthly.openingCashMinor;
    var runningDailySafe = monthly.openingCashMinor;

    var monthlySafeLowestCash = monthly.openingCashMinor;
    String? monthlySafeLowestIso;
    var lowestFixedOnlyCash = rawDays.first.fixedOnlyEndingCashMinor;
    var lowestFixedOnlyIso = rawDays.first.isoDate;

    final finalDays = <DailyForecastPoint>[];
    for (var i = 0; i < rawDays.length; i++) {
      final rd = rawDays[i];
      final mSpend = rd.isLockedOverride
          ? rd.plannedVariableSpendMinor
          : _dailySpendForBreakEven(monthly.breakEven, scenario, rd.weekday);
      final wSpend = rd.isLockedOverride
          ? rd.plannedVariableSpendMinor
          : _dailySpendForBreakEven(
              weeklySolved.solution,
              scenario,
              rd.weekday,
              uniformFallbackMinor: weeklyUniformFallback,
            );
      final dSpend = rd.isLockedOverride
          ? rd.plannedVariableSpendMinor
          : _dailySpendForBreakEven(
              dailySolved.solution,
              scenario,
              rd.weekday,
              uniformFallbackMinor: dailyUniformFallback,
            );

      final netFixed = rd.totalInflowsMinor - rd.fixedOutflowsMinor;
      runningMonthlySafe += netFixed - mSpend;
      runningWeeklySafe += netFixed - wSpend;
      runningDailySafe += netFixed - dSpend;

      if (i == 0 || runningMonthlySafe < monthlySafeLowestCash) {
        monthlySafeLowestCash = runningMonthlySafe;
        monthlySafeLowestIso = rd.isoDate;
      }
      if (rd.fixedOnlyEndingCashMinor < lowestFixedOnlyCash) {
        lowestFixedOnlyCash = rd.fixedOnlyEndingCashMinor;
        lowestFixedOnlyIso = rd.isoDate;
      }

      finalDays.add(
        DailyForecastPoint(
          date: rd.date,
          isoDate: rd.isoDate,
          monthKey: rd.monthKey,
          weekday: rd.weekday,
          isBusyDay: rd.isBusyDay,
          regularIncomeMinor: rd.regularIncomeMinor,
          whatIfInflowsMinor: rd.whatIfInflowsMinor,
          fixedBillsMinor: rd.fixedBillsMinor,
          loansInstallmentsMinor: rd.loansInstallmentsMinor,
          cardBalancesDueMinor: rd.cardBalancesDueMinor,
          whatIfOutflowsMinor: rd.whatIfOutflowsMinor,
          plannedVariableSpendMinor: rd.plannedVariableSpendMinor,
          monthlySafeVariableSpendMinor: mSpend,
          weeklySafeVariableSpendMinor: wSpend,
          dailySafeVariableSpendMinor: dSpend,
          startingCashMinor: rd.startingCashMinor,
          endingCashMinor: rd.endingCashMinor,
          fixedOnlyEndingCashMinor: rd.fixedOnlyEndingCashMinor,
          monthlySafeEndingCashMinor: runningMonthlySafe,
          weeklySafeEndingCashMinor: runningWeeklySafe,
          dailySafeEndingCashMinor: runningDailySafe,
          cumulativeDays: rd.cumDays,
          cumulativeHighDays: rd.cumHighDays,
          cumulativeLowDays: rd.cumLowDays,
          lineItems: rd.lineItems,
        ),
      );
    }

    // 4. Build WeeklyForecastBuckets with per-week safe caps & deltas vs.
    //    the Monthly Cash Forecast safe limit.
    final monthlySafeWeekly =
        _weeklySpendForBreakEven(monthly.breakEven, scenario);
    final finalWeeks = <WeeklyForecastBucket>[];
    for (var w = 0; w < weekRanges.length; w++) {
      final range = weekRanges[w];
      final slice = finalDays.sublist(range.startIdx, range.endIdx + 1);
      final rawSlice = rawDays.sublist(range.startIdx, range.endIdx + 1);
      final firstDay = slice.first;
      final lastDay = slice.last;

      var regInc = 0;
      var wiInc = 0;
      var bills = 0;
      var loans = 0;
      var cards = 0;
      var wiOut = 0;
      var varSpend = 0;
      var mVarSpend = 0;
      var dVarSpend = 0;
      var highDays = 0;
      final wdCounts = <int, int>{
        for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
      };
      final items = <ForecastLineItem>[];

      var lowActive = firstDay.endingCashMinor;
      var lowActiveIso = firstDay.isoDate;
      var lowFixed = firstDay.fixedOnlyEndingCashMinor;
      var lowFixedIso = firstDay.isoDate;
      var lowMSafe = firstDay.monthlySafeEndingCashMinor;
      var lowMSafeIso = firstDay.isoDate;

      for (final d in slice) {
        regInc += d.regularIncomeMinor;
        wiInc += d.whatIfInflowsMinor;
        bills += d.fixedBillsMinor;
        loans += d.loansInstallmentsMinor;
        cards += d.cardBalancesDueMinor;
        wiOut += d.whatIfOutflowsMinor;
        varSpend += d.plannedVariableSpendMinor;
        mVarSpend += d.monthlySafeVariableSpendMinor;
        dVarSpend += d.dailySafeVariableSpendMinor;
        if (d.isBusyDay) highDays++;
        wdCounts[d.weekday] = (wdCounts[d.weekday] ?? 0) + 1;
        items.addAll(d.lineItems);

        if (d.endingCashMinor < lowActive) {
          lowActive = d.endingCashMinor;
          lowActiveIso = d.isoDate;
        }
        if (d.fixedOnlyEndingCashMinor < lowFixed) {
          lowFixed = d.fixedOnlyEndingCashMinor;
          lowFixedIso = d.isoDate;
        }
        if (d.monthlySafeEndingCashMinor < lowMSafe) {
          lowMSafe = d.monthlySafeEndingCashMinor;
          lowMSafeIso = d.isoDate;
        }
      }

      // Solve the safe cap required to keep EVERY day inside this week >= 0
      // (evaluated on this week's daily checkpoints from forecast start).
      final weekOnlyCheckpoints = <_BreakEvenCheckpoint>[
        for (final rd in rawSlice)
          _BreakEvenCheckpoint(
            key: rd.isoDate,
            fixedOnlyCashMinor:
                rd.fixedOnlyEndingCashMinor - rd.cumLockedVarMinor,
            cumDays: rd.cumUnlockedDays,
            cumHighDays: rd.cumUnlockedHighDays,
            cumLowDays: rd.cumUnlockedLowDays,
            cumWeekdayCounts: rd.cumUnlockedWeekdayCounts,
          ),
      ];
      final thisWeekSolved = _solveBreakEvenCheckpoints(
        scenario: scenario,
        checkpoints: weekOnlyCheckpoints,
        effectiveWeekdayRatesMinor: monthly.effectiveWeekdayRatesMinor,
      );
      final thisWeekUniformCap = _solveUniformDailyCap(weekOnlyCheckpoints);
      final isWeekModeFeasible = thisWeekSolved.solution.isFeasible;
      final weekSafeDailyCap =
          isWeekModeFeasible ? thisWeekSolved.solution.dailyCapMinor : null;
      final weekSafeWeeklyTotal = isWeekModeFeasible
          ? _weeklySpendForBreakEven(thisWeekSolved.solution, scenario)
          : null;

      final int? deltaDailyVsMonthly;
      final int? deltaWeeklyVsMonthly;
      if (monthly.breakEven.isFeasible && weekSafeDailyCap != null) {
        deltaDailyVsMonthly = weekSafeDailyCap - monthly.breakEven.dailyCapMinor;
        deltaWeeklyVsMonthly = weekSafeWeeklyTotal! - monthlySafeWeekly;
      } else if (monthly.breakEven.isFeasible && thisWeekUniformCap != null) {
        deltaDailyVsMonthly =
            thisWeekUniformCap - monthly.breakEven.dailyCapMinor;
        deltaWeeklyVsMonthly = (thisWeekUniformCap * 7) - monthlySafeWeekly;
      } else {
        deltaDailyVsMonthly = null;
        deltaWeeklyVsMonthly = null;
      }

      finalWeeks.add(
        WeeklyForecastBucket(
          weekIndex: w,
          weekKey: weekKeys[w],
          startDate: firstDay.date,
          endDate: lastDay.date,
          label: weekLabels[w],
          shortLabel: _formatShortDate(firstDay.date),
          monthKey: firstDay.monthKey,
          isPartialFirstWeek: w == 0 && slice.length < 7,
          isPartialLastWeek: w == weekRanges.length - 1 && slice.length < 7,
          totalDays: slice.length,
          highDays: highDays,
          lowDays: slice.length - highDays,
          weekdayCounts: Map<int, int>.unmodifiable(wdCounts),
          regularIncomeMinor: regInc,
          whatIfInflowsMinor: wiInc,
          fixedBillsMinor: bills,
          loansInstallmentsMinor: loans,
          cardBalancesDueMinor: cards,
          whatIfOutflowsMinor: wiOut,
          variableSpendMinor: varSpend,
          monthlySafeVariableSpendMinor: mVarSpend,
          dailySafeVariableSpendMinor: dVarSpend,
          startingCashMinor: firstDay.startingCashMinor,
          endingCashMinor: lastDay.endingCashMinor,
          lowestIntradayBalanceMinor: lowActive,
          lowestIntradayIsoDate: lowActiveIso,
          fixedOnlyEndingCashMinor: lastDay.fixedOnlyEndingCashMinor,
          lowestFixedOnlyMinor: lowFixed,
          lowestFixedOnlyIsoDate: lowFixedIso,
          monthlySafeEndingCashMinor: lastDay.monthlySafeEndingCashMinor,
          lowestMonthlySafeMinor: lowMSafe,
          lowestMonthlySafeIsoDate: lowMSafeIso,
          weeklySafeEndingCashMinor: lastDay.weeklySafeEndingCashMinor,
          dailySafeEndingCashMinor: lastDay.dailySafeEndingCashMinor,
          isWeekModeFeasible: isWeekModeFeasible,
          weekSafeDailyCapMinor: weekSafeDailyCap,
          weekUniformSafeDailyCapMinor: thisWeekUniformCap,
          weekSafeWeeklyTotalMinor: weekSafeWeeklyTotal,
          deltaDailyVsMonthlySafeMinor: deltaDailyVsMonthly,
          deltaWeeklyVsMonthlySafeMinor: deltaWeeklyVsMonthly,
          days: List<DailyForecastPoint>.unmodifiable(slice),
          lineItems: List<ForecastLineItem>.unmodifiable(items),
        ),
      );
    }

    // 5. Find overall troughs and bottleneck metadata.
    var lowestDay = finalDays.first;
    for (final d in finalDays) {
      if (d.endingCashMinor < lowestDay.endingCashMinor) {
        lowestDay = d;
      }
    }
    var lowestWeek = finalWeeks.first;
    for (final w in finalWeeks) {
      if (w.lowestIntradayBalanceMinor < lowestWeek.lowestIntradayBalanceMinor) {
        lowestWeek = w;
      }
    }

    String? dailyBottleneckWeekKey;
    final dailyBottleneckIso = dailySolved.bottleneckKey;
    if (dailyBottleneckIso != null) {
      final idx = rawDays.indexWhere((d) => d.isoDate == dailyBottleneckIso);
      if (idx >= 0) dailyBottleneckWeekKey = dayWeekKeys[idx];
    }

    String? weeklyBottleneckLabel;
    final weeklyBottleneckKey = weeklySolved.bottleneckKey;
    if (weeklyBottleneckKey != null) {
      final wIdx = weekKeys.indexOf(weeklyBottleneckKey);
      if (wIdx >= 0) weeklyBottleneckLabel = weekLabels[wIdx];
    }

    final summary = ForecastLimitAdjustmentSummary(
      variableMode: scenario.variableMode,
      plannedDailyCapMinor: _plannedPrimaryDailyCap(monthly, scenario),
      plannedWeeklySpendMinor: _plannedWeeklySpend(monthly, scenario),
      appDailyLimitMinor: appDailyLimitMinor,
      monthlySafe: monthly.breakEven,
      monthlySafeWeeklyMinor: monthlySafeWeekly,
      weeklySafe: weeklySolved.solution,
      weeklySafeWeeklyMinor:
          _weeklySpendForBreakEven(weeklySolved.solution, scenario),
      weeklyBottleneckWeekKey: weeklyBottleneckKey,
      weeklyBottleneckLabel: weeklyBottleneckLabel,
      dailySafe: dailySolved.solution,
      dailySafeWeeklyMinor:
          _weeklySpendForBreakEven(dailySolved.solution, scenario),
      dailyBottleneckIsoDate: dailyBottleneckIso,
      dailyBottleneckWeekKey: dailyBottleneckWeekKey,
      dailyUniformFallbackCapMinor: dailyUniformFallback,
      weeklyUniformFallbackCapMinor: weeklyUniformFallback,
      monthlySafeLowestDailyCashMinor: monthlySafeLowestCash,
      monthlySafeLowestIsoDate: monthlySafeLowestIso,
      lowestFixedOnlyCashMinor: lowestFixedOnlyCash,
      lowestFixedOnlyIsoDate: lowestFixedOnlyIso,
    );

    return GranularForecastResult(
      monthly: monthly,
      scenario: scenario,
      weekStartDay: normalizedWeekStart,
      days: List<DailyForecastPoint>.unmodifiable(finalDays),
      weeks: List<WeeklyForecastBucket>.unmodifiable(finalWeeks),
      lowestDay: lowestDay,
      lowestWeek: lowestWeek,
      limitAdjustment: summary,
      currencySpec: monthly.currencySpec,
    );
  }

  /// Builds the raw day-by-day timeline from [monthly.buckets] guaranteeing
  /// 100% centavo reconciliation at every month-end.
  static List<_RawDay> _buildRawDailyTimeline({
    required ForecastResult monthly,
    required ProjectionScenario scenario,
  }) {
    if (monthly.buckets.isEmpty) return const [];

    final firstBucket = monthly.buckets.first;
    final today = monthly.asOfDate != null
        ? DateTime(
            monthly.asOfDate!.year,
            monthly.asOfDate!.month,
            monthly.asOfDate!.day,
          )
        : DateTime(firstBucket.year, firstBucket.month, 0);

    // Pre-enumerate all projected dates and map each date to its parent month
    // bucket and per-day planned variable spend.
    final dateSlots = <({
      DateTime date,
      String isoDate,
      String monthKey,
      int plannedVarMinor,
      bool isLockedOverride,
    })>[];
    final itemsByIsoDate = <String, List<ForecastLineItem>>{};
    final carriedOverItems = <ForecastLineItem>[];

    for (final bucket in monthly.buckets) {
      final monthStart = DateTime(bucket.year, bucket.month, 1);
      final monthEnd = DateTime(bucket.year, bucket.month + 1, 0);
      final windowStart = bucket.isPartialFirstMonth
          ? addCalendarDays(today, 1)
          : monthStart;

      final monthDates = <DateTime>[];
      if (!windowStart.isAfter(monthEnd)) {
        var cursor = windowStart;
        while (!cursor.isAfter(monthEnd)) {
          monthDates.add(cursor);
          cursor = addCalendarDays(cursor, 1);
        }
      }

      // Compute exact per-day planned variable spend matching bucket total
      // (locked future overrides use their exact stored budget; unlocked days
      // follow the active scenario mode).
      final unlockedVarTotal =
          bucket.variableSpendMinor - bucket.lockedVariableSpendMinor;
      final unlockedCount = bucket.unlockedDays;
      final flatMonthlyBase =
          unlockedCount <= 0 ? 0 : unlockedVarTotal ~/ unlockedCount;
      final flatMonthlyRem =
          unlockedCount <= 0 ? 0 : unlockedVarTotal % unlockedCount;
      var unlockedIdx = 0;

      for (var idx = 0; idx < monthDates.length; idx++) {
        final dt = monthDates[idx];
        final iso = formatIsoDate(dt);
        final overrideMinor = monthly.dailyBudgetOverridesMinor[iso];
        final bool isLockedOverride;
        final int plannedVar;
        if (overrideMinor != null) {
          isLockedOverride = true;
          plannedVar = overrideMinor;
        } else {
          isLockedOverride = false;
          plannedVar = switch (scenario.variableMode) {
            VariableSpendMode.historicalPace => monthly.dailyRunRateMinor,
            VariableSpendMode.flatDaily => scenario.flatDailyCapMinor,
            VariableSpendMode.weekdaySplit =>
              scenario.highSpendWeekdays.contains(dt.weekday)
                  ? scenario.highDayCapMinor
                  : scenario.lowDayCapMinor,
            VariableSpendMode.dayByDay =>
              monthly.effectiveWeekdayRatesMinor[dt.weekday] ?? 0,
            VariableSpendMode.flatMonthly =>
              flatMonthlyBase + (unlockedIdx < flatMonthlyRem ? 1 : 0),
          };
          unlockedIdx++;
        }
        dateSlots.add((
          date: dt,
          isoDate: iso,
          monthKey: bucket.monthKey,
          plannedVarMinor: plannedVar,
          isLockedOverride: isLockedOverride,
        ));
      }

      for (final item in bucket.lineItems) {
        final dt = parseIsoDate(item.date);
        if (dt == null || !dt.isAfter(today)) {
          carriedOverItems.add(item);
        } else {
          itemsByIsoDate.putIfAbsent(item.date, () => []).add(item);
        }
      }
    }

    if (dateSlots.isEmpty) return const [];

    // Attach any overdue / due-today card balance items onto the very first
    // projected day so cash reconciles identically with Month 0.
    if (carriedOverItems.isNotEmpty) {
      final firstIso = dateSlots.first.isoDate;
      itemsByIsoDate
          .putIfAbsent(firstIso, () => [])
          .insertAll(0, carriedOverItems);
    }

    var runningActive = monthly.openingCashMinor;
    var runningFixedOnly = monthly.openingCashMinor;
    var cumDays = 0;
    var cumHighDays = 0;
    var cumLowDays = 0;
    var cumUnlockedDays = 0;
    var cumUnlockedHighDays = 0;
    var cumUnlockedLowDays = 0;
    var cumLockedVarMinor = 0;
    final cumWeekdays = <int, int>{
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
    };
    final cumUnlockedWeekdays = <int, int>{
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
    };

    final rawDays = <_RawDay>[];
    for (final slot in dateSlots) {
      final dt = slot.date;
      final isBusy = scenario.highSpendWeekdays.contains(dt.weekday);
      cumDays++;
      if (isBusy) {
        cumHighDays++;
      } else {
        cumLowDays++;
      }
      cumWeekdays[dt.weekday] = (cumWeekdays[dt.weekday] ?? 0) + 1;

      if (slot.isLockedOverride) {
        cumLockedVarMinor += slot.plannedVarMinor;
      } else {
        cumUnlockedDays++;
        if (isBusy) {
          cumUnlockedHighDays++;
        } else {
          cumUnlockedLowDays++;
        }
        cumUnlockedWeekdays[dt.weekday] =
            (cumUnlockedWeekdays[dt.weekday] ?? 0) + 1;
      }

      final dayItems = List<ForecastLineItem>.unmodifiable(
        itemsByIsoDate[slot.isoDate] ?? const <ForecastLineItem>[],
      );

      var regInc = 0;
      var wiInc = 0;
      var bills = 0;
      var loans = 0;
      var cards = 0;
      var wiOut = 0;
      for (final item in dayItems) {
        switch (item.kind) {
          case ForecastLineItemKind.income:
            regInc += item.amountMinor;
          case ForecastLineItemKind.whatIfInflow:
            wiInc += item.amountMinor;
          case ForecastLineItemKind.fixedBill:
            bills += item.amountMinor;
          case ForecastLineItemKind.loanInstallment:
            loans += item.amountMinor;
          case ForecastLineItemKind.cardBalanceDue:
            cards += item.amountMinor;
          case ForecastLineItemKind.whatIfOutflow:
            wiOut += item.amountMinor;
        }
      }

      final totalIn = regInc + wiInc;
      final fixedOut = bills + loans + cards + wiOut;
      final startCash = runningActive;
      runningFixedOnly += totalIn - fixedOut;
      runningActive += totalIn - fixedOut - slot.plannedVarMinor;

      rawDays.add(
        _RawDay(
          date: dt,
          isoDate: slot.isoDate,
          monthKey: slot.monthKey,
          weekday: dt.weekday,
          isBusyDay: isBusy,
          isLockedOverride: slot.isLockedOverride,
          regularIncomeMinor: regInc,
          whatIfInflowsMinor: wiInc,
          fixedBillsMinor: bills,
          loansInstallmentsMinor: loans,
          cardBalancesDueMinor: cards,
          whatIfOutflowsMinor: wiOut,
          plannedVariableSpendMinor: slot.plannedVarMinor,
          startingCashMinor: startCash,
          endingCashMinor: runningActive,
          fixedOnlyEndingCashMinor: runningFixedOnly,
          cumDays: cumDays,
          cumHighDays: cumHighDays,
          cumLowDays: cumLowDays,
          cumWeekdayCounts: Map<int, int>.unmodifiable(cumWeekdays),
          cumUnlockedDays: cumUnlockedDays,
          cumUnlockedHighDays: cumUnlockedHighDays,
          cumUnlockedLowDays: cumUnlockedLowDays,
          cumUnlockedWeekdayCounts:
              Map<int, int>.unmodifiable(cumUnlockedWeekdays),
          cumLockedVarMinor: cumLockedVarMinor,
          lineItems: dayItems,
        ),
      );
    }

    return rawDays;
  }

  /// Solves the exact break-even daily cap across arbitrary checkpoints
  /// (daily, week-end, or a single week's days) matching [CashFlowProjector]'s
  /// spending mode rules.
  static ({BreakEvenSolution solution, String? bottleneckKey})
      _solveBreakEvenCheckpoints({
    required ProjectionScenario scenario,
    required List<_BreakEvenCheckpoint> checkpoints,
    required Map<int, int> effectiveWeekdayRatesMinor,
  }) {
    if (checkpoints.isEmpty) {
      return (
        solution: const BreakEvenSolution(isFeasible: true, dailyCapMinor: 0),
        bottleneckKey: null,
      );
    }

    if (scenario.variableMode == VariableSpendMode.dayByDay) {
      return _solveDayByDayCheckpoints(
        checkpoints: checkpoints,
        effectiveWeekdayRatesMinor: effectiveWeekdayRatesMinor,
      );
    }

    if (scenario.variableMode == VariableSpendMode.weekdaySplit) {
      final lowCap = scenario.lowDayCapMinor;
      int? minHighCap;
      String? bottleneckKey;
      for (final cp in checkpoints) {
        final avail = cp.fixedOnlyCashMinor - (lowCap * cp.cumLowDays);
        if (avail < 0) {
          return (
            solution: BreakEvenSolution(
              isFeasible: false,
              dailyCapMinor: 0,
              isWeekdaySplitHighCap: true,
              lowDayCapMinor: lowCap,
              bottleneckMonthKey: cp.key,
            ),
            bottleneckKey: cp.key,
          );
        }
        if (cp.cumHighDays > 0) {
          final cap = avail ~/ cp.cumHighDays;
          if (minHighCap == null || cap < minHighCap) {
            minHighCap = cap;
            bottleneckKey = cp.key;
          }
        }
      }
      return (
        solution: BreakEvenSolution(
          isFeasible: true,
          dailyCapMinor: minHighCap ?? 0,
          isWeekdaySplitHighCap: true,
          lowDayCapMinor: lowCap,
          bottleneckMonthKey: bottleneckKey,
        ),
        bottleneckKey: bottleneckKey,
      );
    }

    int? minDailyCap;
    String? bottleneckKey;
    for (final cp in checkpoints) {
      if (cp.fixedOnlyCashMinor < 0) {
        return (
          solution: BreakEvenSolution(
            isFeasible: false,
            dailyCapMinor: 0,
            isWeekdaySplitHighCap: false,
            bottleneckMonthKey: cp.key,
          ),
          bottleneckKey: cp.key,
        );
      }
      if (cp.cumDays > 0) {
        final cap = cp.fixedOnlyCashMinor ~/ cp.cumDays;
        if (minDailyCap == null || cap < minDailyCap) {
          minDailyCap = cap;
          bottleneckKey = cp.key;
        }
      }
    }
    return (
      solution: BreakEvenSolution(
        isFeasible: true,
        dailyCapMinor: minDailyCap ?? 0,
        isWeekdaySplitHighCap: false,
        bottleneckMonthKey: bottleneckKey,
      ),
      bottleneckKey: bottleneckKey,
    );
  }

  static ({BreakEvenSolution solution, String? bottleneckKey})
      _solveDayByDayCheckpoints({
    required List<_BreakEvenCheckpoint> checkpoints,
    required Map<int, int> effectiveWeekdayRatesMinor,
  }) {
    const zeroCaps = <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0, 7: 0};

    double? minK;
    String? bottleneckKey;
    int? fallbackFlatCap;
    String? fallbackBottleneckKey;
    var hasAnyUnlockedDay = false;

    for (final cp in checkpoints) {
      if (cp.fixedOnlyCashMinor < 0) {
        return (
          solution: BreakEvenSolution(
            isFeasible: false,
            dailyCapMinor: 0,
            isDayByDayScaled: true,
            dayByDayScaleFactor: 0.0,
            scaledWeekdayCapsMinor: zeroCaps,
            bottleneckMonthKey: cp.key,
          ),
          bottleneckKey: cp.key,
        );
      }
      if (cp.cumDays > 0) {
        hasAnyUnlockedDay = true;
        final flatCap = cp.fixedOnlyCashMinor ~/ cp.cumDays;
        if (fallbackFlatCap == null || flatCap < fallbackFlatCap) {
          fallbackFlatCap = flatCap;
          fallbackBottleneckKey = cp.key;
        }
      }
      final baseCumSpend = _sumWeekdaySpend(
        cp.cumWeekdayCounts,
        effectiveWeekdayRatesMinor,
      );
      if (baseCumSpend > 0) {
        final k = cp.fixedOnlyCashMinor / baseCumSpend;
        if (minK == null || k < minK) {
          minK = k;
          bottleneckKey = cp.key;
        }
      }
    }

    if (!hasAnyUnlockedDay) {
      return (
        solution: const BreakEvenSolution(
          isFeasible: true,
          dailyCapMinor: 0,
          isDayByDayScaled: true,
          dayByDayScaleFactor: 0.0,
          scaledWeekdayCapsMinor: zeroCaps,
        ),
        bottleneckKey: null,
      );
    }

    if (minK == null) {
      final cap = fallbackFlatCap ?? 0;
      return (
        solution: BreakEvenSolution(
          isFeasible: true,
          dailyCapMinor: cap,
          isDayByDayScaled: true,
          dayByDayScaleFactor: null,
          scaledWeekdayCapsMinor: Map<int, int>.unmodifiable({
            for (var d = DateTime.monday; d <= DateTime.sunday; d++) d: cap,
          }),
          bottleneckMonthKey: fallbackBottleneckKey,
        ),
        bottleneckKey: fallbackBottleneckKey,
      );
    }

    bool fits(double k) {
      final scaled = _scaleWeekdayRates(effectiveWeekdayRatesMinor, k);
      for (final cp in checkpoints) {
        if (_sumWeekdaySpend(cp.cumWeekdayCounts, scaled) >
            cp.fixedOnlyCashMinor) {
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

    final scaledCaps = _scaleWeekdayRates(effectiveWeekdayRatesMinor, resolvedK);
    var weeklyTotal = 0;
    for (var d = DateTime.monday; d <= DateTime.sunday; d++) {
      weeklyTotal += scaledCaps[d] ?? 0;
    }

    return (
      solution: BreakEvenSolution(
        isFeasible: true,
        dailyCapMinor: (weeklyTotal / 7).round(),
        isDayByDayScaled: true,
        dayByDayScaleFactor: resolvedK,
        scaledWeekdayCapsMinor: Map<int, int>.unmodifiable(scaledCaps),
        bottleneckMonthKey: bottleneckKey,
      ),
      bottleneckKey: bottleneckKey,
    );
  }

  /// Solves the uniform daily cap across all days (returns null only if
  /// `fixedOnlyCashMinor < 0` at any checkpoint).
  static int? _solveUniformDailyCap(List<_BreakEvenCheckpoint> checkpoints) {
    int? minCap;
    for (final cp in checkpoints) {
      if (cp.fixedOnlyCashMinor < 0) return null;
      if (cp.cumDays > 0) {
        final cap = cp.fixedOnlyCashMinor ~/ cp.cumDays;
        if (minCap == null || cap < minCap) {
          minCap = cap;
        }
      }
    }
    return minCap ?? 0;
  }

  static int _dailySpendForBreakEven(
    BreakEvenSolution be,
    ProjectionScenario scenario,
    int weekday, {
    int? uniformFallbackMinor,
  }) {
    if (!be.isFeasible) {
      return uniformFallbackMinor ?? 0;
    }
    if (be.isWeekdaySplitHighCap) {
      return scenario.highSpendWeekdays.contains(weekday)
          ? be.dailyCapMinor
          : (be.lowDayCapMinor ?? 0);
    }
    if (be.isDayByDayScaled && be.scaledWeekdayCapsMinor != null) {
      return be.scaledWeekdayCapsMinor![weekday] ?? 0;
    }
    return be.dailyCapMinor;
  }

  static int _weeklySpendForBreakEven(
    BreakEvenSolution be,
    ProjectionScenario scenario,
  ) {
    if (!be.isFeasible) return 0;
    if (be.isWeekdaySplitHighCap) {
      final highCount = scenario.highSpendWeekdays.length.clamp(0, 7);
      final lowCount = 7 - highCount;
      return (highCount * be.dailyCapMinor) +
          (lowCount * (be.lowDayCapMinor ?? 0));
    }
    if (be.isDayByDayScaled) {
      return be.scaledWeeklyTotalMinor;
    }
    return be.dailyCapMinor * 7;
  }

  static int _plannedPrimaryDailyCap(
    ForecastResult monthly,
    ProjectionScenario scenario,
  ) {
    return switch (scenario.variableMode) {
      VariableSpendMode.historicalPace => monthly.dailyRunRateMinor,
      VariableSpendMode.flatDaily => scenario.flatDailyCapMinor,
      VariableSpendMode.weekdaySplit => scenario.highDayCapMinor,
      VariableSpendMode.flatMonthly => (scenario.flatMonthlyCapMinor / 30).round(),
      VariableSpendMode.dayByDay =>
        (_plannedWeeklySpend(monthly, scenario) / 7).round(),
    };
  }

  static int _plannedWeeklySpend(
    ForecastResult monthly,
    ProjectionScenario scenario,
  ) {
    switch (scenario.variableMode) {
      case VariableSpendMode.historicalPace:
        return monthly.dailyRunRateMinor * 7;
      case VariableSpendMode.flatDaily:
        return scenario.flatDailyCapMinor * 7;
      case VariableSpendMode.weekdaySplit:
        final highCount = scenario.highSpendWeekdays.length.clamp(0, 7);
        final lowCount = 7 - highCount;
        return (highCount * scenario.highDayCapMinor) +
            (lowCount * scenario.lowDayCapMinor);
      case VariableSpendMode.flatMonthly:
        return ((scenario.flatMonthlyCapMinor * 7) / 30).round();
      case VariableSpendMode.dayByDay:
        var sum = 0;
        for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
          sum += monthly.effectiveWeekdayRatesMinor[wd] ?? 0;
        }
        return sum;
    }
  }

  static Map<int, int> _scaleWeekdayRates(
    Map<int, int> rates,
    double scaleFactor,
  ) {
    final k = math.max(0.0, scaleFactor);
    return <int, int>{
      for (var d = DateTime.monday; d <= DateTime.sunday; d++)
        d: ((rates[d] ?? 0) * k).round(),
    };
  }

  static int _sumWeekdaySpend(
    Map<int, int> weekdayCounts,
    Map<int, int> weekdayRates,
  ) {
    var total = 0;
    for (var d = DateTime.monday; d <= DateTime.sunday; d++) {
      total += (weekdayCounts[d] ?? 0) * (weekdayRates[d] ?? 0);
    }
    return total;
  }

  static String _formatShortDate(DateTime d) =>
      '${_shortMonths[d.month - 1]} ${d.day}';

  static String _formatWeekLabel(DateTime start, DateTime end) {
    final sm = _shortMonths[start.month - 1];
    final em = _shortMonths[end.month - 1];
    if (start == end) return '$sm ${start.day}, ${start.year}';
    if (start.year != end.year) {
      return '$sm ${start.day}, ${start.year} – $em ${end.day}, ${end.year}';
    }
    if (start.month == end.month) {
      return '$sm ${start.day}–${end.day}, ${start.year}';
    }
    return '$sm ${start.day} – $em ${end.day}, ${start.year}';
  }
}

class _RawDay {
  final DateTime date;
  final String isoDate;
  final String monthKey;
  final int weekday;
  final bool isBusyDay;
  final bool isLockedOverride;
  final int regularIncomeMinor;
  final int whatIfInflowsMinor;
  final int fixedBillsMinor;
  final int loansInstallmentsMinor;
  final int cardBalancesDueMinor;
  final int whatIfOutflowsMinor;
  final int plannedVariableSpendMinor;
  final int startingCashMinor;
  final int endingCashMinor;
  final int fixedOnlyEndingCashMinor;
  final int cumDays;
  final int cumHighDays;
  final int cumLowDays;
  final Map<int, int> cumWeekdayCounts;
  final int cumUnlockedDays;
  final int cumUnlockedHighDays;
  final int cumUnlockedLowDays;
  final Map<int, int> cumUnlockedWeekdayCounts;
  final int cumLockedVarMinor;
  final List<ForecastLineItem> lineItems;

  const _RawDay({
    required this.date,
    required this.isoDate,
    required this.monthKey,
    required this.weekday,
    required this.isBusyDay,
    required this.isLockedOverride,
    required this.regularIncomeMinor,
    required this.whatIfInflowsMinor,
    required this.fixedBillsMinor,
    required this.loansInstallmentsMinor,
    required this.cardBalancesDueMinor,
    required this.whatIfOutflowsMinor,
    required this.plannedVariableSpendMinor,
    required this.startingCashMinor,
    required this.endingCashMinor,
    required this.fixedOnlyEndingCashMinor,
    required this.cumDays,
    required this.cumHighDays,
    required this.cumLowDays,
    required this.cumWeekdayCounts,
    required this.cumUnlockedDays,
    required this.cumUnlockedHighDays,
    required this.cumUnlockedLowDays,
    required this.cumUnlockedWeekdayCounts,
    required this.cumLockedVarMinor,
    required this.lineItems,
  });

  int get totalInflowsMinor => regularIncomeMinor + whatIfInflowsMinor;

  int get fixedOutflowsMinor =>
      fixedBillsMinor +
      loansInstallmentsMinor +
      cardBalancesDueMinor +
      whatIfOutflowsMinor;
}

class _BreakEvenCheckpoint {
  final String key;
  final int fixedOnlyCashMinor;
  final int cumDays;
  final int cumHighDays;
  final int cumLowDays;
  final Map<int, int> cumWeekdayCounts;

  const _BreakEvenCheckpoint({
    required this.key,
    required this.fixedOnlyCashMinor,
    required this.cumDays,
    required this.cumHighDays,
    required this.cumLowDays,
    required this.cumWeekdayCounts,
  });
}
