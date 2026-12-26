// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../models/derived_models.dart';
import '../models/enums.dart';
import '../models/forecast_models.dart';
import '../models/granular_forecast_models.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../models/report_models.dart';
import '../money/money.dart';
import '../utils/schedule_template.dart';
import 'report_calculator.dart';

/// Traffic-light health status for at-a-glance report verdicts.
enum ReportHealthStatus {
  onTrack,
  watchOut,
  overBudget,
}

/// Plain-English summary verdict displayed at the top of Daily, Weekly, and
/// Monthly reports.
class ReportGlanceVerdict {
  final ReportHealthStatus status;
  final String badge;
  final String headline;
  final String detail;

  const ReportGlanceVerdict({
    required this.status,
    required this.badge,
    required this.headline,
    required this.detail,
  });
}

/// One calendar week slice inside a focused month (Monday–Sunday, clipped to
/// the month's first and last day).
class MonthWeekBucket {
  final int weekNumber;
  final DateTime startDate;
  final DateTime endDate;
  final int actualSpendMinor;
  final int projectedSpendMinor;
  final int incomeMinor;
  final bool containsToday;
  final bool isAllFuture;

  const MonthWeekBucket({
    required this.weekNumber,
    required this.startDate,
    required this.endDate,
    required this.actualSpendMinor,
    required this.projectedSpendMinor,
    required this.incomeMinor,
    required this.containsToday,
    required this.isAllFuture,
  });

  int get totalSpendMinor => actualSpendMinor + projectedSpendMinor;
  bool get hasProjection => projectedSpendMinor > 0;
}

/// Pure-Dart helpers that turn [DailyReportData], [WeeklyReportData], and
/// [MonthlyReportData] into plain-English verdicts and daily safe-to-spend
/// guidance.
abstract final class ReportGlance {
  /// Safe-to-spend per remaining day in the current week, or `null` when
  /// Safe-to-spend per remaining day in the current week, or `null` when
  /// viewing a past/future week or when neither income nor daily limit is set.
  static int? safeToSpendPerDayForWeekly(WeeklyReportData report) {
    const maxSafeMinor = 9007199254740991;
    if (report.periodState != ReportPeriodState.current ||
        report.futureDays <= 0) {
      return null;
    }
    if (report.forecastTotalIncomeMinor > 0) {
      final remaining = report.forecastTotalIncomeMinor -
          report.actualTotalSpendMinor -
          report.projectedBillsMinor;
      return (remaining / report.futureDays).floor().clamp(0, maxSafeMinor);
    }
    if (report.dailyLimitMinor > 0) {
      final remaining =
          (report.dailyLimitMinor * 7) - report.actualDiscretionaryMinor;
      return (remaining / report.futureDays).floor().clamp(0, maxSafeMinor);
    }
    return null;
  }

  /// Safe-to-spend per remaining day in the focused current month, or `null`
  /// when viewing a past/future month or when neither income nor limit is set.
  static int? safeToSpendPerDayForMonthly(MonthlyReportData report) {
    const maxSafeMinor = 9007199254740991;
    final fm = report.focusedMonthPoint;
    if (!fm.isCurrentMonth || fm.remainingFutureDays <= 0) {
      return null;
    }
    if (fm.combinedIncomeMinor > 0) {
      final remaining = fm.combinedIncomeMinor -
          fm.actualTotalSpendMinor -
          fm.projectedBillsMinor;
      return (remaining / fm.remainingFutureDays)
          .floor()
          .clamp(0, maxSafeMinor);
    }
    if (report.dailyLimitMinor > 0) {
      final daysInMonth = DateTime(fm.year, fm.month + 1, 0).day;
      final remaining =
          (report.dailyLimitMinor * daysInMonth) - fm.actualDiscretionaryMinor;
      return (remaining / fm.remainingFutureDays)
          .floor()
          .clamp(0, maxSafeMinor);
    }
    return null;
  }

