// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/compact_ledger_view.dart';
import '../shared/ui_helpers.dart';

const List<Color> _monthlyPalette = [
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

/// Dedicated Monthly Report screen supporting `3M`, `6M`, `9M`, and `12M`
/// horizons, past & future month navigation, spending projections (daily
/// average/limit + scheduled bills, installments & recurring income), focused
/// month calendar heatmap & pace line, weekday rhythm, category/wallet/merchant
/// breakdowns, and PH tax/statutory summaries.
class CompactMonthlyReportScreen extends ConsumerStatefulWidget {
  final DateTime? initialAnchorMonth;
  final int initialWindowMonths;

  const CompactMonthlyReportScreen({
    super.key,
    this.initialAnchorMonth,
    this.initialWindowMonths = 6,
  });

  @override
  ConsumerState<CompactMonthlyReportScreen> createState() =>
      _CompactMonthlyReportScreenState();
}

class _CompactMonthlyReportScreenState
    extends ConsumerState<CompactMonthlyReportScreen> {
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
      _windowEndMonth = ReportCalculator.shiftMonth(_windowEndMonth, deltaMonths);
      if (_focusedMonth != null) {
        _focusedMonth = ReportCalculator.shiftMonth(_focusedMonth!, deltaMonths);
      }
    });
  }

  void _jumpToCurrentMonth() {
    final now = DateTime.now();
    setState(() {
      _windowEndMonth = DateTime(now.year, now.month, 1);
      _focusedMonth = _windowEndMonth;
    });
  }

  String _formatMonthRange(DateTime start, DateTime end) {
    final s = '${shortMonthNames[start.month - 1]} ${start.year}';
    final e = '${shortMonthNames[end.month - 1]} ${end.year}';
    return '$s – $e';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final visual = HyperVisualTheme.of(context);
    ref.watch(currentLocalDateProvider);

    final today = ReportCalculator.dateOnly(DateTime.now());
    final currentMonthStart = DateTime(today.year, today.month, 1);
    final isEndingAtCurrent = _windowEndMonth == currentMonthStart;

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final schedules = ref.watch(allSchedulesProvider).asData?.value ?? const [];
    final occurrences =
        ref.watch(allScheduleOccurrencesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];

    // Fetch rollups covering both the selected window and the preceding window
    // of equal length for period-over-period comparison (all past days served
    // directly from `daily_ledger_rollups`).
    final windowStart =
        ReportCalculator.shiftMonth(_windowEndMonth, -(_windowMonths - 1));
    final prevWindowStart =
        ReportCalculator.shiftMonth(windowStart, -_windowMonths);
    final windowEndDay = ReportCalculator.endOfMonth(
      _windowEndMonth.year,
      _windowEndMonth.month,
    );
    final rollupRange = DateRange(
      startDate: formatIsoDate(prevWindowStart),
      endDate: formatIsoDate(windowEndDay),
    );
    final rollups = ref
            .watch(dailyRollupsProvider(rollupRange))
            .asData
            ?.value ??
        const <DailyRollupBucket>[];

    final baselineRange = DateRange(
      startDate: formatIsoDate(today.subtract(const Duration(days: 29))),
      endDate: formatIsoDate(today),
    );
    final baselineRollups = ref
            .watch(dailyRollupsProvider(baselineRange))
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
        _formatMonthRange(report.windowStartMonth, report.windowEndMonth);
    final focusedLabel =
        '${monthNames[report.focusedMonth.month - 1]} ${report.focusedMonth.year}';

    final donutItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < report.categories.length; i++) {
      final c = report.categories[i];
      final color = colorFromHex(
        c.colorHex,
        fallback: _monthlyPalette[i % _monthlyPalette.length],
      );
      donutItems.add((
        uuid: c.accountUuid,
        item: CategoryDonutItem(
          label: c.name,
          color: color,
          amountMinor: c.amountMinor,
          shareFraction: c.shareFraction,
        ),
      ));
    }

    // Aggregate bills breakdown from upcoming/focused scheduled outflows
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
    final totalBillsInChart =
        report.windowActualBillsMinor + report.windowProjectedBillsMinor;
    final billsDenom = sortedBills.fold<int>(0, (s, e) => s + e.value.amount);
    final billsVsDaily = BillsVsDailyData(
      billsMinor: totalBillsInChart,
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

    final hasTaxData = report.taxWithholdingMinor > 0 ||
        report.statutoryDeductionsMinor > 0;

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Monthly Report',
              actions: [
                if (!isEndingAtCurrent)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: TextButton(
                      onPressed: _jumpToCurrentMonth,
                      child: const Text('Current'),
                    ),
                  ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
              sliver: SliverList.list(
                children: [
                  // 1. 3M / 6M / 9M / 12M Horizon Selector
                  HyperSegmentedControl<int>(
                    selected: _windowMonths,
                    onChanged: (v) => setState(() => _windowMonths = v),
                    segments: const [
                      HyperSegment(value: 3, label: '3M'),
                      HyperSegment(value: 6, label: '6M'),
                      HyperSegment(value: 9, label: '9M'),
                      HyperSegment(value: 12, label: '12M'),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 2. Range Navigator Pill (shifts backward OR forward into future)
                  HyperGlassCard(
                    borderRadius: 99,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Shift earlier',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => _shiftWindow(-1),
                        ),
                        Expanded(
                          child: Text(
                            rangeLabel,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
                  const SizedBox(height: 10),

                  // 3. Mode + Projection Basis
                  HyperSegmentedControl<ReportSpendMode>(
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
                  if (report.hasProjection) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          'Forecast rate:',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: HyperSegmentedControl<ReportProjectionBasis>(
                            selected: _projectionBasis,
                            onChanged: (v) =>
                                setState(() => _projectionBasis = v),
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
                    ),
                  ],
                  const SizedBox(height: 14),

                  // 4. Hero Multi-Month Summary Card
                  _MonthlyHeroCard(
                    report: report,
                    spec: spec,
                    isOled: visual.isOled,
                  ),
                  const SizedBox(height: 18),

                  // 5. Multi-Month Cashflow Chart (3M/6M/9M/12M)
                  Row(
                    children: [
                      Expanded(
                        child: HyperSectionLabel(
                          '$_windowMonths-MONTH CASHFLOW & FORECAST',
                        ),
                      ),
                      Text(
                        'Tap month to inspect',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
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
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 6. Spending Projection Breakdown Card
                  if (report.hasProjection) ...[
                    const HyperSectionLabel('SPENDING & CASHFLOW PROJECTION'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ForecastLineRow(
                            icon: Icons.trending_up_rounded,
                            color: const Color(0xFF6366F1),
                            label:
                                'Projected daily spend (${formatMinor(report.projectionDailyRateMinor, spec)}/day)',
                            value: formatMinor(
                              report.windowProjectedDiscretionaryMinor,
                              spec,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _ForecastLineRow(
                            icon: Icons.event_repeat_rounded,
                            color: const Color(0xFFF59E0B),
                            label: 'Scheduled bills & installments remaining',
                            value: formatMinor(
                              report.windowProjectedBillsMinor,
                              spec,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _ForecastLineRow(
                            icon: Icons.payments_rounded,
                            color: const Color(0xFF10B981),
                            label: 'Scheduled recurring income remaining',
                            value: formatMinor(
                              report.windowProjectedIncomeMinor,
                              spec,
                              showSign: true,
                            ),
                            valueColor: const Color(0xFF10B981),
                          ),
                          if (report.upcomingWindowScheduledItems.isNotEmpty) ...[
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Divider(height: 1),
                            ),
                            Text(
                              'Next scheduled items in window (${report.upcomingWindowScheduledItems.length})',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            for (var i = 0;
                                i <
                                    report.upcomingWindowScheduledItems
                                        .take(6)
                                        .length;
                                i++) ...[
                              if (i > 0) const Divider(height: 1),
                              _MonthlyScheduleRow(
                                item: report.upcomingWindowScheduledItems[i],
                                spec: spec,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // 7. Focused Month Deep Dive: Cumulative Pace + Calendar Heatmap
                  HyperSectionLabel('FOCUSED MONTH · ${focusedLabel.toUpperCase()}'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Cumulative Pace & Month-End Projection',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              formatMinor(
                                report.focusedMonthPoint
                                    .combinedSpendFor(_spendMode),
                                spec,
                              ),
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        CumulativePaceLineChart(
                          days: report.focusedMonthDays,
                          spendMode: _spendMode,
                          currency: spec,
                          dailyLimitMinor: prefs.dailySpendLimitMinor,
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Divider(height: 1),
                        ),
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
                                fontWeight: FontWeight.w600,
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
                  const SizedBox(height: 18),

                  // 8. Bills & Fixed vs. Daily Spend Split
                  HyperSectionLabel('BILLS VS. DAILY SPEND (${_windowMonths}M)'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: BillsVsDailyChart(
                      data: billsVsDaily,
                      currency: spec,
                      periodLabel: '${_windowMonths}M',
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 9. Day-of-Week Spending Rhythm
                  const HyperSectionLabel('DAY-OF-WEEK SPENDING RHYTHM'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: WeekdayPatternBarChart(
                      points: report.weekdayPattern,
                      currency: spec,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 10. Category Breakdown across Window
                  HyperSectionLabel('CATEGORIES (${_windowMonths}M ACTUALS)'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: donutItems.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No category spending recorded in this window.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : Column(
                            children: [
                              Center(
                                child: CategoryDonutChart(
                                  categories: [
                                    for (final d in donutItems) d.item,
                                  ],
                                  centerAmountLabel: formatMinor(
                                    report.windowActualHeadlineSpendMinor,
                                    spec,
                                  ),
                                  centerSubtitle: '${_windowMonths}M Actual',
                                  size: 160,
                                ),
                              ),
                              const SizedBox(height: 14),
                              for (var i = 0;
                                  i < report.categories.length;
                                  i++) ...[
                                if (i > 0) const Divider(height: 1),
                                _MonthlyCategoryRow(
                                  slice: report.categories[i],
                                  color: donutItems[i].item.color,
                                  spec: spec,
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => CompactActivitiesScreen(
                                        initialAccountUuid:
                                            report.categories[i].accountUuid,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: 18),

                  // 11. Payment Sources (Wallets vs. Credit Cards)
                  if (report.paymentSources.isNotEmpty) ...[
                    const HyperSectionLabel('PAYMENT SOURCES'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          for (var i = 0;
                              i < report.paymentSources.length;
                              i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _MonthlyPaymentSourceRow(
                              source: report.paymentSources[i],
                              spec: spec,
                              fallbackColor:
                                  _monthlyPalette[i % _monthlyPalette.length],
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CompactActivitiesScreen(
                                    initialAccountUuid:
                                        report.paymentSources[i].accountUuid,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // 12. Top Merchants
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
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor: theme.colorScheme.primary
                                    .withValues(alpha: isDark ? 0.22 : 0.12),
                                foregroundColor: theme.colorScheme.primary,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              title: Text(
                                report.topMerchants[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${report.topMerchants[i].entryCount} txn${report.topMerchants[i].entryCount == 1 ? '' : 's'}',
                              ),
                              trailing: Text(
                                formatMinor(
                                  report.topMerchants[i].amountMinor,
                                  spec,
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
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
                    const SizedBox(height: 18),
                  ],

                  // 13. Income, PH Tax & Statutory Summary
                  if (hasTaxData) ...[
                    const HyperSectionLabel('TAX & STATUTORY DEDUCTIONS'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _ForecastLineRow(
                            icon: Icons.payments_outlined,
                            color: const Color(0xFF10B981),
                            label: 'Gross Income (${_windowMonths}M)',
                            value: formatMinor(
                              report.windowActualIncomeMinor,
                              spec,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _ForecastLineRow(
                            icon: Icons.account_balance_rounded,
                            color: const Color(0xFFDC2626),
                            label: 'Withholding Tax (BIR)',
                            value: formatMinor(
                              -report.taxWithholdingMinor,
                              spec,
                              showSign: true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _ForecastLineRow(
                            icon: Icons.shield_outlined,
                            color: const Color(0xFF2563EB),
                            label: 'Statutory (SSS / PhilHealth / Pag-IBIG)',
                            value: formatMinor(
                              -report.statutoryDeductionsMinor,
                              spec,
                              showSign: true,
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Divider(height: 1),
                          ),
                          _ForecastLineRow(
                            icon: Icons.savings_rounded,
                            color: const Color(0xFF059669),
                            label: 'Net Take-Home',
                            value: formatMinor(report.netTakeHomeMinor, spec),
                            valueColor: const Color(0xFF10B981),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // 14. Insights
                  if (report.insights.isNotEmpty) ...[
                    const HyperSectionLabel('KEY INSIGHTS'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < report.insights.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 16,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    report.insights[i],
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyHeroCard extends StatelessWidget {
  final MonthlyReportData report;
  final CurrencySpec spec;
  final bool isOled;

  const _MonthlyHeroCard({
    required this.report,
    required this.spec,
    required this.isOled,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final deltaPct = report.windowDeltaPercent;
    final deltaUp = report.windowDeltaMinor > 0;
    final savingsRate = report.windowSavingsRate;

    return HyperGlassCard(
      borderRadius: 26,
      tintColor: isOled ? null : theme.colorScheme.primary,
      elevated: true,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  report.hasProjection
                      ? '${report.windowMonths}-Month Spend (incl. Forecast)'
                      : '${report.windowMonths}-Month Total Spending',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (savingsRate != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: (savingsRate >= 0
                            ? const Color(0xFF10B981)
                            : theme.colorScheme.error)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    'Save ${savingsRate.round()}%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: savingsRate >= 0
                          ? const Color(0xFF10B981)
                          : theme.colorScheme.error,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatMinor(report.windowForecastSpendMinor, spec),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.0,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              if (deltaPct != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (deltaUp
                            ? theme.colorScheme.error
                            : const Color(0xFF10B981))
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${deltaUp ? '+' : ''}${deltaPct.round()}% vs prior ${report.windowMonths}M',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: deltaUp
                          ? theme.colorScheme.error
                          : const Color(0xFF10B981),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (report.hasProjection) ...[
            const SizedBox(height: 4),
            Text(
              '${formatMinor(report.windowActualHeadlineSpendMinor, spec)} actual + '
              '${formatMinor(report.windowProjectedHeadlineSpendMinor, spec)} projected',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _HeroMiniStat(
                  label: 'Monthly Avg',
                  value: formatMinor(report.monthlyAverageSpendMinor, spec),
                ),
              ),
              Expanded(
                child: _HeroMiniStat(
                  label: 'Income',
                  value: formatMinor(report.windowForecastIncomeMinor, spec),
                  valueColor: const Color(0xFF10B981),
                ),
              ),
              Expanded(
                child: _HeroMiniStat(
                  label: 'Net Flow',
                  value: formatMinor(
                    report.windowForecastNetMinor,
                    spec,
                    showSign: true,
                  ),
                  valueColor: report.windowForecastNetMinor >= 0
                      ? const Color(0xFF10B981)
                      : theme.colorScheme.error,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroMiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _HeroMiniStat({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              color: valueColor,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _ForecastLineRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final Color? valueColor;

  const _ForecastLineRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: valueColor,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _MonthlyScheduleRow extends StatelessWidget {
  final ProjectedScheduleItem item;
  final CurrencySpec spec;

  const _MonthlyScheduleRow({required this.item, required this.spec});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = scheduleKindColor(item.kind);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${formatHumanDate(item.date)} · ${scheduleKindLabel(item.kind)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatMinor(
              item.isInflow ? item.amountMinor : -item.amountMinor,
              spec,
              showSign: true,
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: item.isInflow ? const Color(0xFF10B981) : null,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthlyCategoryRow extends StatelessWidget {
  final ReportCategorySlice slice;
  final Color color;
  final CurrencySpec spec;
  final VoidCallback onTap;

  const _MonthlyCategoryRow({
    required this.slice,
    required this.color,
    required this.spec,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = (slice.shareFraction * 100).round();
    final deltaPct = slice.deltaPercent;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    slice.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '$pct% · ${slice.entryCount} txn${slice.entryCount == 1 ? '' : 's'}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (deltaPct != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: (slice.deltaMinor > 0
                          ? theme.colorScheme.error
                          : const Color(0xFF10B981))
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${slice.deltaMinor > 0 ? '+' : ''}${deltaPct.round()}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: slice.deltaMinor > 0
                        ? theme.colorScheme.error
                        : const Color(0xFF10B981),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(
              formatMinor(slice.amountMinor, spec),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyPaymentSourceRow extends StatelessWidget {
  final ReportPaymentSourceStat source;
  final CurrencySpec spec;
  final Color fallbackColor;
  final VoidCallback? onTap;

  const _MonthlyPaymentSourceRow({
    required this.source,
    required this.spec,
    required this.fallbackColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorFromHex(source.colorHex, fallback: fallbackColor);
    final pct = (source.shareFraction * 100).round();
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                source.isLiability
                    ? Icons.credit_card_rounded
                    : Icons.account_balance_wallet_rounded,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '$pct%',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                formatMinor(source.amountMinor, spec),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: source.shareFraction.clamp(0.0, 1.0),
              minHeight: 5,
              color: color,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
      ),
    );
  }
}
