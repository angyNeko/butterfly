// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';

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

    final billByTitle = <String, ({int amount, int count, bool isInstallment})>{};
    for (final s in report.upcomingWindowScheduledItems.where((e) => e.isOutflow)) {
      final prev = billByTitle[s.title];
      billByTitle[s.title] = (
        amount: (prev?.amount ?? 0) + s.amountMinor,
        count: (prev?.count ?? 0) + 1,
        isInstallment: s.kind == ScheduleKind.installment,
      );
    }
    final sortedBills = billByTitle.entries.toList()
      ..sort((a, b) => b.value.amount.compareTo(a.value.amount));
    final billsDenom = sortedBills.fold<int>(0, (s, e) => s + e.value.amount);
    final billsVsDaily = BillsVsDailyData(
      billsMinor:
          report.windowActualBillsMinor + report.windowProjectedBillsMinor,
      dailyMinor: report.windowActualDiscretionaryMinor +
          report.windowProjectedDiscretionaryMinor,
      items: [
        for (final b in sortedBills.take(6))
          BillBreakdownItem(
            title: b.key,
            amountMinor: b.value.amount,
            count: b.value.count,
            isInstallment: b.value.isInstallment,
            shareOfBills: billsDenom > 0
                ? (b.value.amount / billsDenom).clamp(0.0, 1.0)
                : 0.0,
          ),
      ],
    );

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
                  'Monthly Report',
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
                        label: 'All Spend',
                      ),
                      HyperSegment(
                        value: ReportSpendMode.discretionary,
                        label: 'Daily Budget',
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
                          label: '30d Avg',
                        ),
                        HyperSegment(
                          value: ReportProjectionBasis.dailyLimit,
                          label: 'Daily Limit',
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

        // KPI Row
        Row(
          children: [
            Expanded(
              child: _WideMonthlyKpi(
                label: '${report.windowMonths}M Total Spend',
                value: wideFormatMinor(report.windowForecastSpendMinor, spec),
                sub: report.hasProjection
                    ? '${wideFormatMinor(report.windowActualHeadlineSpendMinor, spec)} actual + ${wideFormatMinor(report.windowProjectedHeadlineSpendMinor, spec)} est.'
                    : 'Avg ${wideFormatMinor(report.monthlyAverageSpendMinor, spec)}/mo',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _WideMonthlyKpi(
                label: '${report.windowMonths}M Income',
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
                label: 'Net Cashflow',
                value: wideFormatMinor(
                  report.windowForecastNetMinor,
                  spec,
                  showSign: true,
                ),
                valueColor: report.windowForecastNetMinor >= 0
                    ? const Color(0xFF10B981)
                    : theme.colorScheme.error,
                sub:
                    'Forecast daily rate ${wideFormatMinor(report.projectionDailyRateMinor, spec)}/day',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Multi-Month Cashflow Chart (Full Width)
        HyperSectionLabel('$_windowMonths-MONTH CASHFLOW & FORECAST'),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: MultiMonthCashflowChart(
            months: report.months,
            spendMode: _spendMode,
            currency: spec,
            focusedYear: report.focusedMonth.year,
            focusedMonth: report.focusedMonth.month,
            onSelectMonth: (y, m) => setState(() {
              _focusedMonth = DateTime(y, m, 1);
            }),
            height: 192,
          ),
        ),
        const SizedBox(height: 16),

        // Focused Month Deep Dive (Pace Line + Calendar Heatmap side-by-side)
        HyperSectionLabel('FOCUSED MONTH · ${focusedLabel.toUpperCase()}'),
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
                  HyperSectionLabel('BILLS VS. DAILY SPEND (${_windowMonths}M)'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: BillsVsDailyChart(
                      data: billsVsDaily,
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
                                  trailing: Text(
                                    wideFormatMinor(
                                      report.categories[i].amountMinor,
                                      spec,
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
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
