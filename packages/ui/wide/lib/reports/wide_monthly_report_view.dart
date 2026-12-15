// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';
import 'wide_report_glance.dart';

const List<Color> _wideMonthlyPalette = [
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

/// Dedicated Wide (`>= 840dp`) Monthly Report view supporting `3M`, `6M`, `9M`,
/// and `12M` horizons, past & future navigation, spending projections,
/// focused-month pace/heatmap, weekday rhythm, categories, payment sources,
/// merchants, and PH tax/statutory summaries.
class WideMonthlyReportView extends ConsumerStatefulWidget {
  final DateTime? initialAnchorMonth;
  final int initialWindowMonths;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectCategory;

  const WideMonthlyReportView({
    super.key,
    this.initialAnchorMonth,
    this.initialWindowMonths = 6,
    this.onBack,
    this.onSelectCategory,
  });

  @override
  ConsumerState<WideMonthlyReportView> createState() =>
      _WideMonthlyReportViewState();
}

enum _WideMonthlyChartMode { line, dues, bars }

class _WideMonthlyReportViewState extends ConsumerState<WideMonthlyReportView> {
  late int _windowMonths = ReportCalculator.supportedMonthlyWindows.contains(
    widget.initialWindowMonths,
  )
      ? widget.initialWindowMonths
      : 6;
  late DateTime _windowEndMonth = DateTime(
    (widget.initialAnchorMonth ?? DateTime.now()).year,
    (widget.initialAnchorMonth ?? DateTime.now()).month,
    1,
  );
  DateTime? _focusedMonth;
  ReportSpendMode _spendMode = ReportSpendMode.actual;
  ReportProjectionBasis _projectionBasis =
      ReportProjectionBasis.historicalDailyAvg;
  _WideMonthlyChartMode _chartMode = _WideMonthlyChartMode.line;

  void _jumpToNext12Months() {
    final now = DateTime.now();
    setState(() {
      _windowMonths = 12;
      _windowEndMonth = DateTime(now.year, now.month + 11, 1);
      _focusedMonth = DateTime(now.year, now.month, 1);
      _chartMode = _WideMonthlyChartMode.dues;
    });
  }

  void _shiftWindow(int deltaMonths) {
    setState(() {
      _windowEndMonth =
          ReportCalculator.shiftMonth(_windowEndMonth, deltaMonths);
      if (_focusedMonth != null) {
        _focusedMonth = ReportCalculator.shiftMonth(_focusedMonth!, deltaMonths);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(currentLocalDateProvider);

    final today = ReportCalculator.dateOnly(DateTime.now());
    final currentMonthStart = DateTime(today.year, today.month, 1);
    final isEndingAtCurrent = _windowEndMonth == currentMonthStart;

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final peopleBalances =
        ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final schedules = ref.watch(allSchedulesProvider).asData?.value ?? const [];
    final occurrences =
        ref.watch(allScheduleOccurrencesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];

    final windowStart =
        ReportCalculator.shiftMonth(_windowEndMonth, -(_windowMonths - 1));
    final prevWindowStart =
        ReportCalculator.shiftMonth(windowStart, -_windowMonths);
    final windowEndDay = ReportCalculator.endOfMonth(
      _windowEndMonth.year,
      _windowEndMonth.month,
    );
    final rollups = ref
            .watch(
              dailyRollupsProvider(
                DateRange(
                  startDate: formatIsoDate(prevWindowStart),
                  endDate: formatIsoDate(windowEndDay),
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

    final report = ReportCalculator.buildMonthlyReport(
      windowEndMonth: _windowEndMonth,
      windowMonths: _windowMonths,
      focusedMonth: _focusedMonth,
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
    );

    final rangeLabel =
        '${wideShortMonths[report.windowStartMonth.month - 1]} ${report.windowStartMonth.year}'
        ' – ${wideShortMonths[report.windowEndMonth.month - 1]} ${report.windowEndMonth.year}';
    final focusedLabel =
        '${wideMonthNames[report.focusedMonth.month - 1]} ${report.focusedMonth.year}';

    final donutItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < report.categories.length; i++) {
      final c = report.categories[i];
      donutItems.add((
        uuid: c.accountUuid,
        item: CategoryDonutItem(
          label: c.name,
          color: colorFromHex(
            c.colorHex,
            fallback: _wideMonthlyPalette[i % _wideMonthlyPalette.length],
          ),
          amountMinor: c.amountMinor,
          shareFraction: c.shareFraction,
        ),
      ));
    }

    final shortFocusedLabel =
        '${wideShortMonths[report.focusedMonth.month - 1]} \'${(report.focusedMonth.year % 100).toString().padLeft(2, '0')}';

    final todayIso = formatIsoDate(today);
    final focusedBillsVsDaily = _wideBuildBillsVsDaily(
      actualBillsMinor: report.focusedMonthPoint.actualBillsMinor,
      billsMinor: report.focusedMonthPoint.combinedBillsMinor,
      dailyMinor: report.focusedMonthPoint.combinedDiscretionaryMinor,
      scheduledItems: report.focusedMonthScheduledItems,
      todayIso: todayIso,
    );
    final windowBillsVsDaily = _wideBuildBillsVsDaily(
      actualBillsMinor: report.windowActualBillsMinor,
      billsMinor: report.windowTotalBillsMinor,
      dailyMinor: report.windowTotalDiscretionaryMinor,
      scheduledItems: report.windowScheduledItems,
      todayIso: todayIso,
    );
    final weekBuckets = ReportGlance.groupFocusedMonthByWeek(
      report,
      weekStartDay: prefs.weekStartDay,
    );
    final duesSeries = ReportGlance.buildMonthlyDuesSeries(report);
    final accountGroups =
        ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final plannerResult = ReportGlance.buildMonthlyLimitPlan(
      report: report,
      today: today,
      balances: balances,
      accountGroups: accountGroups,
      peopleBalances: peopleBalances,
      includeOwesMe: false,
      currentDailyLimitMinor: prefs.dailySpendLimitMinor,
      spec: spec,
    );
    final dailyLimitPlan = plannerResult.plan;

    return ListView(
      children: [
        // Top Toolbar: Back + 3M/6M/9M/12M + Range Pill + Controls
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
                  'Monthly Trends',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 220,
                  child: HyperSegmentedControl<int>(
                    selected: _windowMonths,
                    onChanged: (v) => setState(() => _windowMonths = v),
                    segments: const [
                      HyperSegment(value: 3, label: '3M'),
                      HyperSegment(value: 6, label: '6M'),
                      HyperSegment(value: 9, label: '9M'),
                      HyperSegment(value: 12, label: '12M'),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                HyperGlassCard(
                  borderRadius: 99,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Shift earlier',
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => _shiftWindow(-1),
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
                        tooltip: 'Shift later (include future forecast)',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: () => _shiftWindow(1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: Icon(
                    Icons.event_repeat_rounded,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  label: const Text('Next 12M'),
                  onPressed: _jumpToNext12Months,
                ),
                if (!isEndingAtCurrent) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => setState(() {
                      final now = DateTime.now();
                      _windowEndMonth = DateTime(now.year, now.month, 1);
                      _focusedMonth = _windowEndMonth;
                    }),
                    child: const Text('Current'),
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
                if (report.hasProjection) ...[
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
        WideReportVerdictBanner(verdict: ReportGlance.forMonthly(report, spec)),
        const SizedBox(height: 16),

        // KPI Row
        Row(
          children: [
            Expanded(
              child: _WideMonthlyKpi(
                label: '${report.windowMonths}M Total Spend',
                value: wideFormatMinor(report.windowForecastSpendMinor, spec),
                sub: report.hasProjection
                    ? '${wideFormatMinor(report.windowActualHeadlineSpendMinor, spec)} actual + ${wideFormatMinor(report.windowProjectedHeadlineSpendMinor, spec)} est.'
                    : 'Avg ${wideFormatMinor(report.activeMonthlyAverageSpendMinor, spec)}/mo (${report.activeMonthCount} active mo)',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _WideMonthlyKpi(
                label: 'Fixed Bills (${(report.windowBillsShareFraction * 100).round()}%)',
                value: wideFormatMinor(report.windowTotalBillsMinor, spec),
                valueColor: const Color(0xFF6366F1),
                sub:
                    '${wideFormatMinor(report.windowActualBillsMinor, spec)} paid + ${wideFormatMinor(report.windowProjectedBillsMinor, spec)} due',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _WideMonthlyKpi(
                label: '${report.windowMonths}M Money In',
                value: wideFormatMinor(report.windowForecastIncomeMinor, spec),
                valueColor: const Color(0xFF10B981),
                sub: report.windowSavingsRate != null
                    ? 'Savings rate ${report.windowSavingsRate!.round()}%'
                    : 'Actual + scheduled income',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _WideMonthlyKpi(
                label: 'Left Over',
                value: wideFormatMinor(
                  report.windowForecastNetMinor,
                  spec,
                  showSign: true,
                ),
                valueColor: report.windowForecastNetMinor >= 0
                    ? const Color(0xFF10B981)
                    : theme.colorScheme.error,
                sub: () {
                  final safe = ReportGlance.safeToSpendPerDayForMonthly(report);
                  if (safe != null) {
                    return 'Safe/day: ${wideFormatMinor(safe, spec)}';
                  }
                  return 'Avg ${wideFormatMinor(report.activeMonthlyAverageSpendMinor, spec)}/mo · ${wideFormatMinor(report.projectionDailyRateMinor, spec)}/day';
                }(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Multi-Month Cashflow Chart (Full Width — Line / Dues / Bars)
        Row(
          children: [
            Expanded(
              child: HyperSectionLabel(
                '$_windowMonths-MONTH CASHFLOW & FORECAST',
              ),
            ),
            SegmentedButton<_WideMonthlyChartMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _WideMonthlyChartMode.line,
                  label: Text('Line'),
                ),
                ButtonSegment(
                  value: _WideMonthlyChartMode.dues,
                  label: Text('Dues'),
                ),
                ButtonSegment(
                  value: _WideMonthlyChartMode.bars,
                  label: Text('Bars'),
                ),
              ],
              selected: {_chartMode},
              onSelectionChanged: (s) => setState(() => _chartMode = s.first),
            ),
          ],
        ),
        const SizedBox(height: 8),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: switch (_chartMode) {
            _WideMonthlyChartMode.line => MultiMonthSpendLineChart(
                months: report.months,
                spendMode: _spendMode,
                currency: spec,
                focusedYear: report.focusedMonth.year,
                focusedMonth: report.focusedMonth.month,
                monthlyAverageMinor: report.activeMonthlyAverageSpendMinor,
                onSelectMonth: (y, m) => setState(() {
                  _focusedMonth = DateTime(y, m, 1);
                }),
                height: 192,
              ),
            _WideMonthlyChartMode.dues => MonthlyDuesBarChart(
                months: duesSeries,
                currency: spec,
                focusedYear: report.focusedMonth.year,
                focusedMonth: report.focusedMonth.month,
                onSelectMonth: (y, m) => setState(() {
                  _focusedMonth = DateTime(y, m, 1);
                }),
                height: 192,
              ),
            _WideMonthlyChartMode.bars => MultiMonthCashflowChart(
                months: report.months,
                spendMode: _spendMode,
                currency: spec,
                focusedYear: report.focusedMonth.year,
                focusedMonth: report.focusedMonth.month,
                projectionLabel:
                    _projectionBasis == ReportProjectionBasis.dailyLimit
                        ? 'Daily Limit'
                        : 'Avg Spend',
                onSelectMonth: (y, m) => setState(() {
                  _focusedMonth = DateTime(y, m, 1);
                }),
                height: 192,
              ),
          },
        ),
        const SizedBox(height: 16),

        // Plain-English Daily Limit Planner
        _WideDailyLimitPlannerCard(
          plan: dailyLimitPlan,
          spec: spec,
          onApplyLimit: (minor) async {
            await ref
                .read(preferencesActionsProvider)
                .setDailySpendLimit(minor);
          },
        ),
        const SizedBox(height: 16),

        // Crystal-Clear Projection Math Breakdown
        if (report.hasProjection) ...[
          const HyperSectionLabel('HOW THE PROJECTION ADDS UP'),
          _WideMonthlyProjectionCard(
            report: report,
            spec: spec,
          ),
          const SizedBox(height: 16),
        ],

        // Focused Month Deep Dive: Bills vs Daily + Pace + Calendar Heatmap
        HyperSectionLabel('FOCUSED MONTH · ${focusedLabel.toUpperCase()}'),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Bills vs. Daily Spend ($shortFocusedLabel · Paid + Projected)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              BillsVsDailyChart(
                data: focusedBillsVsDaily,
                currency: spec,
                periodLabel: shortFocusedLabel,
              ),
            ],
          ),
        ),
        if (weekBuckets.isNotEmpty) ...[
          const SizedBox(height: 12),
          _WideFocusedMonthWeeksCard(
            shortFocusedLabel: shortFocusedLabel,
            buckets: weekBuckets,
            spec: spec,
          ),
        ],
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: HyperGlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Cumulative Pace & Month-End Forecast',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    CumulativePaceLineChart(
                      days: report.focusedMonthDays,
                      spendMode: _spendMode,
                      currency: spec,
                      dailyLimitMinor: prefs.dailySpendLimitMinor,
                      projectionLabel:
                          _projectionBasis == ReportProjectionBasis.dailyLimit
                              ? 'Daily Limit'
                              : 'Avg Spend',
                      height: 186,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: HyperGlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Daily Spending Calendar',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          '${report.focusedMonthNoSpendDays} no-spend · ${report.focusedMonthDaysOverLimit} over',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    MonthlySpendingHeatmap(
                      days: report.focusedMonthDays,
                      spendMode: _spendMode,
                      currency: spec,
                      dailyLimitMinor: prefs.dailySpendLimitMinor,
                      scheduledItems: report.focusedMonthScheduledItems,
                      weekStartDay: prefs.weekStartDay,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Bills vs Daily + Weekday Rhythm
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HyperSectionLabel('BILLS VS. DAILY SPEND (${_windowMonths}M WINDOW)'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: BillsVsDailyChart(
                      data: windowBillsVsDaily,
                      currency: spec,
                      periodLabel: '${_windowMonths}M',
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
                  const HyperSectionLabel('DAY-OF-WEEK SPENDING RHYTHM'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: WeekdayPatternBarChart(
                      points: report.weekdayPattern,
                      currency: spec,
                      height: 150,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Categories + Merchants / Tax / Insights
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HyperSectionLabel('CATEGORIES (${_windowMonths}M ACTUALS)'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: donutItems.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              'No category spending recorded in this window.',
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
                                  report.windowActualHeadlineSpendMinor,
                                  spec,
                                ),
                                centerSubtitle: '${_windowMonths}M Actual',
                                size: 152,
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
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (report.topMerchants.isNotEmpty) ...[
                    const HyperSectionLabel('TOP STORES & MERCHANTS'),
                    HyperGlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Column(
                        children: [
                          for (var i = 0;
                              i < report.topMerchants.length;
                              i++) ...[
                            if (i > 0) const Divider(height: 1),
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                report.topMerchants[i].name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${report.topMerchants[i].entryCount} txn${report.topMerchants[i].entryCount == 1 ? '' : 's'}',
                              ),
                              trailing: Text(
                                wideFormatMinor(
                                  report.topMerchants[i].amountMinor,
                                  spec,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (report.insights.isNotEmpty) ...[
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

class _WideFocusedMonthWeeksCard extends StatelessWidget {
  final String shortFocusedLabel;
  final List<MonthWeekBucket> buckets;
  final CurrencySpec spec;

  const _WideFocusedMonthWeeksCard({
    required this.shortFocusedLabel,
    required this.buckets,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final maxSpend = buckets.fold<int>(
      0,
      (m, w) => w.totalSpendMinor > m ? w.totalSpendMinor : m,
    );
    final trackColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'By Week ($shortFocusedLabel)',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < buckets.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            () {
              final w = buckets[i];
              final mName = wideShortMonths[w.startDate.month - 1];
              final rangeText = w.startDate.day == w.endDate.day
                  ? '$mName ${w.startDate.day}'
                  : '$mName ${w.startDate.day}–${w.endDate.day}';
              final frac = maxSpend > 0
                  ? (w.totalSpendMinor / maxSpend).clamp(0.0, 1.0)
                  : 0.0;
              final barColor = w.containsToday
                  ? theme.colorScheme.primary
                  : (w.isAllFuture
                      ? const Color(0xFF6366F1).withValues(alpha: 0.7)
                      : theme.colorScheme.secondary);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'Week ${w.weekNumber} · $rangeText',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (w.containsToday || w.isAllFuture) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: (w.containsToday
                                    ? theme.colorScheme.primary
                                    : const Color(0xFF6366F1))
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            w.containsToday ? 'This week' : 'Est.',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: w.containsToday
                                  ? theme.colorScheme.primary
                                  : const Color(0xFF6366F1),
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      if (w.incomeMinor > 0) ...[
                        Text(
                          '+${wideFormatMinor(w.incomeMinor, spec)} in',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF10B981),
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        wideFormatMinor(w.totalSpendMinor, spec),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: frac,
                      minHeight: 6,
                      backgroundColor: trackColor,
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  ),
                ],
              );
            }(),
          ],
        ],
      ),
    );
  }
}

class _WideMonthlyKpi extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color? valueColor;

  const _WideMonthlyKpi({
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

BillsVsDailyData _wideBuildBillsVsDaily({
  required int actualBillsMinor,
  required int billsMinor,
  required int dailyMinor,
  required List<ProjectedScheduleItem> scheduledItems,
  required String todayIso,
}) {
  final billByTitle = <String, ({
    int amount,
    int paidCount,
    int pendingCount,
    bool isInstallment,
  })>{};
  for (final s in scheduledItems) {
    if (!s.isOutflow || s.isSkipped) continue;
    if (s.isPending && s.date.compareTo(todayIso) < 0) continue;
    if (s.isPaid && actualBillsMinor <= 0) continue;
    final prev = billByTitle[s.title];
    billByTitle[s.title] = (
      amount: (prev?.amount ?? 0) + s.amountMinor,
      paidCount: (prev?.paidCount ?? 0) + (s.isPaid ? 1 : 0),
      pendingCount: (prev?.pendingCount ?? 0) + (s.isPending ? 1 : 0),
      isInstallment: (prev?.isInstallment ?? false) ||
          s.kind == ScheduleKind.installment,
    );
  }
  final sorted = billByTitle.entries.toList()
    ..sort((a, b) => b.value.amount.compareTo(a.value.amount));
  final scheduledTotal = sorted.fold<int>(0, (s, e) => s + e.value.amount);
  final untaggedFixedDelta = billsMinor - scheduledTotal;
  final denom = billsMinor > scheduledTotal ? billsMinor : scheduledTotal;

  final items = <BillBreakdownItem>[];
  for (final e in sorted) {
    final v = e.value;
    final totalCount = v.paidCount + v.pendingCount;
    final String suffix;
    if (v.paidCount > 0 && v.pendingCount > 0) {
      suffix = ' (${v.paidCount} paid, ${v.pendingCount} due)';
    } else if (v.paidCount > 0) {
      suffix = ' (Paid)';
    } else {
      suffix = ' (Due)';
    }
    items.add(
      BillBreakdownItem(
        title: '${e.key}$suffix',
        amountMinor: v.amount,
        count: totalCount,
        isInstallment: v.isInstallment,
        shareOfBills: denom > 0 ? (v.amount / denom).clamp(0.0, 1.0) : 0.0,
      ),
    );
  }
  if (untaggedFixedDelta > 0) {
    items.add(
      BillBreakdownItem(
        title: 'Other fixed & tagged bills',
        amountMinor: untaggedFixedDelta,
        count: 1,
        isInstallment: false,
        shareOfBills:
            denom > 0 ? (untaggedFixedDelta / denom).clamp(0.0, 1.0) : 0.0,
      ),
    );
  }

  return BillsVsDailyData(
    billsMinor: billsMinor,
    dailyMinor: dailyMinor,
    items: items,
  );
}

class _WideMonthlyProjectionCard extends StatefulWidget {
  final MonthlyReportData report;
  final CurrencySpec spec;

  const _WideMonthlyProjectionCard({
    required this.report,
    required this.spec,
  });

  @override
  State<_WideMonthlyProjectionCard> createState() =>
      _WideMonthlyProjectionCardState();
}

class _WideMonthlyProjectionCardState
    extends State<_WideMonthlyProjectionCard> {
  bool _showAllScheduled = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = widget.report;
    final spec = widget.spec;
    final isDiscretionary = report.spendMode == ReportSpendMode.discretionary;
    final singleProjected = report.projectedMonths.length == 1
        ? report.projectedMonths.first
        : null;

    final scopeLabel = singleProjected != null
        ? '${wideShortMonths[singleProjected.month - 1]} ${singleProjected.year}'
        : '${report.windowMonths}M Window';
    final actualDisc = singleProjected?.actualDiscretionaryMinor ??
        report.windowActualDiscretionaryMinor;
    final actualBills =
        singleProjected?.actualBillsMinor ?? report.windowActualBillsMinor;
    final projDisc = singleProjected?.projectedDiscretionaryMinor ??
        report.windowProjectedDiscretionaryMinor;
    final projBills = singleProjected?.projectedBillsMinor ??
        report.windowProjectedBillsMinor;
    final projIncome = singleProjected?.projectedIncomeMinor ??
        report.windowProjectedIncomeMinor;
    final remainingDays = singleProjected?.remainingFutureDays ??
        report.windowRemainingFutureDays;

    final actualShown =
        isDiscretionary ? actualDisc : (actualDisc + actualBills);
    final totalProjSpend = projDisc + (isDiscretionary ? 0 : projBills);
    final totalForecast = actualShown + totalProjSpend;
    final totalBillsAll = actualBills + projBills;
    final totalAllSpend = actualDisc + actualBills + projDisc + projBills;
    final billsPct = totalAllSpend > 0
        ? ((totalBillsAll / totalAllSpend) * 100).round()
        : 0;
    final basisLabel =
        report.projectionBasis == ReportProjectionBasis.dailyLimit
            ? 'Daily Limit'
            : '30d Avg';
    final rateText = wideFormatMinor(report.projectionDailyRateMinor, spec);
    final upcoming = report.upcomingWindowScheduledItems;
    final visibleCount = _showAllScheduled
        ? upcoming.length
        : (upcoming.length > 6 ? 6 : upcoming.length);

    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$scopeLabel · $remainingDays remaining day${remainingDays == 1 ? '' : 's'} ($basisLabel $rateText/day)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: const Color(0xFF6366F1),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                _wideProjLine(
                  theme,
                  'Already spent in $scopeLabel',
                  wideFormatMinor(actualShown, spec),
                ),
                const SizedBox(height: 6),
                _wideProjLine(
                  theme,
                  '+ Projected daily ($remainingDays d × $rateText)',
                  '+${wideFormatMinor(projDisc, spec)}',
                ),
                const SizedBox(height: 6),
                _wideProjLine(
                  theme,
                  isDiscretionary
                      ? '+ Remaining bills (excluded in Daily Budget)'
                      : '+ Remaining scheduled bills & loans',
                  isDiscretionary
                      ? 'Excluded'
                      : '+${wideFormatMinor(projBills, spec)}',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1),
                ),
                _wideProjLine(
                  theme,
                  '= Projected $scopeLabel Spend',
                  wideFormatMinor(totalForecast, spec),
                  bold: true,
                ),
                if (!isDiscretionary && totalBillsAll > 0) ...[
                  const SizedBox(height: 6),
                  _wideProjLine(
                    theme,
                    'Bills & Loans share in $scopeLabel ($billsPct%)',
                    '${wideFormatMinor(totalBillsAll, spec)} (${wideFormatMinor(actualBills, spec)} paid + ${wideFormatMinor(projBills, spec)} due)',
                    valueColor: const Color(0xFF6366F1),
                  ),
                ],
                if (projIncome > 0) ...[
                  const SizedBox(height: 6),
                  _wideProjLine(
                    theme,
                    'Expected recurring income',
                    wideFormatMinor(projIncome, spec, showSign: true),
                    valueColor: const Color(0xFF10B981),
                  ),
                ],
              ],
            ),
          ),
          if (upcoming.isNotEmpty) ...[
            const SizedBox(width: 20),
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Upcoming scheduled items (${upcoming.length})',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (var i = 0; i < visibleCount; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${upcoming[i].title} · ${wideFormatDate(upcoming[i].date)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            wideFormatMinor(
                              upcoming[i].isInflow
                                  ? upcoming[i].amountMinor
                                  : -upcoming[i].amountMinor,
                              spec,
                              showSign: true,
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: upcoming[i].isInflow
                                  ? const Color(0xFF10B981)
                                  : null,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (upcoming.length > 6)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(
                          () => _showAllScheduled = !_showAllScheduled,
                        ),
                        child: Text(
                          _showAllScheduled
                              ? 'Show fewer'
                              : 'Show all ${upcoming.length} items',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _wideProjLine(
    ThemeData theme,
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: (bold
                    ? theme.textTheme.titleSmall
                    : theme.textTheme.bodySmall)
                ?.copyWith(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: (bold
                  ? theme.textTheme.titleSmall
                  : theme.textTheme.bodySmall)
              ?.copyWith(
            color: valueColor,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _WideDailyLimitPlannerCard extends StatelessWidget {
  final DailyLimitPlan plan;
  final CurrencySpec spec;
  final Future<void> Function(int minor) onApplyLimit;

  const _WideDailyLimitPlannerCard({
    required this.plan,
    required this.spec,
    required this.onApplyLimit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final statusColor = switch (plan.status) {
      ReportHealthStatus.onTrack => const Color(0xFF10B981),
      ReportHealthStatus.watchOut => const Color(0xFFF59E0B),
      ReportHealthStatus.overBudget => theme.colorScheme.error,
    };

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      tintColor: statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 18, color: statusColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'DAILY LIMIT PLANNER · ${plan.periodLabel.toUpperCase()} (${plan.remainingDays}d)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              if (plan.safeDailyLimitMinor > 0 &&
                  plan.safeDailyLimitMinor != plan.currentDailyLimitMinor) ...[
                FilledButton.tonalIcon(
                  onPressed: () => onApplyLimit(plan.safeDailyLimitMinor),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: Text(
                    'Set to ${wideFormatMinor(plan.safeDailyLimitMinor, spec)}/day',
                  ),
                ),
                const SizedBox(width: 8),
              ],
              OutlinedButton.icon(
                onPressed: () => _showWideAdjustDailyLimitDialog(
                  context,
                  currentLimitMinor: plan.currentDailyLimitMinor,
                  safeLimitMinor: plan.safeDailyLimitMinor,
                  spec: spec,
                  onSave: onApplyLimit,
                ),
                icon: const Icon(Icons.edit_rounded, size: 15),
                label: const Text('Adjust'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            plan.headline,
            style: theme.textTheme.titleMedium?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface
                        .withValues(alpha: isDark ? 0.06 : 0.04),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      _WidePlannerRow(
                        icon: Icons.account_balance_wallet_rounded,
                        color: theme.colorScheme.primary,
                        label: 'Cash & Banks',
                        value: wideFormatMinor(plan.liquidCashMinor, spec),
                      ),
                      if (plan.upcomingIncomeMinor > 0) ...[
                        const SizedBox(height: 6),
                        _WidePlannerRow(
                          icon: Icons.payments_rounded,
                          color: const Color(0xFF10B981),
                          label: '+ Expected Income',
                          value:
                              '+${wideFormatMinor(plan.upcomingIncomeMinor, spec)}',
                          valueColor: const Color(0xFF10B981),
                        ),
                      ],
                      const SizedBox(height: 6),
                      _WidePlannerRow(
                        icon: Icons.event_repeat_rounded,
                        color: const Color(0xFFF59E0B),
                        label: '− Upcoming Dues',
                        value:
                            '-${wideFormatMinor(plan.upcomingDuesMinor, spec)}',
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Divider(height: 1),
                      ),
                      _WidePlannerRow(
                        icon: Icons.calculate_rounded,
                        color: statusColor,
                        label: '= Left for Everyday (${plan.remainingDays}d)',
                        value:
                            wideFormatMinor(plan.availableForEverydayMinor, spec),
                        valueColor: plan.availableForEverydayMinor <= 0
                            ? theme.colorScheme.error
                            : null,
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WideMonthlyKpi(
                      label: 'Current Limit',
                      value: wideFormatMinor(plan.currentDailyLimitMinor, spec),
                      sub: 'Your daily target',
                    ),
                    const SizedBox(height: 10),
                    _WideMonthlyKpi(
                      label: '30d Daily Avg',
                      value: wideFormatMinor(plan.dailyAvgSpendMinor, spec),
                      sub: 'Actual pace',
                    ),
                    const SizedBox(height: 10),
                    _WideMonthlyKpi(
                      label: 'Safe Limit',
                      value: wideFormatMinor(plan.safeDailyLimitMinor, spec),
                      valueColor: statusColor,
                      sub: 'To stay covered',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _showWideAdjustDailyLimitDialog(
  BuildContext context, {
  required int currentLimitMinor,
  required int safeLimitMinor,
  required CurrencySpec spec,
  required Future<void> Function(int minor) onSave,
}) {
  final ctrl = TextEditingController(
    text: (currentLimitMinor / spec.minorUnitFactor)
        .toStringAsFixed(spec.decimalDigits),
  );
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Adjust Daily Spending Limit'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (safeLimitMinor > 0) ...[
            Text(
              'Suggested safe limit: ${wideFormatMinor(safeLimitMinor, spec)}/day',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Daily Limit',
              prefixText: '${spec.symbol} ',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            final parsed = Money.tryParse(ctrl.text, spec);
            if (parsed == null || parsed.minor <= 0) return;
            await onSave(parsed.minor);
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

class _WidePlannerRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  const _WidePlannerRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: bold ? null : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(
            color: valueColor,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
