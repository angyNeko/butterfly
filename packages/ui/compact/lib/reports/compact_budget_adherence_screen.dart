// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';
import 'compact_daily_report_screen.dart';

const List<String> _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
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

/// Compact screen displaying historical Daily Limit Adherence & Overspend
/// evaluated against the daily limit that was effective on each past day.
class CompactBudgetAdherenceScreen extends ConsumerStatefulWidget {
  final int initialWindowDays;

  const CompactBudgetAdherenceScreen({
    super.key,
    this.initialWindowDays = 30,
  });

  @override
  ConsumerState<CompactBudgetAdherenceScreen> createState() =>
      _CompactBudgetAdherenceScreenState();
}

class _CompactBudgetAdherenceScreenState
    extends ConsumerState<CompactBudgetAdherenceScreen> {
  late int _windowDays = widget.initialWindowDays;
  bool _overspentOnly = false;

  String _formatDayLabel(DateTime d, DateTime today) {
    final wk = _shortWeekdays[d.weekday - 1];
    final m = _shortMonths[d.month - 1];
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today · $m ${d.day}';
    if (diff == 1) return 'Yesterday · $m ${d.day}';
    return '$wk, $m ${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    ref.watch(currentLocalDateProvider);

    final today = ReportCalculator.dateOnly(DateTime.now());
    final start = today.subtract(Duration(days: _windowDays - 1));
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);

    final rollups = ref
            .watch(
              dailyRollupsProvider(
                DateRange(
                  startDate: formatIsoDate(start),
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
                  startDate: formatIsoDate(start),
                  endDate: formatIsoDate(today),
                ),
              ),
            )
            .asData
            ?.value ??
        const <String, DailyBudgetDay>{};

    final report = ReportCalculator.buildDailyLimitAdherenceReport(
      today: today,
      windowDays: _windowDays,
      currencyCode: spec.code,
      currentDailyLimitMinor: prefs.dailySpendLimitMinor,
      dailyLimitHistory: prefs.dailyLimitHistory,
      weekdayBudgetCapsMinor: prefs.weekdayBudgetCapsMinor,
      approvedDailyLimitsByDate: prefs.approvedDailyLimitsByDate,
      dailyBudgetDays: dailyBudgetDays,
      rollups: rollups,
    );

    final visibleDays = (_overspentOnly
            ? report.days.where((d) => d.isOverLimit).toList()
            : report.days.toList())
        .reversed
        .toList();

    final adherencePct = (report.adherenceFraction * 100).round();
    final adherenceColor = adherencePct >= 80
        ? const Color(0xFF10B981)
        : (adherencePct >= 55
            ? const Color(0xFFF59E0B)
            : const Color(0xFFEF4444));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily Limit & Overspend'),
      ),
      body: HyperAmbientCanvas(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
          children: [
            // Window selector
            HyperSegmentedControl<int>(
              selected: _windowDays,
              onChanged: (v) => setState(() => _windowDays = v),
              segments: const [
                HyperSegment(value: 7, label: '7D'),
                HyperSegment(value: 14, label: '14D'),
                HyperSegment(value: 30, label: '30D'),
                HyperSegment(value: 90, label: '90D'),
              ],
            ),
            const SizedBox(height: 14),

            // Hero Summary Card
            HyperGlassCard(
              tintColor: adherenceColor,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ON-TRACK RATE (${_windowDays}D)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$adherencePct%',
                              style: theme.textTheme.displaySmall?.copyWith(
                                color: adherenceColor,
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${report.daysOnTrack} on track · ${report.daysOverLimit} over',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Best streak: ${report.longestOnTrackStreak}d · ${report.noSpendDays} no-spend',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _MetricTile(
                          label: 'Total Overspent',
                          value: formatMinor(report.totalOverspendMinor, spec),
                          color: report.totalOverspendMinor > 0
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MetricTile(
                          label: 'Saved Under Limit',
                          value: formatMinor(report.totalSavedMinor, spec),
                          color: const Color(0xFF10B981),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MetricTile(
                          label: 'Net vs Limits',
                          value: formatMinor(
                            report.netVarianceMinor,
                            spec,
                            showSign: true,
                          ),
                          color: report.netVarianceMinor > 0
                              ? const Color(0xFFEF4444)
                              : const Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                  if (report.worstOverspendDay != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: Color(0xFFEF4444),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Highest overspend: ${_formatDayLabel(report.worstOverspendDay!.date, today)} '
                              '(+${formatMinor(report.worstOverspendDay!.overspendMinor, spec)} over '
                              '${formatMinor(report.worstOverspendDay!.limitMinor, spec)} limit)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: const Color(0xFFEF4444),
                                fontWeight: FontWeight.w700,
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
            const SizedBox(height: 16),

            // Day-by-Day Breakdown
            Row(
              children: [
                Expanded(
                  child: HyperSectionLabel(
                    _overspentOnly
                        ? 'OVERSPENT DAYS (${visibleDays.length})'
                        : 'DAILY BREAKDOWN (${visibleDays.length}D)',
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: visibleDays.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        _overspentOnly
                            ? 'Zero overspent days in the last $_windowDays days!'
                            : 'No days to display.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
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
                              final frac = day.usedFraction.clamp(0.0, 1.0);
                              return InkWell(
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => CompactDailyReportScreen(
                                      initialDate: day.date,
                                    ),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              _formatDayLabel(day.date, today),
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            day.isOverLimit
                                                ? '+${formatMinor(day.overspendMinor, spec)} over'
                                                : (day.isNoSpend
                                                    ? 'No spend'
                                                    : '${formatMinor(day.savedMinor, spec)} left'),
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
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Text(
                                            'Spent ${formatMinor(day.spentMinor, spec)}',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            'Limit ${formatMinor(day.limitMinor, spec)}',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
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
                                          value: frac,
                                          minHeight: 5,
                                          backgroundColor: isDark
                                              ? Colors.white
                                                  .withValues(alpha: 0.08)
                                              : Colors.black
                                                  .withValues(alpha: 0.06),
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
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

            // Recorded Daily Limit History
            if (report.limitChanges.isNotEmpty) ...[
              const SizedBox(height: 16),
              const HyperSectionLabel('DAILY LIMIT HISTORY'),
              HyperGlassCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(
                  children: [
                    for (var i = 0; i < report.limitChanges.length; i++) ...[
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
                          report.limitChanges[i].isInitialBaseline
                              ? 'Previous baseline'
                              : 'Effective ${report.limitChanges[i].effectiveIsoDate}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: Text(
                          '${formatMinor(report.limitChanges[i].limitMinor, spec)}/day',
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
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface
            .withValues(alpha: isDark ? 0.06 : 0.04),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
