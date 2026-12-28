// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/wide_helpers.dart';
import 'wide_report_shared_widgets.dart';

/// Computed data bundle returned by [watchWideBudgetAdherenceReport] for
/// building custom Wide Daily Limit & Overspend report layouts.
class WideBudgetAdherenceBundle {
  final DailyLimitAdherenceReportData report;
  final CurrencySpec spec;
  final DateTime today;

  const WideBudgetAdherenceBundle({
    required this.report,
    required this.spec,
    required this.today,
  });
}

/// Watches all providers needed for a historical Daily Limit & Overspend
/// report over [windowDays] (e.g. 7, 14, 30, 90).
WideBudgetAdherenceBundle watchWideBudgetAdherenceReport(
  WidgetRef ref, {
  int windowDays = 30,
  DateTime? endDate,
}) {
  ref.watch(currentLocalDateProvider);
  final today = ReportCalculator.dateOnly(DateTime.now());
  final end = ReportCalculator.dateOnly(endDate ?? today);
  final start = end.subtract(Duration(days: (windowDays < 1 ? 1 : windowDays) - 1));

  final prefs =
      ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
  final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
  final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
  final rollups = ref
          .watch(
            dailyRollupsProvider(
              DateRange(
                startDate: formatIsoDate(start),
                endDate: formatIsoDate(end),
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
                startDate: formatIsoDate(start),
                endDate: formatIsoDate(end),
              ),
            ),
          )
          .asData
          ?.value ??
      const <String, DailyBudgetDay>{};

  final report = ReportCalculator.buildDailyLimitAdherenceReport(
    today: today,
    endDate: end,
    windowDays: windowDays,
    currencyCode: spec.code,
    currentDailyLimitMinor: prefs.dailySpendLimitMinor,
    dailyLimitHistory: prefs.dailyLimitHistory,
    weekdayBudgetCapsMinor: prefs.weekdayBudgetCapsMinor,
    approvedDailyLimitsByDate: prefs.approvedDailyLimitsByDate,
    dailyBudgetDays: dailyBudgetDays,
    rollups: rollups,
  );

  return WideBudgetAdherenceBundle(
    report: report,
    spec: spec,
    today: today,
  );
}

/// Plug-and-play 4-card KPI row for Daily Limit & Overspend reports.
class WideBudgetAdherenceKpiRow extends StatelessWidget {
  final DailyLimitAdherenceReportData report;
  final CurrencySpec spec;

  const WideBudgetAdherenceKpiRow({
    super.key,
    required this.report,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (report.adherenceFraction * 100).round();
    final adherenceColor = pct >= 80
        ? const Color(0xFF10B981)
        : (pct >= 55 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444));

    return Row(
      children: [
        Expanded(
          child: WideReportKpiCard(
            label: 'On-Track Rate (${report.windowDays}D)',
            value: '$pct%',
            valueColor: adherenceColor,
            sub:
                '${report.daysOnTrack} on track · ${report.daysOverLimit} over · Best ${report.longestOnTrackStreak}d',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: WideReportKpiCard(
            label: 'Total Overspent',
            value: wideFormatMinor(report.totalOverspendMinor, spec),
            valueColor: report.totalOverspendMinor > 0
                ? const Color(0xFFEF4444)
                : const Color(0xFF10B981),
            sub: report.daysOverLimit > 0
                ? 'Avg ${wideFormatMinor(report.averageOverspendOnOverDaysMinor, spec)}/over day'
                : 'Zero overspent days',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: WideReportKpiCard(
            label: 'Saved Under Limit',
            value: wideFormatMinor(report.totalSavedMinor, spec),
            valueColor: const Color(0xFF10B981),
            sub: '${report.noSpendDays} no-spend days',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: WideReportKpiCard(
            label: 'Net vs. Daily Limits',
            value: wideFormatMinor(
              report.netVarianceMinor,
              spec,
              showSign: true,
            ),
            valueColor: report.netVarianceMinor > 0
                ? const Color(0xFFEF4444)
                : const Color(0xFF10B981),
            sub:
                'Spent ${wideFormatMinor(report.totalSpentMinor, spec)} / ${wideFormatMinor(report.totalBudgetMinor, spec)}',
          ),
        ),
      ],
    );
  }
}

/// Plug-and-play day-by-day list comparing each past day's spend against its
/// historical daily limit.
class WideBudgetAdherenceDayListCard extends StatefulWidget {
  final DailyLimitAdherenceReportData report;
  final CurrencySpec spec;
  final ValueChanged<DateTime>? onSelectDay;

  const WideBudgetAdherenceDayListCard({
    super.key,
    required this.report,
    required this.spec,
    this.onSelectDay,
  });

  @override
  State<WideBudgetAdherenceDayListCard> createState() =>
      _WideBudgetAdherenceDayListCardState();
}

class _WideBudgetAdherenceDayListCardState
    extends State<WideBudgetAdherenceDayListCard> {
  bool _overspentOnly = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final visibleDays = (_overspentOnly
            ? widget.report.days.where((d) => d.isOverLimit).toList()
            : widget.report.days.toList())
        .reversed
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: HyperSectionLabel(
                _overspentOnly
                    ? 'OVERSPENT DAYS (${visibleDays.length})'
                    : 'DAILY LIMIT BREAKDOWN (${visibleDays.length}D)',
              ),
            ),
            FilterChip(
              label: const Text('Overspent only'),
              selected: _overspentOnly,
              onSelected: (v) => setState(() => _overspentOnly = v),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        const SizedBox(height: 6),
        HyperGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: visibleDays.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    _overspentOnly
                        ? 'Zero overspent days in this window.'
                        : 'No days to display.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < visibleDays.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Builder(
                        builder: (_) {
                          final day = visibleDays[i];
                          final statusColor = day.isOverLimit
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981);
                          return InkWell(
                            onTap: widget.onSelectDay == null
                                ? null
                                : () => widget.onSelectDay!(day.date),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          wideFormatDate(day.isoDate),
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'Spent ${wideFormatMinor(day.spentMinor, widget.spec)} / ${wideFormatMinor(day.limitMinor, widget.spec)}',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Text(
                                        day.isOverLimit
                                            ? '+${wideFormatMinor(day.overspendMinor, widget.spec)} over'
                                            : (day.isNoSpend
                                                ? 'No spend'
                                                : '${wideFormatMinor(day.savedMinor, widget.spec)} left'),
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                          color: statusColor,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: LinearProgressIndicator(
                                      value: day.usedFraction.clamp(0.0, 1.0),
                                      minHeight: 5,
                                      backgroundColor: isDark
                                          ? Colors.white.withValues(alpha: 0.08)
                                          : Colors.black
                                              .withValues(alpha: 0.06),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        statusColor,
                                      ),
                                    ),
                                  ),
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

/// Plug-and-play timeline card showing recorded effective-dated daily limit
/// changes.
class WideDailyLimitHistoryCard extends StatelessWidget {
  final List<DailyLimitChangeEntry> limitChanges;
  final CurrencySpec spec;

  const WideDailyLimitHistoryCard({
    super.key,
    required this.limitChanges,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    if (limitChanges.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HyperSectionLabel('DAILY LIMIT HISTORY'),
        HyperGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < limitChanges.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.history_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  title: Text(
                    limitChanges[i].isInitialBaseline
                        ? 'Previous baseline'
                        : 'Effective ${limitChanges[i].effectiveIsoDate}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: Text(
                    '${wideFormatMinor(limitChanges[i].limitMinor, spec)}/day',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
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
