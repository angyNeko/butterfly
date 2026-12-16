// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

import 'forecast_theme.dart';
import 'hyper_glass.dart';

/// Top bar for Cash Flow Forecast: Horizon segmented control (`3M`/`6M`/`12M`),
/// scenario mode chips, `+ What-If` button, and ledger/pay overrides button.
class ForecastTopBar extends StatelessWidget {
  final ProjectionScenario scenario;
  final ValueChanged<ForecastHorizon> onHorizonChanged;
  final ValueChanged<VariableSpendMode> onModeChanged;
  final VoidCallback onAddWhatIf;
  final VoidCallback onOpenOverrides;

  const ForecastTopBar({
    super.key,
    required this.scenario,
    required this.onHorizonChanged,
    required this.onModeChanged,
    required this.onAddWhatIf,
    required this.onOpenOverrides,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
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
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Assumptions'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: onAddWhatIf,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('+ What-If'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final mode in VariableSpendMode.values) ...[
                ChoiceChip(
                  label: Text(
                    mode.label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  selected: scenario.variableMode == mode,
                  onSelected: (_) => onModeChanged(mode),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 4-card KPI strip: Liquid Cash Today, Cash Trough, Horizon Ending Cash,
/// and Break-Even Daily Cap. Adapts 2x2 on compact, 4-across on wide.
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
        title: 'Liquid Cash Today',
        value: CashFlowForecastTheme.formatMoney(result.openingCashMinor, spec),
        subtitle: result.isOpeningCashOverridden
            ? 'Manual override active'
            : 'Cash, Bank & E-Wallets',
        icon: Icons.account_balance_wallet_rounded,
        accent: ft.activePlanColor,
      ),
      _KpiCard(
        title: 'Cash Trough',
        value: CashFlowForecastTheme.formatMoney(trough.endingCashMinor, spec),
        subtitle: troughNeg
            ? 'Deficit in ${trough.label}'
            : 'Lowest in ${trough.label}',
        icon: troughNeg ? Icons.warning_amber_rounded : Icons.trending_down_rounded,
        accent: troughNeg ? ft.negativeTextColor : ft.breakEvenColor,
        highlightNegative: troughNeg,
      ),
      _KpiCard(
        title: 'Horizon Ending Cash',
        value: CashFlowForecastTheme.formatMoney(
          result.horizonEndingCashMinor,
          spec,
        ),
        subtitle: 'End of ${result.buckets.last.label}',
        icon: Icons.flag_rounded,
        accent: endNeg ? ft.negativeTextColor : ft.positiveTextColor,
        highlightNegative: endNeg,
      ),
      _KpiCard(
        title: be.isWeekdaySplitHighCap
            ? 'Break-Even High-Day Cap'
            : 'Break-Even Daily Cap',
        value: be.isFeasible
            ? '${CashFlowForecastTheme.formatMoney(be.dailyCapMinor, spec)}/d'
            : 'Infeasible',
        subtitle: be.isFeasible
            ? (be.isWeekdaySplitHighCap
                ? 'Low days held at ${CashFlowForecastTheme.formatCompact(be.lowDayCapMinor ?? 0, spec)}/d'
                : 'Keeps runway >= 0')
            : 'Fixed outflows exceed cash',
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
  final IconData icon;
  final Color accent;
  final bool highlightNegative;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
    this.highlightNegative = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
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
    );
  }
}

/// Scenario Controls Panel: variable spend mode, sliders, weekday chips,
/// Fixed+Loans curve toggle, and toggleable What-If adjustment list.
class ForecastScenarioControlsPanel extends StatelessWidget {
  final ProjectionScenario scenario;
  final ForecastResult result;
  final List<ProjectionAdjustment> adjustments;
  final ValueChanged<ProjectionScenario> onScenarioChanged;
  final void Function(String uuid, bool enabled) onToggleAdjustment;
  final ValueChanged<ProjectionAdjustment> onEditAdjustment;
  final ValueChanged<String> onDeleteAdjustment;
  final VoidCallback onAddWhatIf;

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
  });

