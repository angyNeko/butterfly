// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/compact_ledger_view.dart';
import '../schedules/compact_schedules_view.dart';
import '../shared/ui_helpers.dart';
import 'compact_credit_activity_screen.dart';
import 'compact_weekly_report_screen.dart';
import 'report_glance_widgets.dart';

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
  final bool initialShowNext12MDues;

  const CompactMonthlyReportScreen({
    super.key,
    this.initialAnchorMonth,
    this.initialWindowMonths = 6,
    this.initialShowNext12MDues = false,
  });

  @override
  ConsumerState<CompactMonthlyReportScreen> createState() =>
      _CompactMonthlyReportScreenState();
}

enum _MonthlyChartMode { line, dues, bars }

class _CompactMonthlyReportScreenState
    extends ConsumerState<CompactMonthlyReportScreen> {
  late int _windowMonths = widget.initialShowNext12MDues
      ? 12
      : (ReportCalculator.supportedMonthlyWindows.contains(
          widget.initialWindowMonths,
        )
          ? widget.initialWindowMonths
          : 6);
  late DateTime _windowEndMonth = widget.initialShowNext12MDues
      ? DateTime(DateTime.now().year, DateTime.now().month + 11, 1)
      : DateTime(
          (widget.initialAnchorMonth ?? DateTime.now()).year,
          (widget.initialAnchorMonth ?? DateTime.now()).month,
          1,
        );
  late DateTime? _focusedMonth = widget.initialShowNext12MDues
      ? DateTime(DateTime.now().year, DateTime.now().month, 1)
      : null;
  ReportSpendMode _spendMode = ReportSpendMode.actual;
  ReportLedgerLens? _lensOverride;
  ReportProjectionBasis _projectionBasis =
      ReportProjectionBasis.historicalDailyAvg;
  late _MonthlyChartMode _chartMode = widget.initialShowNext12MDues
      ? _MonthlyChartMode.dues
      : _MonthlyChartMode.line;
  bool _includeCardDues = false;
  bool _includeOwesMeInPlanner = false;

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

  void _jumpToNext12Months() {
    final now = DateTime.now();
    setState(() {
      _windowMonths = 12;
      _windowEndMonth = DateTime(now.year, now.month + 11, 1);
      _focusedMonth = DateTime(now.year, now.month, 1);
      _chartMode = _MonthlyChartMode.dues;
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

    final activeLens = _lensOverride ?? prefs.defaultReportLens;

    final dailyBudgetDays = ref
            .watch(dailyBudgetMapProvider(rollupRange))
            .asData
            ?.value ??
        const <String, DailyBudgetDay>{};

    final report = ReportCalculator.buildMonthlyReport(
      windowEndMonth: _windowEndMonth,
      windowMonths: _windowMonths,
      focusedMonth: _focusedMonth,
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
      spendMode: _spendMode,
      lens: activeLens == ReportLedgerLens.creditCard
          ? ReportLedgerLens.cashFlow
          : activeLens,
      projectionBasis: _projectionBasis,
    );

    final creditReport = activeLens == ReportLedgerLens.creditCard
        ? ReportCalculator.buildCreditActivityReport(
            startDate: formatIsoDate(windowStart),
            endDate: formatIsoDate(windowEndDay),
            currencyCode: spec.code,
            rollups: rollups,
            accounts: accounts,
            balances: balances,
            merchants: merchants,
            groupByMonth: true,
          )
        : null;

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
    final hasTaxData = report.taxWithholdingMinor > 0 ||
        report.statutoryDeductionsMinor > 0;
    final weekBuckets = ReportGlance.groupFocusedMonthByWeek(
      report,
      weekStartDay: prefs.weekStartDay,
    );
    final duesOverride = _includeCardDues
        ? ReportCalculator.projectScheduledItemsInRange(
            range: DateRange(
              startDate: formatIsoDate(windowStart),
              endDate: formatIsoDate(windowEndDay),
            ),
            schedules: schedules,
            occurrences: occurrences,
            cadences: cadences,
            currencyCode: spec.code,
            includeCardPayments: true,
          )
        : null;
    final duesSeries = ReportGlance.buildMonthlyDuesSeries(
      report,
      overrideScheduledItems: duesOverride,
    );
    final focusedDuesPoint = duesSeries.firstWhere(
      (d) =>
          d.year == report.focusedMonth.year &&
          d.month == report.focusedMonth.month,
      orElse: () => duesSeries.last,
    );

    final accountGroups =
        ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final plannerResult = ReportGlance.buildMonthlyLimitPlan(
      report: report,
      today: today,
      balances: balances,
      accountGroups: accountGroups,
      peopleBalances: peopleBalances,
      includeOwesMe: _includeOwesMeInPlanner,
      currentDailyLimitMinor: prefs.dailySpendLimitMinor,
      spec: spec,
    );
    final dailyLimitPlan = plannerResult.plan;
    final owesMeMinor = plannerResult.owesMeMinor;

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Monthly Trends',
              actions: [
                Padding(
                  padding: EdgeInsets.only(right: isEndingAtCurrent ? 12 : 4),
                  child: ReportOptionsChip(
                    spendMode: _spendMode,
                    projectionBasis: _projectionBasis,
                    showProjectionBasis: report.hasProjection,
                    onTap: () => showReportOptionsSheet(
                      context,
                      spendMode: _spendMode,
                      projectionBasis: _projectionBasis,
                      showProjectionBasis: report.hasProjection,
                      onSpendModeChanged: (v) =>
                          setState(() => _spendMode = v),
                      onProjectionBasisChanged: (v) =>
                          setState(() => _projectionBasis = v),
                      weekStartDay: prefs.weekStartDay,
                      onWeekStartDayChanged: (day) {
                        ref.read(preferencesActionsProvider).setWeekStartDay(day);
                      },
                    ),
                  ),
                ),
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
                  // 1. 3M / 6M / 9M / 12M Horizon Selector + 1-tap Next 12M
                  Row(
                    children: [
                      Expanded(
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
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: Icon(
                          Icons.event_repeat_rounded,
                          size: 15,
                          color: theme.colorScheme.primary,
                        ),
                        label: const Text('Next 12M'),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        onPressed: _jumpToNext12Months,
                      ),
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
                  const SizedBox(height: 12),

                  // 2b. Reporting Lens Switcher (Cash Flow | Credit & BNPL | All Spend)
                  HyperReportLensSwitcher(
                    selected: activeLens,
                    onChanged: (lens) => setState(() => _lensOverride = lens),
                  ),
                  const SizedBox(height: 14),

                  if (activeLens == ReportLedgerLens.creditCard &&
                      creditReport != null)
                    CreditActivityReportBody(
                      report: creditReport,
                      spec: spec,
                      periodLabel: rangeLabel,
                    )
                  else ...[
                  // 3. Plain-English At-a-Glance Verdict
                  ReportVerdictBanner(
                    verdict: ReportGlance.forMonthly(report, spec),
                  ),
                  const SizedBox(height: 16),

                  // 4. Multi-Month Chart (Line / Dues / Bars) — graphs first
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      HyperSectionLabel(
                        '$_windowMonths-MONTH CASHFLOW & FORECAST',
                      ),
                      _ChartModeTogglePills(
                        mode: _chartMode,
                        onChanged: (v) => setState(() => _chartMode = v),
                      ),
                    ],
                  ),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: switch (_chartMode) {
                      _MonthlyChartMode.line => MultiMonthSpendLineChart(
                          months: report.months,
                          spendMode: _spendMode,
                          currency: spec,
                          focusedYear: report.focusedMonth.year,
                          focusedMonth: report.focusedMonth.month,
                          monthlyAverageMinor:
                              report.activeMonthlyAverageSpendMinor,
                          onSelectMonth: (y, m) => setState(() {
                            _focusedMonth = DateTime(y, m, 1);
                          }),
                        ),
                      _MonthlyChartMode.dues => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            MonthlyDuesBarChart(
                              months: duesSeries,
                              currency: spec,
                              focusedYear: report.focusedMonth.year,
                              focusedMonth: report.focusedMonth.month,
                              onSelectMonth: (y, m) => setState(() {
                                _focusedMonth = DateTime(y, m, 1);
                              }),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Divider(height: 1),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Dues in $shortFocusedLabel (${focusedDuesPoint.items.length})',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                FilterChip(
                                  label: const Text('Include card payments'),
                                  selected: _includeCardDues,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (v) =>
                                      setState(() => _includeCardDues = v),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (focusedDuesPoint.items.isEmpty) ...[
                              Text(
                                'No scheduled dues in $shortFocusedLabel.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FilledButton.tonalIcon(
                                  onPressed: () =>
                                      showScheduleEditorSheet(context, ref),
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('Add Bill / Installment'),
                                ),
                              ),
                            ] else ...[
                              for (var i = 0;
                                  i <
                                      focusedDuesPoint.items.length.clamp(0, 5);
                                  i++) ...[
                                if (i > 0) const Divider(height: 1),
                                _MonthlyDuePreviewRow(
                                  item: focusedDuesPoint.items[i],
                                  spec: spec,
                                ),
                              ],
                              if (focusedDuesPoint.items.length > 5)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '+${focusedDuesPoint.items.length - 5} more in $shortFocusedLabel',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      _MonthlyChartMode.bars => MultiMonthCashflowChart(
                          months: report.months,
                          spendMode: _spendMode,
                          currency: spec,
                          focusedYear: report.focusedMonth.year,
                          focusedMonth: report.focusedMonth.month,
                          projectionLabel:
                              _projectionBasis ==
                                      ReportProjectionBasis.dailyLimit
                                  ? 'My Budget'
                                  : 'Daily Avg',
                          onSelectMonth: (y, m) => setState(() {
                            _focusedMonth = DateTime(y, m, 1);
                          }),
                        ),
                    },
                  ),
                  const SizedBox(height: 18),

                  // 5. Hero Multi-Month Summary Card
                  _MonthlyHeroCard(
                    report: report,
                    spec: spec,
                    isOled: visual.isOled,
                  ),
                  const SizedBox(height: 18),

                  // 5b. Plain-English Daily Limit Planner
                  _DailyLimitPlannerCard(
                    plan: dailyLimitPlan,
                    spec: spec,
                    owesMeMinor: owesMeMinor,
                    includeOwesMe: _includeOwesMeInPlanner,
                    onToggleIncludeOwesMe: (v) =>
                        setState(() => _includeOwesMeInPlanner = v),
                    onApplyLimit: (minor) async {
                      await ref
                          .read(preferencesActionsProvider)
                          .setDailySpendLimit(minor);
                    },
                  ),
                  const SizedBox(height: 18),

                  // 6. Focused Month: By Week (expanded) + collapsible details
                  _SectionScopeHeader(
                    title: 'FOCUSED MONTH · ${focusedLabel.toUpperCase()}',
                    scopeLabel: shortFocusedLabel.toUpperCase(),
                    scopeColor: theme.colorScheme.primary,
                  ),
                  if (weekBuckets.isNotEmpty) ...[
                    _FocusedMonthWeeksCard(
                      shortFocusedLabel: shortFocusedLabel,
                      buckets: weekBuckets,
                      spec: spec,
                      onTapWeek: (weekStart) => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CompactWeeklyReportScreen(
                            initialWeekDate: weekStart,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 7. Collapsible Deep-Dive Sections (calm by default)
                  if (report.hasProjection) ...[
                    CollapsibleReportSection(
                      title: 'END-OF-MONTH ESTIMATE',
                      summary:
                          'Projected ${formatMinor(report.windowForecastSpendMinor, spec)} total',
                      child: _MonthlyProjectionCard(
                        report: report,
                        spec: spec,
                        today: today,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  CollapsibleReportSection(
                    title: 'DAILY CALENDAR & PACE ($shortFocusedLabel)',
                    summary:
                        '${report.focusedMonthNoSpendDays} no-spend · ${report.focusedMonthDaysOverLimit} over limit',
                    child: HyperGlassCard(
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
                                _projectionBasis ==
                                        ReportProjectionBasis.dailyLimit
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
                            weekStartDay: prefs.weekStartDay,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  CollapsibleReportSection(
                    title: 'FIXED BILLS VS. EVERYDAY ($shortFocusedLabel)',
                    summary:
                        'Bills ${formatMinor(focusedBillsVsDaily.billsMinor, spec)} · Everyday ${formatMinor(focusedBillsVsDaily.dailyMinor, spec)}',
                    child: HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: BillsVsDailyChart(
                        data: focusedBillsVsDaily,
                        currency: spec,
                        periodLabel: shortFocusedLabel,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 8. Day-of-Week Spending Rhythm
                  CollapsibleReportSection(
                    title: 'WEEKDAY PATTERN (${_windowMonths}M)',
                    summary: 'Tap to see which days of the week you spend most',
                    child: HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: WeekdayPatternBarChart(
                        points: report.weekdayPattern,
                        currency: spec,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (activeLens == ReportLedgerLens.cashFlow &&
                      report.debtPaymentsByAccount.isNotEmpty) ...[
                    HyperDebtPaymentsBreakdownCard(
                      totalMinor: report.windowActualDebtPaymentsMinor,
                      items: report.debtPaymentsByAccount,
                      spec: spec,
                      onOpenCreditActivity: () => setState(
                        () => _lensOverride = ReportLedgerLens.creditCard,
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // 9. Category Breakdown across Window
                  CollapsibleReportSection(
                    title: 'CATEGORIES (${_windowMonths}M)',
                    summary: report.categories.isEmpty
                        ? 'No category spending yet'
                        : 'Top: ${report.categories.first.name} (${formatMinor(report.categories.first.amountMinor, spec)}) · ${report.categories.length} total',
                    child: HyperGlassCard(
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
                                    onTap: () {
                                      final catUuid =
                                          report.categories[i].accountUuid;
                                      if (isDebtPaymentCategoryUuid(catUuid)) {
                                        setState(
                                          () => _lensOverride =
                                              ReportLedgerLens.creditCard,
                                        );
                                        return;
                                      }
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              CompactActivitiesScreen(
                                            initialAccountUuid: catUuid,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 11. Payment Sources (Wallets vs. Credit Cards)
                  if (report.paymentSources.isNotEmpty) ...[
                    CollapsibleReportSection(
                      title: 'PAYMENT SOURCES',
                      summary:
                          'Top: ${report.paymentSources.first.name} (${formatMinor(report.paymentSources.first.amountMinor, spec)}) · ${report.paymentSources.length} source${report.paymentSources.length == 1 ? '' : 's'}',
                      child: HyperGlassCard(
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
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 12. Top Merchants
                  if (report.topMerchants.isNotEmpty) ...[
                    CollapsibleReportSection(
                      title: 'TOP STORES & MERCHANTS',
                      summary:
                          'Top: ${report.topMerchants.first.name} (${formatMinor(report.topMerchants.first.amountMinor, spec)})',
                      child: HyperGlassCard(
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
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 13. Income, PH Tax & Statutory Summary
                  if (hasTaxData) ...[
                    CollapsibleReportSection(
                      title: 'TAX & STATUTORY DEDUCTIONS',
                      summary:
                          'Take-home: ${formatMinor(report.netTakeHomeMinor, spec)}',
                      child: HyperGlassCard(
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
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 14. Insights
                  if (report.insights.isNotEmpty) ...[
                    CollapsibleReportSection(
                      title: 'KEY INSIGHTS',
                      summary:
                          '${report.insights.length} insight${report.insights.length == 1 ? '' : 's'} · ${report.insights.first}',
                      child: HyperGlassCard(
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
                    ),
                  ],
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
                  label: 'Money In',
                  value: formatMinor(report.windowForecastIncomeMinor, spec),
                  valueColor: const Color(0xFF10B981),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HeroMiniStat(
                  label: 'Left Over',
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
          if (report.windowForecastIncomeMinor > 0 ||
              ReportGlance.safeToSpendPerDayForMonthly(report) != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            MoneyInVsOutBar(
              incomeMinor: report.windowForecastIncomeMinor,
              spendMinor: report.windowForecastSpendMinor,
              spec: spec,
              safePerDayMinor:
                  ReportGlance.safeToSpendPerDayForMonthly(report),
              isForecast: report.hasProjection,
            ),
          ],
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

class _FocusedMonthWeeksCard extends StatelessWidget {
  final String shortFocusedLabel;
  final List<MonthWeekBucket> buckets;
  final CurrencySpec spec;
  final ValueChanged<DateTime> onTapWeek;

  const _FocusedMonthWeeksCard({
    required this.shortFocusedLabel,
    required this.buckets,
    required this.spec,
    required this.onTapWeek,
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
          Row(
            children: [
              Expanded(
                child: Text(
                  'By Week ($shortFocusedLabel)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                'Tap week to inspect',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < buckets.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            () {
              final w = buckets[i];
              final mName = shortMonthNames[w.startDate.month - 1];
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

              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onTapWeek(w.startDate),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    'Week ${w.weekNumber} · $rangeText',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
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
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (w.incomeMinor > 0) ...[
                            Text(
                              '+${formatMinor(w.incomeMinor, spec)} in',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: const Color(0xFF10B981),
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            formatMinor(w.totalSpendMinor, spec),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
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
                  ),
                ),
              );
            }(),
          ],
        ],
      ),
    );
  }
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
            CategoryDeltaChip(slice: slice, spec: spec),
            if (slice.previousAmountMinor > 0 && slice.deltaMinor != 0)
              const SizedBox(width: 8),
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

class _ChartModeTogglePills extends StatelessWidget {
  final _MonthlyChartMode mode;
  final ValueChanged<_MonthlyChartMode> onChanged;

  const _ChartModeTogglePills({
    required this.mode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color:
            theme.colorScheme.onSurface.withValues(alpha: isDark ? 0.10 : 0.06),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in const [
            (_MonthlyChartMode.line, 'Line'),
            (_MonthlyChartMode.dues, 'Dues'),
            (_MonthlyChartMode.bars, 'Bars'),
          ])
            InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => onChanged(entry.$1),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: mode == entry.$1
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  entry.$2,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: mode == entry.$1
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MonthlyDuePreviewRow extends StatelessWidget {
  final ProjectedScheduleItem item;
  final CurrencySpec spec;

  const _MonthlyDuePreviewRow({required this.item, required this.spec});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isInst = item.kind == ScheduleKind.installment;
    final isCard = item.kind == ScheduleKind.cardPayment;
    final badgeColor = isCard
        ? const Color(0xFF0EA5E9)
        : (isInst ? const Color(0xFF8B5CF6) : const Color(0xFFF59E0B));
    final badgeLabel = isCard ? 'Card' : (isInst ? 'Inst.' : 'Bill');
    final dayLabel = item.date.length >= 10 ? item.date.substring(8, 10) : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 28,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              dayLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: badgeColor,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              badgeLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9.5,
                color: badgeColor,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatMinor(item.amountMinor, spec),
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyLimitPlannerCard extends StatelessWidget {
  final DailyLimitPlan plan;
  final CurrencySpec spec;
  final int owesMeMinor;
  final bool includeOwesMe;
  final ValueChanged<bool> onToggleIncludeOwesMe;
  final Future<void> Function(int newLimitMinor) onApplyLimit;

  const _DailyLimitPlannerCard({
    required this.plan,
    required this.spec,
    required this.owesMeMinor,
    required this.includeOwesMe,
    required this.onToggleIncludeOwesMe,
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
      padding: const EdgeInsets.all(16),
      tintColor: statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 17, color: statusColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'DAILY LIMIT PLANNER · ${plan.periodLabel.toUpperCase()}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Text(
                '${plan.remainingDays}d',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            plan.headline,
            style: theme.textTheme.titleSmall?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface
                  .withValues(alpha: isDark ? 0.06 : 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _PlannerMathRow(
                  label: 'Cash & Banks',
                  value: formatMinor(
                    plan.liquidCashMinor - (includeOwesMe ? owesMeMinor : 0),
                    spec,
                  ),
                ),
                if (includeOwesMe && owesMeMinor > 0) ...[
                  const SizedBox(height: 4),
                  _PlannerMathRow(
                    label: '+ Owes Me',
                    value: '+${formatMinor(owesMeMinor, spec)}',
                    valueColor: const Color(0xFF10B981),
                  ),
                ],
                if (plan.upcomingIncomeMinor > 0) ...[
                  const SizedBox(height: 4),
                  _PlannerMathRow(
                    label: '+ Expected Income',
                    value: '+${formatMinor(plan.upcomingIncomeMinor, spec)}',
                    valueColor: const Color(0xFF10B981),
                  ),
                ],
                const SizedBox(height: 4),
                _PlannerMathRow(
                  label: '− Upcoming Dues',
                  value: '-${formatMinor(plan.upcomingDuesMinor, spec)}',
                  valueColor: const Color(0xFFF59E0B),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Divider(height: 1),
                ),
                _PlannerMathRow(
                  label: '= Left for Everyday (${plan.remainingDays}d)',
                  value: formatMinor(plan.availableForEverydayMinor, spec),
                  bold: true,
                  valueColor: plan.availableForEverydayMinor <= 0
                      ? theme.colorScheme.error
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _PlannerStatPill(
                  label: 'Current Limit',
                  value: formatMinor(plan.currentDailyLimitMinor, spec),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PlannerStatPill(
                  label: '30d Daily Avg',
                  value: formatMinor(plan.dailyAvgSpendMinor, spec),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PlannerStatPill(
                  label: 'Safe Limit',
                  value: formatMinor(plan.safeDailyLimitMinor, spec),
                  highlightColor: statusColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (plan.safeDailyLimitMinor > 0 &&
                  plan.safeDailyLimitMinor != plan.currentDailyLimitMinor)
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await onApplyLimit(plan.safeDailyLimitMinor);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Daily limit updated to ${formatMinor(plan.safeDailyLimitMinor, spec)}/day',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: Text(
                    'Set to ${formatMinor(plan.safeDailyLimitMinor, spec)}/day',
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => _showAdjustDailyLimitSheet(
                  context,
                  currentLimitMinor: plan.currentDailyLimitMinor,
                  safeLimitMinor: plan.safeDailyLimitMinor,
                  spec: spec,
                  onSave: onApplyLimit,
                ),
                icon: const Icon(Icons.edit_rounded, size: 15),
                label: const Text('Adjust'),
              ),
              if (owesMeMinor > 0)
                FilterChip(
                  label: Text(
                    'Include Owes Me (+${formatMinor(owesMeMinor, spec)})',
                  ),
                  selected: includeOwesMe,
                  visualDensity: VisualDensity.compact,
                  onSelected: onToggleIncludeOwesMe,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlannerMathRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  const _PlannerMathRow({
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
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            color: valueColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _PlannerStatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color? highlightColor;

  const _PlannerStatPill({
    required this.label,
    required this.value,
    this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: highlightColor != null
            ? highlightColor!.withValues(alpha: 0.14)
            : theme.colorScheme.onSurface
                .withValues(alpha: isDark ? 0.06 : 0.04),
        borderRadius: BorderRadius.circular(12),
        border: highlightColor != null
            ? Border.all(color: highlightColor!.withValues(alpha: 0.35))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              color: highlightColor ?? theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w900,
                color: highlightColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showAdjustDailyLimitSheet(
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
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        24 + MediaQuery.of(ctx).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HyperSheetHandle(),
          Text(
            'Adjust Daily Spending Limit',
            style: Theme.of(ctx)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (safeLimitMinor > 0) ...[
            const SizedBox(height: 4),
            Text(
              'Suggested safe limit: ${formatMinor(safeLimitMinor, spec)}/day',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Daily Limit',
              prefixText: '${spec.symbol} ',
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () async {
              final parsed = Money.tryParse(ctrl.text, spec);
              if (parsed == null || parsed.minor <= 0) return;
              await onSave(parsed.minor);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Daily Limit'),
          ),
        ],
      ),
    ),
  );
}
