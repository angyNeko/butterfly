// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/wide_helpers.dart';
import 'wide_report_shared_widgets.dart';

/// Chart mode for [WideMonthlyCashflowChartCard].
enum WideMonthlyChartMode { line, dues, bars }

/// Computed data bundle returned by [watchWideMonthlyReport] for building
/// custom Wide Monthly Report layouts.
class WideMonthlyReportBundle {
  final MonthlyReportData report;
  final CurrencySpec spec;
  final AppPreferences prefs;
  final ReportGlanceVerdict verdict;
  final BillsVsDailyData focusedBillsVsDaily;
  final BillsVsDailyData windowBillsVsDaily;
  final List<MonthWeekBucket> weekBuckets;
  final List<MonthlyDuesPoint> duesSeries;
  final DailyLimitPlan dailyLimitPlan;
  final String rangeLabel;
  final String focusedLabel;
  final String shortFocusedLabel;
  final bool isEndingAtCurrent;

  const WideMonthlyReportBundle({
    required this.report,
    required this.spec,
    required this.prefs,
    required this.verdict,
    required this.focusedBillsVsDaily,
    required this.windowBillsVsDaily,
    required this.weekBuckets,
    required this.duesSeries,
    required this.dailyLimitPlan,
    required this.rangeLabel,
    required this.focusedLabel,
    required this.shortFocusedLabel,
    required this.isEndingAtCurrent,
  });
}

