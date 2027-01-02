// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/wide_helpers.dart';
import 'wide_report_shared_widgets.dart';

/// Computed data bundle returned by [watchWideWeeklyReport] for building
/// custom Wide Weekly Report layouts.
class WideWeeklyReportBundle {
  final WeeklyReportData report;
  final CurrencySpec spec;
  final AppPreferences prefs;
  final BillsVsDailyData billsVsDaily;
  final ReportGlanceVerdict verdict;
  final String rangeLabel;
  final bool isThisWeek;
  final Map<String, DailyBudgetDay> dailyBudgetDays;

  const WideWeeklyReportBundle({
    required this.report,
    required this.spec,
    required this.prefs,
    required this.billsVsDaily,
    required this.verdict,
    required this.rangeLabel,
    required this.isThisWeek,
    this.dailyBudgetDays = const {},
  });
}

String _formatWeekRange(DateTime start, DateTime end) {
  final sm = wideShortMonths[start.month - 1];
  final em = wideShortMonths[end.month - 1];
  if (start.year != end.year) {
    return '$sm ${start.day}, ${start.year} – $em ${end.day}, ${end.year}';
  }
  if (start.month == end.month) {
    return '$sm ${start.day} – ${end.day}, ${end.year}';
  }
  return '$sm ${start.day} – $em ${end.day}, ${end.year}';
}

/// Watches all providers required for a Weekly Report and returns a
/// ready-to-use [WideWeeklyReportBundle].
WideWeeklyReportBundle watchWideWeeklyReport(
  WidgetRef ref, {
  required DateTime anchorDate,
  ReportSpendMode spendMode = ReportSpendMode.discretionary,
  ReportLedgerLens? lens,
  ReportProjectionBasis projectionBasis =
      ReportProjectionBasis.historicalDailyAvg,
}) {
  ref.watch(currentLocalDateProvider);
  final today = ReportCalculator.dateOnly(DateTime.now());
  final prefs =
      ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
  final weekStartDay = prefs.weekStartDay;
  final weekStart = ReportCalculator.startOfWeek(
    ReportCalculator.dateOnly(anchorDate),
    weekStartDay: weekStartDay,
  );
  final currentWeekStart = ReportCalculator.startOfWeek(
    today,
    weekStartDay: weekStartDay,
  );
  final isThisWeek = weekStart == currentWeekStart;

  final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
  final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
  final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
  final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
  final schedules = ref.watch(allSchedulesProvider).asData?.value ?? const [];
  final occurrences =
      ref.watch(allScheduleOccurrencesProvider).asData?.value ?? const [];
  final cadences =
      ref.watch(scheduleCadencesProvider).asData?.value ?? const [];

  final prevWeekStart = weekStart.subtract(const Duration(days: 7));
  final weekEnd = weekStart.add(const Duration(days: 6));
  final rollups = ref
          .watch(
            dailyRollupsProvider(
              DateRange(
                startDate: formatIsoDate(prevWeekStart),
                endDate: formatIsoDate(weekEnd),
              ),
            ),
          )
          .asData
          ?.value ??
      const <DailyRollupBucket>[];
  final baselineRollups = ref
          .watch(
            dailyRollupsProvider(
              DateRange(
                startDate: formatIsoDate(
                  today.subtract(const Duration(days: 29)),
                ),
                endDate: formatIsoDate(today),
              ),
            ),
          )
          .asData
          ?.value ??
      const <DailyRollupBucket>[];

  final dailyBudgetDays = ref
          .watch(
            dailyBudgetMapProvider(
              DateRange(
                startDate: formatIsoDate(prevWeekStart),
                endDate: formatIsoDate(weekEnd),
              ),
            ),
          )
          .asData
          ?.value ??
      const <String, DailyBudgetDay>{};

  final report = ReportCalculator.buildWeeklyReport(
    weekStart: weekStart,
    today: today,
    currencyCode: spec.code,
    dailyLimitMinor: prefs.dailySpendLimitMinor,
    dailyLimitHistory: prefs.dailyLimitHistory,
    weekdayBudgetCapsMinor: prefs.weekdayBudgetCapsMinor,
    approvedDailyLimitsByDate: prefs.approvedDailyLimitsByDate,
    dailyBudgetDays: dailyBudgetDays,
    rollups: rollups,
    baselineRollups: baselineRollups,
    accounts: accounts,
    accountGroups:
        ref.watch(accountGroupsProvider).asData?.value ?? const [],
    merchants: merchants,
    schedules: schedules,
    occurrences: occurrences,
    cadences: cadences,
    spendMode: spendMode,
    lens: lens ??
        (prefs.defaultReportLens == ReportLedgerLens.creditCard
            ? ReportLedgerLens.cashFlow
            : prefs.defaultReportLens),
    projectionBasis: projectionBasis,
    weekStartDay: weekStartDay,
  );

  final billsVsDaily = wideBuildBillsVsDaily(
    actualBillsMinor: report.actualBillsMinor,
    billsMinor: report.actualBillsMinor + report.projectedBillsMinor,
    dailyMinor: report.actualDiscretionaryMinor +
        report.projectedDiscretionaryMinor,
    scheduledItems: report.scheduledItems,
    todayIso: formatIsoDate(today),
  );

  return WideWeeklyReportBundle(
    report: report,
    spec: spec,
    prefs: prefs,
    billsVsDaily: billsVsDaily,
    verdict: ReportGlance.forWeekly(report, spec),
    rangeLabel: _formatWeekRange(report.weekStart, report.weekEnd),
    isThisWeek: isThisWeek,
    dailyBudgetDays: dailyBudgetDays,
  );
}

