// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ledger/wide_entry_dialogs.dart';
import '../../shared/wide_helpers.dart';
import 'wide_report_shared_widgets.dart';

const List<String> _wideShortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Computed data bundle returned by [watchWideDailyReport] so custom Wide Daily
/// Report pages can wire up any combination of plug-and-play widgets without
/// repeating Riverpod boilerplate.
class WideDailyReportBundle {
  final DailyReportData report;
  final CurrencySpec spec;
  final AppPreferences prefs;
  final List<CurrencyRecord> currencies;
  final List<EntryWithDetails> postedEntries;
  final BillsVsDailyData billsVsDaily;
  final ReportGlanceVerdict verdict;
  final DateTime today;
  final bool isToday;
  final String dateLabel;
  final DailyBudgetDay? selectedDayBudget;

  const WideDailyReportBundle({
    required this.report,
    required this.spec,
    required this.prefs,
    required this.currencies,
    required this.postedEntries,
    required this.billsVsDaily,
    required this.verdict,
    required this.today,
    required this.isToday,
    required this.dateLabel,
    this.selectedDayBudget,
  });
}

String _formatDailyLabel(DateTime date, DateTime today) {
  final wk = _wideShortWeekdays[date.weekday - 1];
  final m = wideShortMonths[date.month - 1];
  final diff = date.difference(today).inDays;
  if (diff == 0) return 'Today · $wk, $m ${date.day}';
  if (diff == -1) return 'Yesterday · $wk, $m ${date.day}';
  if (diff == 1) return 'Tomorrow · $wk, $m ${date.day}';
  return '$wk, $m ${date.day}, ${date.year}';
}

/// Watches all providers required for a Daily Report and returns a ready-to-use
/// [WideDailyReportBundle].
WideDailyReportBundle watchWideDailyReport(
  WidgetRef ref, {
  required DateTime selectedDate,
  ReportSpendMode spendMode = ReportSpendMode.actual,
  ReportLedgerLens? lens,
  ReportProjectionBasis projectionBasis =
      ReportProjectionBasis.historicalDailyAvg,
}) {
  ref.watch(currentLocalDateProvider);
  final date = ReportCalculator.dateOnly(selectedDate);
  final today = ReportCalculator.dateOnly(DateTime.now());
  final isToday = date == today;
  final selectedIso = formatIsoDate(date);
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

  final contextStart = date.subtract(const Duration(days: 29));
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
    date: date,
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

  final billsVsDaily = wideBuildBillsVsDaily(
    actualBillsMinor: report.actualBillsMinor,
    billsMinor: report.actualBillsMinor + report.projectedBillsMinor,
    dailyMinor: report.combinedDiscretionaryMinor,
    scheduledItems: report.scheduledItems,
    todayIso: todayIso,
  );

  return WideDailyReportBundle(
    report: report,
    spec: spec,
    prefs: prefs,
    currencies: currencies,
    postedEntries: postedEntries,
    billsVsDaily: billsVsDaily,
    verdict: ReportGlance.forDaily(report, spec),
    today: today,
    isToday: isToday,
    dateLabel: _formatDailyLabel(date, today),
    selectedDayBudget: dailyBudgetDays[selectedIso],
  );
}

/// Opens the themed per-day budget editor and persists the single-day override
/// (or resets to template) via [PreferencesActions].
Future<void> editWideDayBudget(
  BuildContext context,
  WidgetRef ref, {
  required DateTime date,
  required int currentBudgetMinor,
  required AppPreferences prefs,
  required CurrencySpec spec,
  DailyBudgetDay? existingRecord,
}) async {
  final result = await showDailyBudgetDayEditSheet(
    context,
    date: date,
    currentBudgetMinor: currentBudgetMinor,
    templateBudgetMinor: prefs.userDailyLimitForDate(date),
    spec: spec,
    existingRecord: existingRecord,
  );
  if (result == null) return;
  final iso = DailyBudgetDateKey.calendarIso(date);
  final actions = ref.read(preferencesActionsProvider);
  if (result.resetToTemplate) {
    await actions.clearDailyBudgetForDate(
      isoDate: iso,
      currencyCode: spec.code,
    );
  } else if (result.budgetMinor != null) {
    await actions.setDailyBudgetForDate(
      isoDate: iso,
      budgetMinor: result.budgetMinor!,
      currencyCode: spec.code,
      notes: result.notes,
    );
  }
}

