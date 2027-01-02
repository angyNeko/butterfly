// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/compact_ledger_view.dart';
import '../shared/ui_helpers.dart';
import 'compact_credit_activity_screen.dart';
import 'report_glance_widgets.dart';

const List<String> _shortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<Color> _weeklyPalette = [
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

/// Dedicated Weekly Report screen supporting past weeks, current week (actuals
/// + projected remainder), and future weeks (forecast from daily spend average
/// / limit + scheduled bills, installments, and recurring income).
class CompactWeeklyReportScreen extends ConsumerStatefulWidget {
  final DateTime? initialWeekDate;

  const CompactWeeklyReportScreen({super.key, this.initialWeekDate});

  @override
  ConsumerState<CompactWeeklyReportScreen> createState() =>
      _CompactWeeklyReportScreenState();
}

class _CompactWeeklyReportScreenState
    extends ConsumerState<CompactWeeklyReportScreen> {
  late DateTime _anchorDate = ReportCalculator.dateOnly(
    widget.initialWeekDate ?? DateTime.now(),
  );
  ReportSpendMode _spendMode = ReportSpendMode.discretionary;
  ReportLedgerLens? _lensOverride;
  ReportProjectionBasis _projectionBasis =
      ReportProjectionBasis.historicalDailyAvg;

  void _shiftWeek(int deltaWeeks) {
    setState(() {
      _anchorDate = _anchorDate.add(Duration(days: 7 * deltaWeeks));
    });
  }

  void _jumpToCurrentWeek() {
    setState(() {
      _anchorDate = ReportCalculator.dateOnly(DateTime.now());
    });
  }

  String _formatWeekRangeLabel(DateTime start, DateTime end) {
    final sm = shortMonthNames[start.month - 1];
    final em = shortMonthNames[end.month - 1];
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
    final isDark = theme.brightness == Brightness.dark;
    final visual = HyperVisualTheme.of(context);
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
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final schedules = ref.watch(allSchedulesProvider).asData?.value ?? const [];
    final occurrences =
        ref.watch(allScheduleOccurrencesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];

    // Fetch current + previous week rollups (cached in `daily_ledger_rollups`
    // for completed past days, live for today).
    final prevWeekStart = weekStart.subtract(const Duration(days: 7));
    final weekEnd = weekStart.add(const Duration(days: 6));
    final rollupRange = DateRange(
      startDate: formatIsoDate(prevWeekStart),
      endDate: formatIsoDate(weekEnd),
    );
    final rollupsAsync = ref.watch(dailyRollupsProvider(rollupRange));
    final rollups = rollupsAsync.asData?.value ?? const <DailyRollupBucket>[];

    // Trailing 30-day baseline rollups for accurate daily discretionary forecast.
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
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];

    final dailyBudgetDays = ref
            .watch(dailyBudgetMapProvider(rollupRange))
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
      spendMode: _spendMode,
      lens: activeLens == ReportLedgerLens.creditCard
          ? ReportLedgerLens.cashFlow
          : activeLens,
      projectionBasis: _projectionBasis,
      weekStartDay: weekStartDay,
    );

    final creditReport = activeLens == ReportLedgerLens.creditCard
        ? ReportCalculator.buildCreditActivityReport(
            startDate: formatIsoDate(weekStart),
            endDate: formatIsoDate(weekEnd),
            currencyCode: spec.code,
            rollups: rollups,
            accounts: accounts,
            balances: balances,
            merchants: merchants,
          )
        : null;

    final rangeLabel = _formatWeekRangeLabel(report.weekStart, report.weekEnd);
    final periodBadge = switch (report.periodState) {
      ReportPeriodState.past => ('Completed', theme.colorScheme.secondary),
      ReportPeriodState.current => ('This Week', theme.colorScheme.primary),
      ReportPeriodState.future => ('Forecast', const Color(0xFF6366F1)),
    };

    final donutItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < report.categories.length; i++) {
      final c = report.categories[i];
      final color = colorFromHex(
        c.colorHex,
        fallback: _weeklyPalette[i % _weeklyPalette.length],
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

    final todayIso = formatIsoDate(today);
    final billBreakdown = <BillBreakdownItem>[];
    final scheduledOutflows = report.scheduledItems
        .where(
          (s) =>
              s.isOutflow &&
              !s.isSkipped &&
              !(s.isPending && s.date.compareTo(todayIso) < 0) &&
              !(s.isPaid && report.actualBillsMinor <= 0),
        )
        .toList();
    final totalBillsInChart = report.actualBillsMinor + report.projectedBillsMinor;
    final billSum = scheduledOutflows.fold<int>(0, (s, e) => s + e.amountMinor);
    final denom =
        totalBillsInChart > billSum ? totalBillsInChart : (billSum > 0 ? billSum : 1);
    for (final s in scheduledOutflows) {
      billBreakdown.add(
        BillBreakdownItem(
          title: s.isPaid ? '${s.title} (Paid)' : '${s.title} (Due)',
          amountMinor: s.amountMinor,
          isInstallment: s.kind == ScheduleKind.installment,
          shareOfBills: (s.amountMinor / denom).clamp(0.0, 1.0),
        ),
      );
    }
    if (totalBillsInChart > billSum) {
      billBreakdown.add(
        BillBreakdownItem(
          title: 'Other fixed & tagged bills',
          amountMinor: totalBillsInChart - billSum,
          isInstallment: false,
          shareOfBills:
              ((totalBillsInChart - billSum) / denom).clamp(0.0, 1.0),
        ),
      );
    }
    final billsVsDaily = BillsVsDailyData(
      billsMinor: totalBillsInChart,
      dailyMinor:
          report.actualDiscretionaryMinor + report.projectedDiscretionaryMinor,
      items: billBreakdown,
    );

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Weekly Activity',
              actions: [
                Padding(
                  padding: EdgeInsets.only(right: isThisWeek ? 12 : 4),
                  child: ReportOptionsChip(
                    spendMode: _spendMode,
                    projectionBasis: _projectionBasis,
                    showProjectionBasis:
                        report.periodState != ReportPeriodState.past,
                    onTap: () => showReportOptionsSheet(
                      context,
                      spendMode: _spendMode,
                      projectionBasis: _projectionBasis,
                      showProjectionBasis:
                          report.periodState != ReportPeriodState.past,
                      onSpendModeChanged: (v) =>
                          setState(() => _spendMode = v),
                      onProjectionBasisChanged: (v) =>
                          setState(() => _projectionBasis = v),
                      weekStartDay: weekStartDay,
                      onWeekStartDayChanged: (day) {
                        ref.read(preferencesActionsProvider).setWeekStartDay(day);
                      },
                    ),
                  ),
                ),
                if (!isThisWeek)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: TextButton(
                      onPressed: _jumpToCurrentWeek,
                      child: const Text('This Week'),
                    ),
                  ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
              sliver: SliverList.list(
                children: [
                  // 1. Week Selector Pill (Past, Current, AND Future weeks)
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
                          tooltip: 'Previous week',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => _shiftWeek(-1),
                        ),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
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
                              if (report.periodState ==
                                  ReportPeriodState.future) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6366F1)
                                        .withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    'Forecast',
                                    style:
                                        theme.textTheme.labelSmall?.copyWith(
                                      color: const Color(0xFF6366F1),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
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
                  const SizedBox(height: 12),

                  // 1b. Reporting Lens Switcher (Cash Flow | Credit & BNPL | All Spend)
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
                  // 2. Plain-English At-a-Glance Verdict
                  ReportVerdictBanner(
                    verdict: ReportGlance.forWeekly(report, spec),
                  ),
                  const SizedBox(height: 16),

                  // 3. Daily Spending + Forecast Bar Chart (graphs first)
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
                              ? 'My Budget'
                              : 'Daily Avg',
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 4. Cumulative Weekly Budget Pace Line Chart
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
                              ? 'My Budget'
                              : 'Daily Avg',
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 5. Hero Summary & WoW Comparison Card
                  _WeeklyHeroCard(
                    report: report,
                    spec: spec,
                    badgeLabel: periodBadge.$1,
                    badgeColor: periodBadge.$2,
                    isOled: visual.isOled,
                  ),
                  const SizedBox(height: 18),

                  // 5b. Day-by-Day Budgets & Projected vs. Actual Variance
                  const HyperSectionLabel('DAY-BY-DAY BUDGETS'),
                  WeeklyDayBudgetBreakdownCard(
                    days: report.days,
                    dailyBudgetDays: dailyBudgetDays,
                    resolveDayBudgetMinor: (iso) =>
                        dailyBudgetDays[iso]?.budgetMinor ??
                        prefs.dailyLimitForDate(iso),
                    spec: spec,
                    onEditDayBudget: (day, existing) async {
                      final currentBudget = existing?.budgetMinor ??
                          prefs.dailyLimitForDate(day.isoDate);
                      final result = await showDailyBudgetDayEditSheet(
                        context,
                        date: day.date,
                        currentBudgetMinor: currentBudget,
                        templateBudgetMinor:
                            prefs.userDailyLimitForDate(day.date),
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
                  const SizedBox(height: 18),

                  // 6. Spending Projection (collapsible; Dues shown only if opted in)
                  if (report.hasProjection &&
                      report.periodState != ReportPeriodState.past) ...[
                    CollapsibleReportSection(
                      title: 'END-OF-WEEK ESTIMATE',
                      summary:
                          'Projected ${formatMinor(report.forecastTotalSpendMinor, spec)} this week',
                      child: HyperGlassCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _ProjectionBreakdownRow(
                              icon: Icons.receipt_long_rounded,
                              color: theme.colorScheme.primary,
                              label: 'Already spent this week',
                              value: formatMinor(
                                report.actualHeadlineSpendMinor,
                                spec,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _ProjectionBreakdownRow(
                              icon: Icons.trending_up_rounded,
                              color: const Color(0xFF6366F1),
                              label:
                                  '+ Projected daily (${report.futureDays}d × ${formatMinor(report.projectionDailyRateMinor, spec)})',
                              value:
                                  '+${formatMinor(report.projectedDiscretionaryMinor, spec)}',
                            ),
                            if (_spendMode == ReportSpendMode.actual) ...[
                              const SizedBox(height: 8),
                              _ProjectionBreakdownRow(
                                icon: Icons.event_repeat_rounded,
                                color: const Color(0xFFF59E0B),
                                label: '+ Upcoming scheduled bills & loans',
                                value:
                                    '+${formatMinor(report.projectedBillsMinor, spec)}',
                              ),
                            ],
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 10),
                              child: Divider(height: 1),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '= Projected Weekly Total',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  formatMinor(
                                    report.forecastTotalSpendMinor,
                                    spec,
                                  ),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (report.projectedIncomeMinor > 0) ...[
                              const SizedBox(height: 8),
                              _ProjectionBreakdownRow(
                                icon: Icons.payments_rounded,
                                color: const Color(0xFF10B981),
                                label: 'Expected recurring income',
                                value: formatMinor(
                                  report.projectedIncomeMinor,
                                  spec,
                                  showSign: true,
                                ),
                                valueColor: const Color(0xFF10B981),
                              ),
                            ],
                            if (_spendMode == ReportSpendMode.actual &&
                                report.scheduledItems.isNotEmpty) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Divider(height: 1),
                              ),
                              Text(
                                'Scheduled in this week (${report.scheduledItems.length})',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              for (var i = 0;
                                  i < report.scheduledItems.length;
                                  i++) ...[
                                if (i > 0) const Divider(height: 1),
                                _ScheduledEventTile(
                                  item: report.scheduledItems[i],
                                  spec: spec,
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 7. Bills & Fixed vs. Daily Spend Split (only when opted in)
                  if (_spendMode == ReportSpendMode.actual &&
                      billsVsDaily.billsMinor > 0) ...[
                    CollapsibleReportSection(
                      title: 'FIXED BILLS VS. EVERYDAY SPENDING',
                      summary:
                          'Bills ${formatMinor(billsVsDaily.billsMinor, spec)} vs. Everyday ${formatMinor(billsVsDaily.dailyMinor, spec)}',
                      child: HyperGlassCard(
                        padding: const EdgeInsets.all(16),
                        child: BillsVsDailyChart(
                          data: billsVsDaily,
                          currency: spec,
                          periodLabel: 'week',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (activeLens == ReportLedgerLens.cashFlow &&
                      report.debtPaymentsByAccount.isNotEmpty) ...[
                    HyperDebtPaymentsBreakdownCard(
                      totalMinor: report.actualDebtPaymentsMinor,
                      items: report.debtPaymentsByAccount,
                      spec: spec,
                      onOpenCreditActivity: () => setState(
                        () => _lensOverride = ReportLedgerLens.creditCard,
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // 8. Category Breakdown (with WoW deltas)
                  if (report.periodState != ReportPeriodState.future) ...[
                    const HyperSectionLabel('CATEGORY BREAKDOWN'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: donutItems.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No expenses logged in this week.',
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
                                      report.actualHeadlineSpendMinor,
                                      spec,
                                    ),
                                    centerSubtitle: 'Actual',
                                    size: 152,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                for (var i = 0;
                                    i < report.categories.length;
                                    i++) ...[
                                  if (i > 0) const Divider(height: 1),
                                  _CategoryDeltaRow(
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
                    const SizedBox(height: 18),
                  ],

                  // 9. Payment Sources (Wallets vs Credit Cards)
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
                              _PaymentSourceRow(
                                source: report.paymentSources[i],
                                spec: spec,
                                fallbackColor:
                                    _weeklyPalette[i % _weeklyPalette.length],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 10. Top Merchants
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
                                  '${report.topMerchants[i].entryCount} visit${report.topMerchants[i].entryCount == 1 ? '' : 's'}',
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

                  // 11. Key Insights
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

class _WeeklyHeroCard extends StatelessWidget {
  final WeeklyReportData report;
  final CurrencySpec spec;
  final String badgeLabel;
  final Color badgeColor;
  final bool isOled;

  const _WeeklyHeroCard({
    required this.report,
    required this.spec,
    required this.badgeLabel,
    required this.badgeColor,
    required this.isOled,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wowPct = report.displayWowDeltaPercent;
    final wowUp = report.wowDeltaMinor > 0;
    final headlineTitle = switch (report.periodState) {
      ReportPeriodState.past => 'Weekly Spending',
      ReportPeriodState.current => 'Projected Weekly Total',
      ReportPeriodState.future => 'Forecasted Weekly Spend',
    };

    return HyperGlassCard(
      borderRadius: 26,
      tintColor: isOled ? null : theme.colorScheme.primary,
      elevated: true,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  headlineTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (report.periodState == ReportPeriodState.current)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.08,
                          ),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'Day ${report.elapsedDays} of 7 · ${_shortWeekdays[report.weekStart.weekday - 1]}–${_shortWeekdays[report.weekEnd.weekday - 1]}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        badgeLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: badgeColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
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
                    formatMinor(report.forecastTotalSpendMinor, spec),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.0,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              if (wowPct != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (wowUp
                            ? theme.colorScheme.error
                            : const Color(0xFF10B981))
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${wowUp ? '+' : ''}${wowPct.round()}% vs last wk',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: wowUp
                          ? theme.colorScheme.error
                          : const Color(0xFF10B981),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (report.periodState == ReportPeriodState.current) ...[
            const SizedBox(height: 4),
            Text(
              '${formatMinor(report.actualHeadlineSpendMinor, spec)} actual + '
              '${formatMinor(report.projectedHeadlineSpendMinor, spec)} est. remainder',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ] else if (report.periodState == ReportPeriodState.future) ...[
            const SizedBox(height: 4),
            Text(
              'Based on ${formatMinor(report.projectionDailyRateMinor, spec)}/day + scheduled bills',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MetricMiniCol(
                  label: 'Daily Pace',
                  value: formatMinor(
                    report.periodState == ReportPeriodState.past
                        ? report.actualDailyAverageMinor
                        : report.forecastDailyAverageMinor,
                    spec,
                  ),
                ),
              ),
              Expanded(
                child: _MetricMiniCol(
                  label: 'Money In',
                  value: formatMinor(report.forecastTotalIncomeMinor, spec),
                  valueColor: const Color(0xFF10B981),
                ),
              ),
              Expanded(
                child: _MetricMiniCol(
                  label: 'Left Over',
                  value: formatMinor(
                    report.forecastNetCashflowMinor,
                    spec,
                    showSign: true,
                  ),
                  valueColor: report.forecastNetCashflowMinor >= 0
                      ? const Color(0xFF10B981)
                      : theme.colorScheme.error,
                ),
              ),
            ],
          ),
          if (report.forecastTotalIncomeMinor > 0 ||
              ReportGlance.safeToSpendPerDayForWeekly(report) != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            MoneyInVsOutBar(
              incomeMinor: report.forecastTotalIncomeMinor,
              spendMinor: report.forecastTotalSpendMinor,
              spec: spec,
              safePerDayMinor: ReportGlance.safeToSpendPerDayForWeekly(report),
              isForecast: report.hasProjection,
            ),
          ],
          if (report.elapsedDays > 0 && report.dailyLimitMinor > 0) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _StatusChip(
                  icon: Icons.check_circle_outline_rounded,
                  color: const Color(0xFF10B981),
                  text:
                      '${report.daysOnTrack}/${report.elapsedDays} on track',
                ),
                if (report.daysOverLimit > 0)
                  _StatusChip(
                    icon: Icons.warning_amber_rounded,
                    color: theme.colorScheme.error,
                    text: '${report.daysOverLimit} over limit',
                  ),
                if (report.noSpendDays > 0)
                  _StatusChip(
                    icon: Icons.spa_outlined,
                    color: theme.colorScheme.primary,
                    text: '${report.noSpendDays} no-spend',
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricMiniCol extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _MetricMiniCol({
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

class _StatusChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _StatusChip({
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectionBreakdownRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final Color? valueColor;

  const _ProjectionBreakdownRow({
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

class _ScheduledEventTile extends StatelessWidget {
  final ProjectedScheduleItem item;
  final CurrencySpec spec;

  const _ScheduledEventTile({required this.item, required this.spec});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kindColor = scheduleKindColor(item.kind);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: item.isPaid ? const Color(0xFF10B981) : kindColor,
              shape: BoxShape.circle,
            ),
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
                  '${formatHumanDate(item.date)} · ${scheduleKindLabel(item.kind)}'
                  '${item.isPaid ? ' · Paid' : (item.isSkipped ? ' · Skipped' : '')}',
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

class _CategoryDeltaRow extends StatelessWidget {
  final ReportCategorySlice slice;
  final Color color;
  final CurrencySpec spec;
  final VoidCallback onTap;

  const _CategoryDeltaRow({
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

class _PaymentSourceRow extends StatelessWidget {
  final ReportPaymentSourceStat source;
  final CurrencySpec spec;
  final Color fallbackColor;

  const _PaymentSourceRow({
    required this.source,
    required this.spec,
    required this.fallbackColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorFromHex(source.colorHex, fallback: fallbackColor);
    final pct = (source.shareFraction * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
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
    );
  }
}