/// Watches all providers required for a Monthly Report (`3M`/`6M`/`9M`/`12M`)
/// and returns a ready-to-use [WideMonthlyReportBundle].
WideMonthlyReportBundle watchWideMonthlyReport(
  WidgetRef ref, {
  required int windowMonths,
  required DateTime windowEndMonth,
  DateTime? focusedMonth,
  ReportSpendMode spendMode = ReportSpendMode.actual,
  ReportLedgerLens? lens,
  ReportProjectionBasis projectionBasis =
      ReportProjectionBasis.historicalDailyAvg,
}) {
  ref.watch(currentLocalDateProvider);
  final today = ReportCalculator.dateOnly(DateTime.now());
  final currentMonth = DateTime(today.year, today.month, 1);
  final endMonth = DateTime(windowEndMonth.year, windowEndMonth.month, 1);
  final isEndingAtCurrent =
      endMonth.year == currentMonth.year && endMonth.month == currentMonth.month;

  final prefs =
      ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
  final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
  final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
  final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
  final accountBalances =
      ref.watch(accountBalancesProvider).asData?.value ?? const [];
  final accountGroups =
      ref.watch(accountGroupsProvider).asData?.value ?? const [];
  final peopleBalances =
      ref.watch(peopleBalancesProvider).asData?.value ?? const [];
  final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
  final schedules = ref.watch(allSchedulesProvider).asData?.value ?? const [];
  final occurrences =
      ref.watch(allScheduleOccurrencesProvider).asData?.value ?? const [];
  final cadences =
      ref.watch(scheduleCadencesProvider).asData?.value ?? const [];

  final windowStart =
      ReportCalculator.shiftMonth(endMonth, -(windowMonths - 1));
  final priorWindowStart =
      ReportCalculator.shiftMonth(windowStart, -windowMonths);
  final windowEndDay = ReportCalculator.endOfMonth(
    endMonth.year,
    endMonth.month,
  );
  final queryEndDay = windowEndDay.isAfter(today) ? windowEndDay : today;

  final rollups = ref
          .watch(
            dailyRollupsProvider(
              DateRange(
                startDate: formatIsoDate(priorWindowStart),
                endDate: formatIsoDate(queryEndDay),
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
                startDate: formatIsoDate(priorWindowStart),
                endDate: formatIsoDate(queryEndDay),
              ),
            ),
          )
          .asData
          ?.value ??
      const <String, DailyBudgetDay>{};

  final report = ReportCalculator.buildMonthlyReport(
    windowMonths: windowMonths,
    windowEndMonth: endMonth,
    focusedMonth: focusedMonth,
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
  );

  final rangeLabel =
      '${wideShortMonths[report.windowStartMonth.month - 1]} ${report.windowStartMonth.year}'
      ' – ${wideShortMonths[report.windowEndMonth.month - 1]} ${report.windowEndMonth.year}';
  final focusedLabel =
      '${wideMonthNames[report.focusedMonth.month - 1]} ${report.focusedMonth.year}';
  final shortFocusedLabel =
      '${wideShortMonths[report.focusedMonth.month - 1]} \'${(report.focusedMonth.year % 100).toString().padLeft(2, '0')}';

  final todayIso = formatIsoDate(today);
  final focusedBillsVsDaily = wideBuildBillsVsDaily(
    actualBillsMinor: report.focusedMonthPoint.actualBillsMinor,
    billsMinor: report.focusedMonthPoint.combinedBillsMinor,
    dailyMinor: report.focusedMonthPoint.combinedDiscretionaryMinor,
    scheduledItems: report.focusedMonthScheduledItems,
    todayIso: todayIso,
  );
  final windowBillsVsDaily = wideBuildBillsVsDaily(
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

  final plannerResult = ReportGlance.buildMonthlyLimitPlan(
    report: report,
    today: today,
    balances: accountBalances,
    accountGroups: accountGroups,
    peopleBalances: peopleBalances,
    includeOwesMe: false,
    currentDailyLimitMinor: prefs.dailySpendLimitMinor,
    spec: spec,
  );
  final dailyLimitPlan = plannerResult.plan;

  return WideMonthlyReportBundle(
    report: report,
    spec: spec,
    prefs: prefs,
    verdict: ReportGlance.forMonthly(report, spec),
    focusedBillsVsDaily: focusedBillsVsDaily,
    windowBillsVsDaily: windowBillsVsDaily,
    weekBuckets: weekBuckets,
    duesSeries: duesSeries,
    dailyLimitPlan: dailyLimitPlan,
    rangeLabel: rangeLabel,
    focusedLabel: focusedLabel,
    shortFocusedLabel: shortFocusedLabel,
    isEndingAtCurrent: isEndingAtCurrent,
  );
}

/// Plug-and-play 4-card KPI row for Monthly Reports (Total Spend, Fixed Bills,
/// Money In, Left Over).
class WideMonthlyKpiRow extends StatelessWidget {
  final MonthlyReportData report;
  final CurrencySpec spec;

  const WideMonthlyKpiRow({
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
            label: '${report.windowMonths}M Total Spend',
            value: wideFormatMinor(report.windowForecastSpendMinor, spec),
            sub: report.hasProjection
                ? '${wideFormatMinor(report.windowActualHeadlineSpendMinor, spec)} actual + ${wideFormatMinor(report.windowProjectedHeadlineSpendMinor, spec)} est.'
                : 'Avg ${wideFormatMinor(report.activeMonthlyAverageSpendMinor, spec)}/mo (${report.activeMonthCount}m)',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: WideReportKpiCard(
            label:
                'Fixed Bills (${(report.windowBillsShareFraction * 100).round()}%)',
            value: wideFormatMinor(report.windowTotalBillsMinor, spec),
            valueColor: const Color(0xFF6366F1),
            sub:
                '${wideFormatMinor(report.windowActualBillsMinor, spec)} paid + ${wideFormatMinor(report.windowProjectedBillsMinor, spec)} due',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: WideReportKpiCard(
            label: '${report.windowMonths}M Money In',
            value: wideFormatMinor(report.windowForecastIncomeMinor, spec),
            valueColor: const Color(0xFF10B981),
            sub: report.windowSavingsRate != null
                ? 'Savings rate ${report.windowSavingsRate!.round()}%'
                : 'Actual + scheduled',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: WideReportKpiCard(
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
    );
  }
}

/// Plug-and-play Multi-Month Cashflow & Forecast chart card with built-in
/// Line / Dues / Bars switcher and interactive month selection.
class WideMonthlyCashflowChartCard extends StatefulWidget {
  final MonthlyReportData report;
  final List<MonthlyDuesPoint> duesSeries;
  final CurrencySpec spec;
  final ReportSpendMode spendMode;
  final ReportProjectionBasis projectionBasis;
  final void Function(int year, int month)? onSelectMonth;
  final double chartHeight;

  const WideMonthlyCashflowChartCard({
    super.key,
    required this.report,
    required this.duesSeries,
    required this.spec,
    required this.spendMode,
    required this.projectionBasis,
    this.onSelectMonth,
    this.chartHeight = 192,
  });

  @override
  State<WideMonthlyCashflowChartCard> createState() =>
      _WideMonthlyCashflowChartCardState();
}

class _WideMonthlyCashflowChartCardState
    extends State<WideMonthlyCashflowChartCard> {
  WideMonthlyChartMode _chartMode = WideMonthlyChartMode.line;

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: HyperSectionLabel(
                '${report.windowMonths}-MONTH CASHFLOW & FORECAST',
              ),
            ),
            SegmentedButton<WideMonthlyChartMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: WideMonthlyChartMode.line,
                  label: Text('Line'),
                ),
                ButtonSegment(
                  value: WideMonthlyChartMode.dues,
                  label: Text('Dues'),
                ),
                ButtonSegment(
                  value: WideMonthlyChartMode.bars,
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
            WideMonthlyChartMode.line => MultiMonthSpendLineChart(
                months: report.months,
                spendMode: widget.spendMode,
                currency: widget.spec,
                focusedYear: report.focusedMonth.year,
                focusedMonth: report.focusedMonth.month,
                monthlyAverageMinor: report.activeMonthlyAverageSpendMinor,
                onSelectMonth: widget.onSelectMonth,
                height: widget.chartHeight,
              ),
            WideMonthlyChartMode.dues => MonthlyDuesBarChart(
                months: widget.duesSeries,
                currency: widget.spec,
                focusedYear: report.focusedMonth.year,
                focusedMonth: report.focusedMonth.month,
                onSelectMonth: widget.onSelectMonth,
                height: widget.chartHeight,
              ),
            WideMonthlyChartMode.bars => MultiMonthCashflowChart(
                months: report.months,
                spendMode: widget.spendMode,
                currency: widget.spec,
                focusedYear: report.focusedMonth.year,
                focusedMonth: report.focusedMonth.month,
                projectionLabel:
                    widget.projectionBasis == ReportProjectionBasis.dailyLimit
                        ? 'Daily Limit'
                        : 'Avg Spend',
                onSelectMonth: widget.onSelectMonth,
                height: widget.chartHeight,
              ),
          },
        ),
      ],
    );
  }
}

