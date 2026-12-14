// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';

import '../shared/ui_helpers.dart';

Color _statusColor(ReportHealthStatus status) => switch (status) {
      ReportHealthStatus.onTrack => const Color(0xFF10B981),
      ReportHealthStatus.watchOut => const Color(0xFFF59E0B),
      ReportHealthStatus.overBudget => const Color(0xFFEF4444),
    };

IconData _statusIcon(ReportHealthStatus status) => switch (status) {
      ReportHealthStatus.onTrack => Icons.check_circle_rounded,
      ReportHealthStatus.watchOut => Icons.warning_amber_rounded,
      ReportHealthStatus.overBudget => Icons.error_rounded,
    };

/// Traffic-light plain-English verdict card placed at the top of report screens.
class ReportVerdictBanner extends StatelessWidget {
  final ReportGlanceVerdict verdict;

  const ReportVerdictBanner({super.key, required this.verdict});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final color = _statusColor(verdict.status);

    return HyperGlassCard(
      tintColor: visual.isOled ? null : color,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(_statusIcon(verdict.status), size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    verdict.badge,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                      fontSize: 10.5,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  verdict.headline,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  verdict.detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Visual two-bar comparison of Money In vs. Money Out + Safe-to-Spend/day pill.
class MoneyInVsOutBar extends StatelessWidget {
  final int incomeMinor;
  final int spendMinor;
  final CurrencySpec spec;
  final int? safePerDayMinor;
  final bool isForecast;

  const MoneyInVsOutBar({
    super.key,
    required this.incomeMinor,
    required this.spendMinor,
    required this.spec,
    this.safePerDayMinor,
    this.isForecast = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final maxVal = incomeMinor > spendMinor ? incomeMinor : spendMinor;
    final inFrac = maxVal > 0 ? (incomeMinor / maxVal).clamp(0.0, 1.0) : 0.0;
    final outFrac = maxVal > 0 ? (spendMinor / maxVal).clamp(0.0, 1.0) : 0.0;
    final netMinor = incomeMinor - spendMinor;
    final overIncome = incomeMinor > 0 && netMinor < 0;
    final outColor = overIncome
        ? theme.colorScheme.error
        : (incomeMinor > 0 && spendMinor > incomeMinor * 0.85
            ? const Color(0xFFF59E0B)
            : theme.colorScheme.primary);
    final trackColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FlowBarRow(
          label: isForecast ? 'Money In (est.)' : 'Money In',
          value: formatMinor(incomeMinor, spec),
          fraction: inFrac,
          barColor: const Color(0xFF10B981),
          trackColor: trackColor,
        ),
        const SizedBox(height: 8),
        _FlowBarRow(
          label: isForecast ? 'Money Out (est.)' : 'Money Out',
          value: formatMinor(spendMinor, spec),
          fraction: outFrac,
          barColor: outColor,
          trackColor: trackColor,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              netMinor >= 0
                  ? '${formatMinor(netMinor, spec)} left over'
                  : '${formatMinor(-netMinor, spec)} over income',
              style: theme.textTheme.labelMedium?.copyWith(
                color: netMinor >= 0
                    ? const Color(0xFF10B981)
                    : theme.colorScheme.error,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (safePerDayMinor != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Safe/day: ${formatMinor(safePerDayMinor!, spec)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF10B981),
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _FlowBarRow extends StatelessWidget {
  final String label;
  final String value;
  final double fraction;
  final Color barColor;
  final Color trackColor;

  const _FlowBarRow({
    required this.label,
    required this.value,
    required this.fraction,
    required this.barColor,
    required this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              value,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 7,
            backgroundColor: trackColor,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
      ],
    );
  }
}

/// Compact header button that opens plain-English report options.
class ReportOptionsChip extends StatelessWidget {
  final ReportSpendMode spendMode;
  final ReportProjectionBasis projectionBasis;
  final bool showProjectionBasis;
  final VoidCallback onTap;

  const ReportOptionsChip({
    super.key,
    required this.spendMode,
    required this.projectionBasis,
    required this.showProjectionBasis,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCustom = spendMode == ReportSpendMode.discretionary ||
        (showProjectionBasis &&
            projectionBasis == ReportProjectionBasis.dailyLimit);
    return ActionChip(
      avatar: Icon(
        Icons.tune_rounded,
        size: 16,
        color: hasCustom
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
      ),
      label: Text(
        'Options',
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: hasCustom ? theme.colorScheme.primary : null,
        ),
      ),
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }
}

/// Plain-English bottom sheet for switching fixed-bills inclusion & forecast pace.
Future<void> showReportOptionsSheet(
  BuildContext context, {
  required ReportSpendMode spendMode,
  required ReportProjectionBasis projectionBasis,
  required bool showProjectionBasis,
  required ValueChanged<ReportSpendMode> onSpendModeChanged,
  required ValueChanged<ReportProjectionBasis> onProjectionBasisChanged,
  int? weekStartDay,
  ValueChanged<int>? onWeekStartDayChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (ctx) {
      var mode = spendMode;
      var basis = projectionBasis;
      var startDay = weekStartDay ?? DateTime.monday;
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final theme = Theme.of(ctx);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HyperSheetHandle(),
                Text(
                  'View Options',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Include fixed bills & loans',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    mode == ReportSpendMode.actual
                        ? 'Showing everything (bills + everyday spending)'
                        : 'Showing everyday spending only',
                    style: theme.textTheme.bodySmall,
                  ),
                  value: mode == ReportSpendMode.actual,
                  onChanged: (includeBills) {
                    final next = includeBills
                        ? ReportSpendMode.actual
                        : ReportSpendMode.discretionary;
                    setSheetState(() => mode = next);
                    onSpendModeChanged(next);
                  },
                ),
                if (showProjectionBasis) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Estimate future days using',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  HyperSegmentedControl<ReportProjectionBasis>(
                    selected: basis,
                    onChanged: (next) {
                      setSheetState(() => basis = next);
                      onProjectionBasisChanged(next);
                    },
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
                ],
                if (onWeekStartDayChanged != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Week starts on',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final entry in const [
                        (DateTime.sunday, 'Sun'),
                        (DateTime.monday, 'Mon'),
                        (DateTime.tuesday, 'Tue'),
                        (DateTime.wednesday, 'Wed'),
                        (DateTime.thursday, 'Thu'),
                        (DateTime.friday, 'Fri'),
                        (DateTime.saturday, 'Sat'),
                      ])
                        ChoiceChip(
                          label: Text(entry.$2),
                          visualDensity: VisualDensity.compact,
                          selected: startDay == entry.$1,
                          onSelected: (selected) {
                            if (!selected) return;
                            setSheetState(() => startDay = entry.$1);
                            onWeekStartDayChanged(entry.$1);
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      );
    },
  );
}

/// Compact period-over-period delta badge next to category amounts.
class CategoryDeltaChip extends StatelessWidget {
  final ReportCategorySlice slice;
  final CurrencySpec spec;

  const CategoryDeltaChip({
    super.key,
    required this.slice,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    if (slice.previousAmountMinor <= 0 || slice.deltaMinor == 0) {
      return const SizedBox.shrink();
    }
    final isUp = slice.deltaMinor > 0;
    final color = isUp ? const Color(0xFFEF4444) : const Color(0xFF10B981);
    final arrow = isUp ? '↑' : '↓';
    final pct = slice.deltaPercent;
    final text = (pct != null && pct.abs() <= 999)
        ? '$arrow ${pct.abs().round()}%'
        : '$arrow ${formatMinor(slice.deltaMinor.abs(), spec)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 10,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
    );
  }
}

/// Expandable section for secondary deep-dive charts & breakdowns.
class CollapsibleReportSection extends StatefulWidget {
  final String title;
  final String? summary;
  final bool initiallyExpanded;
  final Widget child;

  const CollapsibleReportSection({
    super.key,
    required this.title,
    this.summary,
    this.initiallyExpanded = false,
    required this.child,
  });

  @override
  State<CollapsibleReportSection> createState() =>
      _CollapsibleReportSectionState();
}

class _CollapsibleReportSectionState extends State<CollapsibleReportSection> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                      ),
                      if (!_expanded &&
                          widget.summary != null &&
                          widget.summary!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            widget.summary!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  _expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        if (_expanded) ...[
          const SizedBox(height: 4),
          widget.child,
        ],
      ],
    );
  }
}
