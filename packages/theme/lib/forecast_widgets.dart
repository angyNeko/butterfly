// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

import 'forecast_theme.dart';
import 'hyper_glass.dart';

/// Traffic-light plain-English verdict banner for the Cash Forecast page,
/// matching the visual style of Daily, Weekly, and Monthly report verdicts.
class ForecastVerdictBanner extends StatelessWidget {
  final ReportGlanceVerdict verdict;
  final bool isWide;

  const ForecastVerdictBanner({
    super.key,
    required this.verdict,
    this.isWide = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final color = switch (verdict.status) {
      ReportHealthStatus.onTrack => const Color(0xFF10B981),
      ReportHealthStatus.watchOut => const Color(0xFFF59E0B),
      ReportHealthStatus.overBudget => const Color(0xFFEF4444),
    };
    final icon = switch (verdict.status) {
      ReportHealthStatus.onTrack => Icons.check_circle_rounded,
      ReportHealthStatus.watchOut => Icons.warning_amber_rounded,
      ReportHealthStatus.overBudget => Icons.error_rounded,
    };

    if (isWide) {
      return HyperGlassCard(
        tintColor: visual.isOled ? null : color,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: color.withValues(alpha: 0.16),
              foregroundColor: color,
              child: Icon(icon, size: 19),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                verdict.badge,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${verdict.headline} ${verdict.detail}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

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
            child: Icon(icon, size: 18, color: color),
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

/// Top bar for Cash Forecast: timeframe control (`3M`/`6M`/`12M`),
/// Starting Numbers button, and Add Extra button.
class ForecastTopBar extends StatelessWidget {
  final ProjectionScenario scenario;
  final ValueChanged<ForecastHorizon> onHorizonChanged;
  final VoidCallback onAddWhatIf;
  final VoidCallback onOpenOverrides;
  final bool hasCustomOverrides;

  const ForecastTopBar({
    super.key,
    required this.scenario,
    required this.onHorizonChanged,
    required this.onAddWhatIf,
    required this.onOpenOverrides,
    this.hasCustomOverrides = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        SegmentedButton<ForecastHorizon>(
          segments: [
            for (final h in ForecastHorizon.values)
              ButtonSegment<ForecastHorizon>(
                value: h,
                label: Text(h.label),
              ),
          ],
          selected: {scenario.horizon},
          onSelectionChanged: (set) {
            if (set.isNotEmpty) onHorizonChanged(set.first);
          },
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton.icon(
              onPressed: onOpenOverrides,
              style: hasCustomOverrides
                  ? OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.primary,
                      side: BorderSide(color: theme.colorScheme.primary),
                    )
                  : null,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Starting Numbers'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: onAddWhatIf,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Extra'),
            ),
          ],
        ),
      ],
    );
  }
}

/// 4-card summary strip: Cash on Hand, Lowest Balance, End Balance,
/// and Safe Daily Limit. Adapts 2x2 on compact, 4-across on wide.
class ForecastKpiStrip extends StatelessWidget {
  final ForecastResult result;
  final bool isWide;

  const ForecastKpiStrip({
    super.key,
    required this.result,
    this.isWide = false,
  });