/// Plug-and-play 3-card KPI row for Weekly Reports (Spending, Money In, Left Over).
class WideWeeklyKpiRow extends StatelessWidget {
  final WeeklyReportData report;
  final CurrencySpec spec;

  const WideWeeklyKpiRow({
    super.key,
    required this.report,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: WideReportKpiCard(
            label: report.periodState == ReportPeriodState.past
                ? 'Weekly Spending'
                : 'Projected Weekly Total',
            value: wideFormatMinor(report.forecastTotalSpendMinor, spec),
            sub: report.periodState == ReportPeriodState.current
                ? '${wideFormatMinor(report.actualHeadlineSpendMinor, spec)} actual + ${wideFormatMinor(report.projectedHeadlineSpendMinor, spec)} est.'
                : (report.displayWowDeltaPercent != null
                    ? '${report.wowDeltaMinor > 0 ? '+' : ''}${report.displayWowDeltaPercent!.round()}% vs last week'
                    : 'Daily rate ${wideFormatMinor(report.projectionDailyRateMinor, spec)}'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: WideReportKpiCard(
            label: 'Money In (incl. scheduled)',
            value: wideFormatMinor(report.forecastTotalIncomeMinor, spec),
            valueColor: const Color(0xFF10B981),
            sub:
                'Actual ${wideFormatMinor(report.actualIncomeMinor, spec)} · Est. ${wideFormatMinor(report.projectedIncomeMinor, spec)}',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: WideReportKpiCard(
            label: 'Left Over',
            value: wideFormatMinor(
              report.forecastNetCashflowMinor,
              spec,
              showSign: true,
            ),
            valueColor: report.forecastNetCashflowMinor >= 0
                ? const Color(0xFF10B981)
                : theme.colorScheme.error,
            sub: () {
              final safe = ReportGlance.safeToSpendPerDayForWeekly(report);
              if (safe != null) {
                return 'Safe/day: ${wideFormatMinor(safe, spec)}';
              }
              return report.elapsedDays > 0
                  ? '${report.daysOnTrack}/${report.elapsedDays} days on track · ${report.noSpendDays} no-spend'
                  : 'Forecast week';
            }(),
          ),
        ),
      ],
    );
  }
}

/// Plug-and-play Daily Spending & Forecast bar chart card for a week.
class WideWeeklyDailyBarChartCard extends StatelessWidget {
  final WeeklyReportData report;
  final CurrencySpec spec;
  final int dailyLimitMinor;
  final ReportSpendMode spendMode;
  final ReportProjectionBasis projectionBasis;
  final double chartHeight;