/// Plug-and-play Daily Activity chart card with built-in 30D / 7D switcher.
class WideDailyActivityChartCard extends StatefulWidget {
  final DailyReportData report;
  final CurrencySpec spec;
  final int dailyLimitMinor;
  final ReportSpendMode spendMode;
  final ReportProjectionBasis projectionBasis;
  final ValueChanged<DateTime>? onSelectDay;

  const WideDailyActivityChartCard({
    super.key,
    required this.report,
    required this.spec,
    required this.dailyLimitMinor,
    required this.spendMode,
    required this.projectionBasis,
    this.onSelectDay,
  });

  @override
  State<WideDailyActivityChartCard> createState() =>
      _WideDailyActivityChartCardState();
}

class _WideDailyActivityChartCardState
    extends State<WideDailyActivityChartCard> {
  int _activityWindowDays = 30;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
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
                  days: widget.report.last30Days,
                  spendMode: widget.spendMode,
                  currency: widget.spec,
                  dailyLimitMinor: widget.dailyLimitMinor,
                  averageMinor: widget.report.historicalDailyAvgMinor,
                  onSelectDay: widget.onSelectDay == null
                      ? null
                      : (d) =>
                          widget.onSelectDay!(ReportCalculator.dateOnly(d)),
                )
              : ForecastDailyBarChart(
                  days: widget.report.contextDays,
                  spendMode: widget.spendMode,
                  currency: widget.spec,
                  dailyLimitMinor: widget.dailyLimitMinor,
                  averageMinor: widget.report.historicalDailyAvgMinor,
                  projectionLabel:
                      widget.projectionBasis == ReportProjectionBasis.dailyLimit
                          ? 'Daily Limit'
                          : 'Avg Spend',
                ),
        ),
      ],
    );
  }
}

/// Plug-and-play Daily Spend hero summary card with daily budget progress bar
/// and Yesterday / 30d Avg / Same-Weekday comparison stats.
class WideDailySpendHeroCard extends StatelessWidget {
  final DailyReportData report;
  final CurrencySpec spec;
  final ReportSpendMode spendMode;
  final DailyBudgetDay? dayBudgetRecord;
  final VoidCallback? onEditDayBudget;

  const WideDailySpendHeroCard({
    super.key,
    required this.report,
    required this.spec,
    required this.spendMode,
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

    return HyperGlassCard(
      tintColor: const Color(0xFF10B981),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            report.periodState == ReportPeriodState.future
                ? (spendMode == ReportSpendMode.actual
                    ? 'Estimated Total (incl. bills)'
                    : 'Estimated Everyday Spending')
                : (spendMode == ReportSpendMode.actual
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Text(
                'Yesterday: ${wideFormatMinor(report.previousDaySpendMinor, spec)}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (report.historicalDailyAvgMinor > 0)
                Text(
                  '30d Avg: ${wideFormatMinor(report.historicalDailyAvgMinor, spec)}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (report.sameWeekdayAvgMinor > 0)
                Text(
                  'Avg ${_wideShortWeekdays[report.date.weekday - 1]}: ${wideFormatMinor(report.sameWeekdayAvgMinor, spec)}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Plug-and-play Bills & Fixed vs. Daily Spend card for a day.
class WideDailyBillsVsDailyCard extends StatelessWidget {
  final BillsVsDailyData billsVsDaily;
  final CurrencySpec spec;

  const WideDailyBillsVsDailyCard({
    super.key,
    required this.billsVsDaily,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    if (billsVsDaily.billsMinor <= 0 && billsVsDaily.dailyMinor <= 0) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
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
    );
  }
}

/// Plug-and-play list of posted transactions for the selected day.
class WideDailyTransactionsCard extends ConsumerWidget {
  final List<EntryWithDetails> entries;
  final List<CurrencyRecord> currencies;
  final CurrencySpec fallbackSpec;

  const WideDailyTransactionsCard({
    super.key,
    required this.entries,
    required this.currencies,
    required this.fallbackSpec,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        HyperSectionLabel('TRANSACTIONS (${entries.length})'),
        HyperGlassCard(
          padding: const EdgeInsets.all(14),
          child: entries.isEmpty
              ? Text(
                  'No transactions recorded on this day.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Builder(
                        builder: (_) {
                          final e = entries[i];
                          final eCcy = e.postings.firstOrNull?.currencyCode ??
                              fallbackSpec.code;
                          final eSpec = wideResolveCurrency(currencies, eCcy);
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            onTap: () => showWideEntryDetailDialog(
                              context,
                              ref,
                              e.entry.uuid,
                            ),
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
                              wideFormatMinor(e.totalDebitMinor, eSpec),
                              style: theme.textTheme.bodyMedium?.copyWith(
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
    );
  }
}
