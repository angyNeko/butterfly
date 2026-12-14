// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';
import 'wide_report_glance.dart';

const List<Color> _wideWeeklyPalette = [
  Color(0xFF3B82F6),
  Color(0xFFF97316),
  Color(0xFF10B981),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
  Color(0xFFF59E0B),
  Color(0xFF06B6D4),
  Color(0xFFEF4444),
  Color(0xFF6366F1),
  Color(0xFF14B8A6),
];

/// Dedicated Wide (`>= 840dp`) Weekly Report view supporting past, current,
/// and future weeks with spending forecasts and full breakdowns.
class WideWeeklyReportView extends ConsumerStatefulWidget {
  final DateTime? initialWeekDate;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectCategory;

  const WideWeeklyReportView({
    super.key,
    this.initialWeekDate,
    this.onBack,
    this.onSelectCategory,
  });

  @override
  ConsumerState<WideWeeklyReportView> createState() =>
      _WideWeeklyReportViewState();
}

class _WideWeeklyReportViewState extends ConsumerState<WideWeeklyReportView> {
  late DateTime _anchorDate = ReportCalculator.dateOnly(
    widget.initialWeekDate ?? DateTime.now(),
  );
  ReportSpendMode _spendMode = ReportSpendMode.discretionary;
  ReportProjectionBasis _projectionBasis =
      ReportProjectionBasis.historicalDailyAvg;

  void _shiftWeek(int deltaWeeks) {
    setState(() {
      _anchorDate = _anchorDate.add(Duration(days: 7 * deltaWeeks));
    });
  }