  @override
  Widget build(BuildContext context) {
    final ft = CashFlowForecastTheme.of(context);
    final spec = result.currencySpec;
    final trough = result.troughBucket;
    final troughNeg = trough.endingCashMinor < 0;
    final endNeg = result.horizonEndingCashMinor < 0;
    final be = result.breakEven;

    final cards = [
      _KpiCard(
        title: 'Cash on Hand',
        value: CashFlowForecastTheme.formatMoney(result.openingCashMinor, spec),
        subtitle: result.isOpeningCashOverridden
            ? 'Custom amount set'
            : 'Cash, bank & e-wallets',
        tooltip:
            'Total starting cash across your cash, bank, and e-wallet accounts.',
        icon: Icons.account_balance_wallet_rounded,
        accent: ft.activePlanColor,
      ),
      _KpiCard(
        title: 'Lowest Balance',
        value: CashFlowForecastTheme.formatMoney(trough.endingCashMinor, spec),
        subtitle: troughNeg
            ? 'Runs short in ${trough.label}'
            : 'Tightest in ${trough.label}',
        tooltip: 'The lowest projected month-end balance in this timeframe.',
        icon: troughNeg
            ? Icons.warning_amber_rounded
            : Icons.trending_down_rounded,
        accent: troughNeg ? ft.negativeTextColor : ft.breakEvenColor,
        highlightNegative: troughNeg,
      ),
      _KpiCard(
        title: 'End Balance',
        value: CashFlowForecastTheme.formatMoney(
          result.horizonEndingCashMinor,
          spec,
        ),
        subtitle: 'By end of ${result.buckets.last.label}',
        tooltip:
            'Your projected cash balance at the end of ${result.buckets.last.label}.',
        icon: Icons.flag_rounded,
        accent: endNeg ? ft.negativeTextColor : ft.positiveTextColor,
        highlightNegative: endNeg,
      ),
      _KpiCard(
        title: be.isWeekdaySplitHighCap
            ? 'Safe Busy Cap'
            : 'Safe Daily Limit',
        value: be.isFeasible
            ? '${CashFlowForecastTheme.formatMoney(be.dailyCapMinor, spec)}/day'
            : 'Bills too high',
        subtitle: be.isFeasible
            ? (be.isWeekdaySplitHighCap
                ? 'Quiet days at ${CashFlowForecastTheme.formatCompact(be.lowDayCapMinor ?? 0, spec)}/day'
                : 'Max spend to stay above ${spec.symbol}0')
            : 'Bills exceed cash & income',
        tooltip:
            'The most you can spend each day on everyday items without your balance dropping below ${spec.symbol}0.',
        icon: Icons.speed_rounded,
        accent: be.isFeasible ? ft.breakEvenColor : ft.negativeTextColor,
        highlightNegative: !be.isFeasible,
      ),
    ];

    if (isWide) {
      return Row(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            Expanded(child: cards[i]),
            if (i < cards.length - 1) const SizedBox(width: 12),
          ],
        ],
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final String tooltip;
  final IconData icon;
  final Color accent;
  final bool highlightNegative;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.tooltip,
    required this.icon,
    required this.accent,
    this.highlightNegative = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      triggerMode: TooltipTriggerMode.tap,
      child: HyperGlassCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.info_outline_rounded,
                  size: 13,
                  color:
                      theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: highlightNegative ? accent : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: highlightNegative
                    ? accent
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Daily Spending Plan panel: spending mode selector, sliders, busy-day chips,
/// Planned Extras planner, and collapsible More Options section.
class ForecastScenarioControlsPanel extends StatelessWidget {
  final ProjectionScenario scenario;
  final ForecastResult result;
  final List<ProjectionAdjustment> adjustments;
  final ValueChanged<ProjectionScenario> onScenarioChanged;
  final void Function(String uuid, bool enabled) onToggleAdjustment;
  final ValueChanged<ProjectionAdjustment> onEditAdjustment;
  final ValueChanged<String> onDeleteAdjustment;
  final VoidCallback onAddWhatIf;
  final VoidCallback? onOpenOverrides;

  const ForecastScenarioControlsPanel({
    super.key,
    required this.scenario,
    required this.result,
    required this.adjustments,
    required this.onScenarioChanged,
    required this.onToggleAdjustment,
    required this.onEditAdjustment,
    required this.onDeleteAdjustment,
    required this.onAddWhatIf,
    this.onOpenOverrides,
  });

  static const List<({int weekday, String label, String fullName})>
      _weekdayLabels = [
    (weekday: DateTime.monday, label: 'M', fullName: 'Monday'),
    (weekday: DateTime.tuesday, label: 'T', fullName: 'Tuesday'),
    (weekday: DateTime.wednesday, label: 'W', fullName: 'Wednesday'),
    (weekday: DateTime.thursday, label: 'T', fullName: 'Thursday'),
    (weekday: DateTime.friday, label: 'F', fullName: 'Friday'),
    (weekday: DateTime.saturday, label: 'S', fullName: 'Saturday'),
    (weekday: DateTime.sunday, label: 'S', fullName: 'Sunday'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = result.currencySpec;
    final factor = spec.minorUnitFactor;
    final hasCustomMoreOptions = scenario.showFixedOnlyCurve ||
        result.isOpeningCashOverridden ||
        result.isNetPayOverridden;

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Daily Spending Plan',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Estimate everyday non-bill spending (food, transport, shopping)',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mode in VariableSpendMode.values)
                ChoiceChip(
                  label: Text(mode.label),
                  selected: scenario.variableMode == mode,
                  selectedColor: ft.selectedChipBackground,
                  checkmarkColor: ft.selectedChipForeground,
                  labelStyle: scenario.variableMode == mode
                      ? ft.selectedChipLabelStyle
                      : ft.unselectedChipLabelStyle,
                  onSelected: (_) => onScenarioChanged(
                    scenario.copyWith(variableMode: mode),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: ft.badgeSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              scenario.variableMode.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (scenario.variableMode == VariableSpendMode.historicalPace) ...[
            _InfoRow(
              label: 'Your Recent Average',
              value:
                  '${CashFlowForecastTheme.formatMoney(result.dailyRunRateMinor, spec)}/day',
              helper: result.runRateElapsedDays > 0
                  ? 'Average over the last ${result.runRateElapsedDays} days (${scenario.lookbackDays}-day window)'
                  : 'No recent everyday spending logged in the last ${scenario.lookbackDays} days',
            ),
          ] else if (scenario.variableMode == VariableSpendMode.flatDaily) ...[
            _CapSlider(
              label: 'Daily Budget',
              valueMinor: scenario.flatDailyCapMinor,
              maxMajor: math.max(
                3000,
                (scenario.flatDailyCapMinor / factor).ceil() + 500,
              ),
              spec: spec,
              onChanged: (v) =>
                  onScenarioChanged(scenario.copyWith(flatDailyCapMinor: v)),
            ),
          ] else if (scenario.variableMode == VariableSpendMode.weekdaySplit) ...[
            Text(
              'Busy Days (Higher Spend)',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in _weekdayLabels)
                  FilterChip(
                    label: Text(item.label),
                    tooltip: item.fullName,
                    selected: scenario.highSpendWeekdays.contains(item.weekday),
                    selectedColor: ft.selectedChipBackground,
                    checkmarkColor: ft.selectedChipForeground,
                    labelStyle:
                        scenario.highSpendWeekdays.contains(item.weekday)
                            ? ft.selectedChipLabelStyle
                            : ft.unselectedChipLabelStyle,
                    onSelected: (selected) {
                      final next = Set<int>.from(scenario.highSpendWeekdays);
                      if (selected) {
                        next.add(item.weekday);
                      } else {
                        next.remove(item.weekday);
                      }
                      onScenarioChanged(
                        scenario.copyWith(highSpendWeekdays: next),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _CapSlider(
              label: 'Busy-Day Budget',
              valueMinor: scenario.highDayCapMinor,
              maxMajor: math.max(
                3000,
                (scenario.highDayCapMinor / factor).ceil() + 500,
              ),
              spec: spec,
              onChanged: (v) =>
                  onScenarioChanged(scenario.copyWith(highDayCapMinor: v)),
            ),
            const SizedBox(height: 8),
            _CapSlider(
              label: 'Quiet-Day Budget',
              valueMinor: scenario.lowDayCapMinor,
              maxMajor: math.max(
                2000,
                (scenario.lowDayCapMinor / factor).ceil() + 500,
              ),
              spec: spec,
              onChanged: (v) =>
                  onScenarioChanged(scenario.copyWith(lowDayCapMinor: v)),
            ),
          ] else if (scenario.variableMode == VariableSpendMode.flatMonthly) ...[
            _CapSlider(
              label: 'Monthly Budget',
              valueMinor: scenario.flatMonthlyCapMinor,
              stepMajor: 500,
              maxMajor: math.max(
                50000,
                (scenario.flatMonthlyCapMinor / factor).ceil() + 10000,
              ),
              spec: spec,
              onChanged: (v) =>
                  onScenarioChanged(scenario.copyWith(flatMonthlyCapMinor: v)),
            ),
          ],
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Planned Extras (${adjustments.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onAddWhatIf,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          if (adjustments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Test bonuses, payoffs, or big purchases here — nothing changes in your real accounts.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final adj in adjustments) ...[
              Builder(
                builder: (context) {
                  final refDate = result.asOfDate ?? DateTime.now();
                  final today =
                      DateTime(refDate.year, refDate.month, refDate.day);
                  final targetDt = parseIsoDate(adj.targetDate);
                  final isPastExcluded =
                      targetDt != null && !targetDt.isAfter(today);
                  return _WhatIfTile(
                    adjustment: adj,
                    baseSalaryMonthlyMinor:
                        result.effectiveBaseSalaryMonthlyMinor,
                    spec: spec,
                    ft: ft,
                    isPastExcluded: isPastExcluded,
                    onToggle: (v) => onToggleAdjustment(adj.uuid, v),
                    onEdit: () => onEditAdjustment(adj),
                    onDelete: () => onDeleteAdjustment(adj.uuid),
                  );
                },
              ),
            ],
          const Divider(height: 24),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              initiallyExpanded: false,
              title: Text(
                'More options',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text(
                hasCustomMoreOptions
                    ? 'Custom chart line or starting numbers active'
                    : 'Extra chart lines & starting numbers',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Show "Bills Only" line',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    'See your balance if you spent ${spec.symbol}0 on everyday extras',
                  ),
                  value: scenario.showFixedOnlyCurve,
                  onChanged: (v) => onScenarioChanged(
                    scenario.copyWith(showFixedOnlyCurve: v),
                  ),
                ),
                if (onOpenOverrides != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.tune_rounded),
                    title: Text(
                      'Edit Starting Numbers',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: const Text(
                      'Adjust starting cash, take-home pay, or pace window',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: onOpenOverrides,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final String helper;

  const _InfoRow({
    required this.label,
    required this.value,
    required this.helper,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          helper,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _CapSlider extends StatelessWidget {
  final String label;
  final int valueMinor;
  final int maxMajor;
  final int stepMajor;
  final CurrencySpec spec;
  final ValueChanged<int> onChanged;

  const _CapSlider({
    required this.label,
    required this.valueMinor,
    required this.maxMajor,
    this.stepMajor = 50,
    required this.spec,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final major =
        (valueMinor / spec.minorUnitFactor).clamp(0, maxMajor).toDouble();
    final divisions = math.max(1, maxMajor ~/ stepMajor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              CashFlowForecastTheme.formatMoney(valueMinor, spec),
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        Slider(
          value: major,
          min: 0,
          max: maxMajor.toDouble(),
          divisions: divisions,
          onChanged: (v) {
            final snapped = (v / stepMajor).round() * stepMajor;
            onChanged(snapped * spec.minorUnitFactor);
          },
        ),
      ],
    );
  }
}

class _WhatIfTile extends StatelessWidget {
  final ProjectionAdjustment adjustment;
  final int baseSalaryMonthlyMinor;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final bool isPastExcluded;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _WhatIfTile({
    required this.adjustment,
    required this.baseSalaryMonthlyMinor,
    required this.spec,
    required this.ft,
    this.isPastExcluded = false,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolved = adjustment.resolvedAmountMinor(baseSalaryMonthlyMinor);
    final isInflow = adjustment.direction == AdjustmentDirection.inflow;
    final sign = isInflow ? '+' : '-';
    final color = isInflow ? ft.positiveTextColor : ft.negativeTextColor;
    final pctLabel =
        adjustment.amountMode == AdjustmentAmountMode.percentOfBaseSalary
            ? ' (${((adjustment.percentBps ?? 0) / 100).toStringAsFixed(0)}% of salary)'
            : '';
    final isMuted = !adjustment.enabled || isPastExcluded;

    return Opacity(
      opacity: isPastExcluded ? ft.mutedRowOpacity : 1.0,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: Switch.adaptive(
          value: adjustment.enabled,
          onChanged: onToggle,
        ),
        title: Text(
          adjustment.title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            decoration:
                adjustment.enabled ? null : TextDecoration.lineThrough,
          ),
        ),
        subtitle: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('${adjustment.targetDate}$pctLabel'),
            if (isPastExcluded)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: ft.pastBadgeBackground,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Past · excluded',
                  style: ft.pastBadgeTextStyle,
                ),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$sign${CashFlowForecastTheme.formatCompact(resolved, spec)}',
              style: theme.textTheme.labelLarge?.copyWith(
                color: isMuted ? theme.colorScheme.onSurfaceVariant : color,
                fontWeight: FontWeight.w800,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: onEdit,
              tooltip: 'Edit',
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              onPressed: onDelete,
              tooltip: 'Delete',
            ),
          ],
        ),
      ),
    );
  }
}

/// Expandable Month-by-Month Breakdown Table listing Money In, Bills & Loans,
/// Daily Spend, Left Over, Balance, and expandable itemized due dates.
class ForecastBreakdownTable extends StatefulWidget {
  final ForecastResult result;

  const ForecastBreakdownTable({super.key, required this.result});

  @override
  State<ForecastBreakdownTable> createState() => _ForecastBreakdownTableState();
}

class _ForecastBreakdownTableState extends State<ForecastBreakdownTable> {
  final Set<String> _expandedMonths = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = widget.result.currencySpec;

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Month-by-Month Breakdown',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap any month to see expected paydays, bills, loans, and planned extras',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          for (final b in widget.result.buckets) ...[
            _MonthBreakdownTile(
              bucket: b,
              spec: spec,
              ft: ft,
              expanded: _expandedMonths.contains(b.monthKey),
              onTap: () {
                setState(() {
                  if (_expandedMonths.contains(b.monthKey)) {
                    _expandedMonths.remove(b.monthKey);
                  } else {
                    _expandedMonths.add(b.monthKey);
                  }
                });
              },
            ),
            if (b != widget.result.buckets.last) const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class _MonthBreakdownTile extends StatelessWidget {
  final MonthlyForecastBucket bucket;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final bool expanded;
  final VoidCallback onTap;

  const _MonthBreakdownTile({
    required this.bucket,
    required this.spec,
    required this.ft,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isNegEnd = bucket.endingCashMinor < 0;
    final isNegNet = bucket.netFlowMinor < 0;
    final netText =
        '${bucket.netFlowMinor >= 0 ? '+' : ''}${CashFlowForecastTheme.formatCompact(bucket.netFlowMinor, spec)}';

    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 560) {
                  return Row(
                    children: [
                      Icon(
                        expanded
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_right_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              bucket.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (bucket.isPartialFirstMonth)
                              Text(
                                '${bucket.totalDays} days left',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ),
                      _ColCell(
                        label: 'Money In',
                        value: CashFlowForecastTheme.formatCompact(
                          bucket.totalInflowsMinor,
                          spec,
                        ),
                        color: ft.positiveTextColor,
                      ),
                      _ColCell(
                        label: 'Bills & Loans',
                        value: CashFlowForecastTheme.formatCompact(
                          bucket.fixedAndLoansMinor,
                          spec,
                        ),
                      ),
                      _ColCell(
                        label: 'Daily Spend',
                        value: CashFlowForecastTheme.formatCompact(
                          bucket.variableSpendMinor,
                          spec,
                        ),
                      ),
                      _ColCell(
                        label: 'Left Over',
                        value: netText,
                        color: isNegNet
                            ? ft.negativeTextColor
                            : ft.positiveTextColor,
                      ),
                      _ColCell(
                        label: 'Balance',
                        value: CashFlowForecastTheme.formatCompact(
                          bucket.endingCashMinor,
                          spec,
                        ),
                        color: isNegEnd
                            ? ft.negativeTextColor
                            : theme.colorScheme.onSurface,
                        bold: true,
                      ),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          expanded
                              ? Icons.keyboard_arrow_down_rounded
                              : Icons.keyboard_arrow_right_rounded,
                          size: 20,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                bucket.label,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (bucket.isPartialFirstMonth)
                                Text(
                                  '${bucket.totalDays} days left',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              CashFlowForecastTheme.formatCompact(
                                bucket.endingCashMinor,
                                spec,
                              ),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: isNegEnd
                                    ? ft.negativeTextColor
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              netText,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isNegNet
                                    ? ft.negativeTextColor
                                    : ft.positiveTextColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(left: 26),
                      child: Text(
                        'In ${CashFlowForecastTheme.formatCompact(bucket.totalInflowsMinor, spec)} · Bills ${CashFlowForecastTheme.formatCompact(bucket.fixedAndLoansMinor, spec)} · Daily ${CashFlowForecastTheme.formatCompact(bucket.variableSpendMinor, spec)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        if (expanded)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12, left: 12, right: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ft.badgeSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: bucket.lineItems.isEmpty && bucket.variableSpendMinor == 0
                ? Text(
                    'No paydays, bills, loans, or planned extras in ${bucket.label}.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                : Column(
                    children: [
                      for (final item in bucket.lineItems)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 82,
                                child: Text(
                                  item.date,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      item.title,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (item.isFinalLoanPayment)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ft.loansColor
                                              .withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          'Final Payment',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: ft.loansColor,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                '${item.isInflow ? '+' : '-'}${CashFlowForecastTheme.formatMoney(item.amountMinor, spec)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: item.isInflow
                                      ? ft.positiveTextColor
                                      : ft.negativeTextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (bucket.variableSpendMinor > 0) ...[
                        if (bucket.lineItems.isNotEmpty)
                          const Divider(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Everyday spending (${bucket.totalDays} days)',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                '-${CashFlowForecastTheme.formatMoney(bucket.variableSpendMinor, spec)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: ft.negativeTextColor,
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
}

class _ColCell extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool bold;

  const _ColCell({
    required this.label,
    required this.value,
    this.color,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: color ?? theme.colorScheme.onSurface,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Modal dialog for creating or editing a Planned Extra item.
Future<ProjectionAdjustment?> showWhatIfEditorDialog(
  BuildContext context, {
  ProjectionAdjustment? existing,
  required CurrencySpec spec,
}) async {
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final amountCtrl = TextEditingController(
    text: existing != null && existing.amountMinor > 0
        ? (existing.amountMinor / spec.minorUnitFactor).toStringAsFixed(0)
        : '',
  );
  final pctCtrl = TextEditingController(
    text: existing?.percentBps != null
        ? (existing!.percentBps! / 100).toStringAsFixed(0)
        : '100',
  );
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');

  var direction = existing?.direction ?? AdjustmentDirection.outflow;
  var amountMode = existing?.amountMode ?? AdjustmentAmountMode.fixed;
  var targetDate = existing?.targetDate ??
      formatIsoDate(DateTime.now().add(const Duration(days: 1)));

  return showDialog<ProjectionAdjustment>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: Text(
              existing == null ? 'Add Planned Extra' : 'Edit Planned Extra',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'What is it? (e.g. 13th Month Bonus, Car Repair)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<AdjustmentDirection>(
                    segments: const [
                      ButtonSegment(
                        value: AdjustmentDirection.inflow,
                        label: Text('Extra Income (+)'),
                      ),
                      ButtonSegment(
                        value: AdjustmentDirection.outflow,
                        label: Text('Expense (-)'),
                      ),
                    ],
                    selected: {direction},
                    onSelectionChanged: (s) =>
                        setState(() => direction = s.first),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<AdjustmentAmountMode>(
                    segments: const [
                      ButtonSegment(
                        value: AdjustmentAmountMode.fixed,
                        label: Text('Fixed Amount'),
                      ),
                      ButtonSegment(
                        value: AdjustmentAmountMode.percentOfBaseSalary,
                        label: Text('% of Salary'),
                      ),
                    ],
                    selected: {amountMode},
                    onSelectionChanged: (s) =>
                        setState(() => amountMode = s.first),
                  ),
                  const SizedBox(height: 12),
                  if (amountMode == AdjustmentAmountMode.fixed)
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Amount (${spec.code})',
                        prefixText: spec.symbol,
                      ),
                    )
                  else
                    TextField(
                      controller: pctCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Percent of Monthly Salary',
                        suffixText: '%',
                      ),
                    ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Expected Date'),
                    subtitle: Text(targetDate),
                    trailing: const Icon(Icons.calendar_today_rounded, size: 18),
                    onTap: () async {
                      final initial = parseIsoDate(targetDate) ?? DateTime.now();
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: initial,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setState(() => targetDate = formatIsoDate(picked));
                      }
                    },
                  ),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'Notes (optional)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final title = titleCtrl.text.trim();
                  if (title.isEmpty) return;
                  final amountMajor = double.tryParse(amountCtrl.text.trim()) ?? 0;
                  final pct = double.tryParse(pctCtrl.text.trim()) ?? 0;
                  Navigator.pop(
                    ctx,
                    ProjectionAdjustment(
                      uuid: existing?.uuid ?? newUuidV7(),
                      scenarioUuid: existing?.scenarioUuid ??
                          ProjectionScenario.defaultUuid,
                      title: title,
                      direction: direction,
                      targetDate: targetDate,
                      amountMode: amountMode,
                      amountMinor: (amountMajor * spec.minorUnitFactor).round(),
                      percentBps:
                          amountMode == AdjustmentAmountMode.percentOfBaseSalary
                              ? (pct * 100).round()
                              : null,
                      enabled: existing?.enabled ?? true,
                      notes: notesCtrl.text.trim().isEmpty
                          ? null
                          : notesCtrl.text.trim(),
                      sortOrder: existing?.sortOrder ?? 0,
                    ),
                  );
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Modal dialog for editing Starting Cash override, Take-Home Pay per payday
/// override, Monthly Salary, and Usual Pace Window (14–30 days).
Future<ProjectionScenario?> showForecastAssumptionsDialog(
  BuildContext context, {
  required ProjectionScenario scenario,
  required ForecastResult result,
}) async {
  final spec = result.currencySpec;
  final factor = spec.minorUnitFactor;
  final openingCtrl = TextEditingController(
    text: scenario.openingCashOverrideMinor != null
        ? (scenario.openingCashOverrideMinor! / factor).toStringAsFixed(0)
        : '',
  );
  final netPayCtrl = TextEditingController(
    text: scenario.netPayPerCutoffOverrideMinor != null
        ? (scenario.netPayPerCutoffOverrideMinor! / factor).toStringAsFixed(0)
        : '',
  );
  final baseSalaryCtrl = TextEditingController(
    text: scenario.baseSalaryMonthlyMinor != null
        ? (scenario.baseSalaryMonthlyMinor! / factor).toStringAsFixed(0)
        : (result.effectiveBaseSalaryMonthlyMinor / factor).toStringAsFixed(0),
  );
  var lookback = scenario.lookbackDays.clamp(14, 30);

  return showDialog<ProjectionScenario>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          final theme = Theme.of(ctx);
          return AlertDialog(
            title: const Text('Starting Numbers'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Leave blank to automatically use your real accounts and payslips.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: openingCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Starting Cash (optional)',
                      hintText:
                          'Using accounts: ${CashFlowForecastTheme.formatMoney(result.openingCashMinor, spec)}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: netPayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Take-Home Pay per Payday (optional)',
                      hintText:
                          'From payslips: ${CashFlowForecastTheme.formatMoney(result.effectiveNetPayPerCutoffMinor, spec)}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: baseSalaryCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Monthly Salary (for % bonuses)',
                      prefixText: spec.symbol,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Usual Pace Window'),
                      Text(
                        '$lookback days',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'How many recent days to average in "Usual Pace" mode',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Slider(
                    value: lookback.toDouble(),
                    min: 14,
                    max: 30,
                    divisions: 16,
                    onChanged: (v) => setState(() => lookback = v.round()),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final openVal = double.tryParse(openingCtrl.text.trim());
                  final netVal = double.tryParse(netPayCtrl.text.trim());
                  final baseVal = double.tryParse(baseSalaryCtrl.text.trim());
                  Navigator.pop(
                    ctx,
                    scenario.copyWith(
                      openingCashOverrideMinor:
                          openVal != null ? (openVal * factor).round() : null,
                      clearOpeningCashOverride: openVal == null,
                      netPayPerCutoffOverrideMinor:
                          netVal != null ? (netVal * factor).round() : null,
                      clearNetPayPerCutoffOverride: netVal == null,
                      baseSalaryMonthlyMinor:
                          baseVal != null ? (baseVal * factor).round() : null,
                      clearBaseSalaryMonthly: baseVal == null,
                      lookbackDays: lookback,
                    ),
                  );
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      );
    },
  );
}
