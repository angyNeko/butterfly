// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/compact_ledger_view.dart';
import '../ledger/entry_detail_sheet.dart';
import '../shared/ui_helpers.dart';
import 'compact_credit_activity_screen.dart';
import 'report_glance_widgets.dart';

const List<Color> _dailyPalette = [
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

const List<String> _shortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Dedicated Daily Report screen supporting past days, today (actuals + unpaid
/// bills due today), and future days (daily forecast + scheduled bills & income),
/// paired with a 7-day trend bar chart and interactive day transaction list.
class CompactDailyReportScreen extends ConsumerStatefulWidget {
  final DateTime? initialDate;

  const CompactDailyReportScreen({super.key, this.initialDate});

  @override
  ConsumerState<CompactDailyReportScreen> createState() =>
      _CompactDailyReportScreenState();
}

class _CompactDailyReportScreenState
    extends ConsumerState<CompactDailyReportScreen> {
  late DateTime _selectedDate = ReportCalculator.dateOnly(
    widget.initialDate ?? DateTime.now(),
  );
  ReportSpendMode _spendMode = ReportSpendMode.actual;
  ReportLedgerLens? _lensOverride;
  ReportProjectionBasis _projectionBasis =
      ReportProjectionBasis.historicalDailyAvg;
  int _activityWindowDays = 30;

  void _shiftDay(int deltaDays) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: deltaDays));
    });
  }

  void _jumpToToday() {
    setState(() {
      _selectedDate = ReportCalculator.dateOnly(DateTime.now());
    });
  }

  Future<void> _pickDate() async {
    final picked = await pickIsoDate(context, formatIsoDate(_selectedDate));
    if (picked == null) return;
    final parsed = parseIsoDate(picked);
    if (parsed != null && mounted) {
      setState(() => _selectedDate = ReportCalculator.dateOnly(parsed));
    }
  }

  String _formatDateLabel(DateTime date, DateTime today) {
    final wk = _shortWeekdays[date.weekday - 1];
    final m = shortMonthNames[date.month - 1];
    final base = '$wk, $m ${date.day}, ${date.year}';
    final diff = date.difference(today).inDays;
    if (diff == 0) return 'Today · $wk, $m ${date.day}';
    if (diff == -1) return 'Yesterday · $wk, $m ${date.day}';
    if (diff == 1) return 'Tomorrow · $wk, $m ${date.day}';
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final visual = HyperVisualTheme.of(context);
    ref.watch(currentLocalDateProvider);

    final today = ReportCalculator.dateOnly(DateTime.now());
    final isToday = _selectedDate == today;
    final selectedIso = formatIsoDate(_selectedDate);
    final todayIso = formatIsoDate(today);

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

    // 30-day activity window ending on _selectedDate.
    final contextStart = _selectedDate.subtract(const Duration(days: 29));
    final rollups = ref
            .watch(
              dailyRollupsProvider(
                DateRange(
                  startDate: formatIsoDate(contextStart),
                  endDate: selectedIso,
                ),
              ),
            )
            .asData
            ?.value ??
        const <DailyRollupBucket>[];

    // Trailing 30-day baseline rollups (also powers same-weekday average).
    final baselineRollups = ref
            .watch(
              dailyRollupsProvider(
                DateRange(
                  startDate: formatIsoDate(
                    today.subtract(const Duration(days: 29)),
                  ),
                  endDate: todayIso,
                ),
              ),
            )
            .asData
            ?.value ??
        const <DailyRollupBucket>[];

    // Interactive activity feed for this exact day.
    final dayFeed = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(startDate: selectedIso, endDate: selectedIso),
              ),
            )
            .asData
            ?.value ??
        const <EntryWithDetails>[];
    final postedDayEntries = dayFeed
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null,
        )
        .toList();

    final activeLens = _lensOverride ?? prefs.defaultReportLens;
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];

    final dailyBudgetDays = ref
            .watch(
              dailyBudgetMapProvider(
                DateRange(
                  startDate: formatIsoDate(contextStart),
                  endDate: selectedIso,
                ),
              ),
            )
            .asData
            ?.value ??
        const <String, DailyBudgetDay>{};

    final report = ReportCalculator.buildDailyReport(
      date: _selectedDate,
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
            startDate: selectedIso,
            endDate: selectedIso,
            currencyCode: spec.code,
            rollups: rollups,
            accounts: accounts,
            balances: balances,
            merchants: merchants,
          )
        : null;

    final periodBadge = switch (report.periodState) {
      ReportPeriodState.past => ('Completed', theme.colorScheme.secondary),
      ReportPeriodState.current => ('Today', theme.colorScheme.primary),
      ReportPeriodState.future => ('Forecast', const Color(0xFF6366F1)),
    };

    final donutItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < report.categories.length; i++) {
      final c = report.categories[i];
      final color = colorFromHex(
        c.colorHex,
        fallback: _dailyPalette[i % _dailyPalette.length],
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
    final denom = totalBillsInChart > billSum
        ? totalBillsInChart
        : (billSum > 0 ? billSum : 1);
    final billBreakdown = <BillBreakdownItem>[
      for (final s in scheduledOutflows)
        BillBreakdownItem(
          title: s.isPaid ? '${s.title} (Paid)' : '${s.title} (Due)',
          amountMinor: s.amountMinor,
          isInstallment: s.kind == ScheduleKind.installment,
          shareOfBills: (s.amountMinor / denom).clamp(0.0, 1.0),
        ),
      if (totalBillsInChart > billSum)
        BillBreakdownItem(
          title: 'Other fixed & tagged bills',
          amountMinor: totalBillsInChart - billSum,
          isInstallment: false,
          shareOfBills: ((totalBillsInChart - billSum) / denom).clamp(0.0, 1.0),
        ),
    ];
    final billsVsDaily = BillsVsDailyData(
      billsMinor: totalBillsInChart,
      dailyMinor: report.combinedDiscretionaryMinor,
      items: billBreakdown,
    );

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: const Color(0xFF10B981),
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Daily Activity',
              actions: [
                Padding(
                  padding: EdgeInsets.only(right: isToday ? 12 : 4),
                  child: ReportOptionsChip(
                    spendMode: _spendMode,
                    projectionBasis: _projectionBasis,
                    showProjectionBasis:
                        report.periodState == ReportPeriodState.future,
                    onTap: () => showReportOptionsSheet(
                      context,
                      spendMode: _spendMode,
                      projectionBasis: _projectionBasis,
                      showProjectionBasis:
                          report.periodState == ReportPeriodState.future,
                      onSpendModeChanged: (v) =>
                          setState(() => _spendMode = v),
                      onProjectionBasisChanged: (v) =>
                          setState(() => _projectionBasis = v),
                    ),
                  ),
                ),
                if (!isToday)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: TextButton(
                      onPressed: _jumpToToday,
                      child: const Text('Today'),
                    ),
                  ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
              sliver: SliverList.list(
                children: [
                  // 1. Day Selector Pill (Past, Today, AND Future days + Calendar jump)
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
                          tooltip: 'Previous day',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => _shiftDay(-1),
                        ),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: _pickDate,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.calendar_today_rounded,
                                    size: 14,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      _formatDateLabel(_selectedDate, today),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Next day',
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: () => _shiftDay(1),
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
                      periodLabel: _formatDateLabel(_selectedDate, today),
                    )
                  else ...[
                  // 2. Plain-English At-a-Glance Verdict
                  ReportVerdictBanner(
                    verdict: ReportGlance.forDaily(report, spec),
                  ),
                  const SizedBox(height: 16),

                  // 3. Daily Activity Graph (30D / 7D toggle) — graphs first!
                  Row(
                    children: [
                      Expanded(
                        child: HyperSectionLabel(
                          _activityWindowDays == 30
                              ? 'DAILY ACTIVITY · PAST 30 DAYS'
                              : 'DAILY ACTIVITY · PAST 7 DAYS',
                        ),
                      ),
                      const SizedBox(width: 8),
                      _WindowTogglePills(
                        selectedDays: _activityWindowDays,
                        onChanged: (d) =>
                            setState(() => _activityWindowDays = d),
                      ),
                    ],
                  ),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: _activityWindowDays == 30
                        ? Daily30DayActivityChart(
                            days: report.last30Days,
                            spendMode: _spendMode,
                            currency: spec,
                            dailyLimitMinor: prefs.dailySpendLimitMinor,
                            averageMinor: report.historicalDailyAvgMinor,
                            onSelectDay: (d) => setState(
                              () => _selectedDate =
                                  ReportCalculator.dateOnly(d),
                            ),
                          )
                        : ForecastDailyBarChart(
                            days: report.contextDays,
                            spendMode: _spendMode,
                            currency: spec,
                            dailyLimitMinor: prefs.dailySpendLimitMinor,
                            averageMinor: report.historicalDailyAvgMinor,
                            projectionLabel:
                                _projectionBasis ==
                                        ReportProjectionBasis.dailyLimit
                                    ? 'My Budget'
                                    : 'Daily Avg',
                          ),
                  ),
                  const SizedBox(height: 18),

                  if (activeLens == ReportLedgerLens.cashFlow &&
                      report.debtPaymentsByAccount.isNotEmpty &&
                      report.periodState != ReportPeriodState.future) ...[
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

                  // 4. Category Breakdown (donut + list)
                  if (report.periodState != ReportPeriodState.future) ...[
                    const HyperSectionLabel('CATEGORY BREAKDOWN'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: donutItems.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No expenses logged on this day.',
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
                                    size: 148,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                for (var i = 0;
                                    i < report.categories.length;
                                    i++) ...[
                                  if (i > 0) const Divider(height: 1),
                                  _DailyCategoryRow(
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

                  // 5. Hero Daily Summary & Budget Gauge Card
                  _DailyHeroCard(
                    report: report,
                    spec: spec,
                    badgeLabel: periodBadge.$1,
                    badgeColor: periodBadge.$2,
                    isOled: visual.isOled,
                    dayBudgetRecord: dailyBudgetDays[selectedIso],
                    onEditDayBudget: () async {
                      final existing = dailyBudgetDays[selectedIso];
                      final result = await showDailyBudgetDayEditSheet(
                        context,
                        date: _selectedDate,
                        currentBudgetMinor: report.dailyLimitMinor,
                        templateBudgetMinor:
                            prefs.userDailyLimitForDate(_selectedDate),
                        spec: spec,
                        existingRecord: existing,
                      );
                      if (result == null) return;
                      final actions = ref.read(preferencesActionsProvider);
                      if (result.resetToTemplate) {
                        await actions.clearDailyBudgetForDate(
                          isoDate: selectedIso,
                          currencyCode: spec.code,
                        );
                      } else if (result.budgetMinor != null) {
                        await actions.setDailyBudgetForDate(
                          isoDate: selectedIso,
                          budgetMinor: result.budgetMinor!,
                          currencyCode: spec.code,
                          notes: result.notes,
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 18),

                  // 6. Transactions on This Day
                  if (report.periodState != ReportPeriodState.future) ...[
                    HyperSectionLabel(
                      'TRANSACTIONS (${postedDayEntries.length})',
                    ),
                    HyperGlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: postedDayEntries.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Text(
                                'No transactions recorded on this day.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : Column(
                              children: [
                                for (var i = 0;
                                    i < postedDayEntries.length;
                                    i++) ...[
                                  if (i > 0) const Divider(height: 1),
                                  Builder(
                                    builder: (_) {
                                      final e = postedDayEntries[i];
                                      final eCcy =
                                          e.postings.firstOrNull?.currencyCode ??
                                              spec.code;
                                      final eSpec =
                                          resolveCurrencySpec(currencies, eCcy);
                                      final accById = {
                                        for (final a in accounts) a.uuid: a,
                                      };
                                      final kindColor =
                                          entryDisplayColor(e, accById);
                                      final displayLabel =
                                          entryDisplayLabel(e, accById);
                                      return ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        onTap: () => showEntryDetailSheet(
                                          context,
                                          ref,
                                          e.entry.uuid,
                                        ),
                                        leading: CircleAvatar(
                                          radius: 17,
                                          backgroundColor: kindColor
                                              .withValues(alpha: 0.16),
                                          foregroundColor: kindColor,
                                          child: Icon(
                                            entryDisplayIcon(e, accById),
                                            size: 17,
                                          ),
                                        ),
                                        title: Text(
                                          e.entry.memo ??
                                              e.merchantName ??
                                              displayLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        subtitle: Text(
                                          [
                                            displayLabel,
                                            if (e.merchantName != null &&
                                                e.merchantName != e.entry.memo)
                                              e.merchantName!,
                                          ].join(' · '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing: Text(
                                          formatMinor(e.totalDebitMinor, eSpec),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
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

                  // 7. Projection & Scheduled Dues on This Day
                  if (report.hasProjection ||
                      report.scheduledItems.isNotEmpty) ...[
                    const HyperSectionLabel('END-OF-DAY ESTIMATE'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (report.periodState != ReportPeriodState.past) ...[
                            if (report.periodState ==
                                ReportPeriodState.current) ...[
                              _DailyBreakdownRow(
                                icon: Icons.receipt_long_rounded,
                                color: theme.colorScheme.primary,
                                label: 'Already spent today',
                                value: formatMinor(
                                  report.actualHeadlineSpendMinor,
                                  spec,
                                ),
                              ),
                              const SizedBox(height: 8),
                            ] else ...[
                              _DailyBreakdownRow(
                                icon: Icons.trending_up_rounded,
                                color: const Color(0xFF6366F1),
                                label:
                                    'Projected daily (${_projectionBasis.label})',
                                value: formatMinor(
                                  report.projectedDiscretionaryMinor,
                                  spec,
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            Opacity(
                              opacity:
                                  _spendMode == ReportSpendMode.discretionary
                                      ? 0.55
                                      : 1.0,
                              child: _DailyBreakdownRow(
                                icon: Icons.event_repeat_rounded,
                                color: const Color(0xFFF59E0B),
                                label: _spendMode ==
                                        ReportSpendMode.discretionary
                                    ? '+ Bills due (excluded in Daily Budget)'
                                    : '+ Scheduled bills & dues',
                                value: _spendMode ==
                                        ReportSpendMode.discretionary
                                    ? 'Excluded'
                                    : '+${formatMinor(report.projectedBillsMinor, spec)}',
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 10),
                              child: Divider(height: 1),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    report.periodState ==
                                            ReportPeriodState.current
                                        ? '= Expected Today Total'
                                        : '= Projected Day Total',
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
                              _DailyBreakdownRow(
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
                          ],
                          if (report.scheduledItems.isNotEmpty) ...[
                            if (report.periodState != ReportPeriodState.past)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Divider(height: 1),
                              ),
                            Text(
                              'Scheduled on this day (${report.scheduledItems.length})',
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
                              _DailyScheduledItemTile(
                                item: report.scheduledItems[i],
                                spec: spec,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // 8. Collapsible Deep-Dive Sections
                  if (billsVsDaily.billsMinor > 0) ...[
                    CollapsibleReportSection(
                      title: 'FIXED BILLS VS. EVERYDAY SPENDING',
                      summary:
                          'Bills ${formatMinor(billsVsDaily.billsMinor, spec)} vs. Everyday ${formatMinor(billsVsDaily.dailyMinor, spec)}',
                      child: HyperGlassCard(
                        padding: const EdgeInsets.all(16),
                        child: BillsVsDailyChart(
                          data: billsVsDaily,
                          currency: spec,
                          periodLabel: 'day',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (report.paymentSources.isNotEmpty) ...[
                    CollapsibleReportSection(
                      title: 'PAYMENT SOURCES',
                      summary:
                          'Top: ${report.paymentSources.first.name} (${formatMinor(report.paymentSources.first.amountMinor, spec)})',
                      child: HyperGlassCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            for (var i = 0;
                                i < report.paymentSources.length;
                                i++) ...[
                              if (i > 0) const Divider(height: 1),
                              _DailyPaymentSourceRow(
                                source: report.paymentSources[i],
                                spec: spec,
                                fallbackColor:
                                    _dailyPalette[i % _dailyPalette.length],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (report.topMerchants.isNotEmpty) ...[
                    CollapsibleReportSection(
                      title: 'STORES & MERCHANTS',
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
                    const SizedBox(height: 12),
                  ],

                  if (report.insights.isNotEmpty) ...[
                    CollapsibleReportSection(
                      title: 'DAILY INSIGHTS',
                      summary:
                          '${report.insights.length} insight${report.insights.length == 1 ? '' : 's'} · ${report.insights.first}',
                      child: HyperGlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < report.insights.length; i++) ...[
                              if (i > 0) const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 16,
                                    color: Color(0xFF10B981),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      report.insights[i],
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        height: 1.35,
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

class _DailyHeroCard extends StatelessWidget {
  final DailyReportData report;
  final CurrencySpec spec;
  final String badgeLabel;
  final Color badgeColor;
  final bool isOled;
  final DailyBudgetDay? dayBudgetRecord;
  final VoidCallback? onEditDayBudget;

  const _DailyHeroCard({
    required this.report,
    required this.spec,
    required this.badgeLabel,
    required this.badgeColor,
    required this.isOled,
    this.dayBudgetRecord,
    this.onEditDayBudget,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final usedFrac = report.dailyBudgetUsedFraction.clamp(0.0, 1.0);
    final barColor = report.isOverDailyLimit
        ? const Color(0xFFEF4444)
        : (usedFrac >= 0.85
            ? const Color(0xFFF59E0B)
            : const Color(0xFF10B981));
    final wkLabel = _shortWeekdays[report.date.weekday - 1];
    final dodPct = report.displayDayOverDayPercent;
    final dodUp = report.dayOverDayDeltaMinor > 0;

    return HyperGlassCard(
      tintColor: isOled ? null : badgeColor,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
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
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  report.periodState == ReportPeriodState.future
                      ? (report.spendMode == ReportSpendMode.actual
                          ? 'Estimated Total (incl. bills)'
                          : 'Estimated Everyday Spending')
                      : (report.spendMode == ReportSpendMode.actual
                          ? 'Everything (incl. bills)'
                          : 'Everyday Spending'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (report.previousDaySpendMinor > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (dodUp
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF10B981))
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    dodPct != null
                        ? '${dodUp ? '+' : ''}${dodPct.round()}% vs prev'
                        : '${dodUp ? '+' : ''}${formatMinor(report.dayOverDayDeltaMinor, spec)} vs prev',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: dodUp
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF10B981),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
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
          if (report.dailyLimitMinor > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    report.isOverDailyLimit
                        ? 'Over daily limit by ${formatMinor(-report.dailyBudgetRemainingMinor, spec)}'
                        : '${formatMinor(report.dailyBudgetRemainingMinor, spec)} left of ${formatMinor(report.dailyLimitMinor, spec)} daily limit',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: report.isOverDailyLimit
                          ? const Color(0xFFEF4444)
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${(report.dailyBudgetUsedFraction * 100).round()}%',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: barColor,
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
                value: usedFrac,
                minHeight: 7,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.black.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
          ],
          const SizedBox(height: 12),
          DailyBudgetDayActionBar(
            record: dayBudgetRecord,
            actualMinor: report.actualDiscretionaryMinor,
            projectedSpendMinor: report.snapshottedProjectedSpendMinor,
            projectedEndingCashMinor:
                report.snapshottedProjectedEndingCashMinor,
            spec: spec,
            isFuture: report.periodState == ReportPeriodState.future,
            onEditBudget: onEditDayBudget,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _DailyMetricPill(
                label: 'Yesterday',
                value: formatMinor(report.previousDaySpendMinor, spec),
              ),
              if (report.historicalDailyAvgMinor > 0)
                _DailyMetricPill(
                  label: 'Daily Avg',
                  value: formatMinor(report.historicalDailyAvgMinor, spec),
                ),
              if (report.sameWeekdayAvgMinor > 0)
                _DailyMetricPill(
                  label: 'Avg $wkLabel',
                  value: formatMinor(report.sameWeekdayAvgMinor, spec),
                ),
            ],
          ),
          if (report.forecastTotalIncomeMinor > 0) ...[
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            MoneyInVsOutBar(
              incomeMinor: report.forecastTotalIncomeMinor,
              spendMinor: report.forecastTotalSpendMinor,
              spec: spec,
              isForecast: report.periodState == ReportPeriodState.future,
            ),
          ],
        ],
      ),
    );
  }
}

class _DailyMetricPill extends StatelessWidget {
  final String label;
  final String value;

  const _DailyMetricPill({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.045),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyBreakdownRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final Color? valueColor;

  const _DailyBreakdownRow({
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

class _DailyScheduledItemTile extends StatelessWidget {
  final ProjectedScheduleItem item;
  final CurrencySpec spec;

  const _DailyScheduledItemTile({required this.item, required this.spec});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = scheduleKindColor(item.kind);
    final statusLabel = item.isPaid
        ? 'Paid'
        : (item.isSkipped ? 'Skipped' : 'Due');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: color.withValues(alpha: 0.16),
            foregroundColor: color,
            child: Icon(
              item.isInflow
                  ? Icons.payments_rounded
                  : Icons.event_repeat_rounded,
              size: 16,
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
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${scheduleKindLabel(item.kind)} · $statusLabel',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            formatMinor(item.amountMinor, spec, showSign: item.isInflow),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: item.isInflow ? const Color(0xFF10B981) : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyCategoryRow extends StatelessWidget {
  final ReportCategorySlice slice;
  final Color color;
  final CurrencySpec spec;
  final VoidCallback onTap;

  const _DailyCategoryRow({
    required this.slice,
    required this.color,
    required this.spec,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = (slice.shareFraction * 100).round();
    final delta = slice.deltaMinor;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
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
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '$pct% · ${slice.entryCount} item${slice.entryCount == 1 ? '' : 's'}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatMinor(slice.amountMinor, spec),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (slice.previousAmountMinor > 0 && delta != 0) ...[
                  const SizedBox(height: 2),
                  CategoryDeltaChip(slice: slice, spec: spec),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyPaymentSourceRow extends StatelessWidget {
  final ReportPaymentSourceStat source;
  final CurrencySpec spec;
  final Color fallbackColor;

  const _DailyPaymentSourceRow({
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
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: color.withValues(alpha: 0.16),
            foregroundColor: color,
            child: Icon(
              source.isLiability
                  ? Icons.credit_card_rounded
                  : Icons.account_balance_wallet_rounded,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '$pct% · ${source.entryCount} txn${source.entryCount == 1 ? '' : 's'}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            formatMinor(source.amountMinor, spec),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowTogglePills extends StatelessWidget {
  final int selectedDays;
  final ValueChanged<int> onChanged;

  const _WindowTogglePills({
    required this.selectedDays,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: isDark ? 0.10 : 0.06),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final days in const [30, 7])
            InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => onChanged(days),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: selectedDays == days
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '${days}D',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: selectedDays == days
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
