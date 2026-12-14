// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';
import 'wide_report_glance.dart';

const List<Color> _wideDailyPalette = [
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

const List<String> _wideShortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Dedicated Wide (`>= 840dp`) Daily Report view supporting past, today, and
/// future days with 7-day trend context, daily limit progress, bills & dues,
/// category/payment breakdowns, and the day's transactions.
class WideDailyReportView extends ConsumerStatefulWidget {
  final DateTime? initialDate;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectCategory;

  const WideDailyReportView({
    super.key,
    this.initialDate,
    this.onBack,
    this.onSelectCategory,
  });

  @override
  ConsumerState<WideDailyReportView> createState() =>
      _WideDailyReportViewState();
}

class _WideDailyReportViewState extends ConsumerState<WideDailyReportView> {
  late DateTime _selectedDate = ReportCalculator.dateOnly(
    widget.initialDate ?? DateTime.now(),
  );
  ReportSpendMode _spendMode = ReportSpendMode.actual;
  ReportProjectionBasis _projectionBasis =
      ReportProjectionBasis.historicalDailyAvg;
  int _activityWindowDays = 30;

  void _shiftDay(int deltaDays) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: deltaDays));
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = ReportCalculator.dateOnly(picked));
    }
  }

  String _formatDateLabel(DateTime date, DateTime today) {
    final wk = _wideShortWeekdays[date.weekday - 1];
    final m = wideShortMonths[date.month - 1];
    final diff = date.difference(today).inDays;
    if (diff == 0) return 'Today · $wk, $m ${date.day}';
    if (diff == -1) return 'Yesterday · $wk, $m ${date.day}';
    if (diff == 1) return 'Tomorrow · $wk, $m ${date.day}';
    return '$wk, $m ${date.day}, ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    ref.watch(currentLocalDateProvider);

    final today = ReportCalculator.dateOnly(DateTime.now());
    final isToday = _selectedDate == today;
    final selectedIso = formatIsoDate(_selectedDate);
    final todayIso = formatIsoDate(today);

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
    final dayFeed = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(startDate: selectedIso, endDate: selectedIso),
              ),
            )
            .asData
            ?.value ??
        const <EntryWithDetails>[];
    final postedEntries = dayFeed
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null,
        )
        .toList();

    final report = ReportCalculator.buildDailyReport(
      date: _selectedDate,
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

    final donutItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < report.categories.length; i++) {
      final c = report.categories[i];
      donutItems.add((
        uuid: c.accountUuid,
        item: CategoryDonutItem(
          label: c.name,
          color: colorFromHex(
            c.colorHex,
            fallback: _wideDailyPalette[i % _wideDailyPalette.length],
          ),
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
    final billDenom = totalBillsInChart > billSum
        ? totalBillsInChart
        : (billSum > 0 ? billSum : 1);
    final billsVsDaily = BillsVsDailyData(
      billsMinor: totalBillsInChart,
      dailyMinor: report.combinedDiscretionaryMinor,
      items: [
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
      ],
    );

    final usedFrac = report.dailyBudgetUsedFraction.clamp(0.0, 1.0);
    final barColor = report.isOverDailyLimit
        ? const Color(0xFFEF4444)
        : (usedFrac >= 0.85
            ? const Color(0xFFF59E0B)
            : const Color(0xFF10B981));

    return ListView(
      children: [
        // Top toolbar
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
                  'Daily Activity',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 14),
                HyperGlassCard(
                  borderRadius: 99,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Previous day',
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => _shiftDay(-1),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(99),
                        onTap: _pickDate,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            _formatDateLabel(_selectedDate, today),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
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
                if (!isToday) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => setState(() => _selectedDate = today),
                    child: const Text('Today'),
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
                if (report.periodState == ReportPeriodState.future) ...[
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
        WideReportVerdictBanner(verdict: ReportGlance.forDaily(report, spec)),
        const SizedBox(height: 16),

        // Two-column responsive body
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left: Daily Activity Graph (first!) + Hero + Bills vs Daily + Transactions
            Expanded(
              flex: 7,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 30, label: Text('30D')),
                          ButtonSegment(value: 7, label: Text('7D')),
                        ],
                        selected: {_activityWindowDays},
                        onSelectionChanged: (s) =>
                            setState(() => _activityWindowDays = s.first),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(18),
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
                                    ? 'Daily Limit'
                                    : 'Avg Spend',
                          ),
                  ),
                  const SizedBox(height: 16),
                  HyperGlassCard(
                    tintColor: const Color(0xFF10B981),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          report.periodState == ReportPeriodState.future
                              ? (_spendMode == ReportSpendMode.actual
                                  ? 'Estimated Total (incl. bills)'
                                  : 'Estimated Everyday Spending')
                              : (_spendMode == ReportSpendMode.actual
                                  ? 'Everything (incl. bills)'
                                  : 'Everyday Spending'),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          wideFormatMinor(report.forecastTotalSpendMinor, spec),
                          style: theme.textTheme.displaySmall?.copyWith(
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (report.dailyLimitMinor > 0) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  report.isOverDailyLimit
                                      ? 'Over daily limit by ${wideFormatMinor(-report.dailyBudgetRemainingMinor, spec)}'
                                      : '${wideFormatMinor(report.dailyBudgetRemainingMinor, spec)} left of ${wideFormatMinor(report.dailyLimitMinor, spec)} daily limit',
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
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(barColor),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 16,
                          runSpacing: 8,
                          children: [
                            Text(
                              'Yesterday: ${wideFormatMinor(report.previousDaySpendMinor, spec)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (report.historicalDailyAvgMinor > 0)
                              Text(
                                '30d Avg: ${wideFormatMinor(report.historicalDailyAvgMinor, spec)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            if (report.sameWeekdayAvgMinor > 0)
                              Text(
                                'Avg ${_wideShortWeekdays[report.date.weekday - 1]}: ${wideFormatMinor(report.sameWeekdayAvgMinor, spec)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (billsVsDaily.billsMinor > 0 ||
                      billsVsDaily.dailyMinor > 0) ...[
                    const SizedBox(height: 16),
                    const HyperSectionLabel('BILLS & FIXED VS. DAILY SPEND'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(18),
                      child: BillsVsDailyChart(
                        data: billsVsDaily,
                        currency: spec,
                        periodLabel: 'day',
                      ),
                    ),
                  ],
                  if (report.periodState != ReportPeriodState.future) ...[
                    const SizedBox(height: 16),
                    HyperSectionLabel('TRANSACTIONS (${postedEntries.length})'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(14),
                      child: postedEntries.isEmpty
                          ? Text(
                              'No transactions recorded on this day.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            )
                          : Column(
                              children: [
                                for (var i = 0;
                                    i < postedEntries.length;
                                    i++) ...[
                                  if (i > 0) const Divider(height: 1),
                                  Builder(
                                    builder: (_) {
                                      final e = postedEntries[i];
                                      final eCcy =
                                          e.postings.firstOrNull?.currencyCode ??
                                              spec.code;
                                      final eSpec =
                                          wideResolveCurrency(currencies, eCcy);
                                      return ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(
                                          e.entry.memo ??
                                              e.merchantName ??
                                              e.entry.kind.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        trailing: Text(
                                          wideFormatMinor(
                                            e.totalDebitMinor,
                                            eSpec,
                                          ),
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
                  ],
                ],
              ),
            ),
            const SizedBox(width: 18),

            // Right: Categories + Scheduled Dues + Insights
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (report.periodState != ReportPeriodState.future) ...[
                    const HyperSectionLabel('CATEGORY BREAKDOWN'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: donutItems.isEmpty
                          ? Text(
                              'No expenses logged on this day.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            )
                          : Column(
                              children: [
                                Center(
                                  child: CategoryDonutChart(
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
                                ),
                                const SizedBox(height: 12),
                                for (var i = 0;
                                    i < report.categories.length;
                                    i++) ...[
                                  if (i > 0) const Divider(height: 1),
                                  ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    onTap: widget.onSelectCategory == null
                                        ? null
                                        : () => widget.onSelectCategory!(
                                              report.categories[i].accountUuid,
                                            ),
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
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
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
                                            report.categories[i].deltaMinor !=
                                                0)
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
                                  ),
                                ],
                              ],
                            ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (report.scheduledItems.isNotEmpty) ...[
                    const HyperSectionLabel('SCHEDULED ON THIS DAY'),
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
                                report.scheduledItems[i].isPaid
                                    ? 'Paid'
                                    : (report.scheduledItems[i].isSkipped
                                        ? 'Skipped'
                                        : 'Due'),
                              ),
                              trailing: Text(
                                wideFormatMinor(
                                  report.scheduledItems[i].amountMinor,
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
                    const HyperSectionLabel('DAILY INSIGHTS'),
                    HyperGlassCard(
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
      ],
    );
  }
}