  static const List<({int weekday, String label})> _weekdayLabels = [
    (weekday: DateTime.monday, label: 'M'),
    (weekday: DateTime.tuesday, label: 'T'),
    (weekday: DateTime.wednesday, label: 'W'),
    (weekday: DateTime.thursday, label: 'T'),
    (weekday: DateTime.friday, label: 'F'),
    (weekday: DateTime.saturday, label: 'S'),
    (weekday: DateTime.sunday, label: 'S'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = result.currencySpec;
    final factor = spec.minorUnitFactor;

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Scenario Controls',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          if (scenario.variableMode == VariableSpendMode.historicalPace) ...[
            _InfoRow(
              label: 'Historical Daily Run-Rate',
              value:
                  '${CashFlowForecastTheme.formatMoney(result.dailyRunRateMinor, spec)}/day',
              helper:
                  'Over ${result.runRateElapsedDays} elapsed days (${scenario.lookbackDays}d lookback)',
            ),
          ] else if (scenario.variableMode == VariableSpendMode.flatDaily) ...[
            _CapSlider(
              label: 'Flat Daily Cap',
              valueMinor: scenario.flatDailyCapMinor,
              maxMajor: math.max(3000, (scenario.flatDailyCapMinor / factor).ceil() + 500),
              spec: spec,
              onChanged: (v) =>
                  onScenarioChanged(scenario.copyWith(flatDailyCapMinor: v)),
            ),
          ] else if (scenario.variableMode == VariableSpendMode.weekdaySplit) ...[
            Text(
              'High-Spend Weekdays',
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
                    selected: scenario.highSpendWeekdays.contains(item.weekday),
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
              label: 'High-Spend Day Cap',
              valueMinor: scenario.highDayCapMinor,
              maxMajor: math.max(3000, (scenario.highDayCapMinor / factor).ceil() + 500),
              spec: spec,
              onChanged: (v) =>
                  onScenarioChanged(scenario.copyWith(highDayCapMinor: v)),
            ),
            const SizedBox(height: 8),
            _CapSlider(
              label: 'Low-Spend Day Cap',
              valueMinor: scenario.lowDayCapMinor,
              maxMajor: math.max(2000, (scenario.lowDayCapMinor / factor).ceil() + 500),
              spec: spec,
              onChanged: (v) =>
                  onScenarioChanged(scenario.copyWith(lowDayCapMinor: v)),
            ),
          ] else if (scenario.variableMode == VariableSpendMode.flatMonthly) ...[
            _CapSlider(
              label: 'Flat Monthly Cap',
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
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Show Fixed + Loans Only Curve',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: const Text('Zero variable spend baseline on runway chart'),
            value: scenario.showFixedOnlyCurve,
            onChanged: (v) =>
                onScenarioChanged(scenario.copyWith(showFixedOnlyCurve: v)),
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'What-If Sandbox (${adjustments.length})',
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
                'No What-If adjustments yet. Add bonuses, payoffs, or big purchases without touching your ledger.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final adj in adjustments) ...[
              _WhatIfTile(
                adjustment: adj,
                baseSalaryMonthlyMinor: result.effectiveBaseSalaryMonthlyMinor,
                spec: spec,
                ft: ft,
                onToggle: (v) => onToggleAdjustment(adj.uuid, v),
                onEdit: () => onEditAdjustment(adj),
                onDelete: () => onDeleteAdjustment(adj.uuid),
              ),
            ],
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
    final major = (valueMinor / spec.minorUnitFactor).clamp(0, maxMajor).toDouble();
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
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _WhatIfTile({
    required this.adjustment,
    required this.baseSalaryMonthlyMinor,
    required this.spec,
    required this.ft,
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
    final pctLabel = adjustment.amountMode == AdjustmentAmountMode.percentOfBaseSalary
        ? ' (${((adjustment.percentBps ?? 0) / 100).toStringAsFixed(0)}% base)'
        : '';

    return ListTile(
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
      subtitle: Text('${adjustment.targetDate}$pctLabel'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$sign${CashFlowForecastTheme.formatCompact(resolved, spec)}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: adjustment.enabled ? color : theme.colorScheme.onSurfaceVariant,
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
    );
  }
}

/// Expandable Monthly Breakdown Table listing Month, Inflows, Fixed+Loans,
/// Variable, Net Flow, Ending Cash, and expandable itemized due dates.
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
            'Monthly Cash Flow Breakdown',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap any month to inspect projected paydays, recurring bills, loan due dates, and What-If items',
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

    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Row(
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
                          'Remaining ${bucket.totalDays}d',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
                _ColCell(
                  label: 'Inflows',
                  value: CashFlowForecastTheme.formatCompact(
                    bucket.totalInflowsMinor,
                    spec,
                  ),
                  color: ft.positiveTextColor,
                ),
                _ColCell(
                  label: 'Fixed+Loans',
                  value: CashFlowForecastTheme.formatCompact(
                    bucket.fixedAndLoansMinor,
                    spec,
                  ),
                ),
                _ColCell(
                  label: 'Variable',
                  value: CashFlowForecastTheme.formatCompact(
                    bucket.variableSpendMinor,
                    spec,
                  ),
                ),
                _ColCell(
                  label: 'Net',
                  value:
                      '${bucket.netFlowMinor >= 0 ? '+' : ''}${CashFlowForecastTheme.formatCompact(bucket.netFlowMinor, spec)}',
                  color: isNegNet ? ft.negativeTextColor : ft.positiveTextColor,
                ),
                _ColCell(
                  label: 'Ending',
                  value: CashFlowForecastTheme.formatCompact(
                    bucket.endingCashMinor,
                    spec,
                  ),
                  color: isNegEnd ? ft.negativeTextColor : theme.colorScheme.onSurface,
                  bold: true,
                ),
              ],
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
            child: bucket.lineItems.isEmpty
                ? Text(
                    'No scheduled bills, loans, paydays, or What-If events in ${bucket.label}.',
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

/// Modal dialog for creating or editing a What-If adjustment.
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
  var targetDate = existing?.targetDate ?? formatIsoDate(DateTime.now());

  return showDialog<ProjectionAdjustment>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            title: Text(existing == null ? 'Add What-If Item' : 'Edit What-If Item'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Title (e.g. 13th Month Bonus, Car Repair)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<AdjustmentDirection>(
                    segments: const [
                      ButtonSegment(
                        value: AdjustmentDirection.inflow,
                        label: Text('Inflow (+)'),
                      ),
                      ButtonSegment(
                        value: AdjustmentDirection.outflow,
                        label: Text('Outflow (-)'),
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
                        label: Text('Fixed'),
                      ),
                      ButtonSegment(
                        value: AdjustmentAmountMode.percentOfBaseSalary,
                        label: Text('% Base Salary'),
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
                        labelText: 'Percent of Monthly Base Salary',
                        suffixText: '%',
                      ),
                    ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Target Date'),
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
                      percentBps: amountMode == AdjustmentAmountMode.percentOfBaseSalary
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

/// Modal dialog for editing Opening Cash override, Net Pay per cutoff override,
/// Base Monthly Salary, and Lookback Days (14–30).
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
          return AlertDialog(
            title: const Text('Forecast Assumptions'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: openingCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Opening Liquid Cash Override (${spec.code})',
                      hintText:
                          'Ledger: ${CashFlowForecastTheme.formatMoney(result.openingCashMinor, spec)}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: netPayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Net Pay per Cutoff Override (${spec.code})',
                      hintText:
                          'Auto: ${CashFlowForecastTheme.formatMoney(result.effectiveNetPayPerCutoffMinor, spec)}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: baseSalaryCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Base Monthly Salary (for % bonuses)',
                      prefixText: spec.symbol,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Historical Lookback Window'),
                      Text(
                        '$lookback days',
                        style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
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