  const WideWeeklyDailyBarChartCard({
    super.key,
    required this.report,
    required this.spec,
    required this.dailyLimitMinor,
    required this.spendMode,
    required this.projectionBasis,
    this.chartHeight = 164,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HyperSectionLabel('DAILY SPENDING & FORECAST'),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: ForecastDailyBarChart(
            days: report.days,
            spendMode: spendMode,
            currency: spec,
            dailyLimitMinor: dailyLimitMinor,
            averageMinor: report.actualDailyAverageMinor,
            projectionLabel: projectionBasis == ReportProjectionBasis.dailyLimit
                ? 'Daily Limit'
                : 'Avg Spend',
            height: chartHeight,
          ),
        ),
      ],
    );
  }
}

/// Plug-and-play Weekly Budget Pace cumulative line chart card.
class WideWeeklyBudgetPaceCard extends StatelessWidget {
  final WeeklyReportData report;
  final CurrencySpec spec;
  final int dailyLimitMinor;
  final ReportSpendMode spendMode;
  final ReportProjectionBasis projectionBasis;
  final double chartHeight;

  const WideWeeklyBudgetPaceCard({
    super.key,
    required this.report,
    required this.spec,
    required this.dailyLimitMinor,
    required this.spendMode,
    required this.projectionBasis,
    this.chartHeight = 164,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HyperSectionLabel('WEEKLY BUDGET PACE'),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: CumulativePaceLineChart(
            days: report.days,
            spendMode: spendMode,
            currency: spec,
            dailyLimitMinor: dailyLimitMinor,
            projectionLabel: projectionBasis == ReportProjectionBasis.dailyLimit
                ? 'Daily Limit'
                : 'Avg Spend',
            height: chartHeight,
          ),
        ),
      ],
    );
  }
}

/// Plug-and-play Bills & Fixed vs. Daily Spend card for a week.
class WideWeeklyBillsVsDailyCard extends StatelessWidget {
  final BillsVsDailyData billsVsDaily;
  final CurrencySpec spec;

  const WideWeeklyBillsVsDailyCard({
    super.key,
    required this.billsVsDaily,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HyperSectionLabel('BILLS & FIXED VS. DAILY SPEND'),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: BillsVsDailyChart(
            data: billsVsDaily,
            currency: spec,
            periodLabel: 'week',
          ),
        ),
      ],
    );
  }
}

/// Plug-and-play Day-by-Day Budgets & Projected vs. Actual breakdown card for
/// Wide Weekly Reports.
class WideWeeklyDayBudgetBreakdownCard extends ConsumerWidget {
  final WeeklyReportData report;
  final Map<String, DailyBudgetDay> dailyBudgetDays;
  final AppPreferences prefs;
  final CurrencySpec spec;
  final ValueChanged<DateTime>? onSelectDay;

  const WideWeeklyDayBudgetBreakdownCard({
    super.key,
    required this.report,
    required this.dailyBudgetDays,
    required this.prefs,
    required this.spec,
    this.onSelectDay,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HyperSectionLabel('DAY-BY-DAY BUDGETS'),
        WeeklyDayBudgetBreakdownCard(
          days: report.days,
          dailyBudgetDays: dailyBudgetDays,
          resolveDayBudgetMinor: (iso) =>
              dailyBudgetDays[iso]?.budgetMinor ?? prefs.dailyLimitForDate(iso),
          spec: spec,
          onSelectDay: onSelectDay,
          onEditDayBudget: (day, existing) async {
            final currentBudget =
                existing?.budgetMinor ?? prefs.dailyLimitForDate(day.isoDate);
            final result = await showDailyBudgetDayEditSheet(
              context,
              date: day.date,
              currentBudgetMinor: currentBudget,
              templateBudgetMinor: prefs.userDailyLimitForDate(day.date),
              spec: spec,
              existingRecord: existing,
            );
            if (result == null) return;
            final actions = ref.read(preferencesActionsProvider);
            if (result.resetToTemplate) {
              await actions.clearDailyBudgetForDate(
                isoDate: day.isoDate,
                currencyCode: spec.code,
              );
            } else if (result.budgetMinor != null) {
              await actions.setDailyBudgetForDate(
                isoDate: day.isoDate,
                budgetMinor: result.budgetMinor!,
                currencyCode: spec.code,
                notes: result.notes,
              );
            }
          },
        ),
      ],
    );
  }
}
