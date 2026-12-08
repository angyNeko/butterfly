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

    final shortFocusedLabel =
        '${shortMonthNames[report.focusedMonth.month - 1]} \'${(report.focusedMonth.year % 100).toString().padLeft(2, '0')}';

    // Build Bills vs Daily Spend for BOTH the focused month (paid + upcoming)
    // and the full multi-month window (paid + upcoming), reconciling any extra
    // manually tagged fixed expenses so the item rows always explain the bar.
    final todayIso = formatIsoDate(today);
    final focusedBillsVsDaily = _buildBillsVsDailyData(
      actualBillsMinor: report.focusedMonthPoint.actualBillsMinor,
      billsMinor: report.focusedMonthPoint.combinedBillsMinor,
      dailyMinor: report.focusedMonthPoint.combinedDiscretionaryMinor,
      scheduledItems: report.focusedMonthScheduledItems,
      todayIso: todayIso,
    );
    final windowBillsVsDaily = _buildBillsVsDailyData(
      actualBillsMinor: report.windowActualBillsMinor,
      billsMinor: report.windowTotalBillsMinor,
      dailyMinor: report.windowTotalDiscretionaryMinor,
      scheduledItems: report.windowScheduledItems,
      todayIso: todayIso,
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
                      projectionLabel:
                          _projectionBasis == ReportProjectionBasis.dailyLimit
                              ? 'Daily Limit'
                              : 'Avg Spend',
                      onSelectMonth: (y, m) => setState(() {
                        _focusedMonth = DateTime(y, m, 1);
                      }),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 6. Crystal-Clear Spending & Cashflow Projection Breakdown
                  if (report.hasProjection) ...[
                    _SectionScopeHeader(
                      title: 'HOW THE PROJECTION ADDS UP',
                      scopeLabel: report.projectedMonths.length == 1
                          ? '${shortMonthNames[report.projectedMonths.first.month - 1].toUpperCase()} ${report.projectedMonths.first.year}'
                          : '${_windowMonths}M FORECAST',
                      scopeColor: const Color(0xFF6366F1),
                    ),
                    _MonthlyProjectionCard(
                      report: report,
                      spec: spec,
                      today: today,
                    ),
                    const SizedBox(height: 18),
                  ],

                  // 7. Focused Month Deep Dive: Bills Split + Pace + Calendar
                  _SectionScopeHeader(
                    title: 'FOCUSED MONTH · ${focusedLabel.toUpperCase()}',
                    scopeLabel: shortFocusedLabel.toUpperCase(),
                    scopeColor: theme.colorScheme.primary,
                  ),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Bills vs. Daily Spend ($shortFocusedLabel)',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (report.focusedMonthPoint.hasProjection)
                              Text(
                                'Paid + Projected',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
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
                  const SizedBox(height: 12),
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
                          projectionLabel:
                              _projectionBasis == ReportProjectionBasis.dailyLimit
                                  ? 'Daily Limit'
                                  : 'Avg Spend',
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

                  // 8. Window-Wide Bills & Fixed vs. Daily Spend Split
                  _SectionScopeHeader(
                    title: 'BILLS VS. DAILY SPEND',
                    scopeLabel: '${_windowMonths}M WINDOW',
                  ),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: BillsVsDailyChart(
                      data: windowBillsVsDaily,
                      currency: spec,
                      periodLabel: '${_windowMonths}M',
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 9. Day-of-Week Spending Rhythm
                  _SectionScopeHeader(
                    title: 'DAY-OF-WEEK SPENDING RHYTHM',
                    scopeLabel: '${_windowMonths}M WINDOW',
                  ),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: WeekdayPatternBarChart(
                      points: report.weekdayPattern,
                      currency: spec,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 10. Category Breakdown across Window
                  _SectionScopeHeader(
                    title: 'CATEGORIES',
                    scopeLabel: '${_windowMonths}M ACTUALS',
                  ),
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
    final isDark = theme.brightness == Brightness.dark;
    final deltaPct = report.displayDeltaPercent;
    final deltaUp = report.windowDeltaMinor > 0;
    final savingsRate = report.windowSavingsRate;
    final billsPct = (report.windowBillsShareFraction * 100).round();
    final billsColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);
    final avgLabel = report.activeMonthCount < report.windowMonths
        ? 'Avg (${report.activeMonthCount} active mo)'
        : 'Monthly Avg';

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
                  label: avgLabel,
                  value: formatMinor(
                    report.activeMonthlyAverageSpendMinor,
                    spec,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HeroMiniStat(
                  label: report.windowTotalBillsMinor > 0
                      ? 'Bills & Fixed ($billsPct%)'
                      : 'Bills & Fixed',
                  value: formatMinor(report.windowTotalBillsMinor, spec),
                  valueColor:
                      report.windowTotalBillsMinor > 0 ? billsColor : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _HeroMiniStat(
                  label: 'Income',
                  value: formatMinor(report.windowForecastIncomeMinor, spec),
                  valueColor: const Color(0xFF10B981),
                ),
              ),
              const SizedBox(width: 10),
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

BillsVsDailyData _buildBillsVsDailyData({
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
    // Match ReportCalculator's bill accounting: past unconfirmed pending items
    // are not included in projectedBillsMinor, and paid schedules only belong
    // to actualBillsMinor when fixed/bill ledger entries were recorded.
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
    final String statusSuffix;
    if (v.paidCount > 0 && v.pendingCount > 0) {
      statusSuffix = ' (${v.paidCount} paid, ${v.pendingCount} due)';
    } else if (v.paidCount > 0) {
      statusSuffix = ' (Paid)';
    } else {
      statusSuffix = ' (Due)';
    }
    items.add(
      BillBreakdownItem(
        title: '${e.key}$statusSuffix',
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

class _SectionScopeHeader extends StatelessWidget {
  final String title;
  final String scopeLabel;
  final Color? scopeColor;

  const _SectionScopeHeader({
    required this.title,
    required this.scopeLabel,
    this.scopeColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pillColor = scopeColor ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Expanded(child: HyperSectionLabel(title)),
        Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
          decoration: BoxDecoration(
            color: pillColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            scopeLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              color: pillColor,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _MonthlyProjectionCard extends StatefulWidget {
  final MonthlyReportData report;
  final CurrencySpec spec;
  final DateTime today;

  const _MonthlyProjectionCard({
    required this.report,
    required this.spec,
    required this.today,
  });

  @override
  State<_MonthlyProjectionCard> createState() => _MonthlyProjectionCardState();
}

class _MonthlyProjectionCardState extends State<_MonthlyProjectionCard> {
  bool _showFullWindow = false;
  bool _showAllScheduled = false;

  String _dateRangeLabel({
    required DateTime startMonth,
    required DateTime endMonth,
    required int remainingDays,
  }) {
    final tomorrow = widget.today.add(const Duration(days: 1));
    final firstDay =
        startMonth.isAfter(tomorrow) ? startMonth : tomorrow;
    final lastDay = ReportCalculator.endOfMonth(endMonth.year, endMonth.month);
    if (remainingDays <= 0 || firstDay.isAfter(lastDay)) {
      return 'Scheduled items remaining';
    }
    final sm = shortMonthNames[firstDay.month - 1];
    final em = shortMonthNames[lastDay.month - 1];
    final span = firstDay.year == lastDay.year && firstDay.month == lastDay.month
        ? '$sm ${firstDay.day} – ${lastDay.day}'
        : '$sm ${firstDay.day} – $em ${lastDay.day}';
    return '$span · $remainingDays day${remainingDays == 1 ? '' : 's'} left';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final report = widget.report;
    final spec = widget.spec;
    final isDiscretionary = report.spendMode == ReportSpendMode.discretionary;

    final projectedMonths = report.projectedMonths;
    final canToggleScope =
        projectedMonths.length > 1 && report.focusedMonthPoint.hasProjection;
    final singleProjected = projectedMonths.length == 1
        ? projectedMonths.first
        : null;

    // Decide whether we're inspecting one focused month or the full window.
    final MonthlyBucketPoint? targetMonth;
    if (canToggleScope && !_showFullWindow) {
      targetMonth = report.focusedMonthPoint;
    } else if (singleProjected != null) {
      targetMonth = singleProjected;
    } else {
      targetMonth = null;
    }

    final scopeTitle = targetMonth != null
        ? '${shortMonthNames[targetMonth.month - 1]} ${targetMonth.year}'
        : '${report.windowMonths}M Window';

    final int actualDisc;
    final int actualBills;
    final int projDisc;
    final int projBills;
    final int projIncome;
    final int actualIncome;
    final int remainingDays;
    final DateTime spanStartMonth;
    final DateTime spanEndMonth;
    final List<ProjectedScheduleItem> upcomingItems;

    if (targetMonth != null) {
      final ym =
          '${targetMonth.year.toString().padLeft(4, '0')}-${targetMonth.month.toString().padLeft(2, '0')}';
      actualDisc = targetMonth.actualDiscretionaryMinor;
      actualBills = targetMonth.actualBillsMinor;
      actualIncome = targetMonth.actualIncomeMinor;
      projDisc = targetMonth.projectedDiscretionaryMinor;
      projBills = targetMonth.projectedBillsMinor;
      projIncome = targetMonth.projectedIncomeMinor;
      remainingDays = targetMonth.remainingFutureDays;
      spanStartMonth = DateTime(targetMonth.year, targetMonth.month, 1);
      spanEndMonth = spanStartMonth;
      upcomingItems = report.upcomingWindowScheduledItems
          .where((s) => s.date.startsWith(ym))
          .toList(growable: false);
    } else {
      actualDisc = report.windowActualDiscretionaryMinor;
      actualBills = report.windowActualBillsMinor;
      actualIncome = report.windowActualIncomeMinor;
      projDisc = report.windowProjectedDiscretionaryMinor;
      projBills = report.windowProjectedBillsMinor;
      projIncome = report.windowProjectedIncomeMinor;
      remainingDays = report.windowRemainingFutureDays;
      spanStartMonth = projectedMonths.isNotEmpty
          ? DateTime(projectedMonths.first.year, projectedMonths.first.month, 1)
          : report.windowStartMonth;
      spanEndMonth = projectedMonths.isNotEmpty
          ? DateTime(projectedMonths.last.year, projectedMonths.last.month, 1)
          : report.windowEndMonth;
      upcomingItems = report.upcomingWindowScheduledItems;
    }

    final actualShown = isDiscretionary ? actualDisc : (actualDisc + actualBills);
    final projBillsIncluded = isDiscretionary ? 0 : projBills;
    final totalProjectedSpend = projDisc + projBillsIncluded;
    final totalForecastSpend = actualShown + totalProjectedSpend;
    final totalBillsAll = actualBills + projBills;
    final totalAllSpend = actualDisc + actualBills + projDisc + projBills;
    final billsSharePct = totalAllSpend > 0
        ? ((totalBillsAll / totalAllSpend) * 100).round()
        : 0;
    final upcomingBillCount = upcomingItems.where((s) => s.isOutflow).length;

    final basisLabel =
        report.projectionBasis == ReportProjectionBasis.dailyLimit
            ? 'Daily Limit'
            : '30d Avg';
    final rateText = formatMinor(report.projectionDailyRateMinor, spec);
    final spanChipText = _dateRangeLabel(
      startMonth: spanStartMonth,
      endMonth: spanEndMonth,
      remainingDays: remainingDays,
    );

    final visibleScheduleCount = _showAllScheduled
        ? upcomingItems.length
        : (upcomingItems.length > 6 ? 6 : upcomingItems.length);

    final billsColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);

    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canToggleScope) ...[
            HyperSegmentedControl<bool>(
              selected: _showFullWindow,
              onChanged: (v) => setState(() {
                _showFullWindow = v;
                _showAllScheduled = false;
              }),
              segments: [
                HyperSegment(
                  value: false,
                  label:
                      '${shortMonthNames[report.focusedMonthPoint.month - 1]} ${report.focusedMonthPoint.year}',
                ),
                HyperSegment(
                  value: true,
                  label: 'All ${projectedMonths.length} Forecast Mos',
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          // Date span & rate pills so the user immediately sees the inputs
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _FormulaPill(
                icon: Icons.calendar_today_rounded,
                label: spanChipText,
                color: const Color(0xFF6366F1),
              ),
              _FormulaPill(
                icon: Icons.speed_rounded,
                label: '$basisLabel: $rateText/day',
                color: theme.colorScheme.primary,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Step-by-step reconciliation ladder
          _ForecastStepRow(
            icon: Icons.receipt_long_rounded,
            color: theme.colorScheme.primary,
            label: 'Already spent in $scopeTitle',
            subtitle: !isDiscretionary && actualBills > 0
                ? 'Daily ${formatMinor(actualDisc, spec)} · Bills paid ${formatMinor(actualBills, spec)}'
                : 'Actual recorded spend so far',
            value: formatMinor(actualShown, spec),
          ),
          const SizedBox(height: 10),
          _ForecastStepRow(
            icon: Icons.trending_up_rounded,
            color: const Color(0xFF6366F1),
            label: '+ Projected daily spend',
            subtitle: '$remainingDays remaining day${remainingDays == 1 ? '' : 's'} × $rateText/day ($basisLabel)',
            value: '+${formatMinor(projDisc, spec)}',
          ),
          const SizedBox(height: 10),
          _ForecastStepRow(
            icon: Icons.event_repeat_rounded,
            color: const Color(0xFFF59E0B),
            label: upcomingBillCount > 0
                ? '+ Remaining bills & loans ($upcomingBillCount)'
                : '+ Remaining bills & loans',
            subtitle: isDiscretionary
                ? 'Excluded while in Daily Budget mode (${formatMinor(projBills, spec)} due)'
                : (upcomingBillCount > 0
                    ? 'Unpaid scheduled outflows due in $scopeTitle'
                    : 'No unpaid bills remaining in $scopeTitle'),
            value: isDiscretionary
                ? 'Excluded'
                : '+${formatMinor(projBills, spec)}',
            dimmed: isDiscretionary,
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1),
          ),

          // Total Projected Spend Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '= Projected $scopeTitle Spend',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Remaining projection: ${formatMinor(totalProjectedSpend, spec)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatMinor(totalForecastSpend, spec),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),

          // Highlighted Bills Share summary banner
          if (!isDiscretionary && totalBillsAll > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: billsColor.withValues(alpha: isDark ? 0.14 : 0.09),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: billsColor.withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.pie_chart_rounded, size: 17, color: billsColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bills & Loans in $scopeTitle: $billsSharePct% of total',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: billsColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${formatMinor(actualBills, spec)} paid + ${formatMinor(projBills, spec)} upcoming',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatMinor(totalBillsAll, spec),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: billsColor,
                      fontWeight: FontWeight.w900,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (projIncome > 0 || actualIncome > 0) ...[
            const SizedBox(height: 10),
            _ForecastStepRow(
              icon: Icons.payments_rounded,
              color: const Color(0xFF10B981),
              label: 'Expected recurring income',
              subtitle: actualIncome > 0
                  ? '${formatMinor(actualIncome, spec)} received + ${formatMinor(projIncome, spec)} upcoming'
                  : 'Scheduled inflows remaining in $scopeTitle',
              value: formatMinor(projIncome, spec, showSign: true),
              valueColor: const Color(0xFF10B981),
            ),
          ],

          // Per-month forecast mini-breakdown when viewing multiple future months
          if (targetMonth == null && projectedMonths.length > 1) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
            Text(
              'Projection by month',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < projectedMonths.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              Builder(
                builder: (context) {
                  final pm = projectedMonths[i];
                  final mLabel = '${shortMonthNames[pm.month - 1]} ${pm.year}';
                  final pmProj = pm.projectedSpendFor(report.spendMode);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$mLabel (${pm.remainingFutureDays}d)',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                isDiscretionary
                                    ? 'Daily est. ${formatMinor(pm.projectedDiscretionaryMinor, spec)}'
                                    : 'Daily ${formatMinor(pm.projectedDiscretionaryMinor, spec)} + Bills ${formatMinor(pm.projectedBillsMinor, spec)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '+${formatMinor(pmProj, spec)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],

          if (upcomingItems.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
            Text(
              'Upcoming scheduled items in $scopeTitle (${upcomingItems.length})',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < visibleScheduleCount; i++) ...[
              if (i > 0) const Divider(height: 1),
              _MonthlyScheduleRow(
                item: upcomingItems[i],
                spec: spec,
              ),
            ],
            if (upcomingItems.length > 6) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: () =>
                      setState(() => _showAllScheduled = !_showAllScheduled),
                  icon: Icon(
                    _showAllScheduled
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _showAllScheduled
                        ? 'Show fewer'
                        : 'Show all ${upcomingItems.length} scheduled items',
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _FormulaPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _FormulaPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastStepRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String subtitle;
  final String value;
  final Color? valueColor;
  final bool dimmed;

  const _ForecastStepRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.subtitle,
    required this.value,
    this.valueColor,
    this.dimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Opacity(
      opacity: dimmed ? 0.55 : 1.0,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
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