  String _formatRange(DateTime start, DateTime end) {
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(currentLocalDateProvider);

    final today = ReportCalculator.dateOnly(DateTime.now());
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final weekStartDay = prefs.weekStartDay;
    final weekStart = ReportCalculator.startOfWeek(
      _anchorDate,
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

    final report = ReportCalculator.buildWeeklyReport(
      weekStart: weekStart,
      today: today,
      currencyCode: spec.code,
      dailyLimitMinor: prefs.dailySpendLimitMinor,
      rollups: rollups,
      baselineRollups: baselineRollups,
      accounts: accounts,
      merchants: merchants,
      schedules: schedules,
      occurrences: occurrences,
      cadences: cadences,
      spendMode: _spendMode,
      projectionBasis: _projectionBasis,
      weekStartDay: weekStartDay,
    );

    final rangeLabel = _formatRange(report.weekStart, report.weekEnd);
    final donutItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < report.categories.length; i++) {
      final c = report.categories[i];
      donutItems.add((
        uuid: c.accountUuid,
        item: CategoryDonutItem(
          label: c.name,
          color: colorFromHex(
            c.colorHex,
            fallback: _wideWeeklyPalette[i % _wideWeeklyPalette.length],
          ),
          amountMinor: c.amountMinor,
          shareFraction: c.shareFraction,
        ),
      ));
    }

    final todayIso = formatIsoDate(today);
    final scheduledOutflows = report.scheduledItems
        .where(
          (s) =>
              s.isOutflow &&
              !s.isSkipped &&
              !(s.isPending && s.date.compareTo(todayIso) < 0) &&
              !(s.isPaid && report.actualBillsMinor <= 0),
        )
        .toList();
    final totalBillsInChart =
        report.actualBillsMinor + report.projectedBillsMinor;
    final billSum = scheduledOutflows.fold<int>(0, (s, e) => s + e.amountMinor);
    final billDenom =
        totalBillsInChart > billSum ? totalBillsInChart : (billSum > 0 ? billSum : 1);
    final billItems = <BillBreakdownItem>[
      for (final s in scheduledOutflows)
        BillBreakdownItem(
          title: s.isPaid ? '${s.title} (Paid)' : '${s.title} (Due)',
          amountMinor: s.amountMinor,
          isInstallment: s.kind == ScheduleKind.installment,
          shareOfBills: (s.amountMinor / billDenom).clamp(0.0, 1.0),
        ),
      if (totalBillsInChart > billSum)
        BillBreakdownItem(
          title: 'Other fixed & tagged bills',
          amountMinor: totalBillsInChart - billSum,
          isInstallment: false,
          shareOfBills:
              ((totalBillsInChart - billSum) / billDenom).clamp(0.0, 1.0),
        ),
    ];
    final billsVsDaily = BillsVsDailyData(
      billsMinor: totalBillsInChart,
      dailyMinor:
          report.actualDiscretionaryMinor + report.projectedDiscretionaryMinor,
      items: billItems,
    );

    return ListView(
      children: [
        // Top toolbar: Back + Week Navigator + Controls
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.onBack != null) ...[
                  IconButton.filledTonal(
                    tooltip: 'Back to Finance Overview',
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  ),
                  const SizedBox(width: 10),
                ],
                Text(
                  'Weekly Activity',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 14),
                HyperGlassCard(
                  borderRadius: 99,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Previous week',
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => _shiftWeek(-1),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          rangeLabel,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Next week',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: () => _shiftWeek(1),
                      ),
                    ],
                  ),
                ),
                if (!isThisWeek) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => setState(() {
                      _anchorDate = ReportCalculator.dateOnly(DateTime.now());
                    }),
                    child: const Text('This Week'),
                  ),
                ],
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 220,
                  child: HyperSegmentedControl<ReportSpendMode>(
                    selected: _spendMode,
                    onChanged: (v) => setState(() => _spendMode = v),
                    segments: const [
                      HyperSegment(
                        value: ReportSpendMode.actual,
                        label: 'Everything (incl. bills)',
                      ),
                      HyperSegment(
                        value: ReportSpendMode.discretionary,
                        label: 'Everyday Spending',
                      ),
                    ],
                  ),
                ),
                if (report.periodState != ReportPeriodState.past) ...[
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 210,
                    child: HyperSegmentedControl<ReportProjectionBasis>(
                      selected: _projectionBasis,
                      onChanged: (v) => setState(() => _projectionBasis = v),
                      segments: const [
                        HyperSegment(
                          value: ReportProjectionBasis.historicalDailyAvg,
                          label: 'Daily Avg',
                        ),
                        HyperSegment(
                          value: ReportProjectionBasis.dailyLimit,
                          label: 'My Budget',
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        WideReportVerdictBanner(verdict: ReportGlance.forWeekly(report, spec)),
        const SizedBox(height: 16),

        // KPI Row
        Row(
          children: [
            Expanded(
              child: _WideKpiCard(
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
              child: _WideKpiCard(
                label: 'Money In (incl. scheduled)',
                value: wideFormatMinor(report.forecastTotalIncomeMinor, spec),
                valueColor: const Color(0xFF10B981),
                sub:
                    'Actual ${wideFormatMinor(report.actualIncomeMinor, spec)} · Est. ${wideFormatMinor(report.projectedIncomeMinor, spec)}',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _WideKpiCard(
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
        ),
        const SizedBox(height: 16),

        // Row 2: Daily Bar Chart + Cumulative Weekly Pace
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HyperSectionLabel('DAILY SPENDING & FORECAST'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: ForecastDailyBarChart(
                      days: report.days,
                      spendMode: _spendMode,
                      currency: spec,
                      dailyLimitMinor: prefs.dailySpendLimitMinor,
                      averageMinor: report.actualDailyAverageMinor,
                      projectionLabel:
                          _projectionBasis == ReportProjectionBasis.dailyLimit
                              ? 'Daily Limit'
                              : 'Avg Spend',
                      height: 164,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HyperSectionLabel('WEEKLY BUDGET PACE'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: CumulativePaceLineChart(
                      days: report.days,
                      spendMode: _spendMode,
                      currency: spec,
                      dailyLimitMinor: prefs.dailySpendLimitMinor,
                      projectionLabel:
                          _projectionBasis == ReportProjectionBasis.dailyLimit
                              ? 'Daily Limit'
                              : 'Avg Spend',
                      height: 164,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Row 3: Bills vs Daily + Category Breakdown
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  if (report.scheduledItems.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const HyperSectionLabel('SCHEDULED BILLS & INCOME'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          for (var i = 0;
                              i < report.scheduledItems.length;
                              i++) ...[
                            if (i > 0) const Divider(height: 1),
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                report.scheduledItems[i].title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${wideFormatDate(report.scheduledItems[i].date)} · ${wideScheduleKindLabel(report.scheduledItems[i].kind)}',
                              ),
                              trailing: Text(
                                wideFormatMinor(
                                  report.scheduledItems[i].isInflow
                                      ? report.scheduledItems[i].amountMinor
                                      : -report.scheduledItems[i].amountMinor,
                                  spec,
                                  showSign: true,
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: report.scheduledItems[i].isInflow
                                      ? const Color(0xFF10B981)
                                      : null,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HyperSectionLabel('CATEGORY & PAYMENT BREAKDOWN'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: donutItems.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              report.periodState == ReportPeriodState.future
                                  ? 'Future week forecast — actual category split populates as you log expenses.'
                                  : 'No expenses logged in this week.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : Column(
                            children: [
                              CategoryDonutChart(
                                categories: [
                                  for (final d in donutItems) d.item,
                                ],
                                centerAmountLabel: wideFormatMinor(
                                  report.actualHeadlineSpendMinor,
                                  spec,
                                ),
                                centerSubtitle: 'Actual',
                                size: 148,
                              ),
                              const SizedBox(height: 12),
                              for (var i = 0;
                                  i < report.categories.length;
                                  i++) ...[
                                if (i > 0) const Divider(height: 1),
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: donutItems[i].item.color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  title: Text(
                                    report.categories[i].name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      WideCategoryDeltaChip(
                                        slice: report.categories[i],
                                        spec: spec,
                                      ),
                                      if (report.categories[i]
                                                  .previousAmountMinor >
                                              0 &&
                                          report.categories[i].deltaMinor != 0)
                                        const SizedBox(width: 8),
                                      Text(
                                        wideFormatMinor(
                                          report.categories[i].amountMinor,
                                          spec,
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  onTap: widget.onSelectCategory == null
                                      ? null
                                      : () => widget.onSelectCategory!(
                                            report.categories[i].accountUuid,
                                          ),
                                ),
                              ],
                            ],
                          ),
                  ),
                  if (report.insights.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const HyperSectionLabel('KEY INSIGHTS'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in report.insights)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 15,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      line,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _WideKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color? valueColor;

  const _WideKpiCard({
    required this.label,
    required this.value,
    required this.sub,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: valueColor,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