/// Plug-and-play Daily Limit Planner card that computes a safe daily limit
/// from cash, expected income, and upcoming dues, and persists changes via
/// [preferencesActionsProvider].
class WideDailyLimitPlannerCard extends ConsumerWidget {
  final DailyLimitPlan plan;
  final CurrencySpec spec;

  const WideDailyLimitPlannerCard({
    super.key,
    required this.plan,
    required this.spec,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final statusColor = switch (plan.status) {
      ReportHealthStatus.onTrack => const Color(0xFF10B981),
      ReportHealthStatus.watchOut => const Color(0xFFF59E0B),
      ReportHealthStatus.overBudget => theme.colorScheme.error,
    };

    Future<void> applyLimit(int minor) async {
      await ref.read(preferencesActionsProvider).setDailySpendLimit(minor);
    }

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      tintColor: statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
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
                  onPressed: () => applyLimit(plan.safeDailyLimitMinor),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: Text(
                    'Set to ${wideFormatMinor(plan.safeDailyLimitMinor, spec)}/day',
                  ),
                ),
                const SizedBox(width: 8),
              ],
              OutlinedButton.icon(
                onPressed: () => _showAdjustDailyLimitDialog(
                  context,
                  currentLimitMinor: plan.currentDailyLimitMinor,
                  safeLimitMinor: plan.safeDailyLimitMinor,
                  spec: spec,
                  onSave: applyLimit,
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
                      _PlannerRow(
                        icon: Icons.account_balance_wallet_rounded,
                        color: theme.colorScheme.primary,
                        label: 'Cash & Banks',
                        value: wideFormatMinor(plan.liquidCashMinor, spec),
                      ),
                      if (plan.upcomingIncomeMinor > 0) ...[
                        const SizedBox(height: 6),
                        _PlannerRow(
                          icon: Icons.payments_rounded,
                          color: const Color(0xFF10B981),
                          label: '+ Expected Income',
                          value:
                              '+${wideFormatMinor(plan.upcomingIncomeMinor, spec)}',
                          valueColor: const Color(0xFF10B981),
                        ),
                      ],
                      const SizedBox(height: 6),
                      _PlannerRow(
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
                      _PlannerRow(
                        icon: Icons.calculate_rounded,
                        color: statusColor,
                        label: '= Left for Everyday (${plan.remainingDays}d)',
                        value: wideFormatMinor(
                          plan.availableForEverydayMinor,
                          spec,
                        ),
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
                    WideReportKpiCard(
                      label: 'Current Limit',
                      value: wideFormatMinor(plan.currentDailyLimitMinor, spec),
                      sub: 'Your daily target',
                    ),
                    const SizedBox(height: 10),
                    WideReportKpiCard(
                      label: '30d Daily Avg',
                      value: wideFormatMinor(plan.dailyAvgSpendMinor, spec),
                      sub: 'Actual pace',
                    ),
                    const SizedBox(height: 10),
                    WideReportKpiCard(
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

/// Plug-and-play "How the Projection Adds Up" breakdown card for Monthly Reports.
class WideMonthlyProjectionCard extends StatefulWidget {
  final MonthlyReportData report;
  final CurrencySpec spec;

  const WideMonthlyProjectionCard({
    super.key,
    required this.report,
    required this.spec,
  });

  @override
  State<WideMonthlyProjectionCard> createState() =>
      _WideMonthlyProjectionCardState();
}

class _WideMonthlyProjectionCardState extends State<WideMonthlyProjectionCard> {
  bool _showAllScheduled = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = widget.report;
    final spec = widget.spec;
    if (!report.hasProjection) return const SizedBox.shrink();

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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HyperSectionLabel('HOW THE PROJECTION ADDS UP'),
        HyperGlassCard(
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
                    _projLine(
                      theme,
                      'Already spent in $scopeLabel',
                      wideFormatMinor(actualShown, spec),
                    ),
                    const SizedBox(height: 6),
                    _projLine(
                      theme,
                      '+ Projected daily ($remainingDays d × $rateText)',
                      '+${wideFormatMinor(projDisc, spec)}',
                    ),
                    const SizedBox(height: 6),
                    _projLine(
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
                    _projLine(
                      theme,
                      '= Projected $scopeLabel Spend',
                      wideFormatMinor(totalForecast, spec),
                      bold: true,
                    ),
                    if (!isDiscretionary && totalBillsAll > 0) ...[
                      const SizedBox(height: 6),
                      _projLine(
                        theme,
                        'Bills & Loans share in $scopeLabel ($billsPct%)',
                        '${wideFormatMinor(totalBillsAll, spec)} (${wideFormatMinor(actualBills, spec)} paid + ${wideFormatMinor(projBills, spec)} due)',
                        valueColor: const Color(0xFF6366F1),
                      ),
                    ],
                    if (projIncome > 0) ...[
                      const SizedBox(height: 6),
                      _projLine(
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
        ),
      ],
    );
  }

  Widget _projLine(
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
            style: (bold ? theme.textTheme.titleSmall : theme.textTheme.bodySmall)
                ?.copyWith(fontWeight: bold ? FontWeight.w800 : FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: (bold ? theme.textTheme.titleSmall : theme.textTheme.bodySmall)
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

/// Plug-and-play week-by-week spending breakdown card for the focused month.
class WideFocusedMonthWeeksCard extends StatelessWidget {
  final String shortFocusedLabel;
  final List<MonthWeekBucket> buckets;
  final CurrencySpec spec;

  const WideFocusedMonthWeeksCard({
    super.key,
    required this.shortFocusedLabel,
    required this.buckets,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    if (buckets.isEmpty) return const SizedBox.shrink();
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
        mainAxisSize: MainAxisSize.min,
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

/// Plug-and-play Cumulative Pace & Month-End Forecast line chart card.
class WideMonthlyCumulativePaceCard extends StatelessWidget {
  final MonthlyReportData report;
  final CurrencySpec spec;
  final int dailyLimitMinor;
  final ReportSpendMode spendMode;
  final ReportProjectionBasis projectionBasis;
  final double chartHeight;

  const WideMonthlyCumulativePaceCard({
    super.key,
    required this.report,
    required this.spec,
    required this.dailyLimitMinor,
    required this.spendMode,
    required this.projectionBasis,
    this.chartHeight = 186,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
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
            spendMode: spendMode,
            currency: spec,
            dailyLimitMinor: dailyLimitMinor,
            projectionLabel: projectionBasis == ReportProjectionBasis.dailyLimit
                ? 'Daily Limit'
                : 'Avg Spend',
            height: chartHeight,
          ),
        ],
      ),
    );
  }
}

/// Plug-and-play Daily Spending Calendar Heatmap card for the focused month.
class WideMonthlyHeatmapCard extends StatelessWidget {
  final MonthlyReportData report;
  final CurrencySpec spec;
  final int dailyLimitMinor;
  final int weekStartDay;
  final ReportSpendMode spendMode;

  const WideMonthlyHeatmapCard({
    super.key,
    required this.report,
    required this.spec,
    required this.dailyLimitMinor,
    required this.weekStartDay,
    required this.spendMode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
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
            spendMode: spendMode,
            currency: spec,
            dailyLimitMinor: dailyLimitMinor,
            scheduledItems: report.focusedMonthScheduledItems,
            weekStartDay: weekStartDay,
          ),
        ],
      ),
    );
  }
}

/// Plug-and-play Day-of-Week Spending Rhythm bar chart card.
class WideMonthlyWeekdayRhythmCard extends StatelessWidget {
  final List<WeekdayAvgPoint> points;
  final CurrencySpec spec;
  final double chartHeight;

  const WideMonthlyWeekdayRhythmCard({
    super.key,
    required this.points,
    required this.spec,
    this.chartHeight = 150,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HyperSectionLabel('DAY-OF-WEEK SPENDING RHYTHM'),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: WeekdayPatternBarChart(
            points: points,
            currency: spec,
            height: chartHeight,
          ),
        ),
      ],
    );
  }
}

/// Plug-and-play Top Stores & Merchants card for Monthly Reports.
class WideMonthlyTopMerchantsCard extends StatelessWidget {
  final List<ReportMerchantStat> merchants;
  final CurrencySpec spec;

  const WideMonthlyTopMerchantsCard({
    super.key,
    required this.merchants,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    if (merchants.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HyperSectionLabel('TOP STORES & MERCHANTS'),
        HyperGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < merchants.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    merchants[i].name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${merchants[i].entryCount} txn${merchants[i].entryCount == 1 ? '' : 's'}',
                  ),
                  trailing: Text(
                    wideFormatMinor(merchants[i].amountMinor, spec),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> _showAdjustDailyLimitDialog(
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

class _PlannerRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  const _PlannerRow({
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