  /// Plain-English verdict for [DailyReportData].
  static ReportGlanceVerdict forDaily(
    DailyReportData report,
    CurrencySpec spec,
  ) {
    String fmt(int minor) => Money(minor, spec.code).format(spec);
    final topCat = report.categories.isNotEmpty ? report.categories.first : null;

    if (report.periodState == ReportPeriodState.future) {
      final hasIncome = report.forecastTotalIncomeMinor > 0;
      return ReportGlanceVerdict(
        status: ReportHealthStatus.onTrack,
        badge: 'Forecast',
        headline:
            'Estimated ${fmt(report.forecastTotalSpendMinor)} planned for this day.',
        detail: hasIncome
            ? 'Expected income of ${fmt(report.forecastTotalIncomeMinor)} leaves ${fmt(report.forecastNetCashflowMinor)} left over.'
            : (report.projectedBillsMinor > 0
                ? 'Includes ${fmt(report.projectedBillsMinor)} in scheduled bills.'
                : 'Based on your ${report.projectionBasis == ReportProjectionBasis.dailyLimit ? 'daily budget' : 'usual daily pace'}.'),
      );
    }

    if (report.isOverDailyLimit) {
      final overBy = -report.dailyBudgetRemainingMinor;
      return ReportGlanceVerdict(
        status: ReportHealthStatus.overBudget,
        badge: 'Over budget',
        headline:
            '${fmt(overBy)} over your ${fmt(report.dailyLimitMinor)} daily budget.',
        detail: topCat != null
            ? 'Biggest driver: ${topCat.name} (${fmt(topCat.amountMinor)}).'
            : 'Everyday spending exceeded your daily budget.',
      );
    }

    if (report.dailyLimitMinor > 0 && report.dailyBudgetUsedFraction >= 0.85) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.watchOut,
        badge: 'Heads up',
        headline:
            'Close to your daily limit — ${fmt(report.dailyBudgetRemainingMinor)} left today.',
        detail: topCat != null
            ? 'Top category so far: ${topCat.name} (${fmt(topCat.amountMinor)}).'
            : 'You have used ${(report.dailyBudgetUsedFraction * 100).round()}% of your daily budget.',
      );
    }

    if (report.forecastTotalSpendMinor == 0 &&
        report.forecastTotalIncomeMinor == 0) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.onTrack,
        badge: 'On track',
        headline: 'No spending logged for this day yet.',
        detail: report.dailyLimitMinor > 0
            ? 'Full ${fmt(report.dailyLimitMinor)} daily budget available.'
            : 'A quiet no-spend day so far.',
      );
    }

    final detailParts = <String>[];
    if (report.dailyLimitMinor > 0) {
      detailParts.add('${fmt(report.dailyBudgetRemainingMinor)} left in daily budget');
    }
    if (report.lens == ReportLedgerLens.cashFlow &&
        report.actualDebtPaymentsMinor > 0) {
      detailParts.add(
        'Includes ${fmt(report.actualDebtPaymentsMinor)} card & loan payment${report.debtPaymentsByAccount.length == 1 ? '' : 's'}',
      );
    } else if (topCat != null) {
      detailParts.add('Top spend: ${topCat.name} (${fmt(topCat.amountMinor)})');
    }
    return ReportGlanceVerdict(
      status: ReportHealthStatus.onTrack,
      badge: 'On track',
      headline: report.periodState == ReportPeriodState.past
          ? 'Finished the day within budget at ${fmt(report.forecastTotalSpendMinor)}.'
          : 'On track today with ${fmt(report.forecastTotalSpendMinor)} spent so far.',
      detail: detailParts.isNotEmpty
          ? '${detailParts.join(' · ')}.'
          : 'Spending is well within your daily average.',
    );
  }

  /// Plain-English verdict for [WeeklyReportData].
  static ReportGlanceVerdict forWeekly(
    WeeklyReportData report,
    CurrencySpec spec,
  ) {
    String fmt(int minor) => Money(minor, spec.code).format(spec);
    final topCat = report.categories.isNotEmpty ? report.categories.first : null;
    final wowPct = report.displayWowDeltaPercent;
    final safePerDay = safeToSpendPerDayForWeekly(report);
    final hasIncome = report.forecastTotalIncomeMinor > 0;
    final net = report.forecastNetCashflowMinor;

    if (hasIncome && net < 0) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.overBudget,
        badge: 'Over budget',
        headline:
            '${fmt(-net)} more is going out than coming in this week.',
        detail: topCat != null
            ? 'Biggest driver: ${topCat.name} (${fmt(topCat.amountMinor)}).'
            : 'Spending and bills exceed this week’s income.',
      );
    }

    final highWow = wowPct != null && wowPct > 15.0;
    final moreOverDays =
        report.elapsedDays > 0 && report.daysOverLimit > report.daysOnTrack;
    if (highWow || moreOverDays) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.watchOut,
        badge: 'Heads up',
        headline: highWow
            ? 'Spending is ${wowPct.round()}% higher than last week (${fmt(report.wowDeltaMinor.abs())} more).'
            : '${report.daysOverLimit} of ${report.elapsedDays} days went over your daily budget.',
        detail: safePerDay != null
            ? 'Safe to spend ${fmt(safePerDay)}/day for the rest of the week.'
            : (topCat != null
                ? 'Mostly driven by ${topCat.name} (${fmt(topCat.amountMinor)}).'
                : 'Keep an eye on everyday spending for the rest of the week.'),
      );
    }

    final headline = hasIncome
        ? 'On track — ${fmt(net)} expected left over this week.'
        : (report.periodState == ReportPeriodState.past
            ? 'Finished the week at ${fmt(report.forecastTotalSpendMinor)} spent.'
            : 'On track for ${fmt(report.forecastTotalSpendMinor)} this week.');
    final detail = safePerDay != null
        ? 'Safe to spend ${fmt(safePerDay)}/day for the remaining ${report.futureDays} day${report.futureDays == 1 ? '' : 's'}.'
        : (report.lens == ReportLedgerLens.cashFlow &&
                report.actualDebtPaymentsMinor > 0
            ? 'Includes ${fmt(report.actualDebtPaymentsMinor)} in card & loan payments.'
            : (topCat != null
                ? 'Top category: ${topCat.name} (${fmt(topCat.amountMinor)}).'
                : 'Spending is steady compared to your daily average.'));

    return ReportGlanceVerdict(
      status: ReportHealthStatus.onTrack,
      badge: 'On track',
      headline: headline,
      detail: detail,
    );
  }

  /// Plain-English verdict for [MonthlyReportData].
  static ReportGlanceVerdict forMonthly(
    MonthlyReportData report,
    CurrencySpec spec,
  ) {
    String fmt(int minor) => Money(minor, spec.code).format(spec);
    final topCat = report.categories.isNotEmpty ? report.categories.first : null;
    final deltaPct = report.displayDeltaPercent;
    final safePerDay = safeToSpendPerDayForMonthly(report);
    final hasIncome = report.windowForecastIncomeMinor > 0;
    final net = report.windowForecastNetMinor;

    if (hasIncome && net < 0) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.overBudget,
        badge: 'Over budget',
        headline:
            '${fmt(-net)} more is going out than coming in across this ${report.windowMonths}M window.',
        detail: topCat != null
            ? 'Biggest driver: ${topCat.name} (${fmt(topCat.amountMinor)}).'
            : 'Outflows exceed income across the selected months.',
      );
    }

    if (deltaPct != null && deltaPct > 15.0) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.watchOut,
        badge: 'Heads up',
        headline:
            'Spending is ${deltaPct.round()}% higher than the prior ${report.windowMonths} months.',
        detail: safePerDay != null
            ? 'Safe to spend ${fmt(safePerDay)}/day for the rest of this month.'
            : (topCat != null
                ? 'Top category: ${topCat.name} (${fmt(topCat.amountMinor)}).'
                : 'Your spending pace is above your previous window.'),
      );
    }

    final headline = hasIncome
        ? 'On track — ${fmt(net)} left over across this ${report.windowMonths}M window.'
        : 'Averaging ${fmt(report.activeMonthlyAverageSpendMinor)}/month across ${report.activeMonthCount} active month${report.activeMonthCount == 1 ? '' : 's'}.';
    final detail = safePerDay != null
        ? 'Safe to spend ${fmt(safePerDay)}/day for the rest of this month.'
        : (topCat != null
            ? 'Top category: ${topCat.name} (${fmt(topCat.amountMinor)}).'
            : 'Cashflow and spending pace look healthy.');

    return ReportGlanceVerdict(
      status: ReportHealthStatus.onTrack,
      badge: 'On track',
      headline: headline,
      detail: detail,
    );
  }

  /// Groups `report.focusedMonthDays` into week buckets starting on
  /// [weekStartDay] (ISO weekday `1..7`, default `DateTime.monday`), clipped to
  /// the focused month's boundaries.
  static List<MonthWeekBucket> groupFocusedMonthByWeek(
    MonthlyReportData report, {
    int weekStartDay = DateTime.monday,
  }) {
    final days = report.focusedMonthDays;
    if (days.isEmpty) return const [];
    final safeStart = weekStartDay.clamp(DateTime.monday, DateTime.sunday);

    final buckets = <MonthWeekBucket>[];
    var currentGroup = <ReportDayPoint>[];

    void flushGroup() {
      if (currentGroup.isEmpty) return;
      var actual = 0;
      var projected = 0;
      var income = 0;
      var containsToday = false;
      var allFuture = true;
      for (final d in currentGroup) {
        actual += d.actualSpendFor(report.spendMode);
        projected += d.projectedSpendFor(report.spendMode);
        income += d.actualIncomeMinor + d.projectedIncomeMinor;
        if (d.isToday) containsToday = true;
        if (!d.isFuture) allFuture = false;
      }
      buckets.add(
        MonthWeekBucket(
          weekNumber: buckets.length + 1,
          startDate: currentGroup.first.date,
          endDate: currentGroup.last.date,
          actualSpendMinor: actual,
          projectedSpendMinor: projected,
          incomeMinor: income,
          containsToday: containsToday,
          isAllFuture: allFuture,
        ),
      );
      currentGroup = <ReportDayPoint>[];
    }

    for (final day in days) {
      if (currentGroup.isNotEmpty && day.date.weekday == safeStart) {
        flushGroup();
      }
      currentGroup.add(day);
    }
    flushGroup();

    return List.unmodifiable(buckets);
  }

  /// Builds a month-by-month dues series (Fixed Bills vs. Installments, and
  /// optionally Credit Card payments when [overrideScheduledItems] includes
  /// them) from [report.months].
  static List<MonthlyDuesPoint> buildMonthlyDuesSeries(
    MonthlyReportData report, {
    List<ProjectedScheduleItem>? overrideScheduledItems,
  }) {
    final sourceItems = overrideScheduledItems ?? report.windowScheduledItems;
    final byYm = <String, List<ProjectedScheduleItem>>{};
    for (final item in sourceItems) {
      if (item.isSkipped) continue;
      final isDueItem = item.isOutflow || item.kind == ScheduleKind.cardPayment;
      if (!isDueItem) continue;
      if (item.date.length < 7) continue;
      final ym = item.date.substring(0, 7);
      (byYm[ym] ??= <ProjectedScheduleItem>[]).add(item);
    }

    final points = <MonthlyDuesPoint>[];
    for (final m in report.months) {
      final ym = '${m.year}-${m.month.toString().padLeft(2, '0')}';
      final items = List<ProjectedScheduleItem>.unmodifiable(
        byYm[ym] ?? const <ProjectedScheduleItem>[],
      );
      var bills = 0;
      var installments = 0;
      var cardPayments = 0;
      for (final item in items) {
        if (item.kind == ScheduleKind.installment) {
          installments += item.amountMinor;
        } else if (item.kind == ScheduleKind.cardPayment) {
          cardPayments += item.amountMinor;
        } else {
          bills += item.amountMinor;
        }
      }
      points.add(
        MonthlyDuesPoint(
          year: m.year,
          month: m.month,
          billsMinor: bills,
          installmentsMinor: installments,
          cardPaymentsMinor: cardPayments,
          items: items,
          isCurrentMonth: m.isCurrentMonth,
          isFutureMonth: m.isFutureMonth,
        ),
      );
    }
    return List.unmodifiable(points);
  }

  /// Computes a plain-English daily limit recommendation from current cash/bank
  /// balances, expected income, and upcoming dues.
  static DailyLimitPlan buildDailyLimitPlan({
    required String periodLabel,
    required int remainingDays,
    required int liquidCashMinor,
    required int upcomingIncomeMinor,
    required int upcomingDuesMinor,
    required int currentDailyLimitMinor,
    required int dailyAvgSpendMinor,
    required CurrencySpec spec,
  }) {
    final safeDays = remainingDays < 1 ? 1 : remainingDays;
    final available =
        liquidCashMinor + upcomingIncomeMinor - upcomingDuesMinor;
    final safeDaily = available > 0 ? (available / safeDays).floor() : 0;

    String fmt(int minor) => Money(minor, spec.code).format(spec);

    final ReportHealthStatus status;
    final String headline;
    if (available <= 0) {
      status = ReportHealthStatus.overBudget;
      headline =
          'Upcoming dues exceed your available money by ${fmt(-available)}.';
    } else if (currentDailyLimitMinor > safeDaily) {
      status = ReportHealthStatus.watchOut;
      headline = 'Lower your daily limit to ${fmt(safeDaily)}/day to stay covered.';
    } else if (dailyAvgSpendMinor > safeDaily) {
      status = ReportHealthStatus.watchOut;
      headline =
          'Your limit fits, but your daily avg (${fmt(dailyAvgSpendMinor)}) is above ${fmt(safeDaily)}/day.';
    } else {
      status = ReportHealthStatus.onTrack;
      headline =
          'Your ${fmt(currentDailyLimitMinor)}/day limit fits comfortably.';
    }

    return DailyLimitPlan(
      periodLabel: periodLabel,
      remainingDays: safeDays,
      liquidCashMinor: liquidCashMinor,
      upcomingIncomeMinor: upcomingIncomeMinor,
      upcomingDuesMinor: upcomingDuesMinor,
      availableForEverydayMinor: available,
      currentDailyLimitMinor: currentDailyLimitMinor,
      dailyAvgSpendMinor: dailyAvgSpendMinor,
      safeDailyLimitMinor: safeDaily,
      status: status,
      headline: headline,
    );
  }

  static const List<String> _shortMonthLabels = [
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

  /// Shared Monthly Trends Daily Limit Planner builder used by both Compact and
  /// Wide views, handling both future focused months and the rest of the
  /// current month.
  static ({DailyLimitPlan plan, int owesMeMinor, int liquidCashMinor})
      buildMonthlyLimitPlan({
    required MonthlyReportData report,
    required DateTime today,
    required List<AccountBalance> balances,
    List<AccountGroup> accountGroups = const [],
    required List<PersonBalance> peopleBalances,
    required bool includeOwesMe,
    required int currentDailyLimitMinor,
    required CurrencySpec spec,
  }) {
    final upperCcy = spec.code.toUpperCase();
    final groupById = {for (final g in accountGroups) g.uuid: g};
    final liquidCashMinor = balances
        .where(
          (b) =>
              isLiquidMoneyAccount(b.account, groupById) &&
              b.account.currencyCode.toUpperCase() == upperCcy,
        )
        .fold<int>(0, (s, b) => s + b.balanceMinor);

    final owesMeMinor = peopleBalances
        .where(
          (b) =>
              b.receivableMinor > 0 &&
              b.currencyCode.toUpperCase() == upperCcy,
        )
        .fold<int>(0, (s, b) => s + b.receivableMinor);

    final effectiveCashMinor =
        liquidCashMinor + (includeOwesMe ? owesMeMinor : 0);

    final DailyLimitPlan plan;
    if (report.focusedMonthPoint.isFutureMonth) {
      final focusLabel =
          '${_shortMonthLabels[report.focusedMonth.month - 1]} ${report.focusedMonth.year}';
      plan = buildDailyLimitPlan(
        periodLabel: focusLabel,
        remainingDays: report.focusedMonthDays.length,
        liquidCashMinor: effectiveCashMinor,
        upcomingIncomeMinor: report.focusedMonthPoint.projectedIncomeMinor,
        upcomingDuesMinor: report.focusedMonthPoint.projectedBillsMinor,
        currentDailyLimitMinor: currentDailyLimitMinor,
        dailyAvgSpendMinor: report.historicalDailyAvgMinor,
        spec: spec,
      );
    } else {
      final todayIso = formatIsoDate(today);
      final endOfCurrMonth = ReportCalculator.endOfMonth(today.year, today.month);
      final endOfCurrMonthIso = formatIsoDate(endOfCurrMonth);
      final remainingDays = (endOfCurrMonth.day - today.day + 1).clamp(1, 31);
      var upcomingInc = 0;
      var upcomingDues = 0;
      for (final item in report.windowScheduledItems) {
        if (!item.isPending) continue;
        if (item.date.compareTo(todayIso) < 0 ||
            item.date.compareTo(endOfCurrMonthIso) > 0) {
          continue;
        }
        if (item.isInflow) {
          upcomingInc += item.amountMinor;
        } else if (item.isOutflow) {
          upcomingDues += item.amountMinor;
        }
      }
      plan = buildDailyLimitPlan(
        periodLabel: 'Rest of ${_shortMonthLabels[today.month - 1]}',
        remainingDays: remainingDays,
        liquidCashMinor: effectiveCashMinor,
        upcomingIncomeMinor: upcomingInc,
        upcomingDuesMinor: upcomingDues,
        currentDailyLimitMinor: currentDailyLimitMinor,
        dailyAvgSpendMinor: report.historicalDailyAvgMinor,
        spec: spec,
      );
    }

    return (
      plan: plan,
      owesMeMinor: owesMeMinor,
      liquidCashMinor: liquidCashMinor,
    );
  }

  /// Groups projected outgoing dues per month into **15th cutoff** (days 1–15)
  /// and **Month-End cutoff** (days 16–end of month) across [monthCount] months
  /// starting from `(startYear, startMonth)`.
  static List<CutoffDuesMonthPoint> buildCutoffDuesSeries({
    required int startYear,
    required int startMonth,
    int monthCount = 6,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    required List<ScheduleCadence> cadences,
    required String currencyCode,
    bool includeCardPayments = true,
  }) {
    if (monthCount <= 0) return const [];
    final startDate = DateTime(startYear, startMonth, 1);
    final lastMonthEnd = DateTime(startYear, startMonth + monthCount, 0);
    final rangeStart = formatIsoDate(startDate);
    final rangeEnd = formatIsoDate(lastMonthEnd);

    final projected = ReportCalculator.projectScheduledItemsInRange(
      range: DateRange(startDate: rangeStart, endDate: rangeEnd),
      schedules: schedules,
      occurrences: occurrences,
      cadences: cadences,
      currencyCode: currencyCode,
      includeCardPayments: includeCardPayments,
    );

    final buckets = <(int, int),
        ({
          int firstMinor,
          int secondMinor,
          int firstCount,
          int secondCount,
          int firstPaid,
          int secondPaid,
        })>{};

    for (final item in projected) {
      if (item.isSkipped || item.kind == ScheduleKind.income) continue;
      final dt = parseIsoDate(item.date);
      if (dt == null) continue;
      final key = (dt.year, dt.month);
      final prev = buckets[key] ??
          (
            firstMinor: 0,
            secondMinor: 0,
            firstCount: 0,
            secondCount: 0,
            firstPaid: 0,
            secondPaid: 0,
          );
      if (dt.day <= 15) {
        buckets[key] = (
          firstMinor: prev.firstMinor + item.amountMinor,
          secondMinor: prev.secondMinor,
          firstCount: prev.firstCount + 1,
          secondCount: prev.secondCount,
          firstPaid: prev.firstPaid + (item.isPaid ? item.amountMinor : 0),
          secondPaid: prev.secondPaid,
        );
      } else {
        buckets[key] = (
          firstMinor: prev.firstMinor,
          secondMinor: prev.secondMinor + item.amountMinor,
          firstCount: prev.firstCount,
          secondCount: prev.secondCount + 1,
          firstPaid: prev.firstPaid,
          secondPaid: prev.secondPaid + (item.isPaid ? item.amountMinor : 0),
        );
      }
    }

    final result = <CutoffDuesMonthPoint>[];
    for (var i = 0; i < monthCount; i++) {
      final mDate = DateTime(startYear, startMonth + i, 1);
      final b = buckets[(mDate.year, mDate.month)];
      result.add(
        CutoffDuesMonthPoint(
          year: mDate.year,
          month: mDate.month,
          firstHalfMinor: b?.firstMinor ?? 0,
          secondHalfMinor: b?.secondMinor ?? 0,
          firstHalfCount: b?.firstCount ?? 0,
          secondHalfCount: b?.secondCount ?? 0,
          firstHalfPaidMinor: b?.firstPaid ?? 0,
          secondHalfPaidMinor: b?.secondPaid ?? 0,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  /// Plain-English traffic-light verdict summarizing a multi-month cash flow
  /// forecast for [ForecastVerdictBanner].
  static ReportGlanceVerdict forForecast(
    ForecastResult result,
    ProjectionScenario scenario,
  ) {
    String fmt(int minor) =>
        Money(minor, result.currencySpec.code).format(result.currencySpec);

    if (result.buckets.isEmpty) {
      return const ReportGlanceVerdict(
        status: ReportHealthStatus.onTrack,
        badge: 'Forecast',
        headline: 'Add accounts or bills to see your balance outlook.',
        detail: 'Your projected monthly balance will appear here.',
      );
    }

    final trough = result.troughBucket;
    final endBucket = result.buckets.last;
    final be = result.breakEven;
    final months = result.buckets.length;
    final zero = fmt(0);

    if (!be.isFeasible) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.overBudget,
        badge: 'Shortfall ahead',
        headline:
            'Your bills and loans exceed your expected cash in ${trough.label}.',
        detail:
            'Balance drops to ${fmt(trough.endingCashMinor)} even before everyday spending. Review upcoming bills or check your starting numbers.',
      );
    }

    if (trough.endingCashMinor < 0) {
      final capDetail = be.isWeekdaySplitHighCap
          ? 'Keeping busy days under ${fmt(be.dailyCapMinor)}/day (with quiet days at ${fmt(be.lowDayCapMinor ?? 0)}/day) keeps you above $zero.'
          : be.isDayByDayScaled
              ? 'Scaling your day-by-day plan to avg ${fmt(be.dailyCapMinor)}/day (${fmt(be.scaledWeeklyTotalMinor)}/wk) keeps your balance above $zero.'
              : 'Keeping everyday spending under ${fmt(be.dailyCapMinor)}/day keeps your balance above $zero.';
      return ReportGlanceVerdict(
        status: ReportHealthStatus.overBudget,
        badge: 'Balance runs short',
        headline:
            'Your balance dips to ${fmt(trough.endingCashMinor)} in ${trough.label} at this pace.',
        detail: capDetail,
      );
    }

    final isTightBuffer = trough.endingCashMinor == 0 ||
        (trough.totalExpensesMinor > 0 &&
            trough.endingCashMinor < trough.totalExpensesMinor * 0.25) ||
        (result.openingCashMinor > 0 &&
            result.horizonEndingCashMinor < result.openingCashMinor * 0.75);

    final capSuffix = be.isWeekdaySplitHighCap
        ? ' on busy days'
        : be.isDayByDayScaled
            ? ' avg (${fmt(be.scaledWeeklyTotalMinor)}/wk)'
            : '';

    if (isTightBuffer) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.watchOut,
        badge: 'Tight month ahead',
        headline:
            'You stay above $zero, but cash gets tight in ${trough.label} (${fmt(trough.endingCashMinor)}).',
        detail:
            'Projected balance by ${endBucket.label}: ${fmt(result.horizonEndingCashMinor)}. Safe daily limit: ${fmt(be.dailyCapMinor)}/day$capSuffix.',
      );
    }

    return ReportGlanceVerdict(
      status: ReportHealthStatus.onTrack,
      badge: 'On track',
      headline:
          'You stay above $zero for the next $months months, ending at ${fmt(result.horizonEndingCashMinor)}.',
      detail:
          'Lowest point is ${fmt(trough.endingCashMinor)} in ${trough.label}. You can spend up to ${fmt(be.dailyCapMinor)}/day$capSuffix without running short.',
    );
  }

  /// Plain-English verdict for the Weekly & Daily Cash Forecast report,
  /// highlighting hidden mid-month dips and exact daily/weekly limit
  /// adjustments vs. the monthly Cash Forecast safe limit.
  static ReportGlanceVerdict forGranularForecast(
    GranularForecastResult result,
  ) {
    final spec = result.currencySpec;
    String fmt(int minor) => Money(minor, spec.code).format(spec);
    String fmtSigned(int minor) {
      final sign = minor > 0 ? '+' : (minor < 0 ? '-' : '');
      return '$sign${fmt(minor.abs())}';
    }

    if (result.days.isEmpty || result.lowestDay == null) {
      return const ReportGlanceVerdict(
        status: ReportHealthStatus.onTrack,
        badge: 'Weekly & Daily',
        headline: 'Add accounts or bills to see your weekly & daily outlook.',
        detail: 'Your day-by-day and week-by-week cash flow will appear here.',
      );
    }

    final adj = result.limitAdjustment;
    final lowestDay = result.lowestDay!;
    final zero = fmt(0);

    if (!adj.hasFeasibleUniformDailyCap) {
      final dateLabel = adj.lowestFixedOnlyIsoDate ?? lowestDay.isoDate;
      return ReportGlanceVerdict(
        status: ReportHealthStatus.overBudget,
        badge: 'Mid-month shortfall',
        headline:
            'Bills exceed cash by ${fmt(-adj.lowestFixedOnlyCashMinor)} on $dateLabel even at $zero/day.',
        detail:
            'Adjusting daily spending alone cannot cover bills before payday. Add extra cash/income or move due dates.',
      );
    }

    if (adj.needsUniformFallback) {
      final fallback = adj.dailyUniformFallbackCapMinor ?? 0;
      final deltaDay = adj.dailyDeltaVsMonthlySafeMinor;
      final deltaWk = adj.weeklyDeltaVsMonthlySafeMinor;
      final bnDate = adj.dailyBottleneckIsoDate ?? lowestDay.isoDate;
      return ReportGlanceVerdict(
        status: ReportHealthStatus.overBudget,
        badge: 'Lower all days',
        headline:
            'Quiet-day budget alone dips below $zero on $bnDate — cap all days at ${fmt(fallback)}/day (${fmt(fallback * 7)}/wk).',
        detail:
            'That is ${fmtSigned(deltaDay)}/day (${fmtSigned(deltaWk)}/wk) vs. your monthly safe limit so every day stays above $zero.',
      );
    }

    if (result.hasNegativeDay || adj.monthlySafeHasHiddenMidMonthDip) {
      final deltaDay = adj.dailyDeltaVsMonthlySafeMinor;
      final deltaWk = adj.weeklyDeltaVsMonthlySafeMinor;
      final bnDate = adj.dailyBottleneckIsoDate ?? lowestDay.isoDate;
      final capKind = adj.dailySafe.isWeekdaySplitHighCap
          ? 'busy days'
          : 'everyday spending';
      final dipText = result.hasNegativeDay
          ? 'Balance dips to ${fmt(lowestDay.endingCashMinor)} on ${lowestDay.isoDate} (${result.negativeWeekCount} ${result.negativeWeekCount == 1 ? 'week' : 'weeks'} affected).'
          : 'Monthly safe limit still dips to ${fmt(adj.monthlySafeLowestDailyCashMinor)} on ${adj.monthlySafeLowestIsoDate ?? bnDate}.';

      final vsMonthly = deltaDay < 0
          ? 'Trim ${fmt(-deltaDay)}/day (${fmt(-deltaWk)}/wk) below the monthly safe cap → ${fmt(adj.recommendedDailyCapMinor)}/day on $capKind.'
          : 'Keep $capKind under ${fmt(adj.recommendedDailyCapMinor)}/day (${fmt(adj.recommendedWeeklySpendMinor)}/wk) to stay above $zero on $bnDate.';

      return ReportGlanceVerdict(
        status: result.hasNegativeDay
            ? ReportHealthStatus.overBudget
            : ReportHealthStatus.watchOut,
        badge: result.hasNegativeDay ? 'Mid-month dip' : 'Hidden dip alert',
        headline: dipText,
        detail: vsMonthly,
      );
    }

    final isTight = lowestDay.endingCashMinor == 0 ||
        (result.openingCashMinor > 0 &&
            lowestDay.endingCashMinor < result.openingCashMinor * 0.15);
    final capSuffix = adj.dailySafe.isWeekdaySplitHighCap ? ' on busy days' : '';

    if (isTight) {
      return ReportGlanceVerdict(
        status: ReportHealthStatus.watchOut,
        badge: 'Tight day ahead',
        headline:
            'Every day stays above $zero, with a low of ${fmt(lowestDay.endingCashMinor)} on ${lowestDay.isoDate}.',
        detail:
            'True daily-safe limit: ${fmt(adj.recommendedDailyCapMinor)}/day$capSuffix (${fmt(adj.recommendedWeeklySpendMinor)}/wk).',
      );
    }

    return ReportGlanceVerdict(
      status: ReportHealthStatus.onTrack,
      badge: 'Safe every day',
      headline:
          'You stay above $zero every single day, lowest at ${fmt(lowestDay.endingCashMinor)} on ${lowestDay.isoDate}.',
      detail:
          'Safe up to ${fmt(adj.recommendedDailyCapMinor)}/day$capSuffix (${fmt(adj.recommendedWeeklySpendMinor)}/wk) across all ${result.weeks.length} weeks.',
    );
  }
}

/// Monthly dues summary separating Fixed Bills from Installments.
class MonthlyDuesPoint {
  final int year;
  final int month;
  final int billsMinor;
  final int installmentsMinor;
  final int cardPaymentsMinor;
  final List<ProjectedScheduleItem> items;
  final bool isCurrentMonth;
  final bool isFutureMonth;

  const MonthlyDuesPoint({
    required this.year,
    required this.month,
    required this.billsMinor,
    required this.installmentsMinor,
    this.cardPaymentsMinor = 0,
    required this.items,
    this.isCurrentMonth = false,
    this.isFutureMonth = false,
  });

  int get totalDuesMinor =>
      billsMinor + installmentsMinor + cardPaymentsMinor;
}

/// Plain-English Daily Limit Planner summary connecting balances, dues, and
/// everyday spending capacity.
class DailyLimitPlan {
  final String periodLabel;
  final int remainingDays;
  final int liquidCashMinor;
  final int upcomingIncomeMinor;
  final int upcomingDuesMinor;
  final int availableForEverydayMinor;
  final int currentDailyLimitMinor;
  final int dailyAvgSpendMinor;
  final int safeDailyLimitMinor;
  final ReportHealthStatus status;
  final String headline;

  const DailyLimitPlan({
    required this.periodLabel,
    required this.remainingDays,
    required this.liquidCashMinor,
    required this.upcomingIncomeMinor,
    required this.upcomingDuesMinor,
    required this.availableForEverydayMinor,
    required this.currentDailyLimitMinor,
    required this.dailyAvgSpendMinor,
    required this.safeDailyLimitMinor,
    required this.status,
    required this.headline,
  });
}

/// Monthly dues split by semi-monthly cutoff: 15th (days 1–15) vs Month-End (days 16–end).
class CutoffDuesMonthPoint {
  final int year;
  final int month;
  final int firstHalfMinor;
  final int secondHalfMinor;
  final int firstHalfCount;
  final int secondHalfCount;
  final int firstHalfPaidMinor;
  final int secondHalfPaidMinor;

  const CutoffDuesMonthPoint({
    required this.year,
    required this.month,
    required this.firstHalfMinor,
    required this.secondHalfMinor,
    this.firstHalfCount = 0,
    this.secondHalfCount = 0,
    this.firstHalfPaidMinor = 0,
    this.secondHalfPaidMinor = 0,
  });

  int get totalMinor => firstHalfMinor + secondHalfMinor;
  int get totalCount => firstHalfCount + secondHalfCount;
  int get firstHalfUnpaidMinor =>
      (firstHalfMinor - firstHalfPaidMinor).clamp(0, firstHalfMinor);
  int get secondHalfUnpaidMinor =>
      (secondHalfMinor - secondHalfPaidMinor).clamp(0, secondHalfMinor);
}
