// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'forecast_theme.dart';
import 'hyper_glass.dart';

/// Graph 1 — Monthly Income vs. Projected Expenses (Combo Chart).
///
/// Uses a synchronized `Stack` of `BarChart` (bottom) and `LineChart` (top)
/// with `minX: -0.5, maxX: buckets.length - 0.5`, identical Y bounds, and
/// identical title reserved sizes so inflow markers center precisely over each
/// stacked bar and the top layer renders the unified interactive tooltip.
class CashFlowComboChart extends StatelessWidget {
  final ForecastResult result;

  const CashFlowComboChart({super.key, required this.result});

  static const double _leftReservedSize = 54;
  static const double _bottomReservedSize = 28;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final buckets = result.buckets;
    final spec = result.currencySpec;

    if (buckets.isEmpty) return const SizedBox.shrink();

    var maxMinor = 0;
    for (final b in buckets) {
      if (b.totalExpensesMinor > maxMinor) maxMinor = b.totalExpensesMinor;
      if (b.totalInflowsMinor > maxMinor) maxMinor = b.totalInflowsMinor;
    }
    if (maxMinor <= 0) maxMinor = 100000;
    final maxY = (maxMinor / spec.minorUnitFactor) * 1.18;
    final barWidth = buckets.length <= 4
        ? 28.0
        : (buckets.length <= 6 ? 22.0 : 13.0);

    final barGroups = <BarChartGroupData>[];
    final inflowSpots = <FlSpot>[];

    for (var i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      final fixed = b.fixedBillsMinor / spec.minorUnitFactor;
      final loans = b.loansInstallmentsMinor / spec.minorUnitFactor;
      final oneOffs = b.whatIfOutflowsMinor / spec.minorUnitFactor;
      final variable = b.variableSpendMinor / spec.minorUnitFactor;
      final totalExp = fixed + loans + oneOffs + variable;

      final items = <BarChartRodStackItem>[];
      var cursor = 0.0;
      if (fixed > 0) {
        items.add(BarChartRodStackItem(cursor, cursor + fixed, ft.fixedBillsColor));
        cursor += fixed;
      }
      if (loans > 0) {
        items.add(BarChartRodStackItem(cursor, cursor + loans, ft.loansColor));
        cursor += loans;
      }
      if (oneOffs > 0) {
        items.add(BarChartRodStackItem(cursor, cursor + oneOffs, ft.oneOffsColor));
        cursor += oneOffs;
      }
      if (variable > 0) {
        items.add(
          BarChartRodStackItem(cursor, cursor + variable, ft.variableSpendColor),
        );
      }

      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: totalExp,
              width: barWidth,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
              rodStackItems: items,
              color: Colors.transparent,
            ),
          ],
        ),
      );

      inflowSpots.add(
        FlSpot(i.toDouble(), b.totalInflowsMinor / spec.minorUnitFactor),
      );
    }

    Widget bottomTitle(double value, TitleMeta meta) {
      final idx = value.round();
      if (idx < 0 || idx >= buckets.length) return const SizedBox.shrink();
      if ((value - idx).abs() > 0.05) return const SizedBox.shrink();
      if (buckets.length > 8 && idx.isOdd && idx != buckets.length - 1) {
        return const SizedBox.shrink();
      }
      return SideTitleWidget(
        meta: meta,
        space: 6,
        child: Text(
          buckets[idx].shortLabel,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    Widget leftTitle(double value, TitleMeta meta) {
      if (value < 0) return const SizedBox.shrink();
      final minor = (value * spec.minorUnitFactor).round();
      return SideTitleWidget(
        meta: meta,
        space: 6,
        child: Text(
          CashFlowForecastTheme.formatCompact(minor, spec),
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 10,
          ),
        ),
      );
    }

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Monthly Income vs. Projected Expenses',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Stacked outflows vs. projected inflows',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _LegendDot(color: ft.inflowsColor, label: 'Inflows', isLine: true),
              _LegendDot(color: ft.fixedBillsColor, label: 'Fixed Bills'),
              _LegendDot(color: ft.loansColor, label: 'Loans'),
              _LegendDot(color: ft.oneOffsColor, label: 'One-Offs'),
              _LegendDot(color: ft.variableSpendColor, label: 'Variable'),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: ft.chartHeight,
            child: Stack(
              children: [
                // Bottom layer: stacked expense bars
                BarChart(
                  BarChartData(
                    minY: 0,
                    maxY: maxY,
                    alignment: BarChartAlignment.spaceAround,
                    barTouchData: BarTouchData(enabled: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: ft.gridLineColor,
                        strokeWidth: 1,
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: _leftReservedSize,
                          getTitlesWidget: leftTitle,
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: _bottomReservedSize,
                          getTitlesWidget: bottomTitle,
                        ),
                      ),
                    ),
                    barGroups: barGroups,
                  ),
                ),
                // Top layer: inflows line overlay + unified interactive tooltip
                LineChart(
                  LineChartData(
                    minX: -0.5,
                    maxX: buckets.length - 0.5,
                    minY: 0,
                    maxY: maxY,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: const FlTitlesData(
                      topTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: _leftReservedSize,
                          getTitlesWidget: _emptyTitle,
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: _bottomReservedSize,
                          getTitlesWidget: _emptyTitle,
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      enabled: true,
                      handleBuiltInTouches: true,
                      touchTooltipData: LineTouchTooltipData(
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipColor: (_) => ft.tooltipBackground,
                        tooltipBorder: BorderSide(color: ft.tooltipBorder),
                        getTooltipItems: (spots) => spots.map((spot) {
                          final idx = spot.x.round().clamp(0, buckets.length - 1);
                          final b = buckets[idx];
                          final netSign = b.netFlowMinor >= 0 ? '+' : '';
                          return LineTooltipItem(
                            '${b.label}\n'
                            'Inflows: ${CashFlowForecastTheme.formatCompact(b.totalInflowsMinor, spec)}\n'
                            'Bills: ${CashFlowForecastTheme.formatCompact(b.fixedBillsMinor, spec)}\n'
                            'Loans: ${CashFlowForecastTheme.formatCompact(b.loansInstallmentsMinor, spec)}\n'
                            'One-Offs: ${CashFlowForecastTheme.formatCompact(b.whatIfOutflowsMinor, spec)}\n'
                            'Variable: ${CashFlowForecastTheme.formatCompact(b.variableSpendMinor, spec)}\n'
                            'Net: $netSign${CashFlowForecastTheme.formatCompact(b.netFlowMinor, spec)}',
                            theme.textTheme.labelSmall!.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: inflowSpots,
                        isCurved: false,
                        color: ft.inflowsColor,
                        barWidth: 2.8,
                        dotData: FlDotData(
                          show: true,
                          getDotPainter: (spot, percent, bar, idx) =>
                              FlDotCirclePainter(
                            radius: 4.5,
                            color: ft.inflowsColor,
                            strokeWidth: 2,
                            strokeColor: theme.colorScheme.surface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _emptyTitle(double value, TitleMeta meta) =>
      const SizedBox.shrink();
}

/// Graph 2 — Projected Month-End Cash Runway (Multi-Scenario Line Chart).
///
/// Plots Active Plan (primary), Break-Even Cap (amber), and optional
/// Fixed + Loans Only (dashed green) with a horizontal dashed `Y = 0` line,
/// translucent red shading strictly below `0`, and a trough callout badge.
class CashRunwayLineChart extends StatelessWidget {
  final ForecastResult result;
  final bool showFixedOnly;

  const CashRunwayLineChart({
    super.key,
    required this.result,
    required this.showFixedOnly,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final buckets = result.buckets;
    final spec = result.currencySpec;
    if (buckets.isEmpty) return const SizedBox.shrink();

    final activeSpots = <FlSpot>[];
    final breakEvenSpots = <FlSpot>[];
    final fixedOnlySpots = <FlSpot>[];

    var minMinor = 0;
    var maxMinor = 0;
    var troughIndex = 0;
    var troughMinor = buckets.first.endingCashMinor;

    for (var i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      if (b.endingCashMinor < troughMinor) {
        troughMinor = b.endingCashMinor;
        troughIndex = i;
      }
      for (final val in [
        b.endingCashMinor,
        b.breakEvenEndingCashMinor,
        if (showFixedOnly) b.fixedOnlyEndingCashMinor,
      ]) {
        if (val < minMinor) minMinor = val;
        if (val > maxMinor) maxMinor = val;
      }
      activeSpots.add(FlSpot(i.toDouble(), b.endingCashMinor / spec.minorUnitFactor));
      breakEvenSpots.add(
        FlSpot(i.toDouble(), b.breakEvenEndingCashMinor / spec.minorUnitFactor),
      );
      if (showFixedOnly) {
        fixedOnlySpots.add(
          FlSpot(i.toDouble(), b.fixedOnlyEndingCashMinor / spec.minorUnitFactor),
        );
      }
    }

    if (maxMinor == minMinor) {
      maxMinor = minMinor + 100000;
    }
    final span = (maxMinor - minMinor) / spec.minorUnitFactor;
    final minY = (minMinor / spec.minorUnitFactor) - (span * 0.12);
    final maxY = (maxMinor / spec.minorUnitFactor) + (span * 0.14);

    final bars = <LineChartBarData>[
      // 0: Active Plan (with translucent red shading below Y = 0)
      LineChartBarData(
        spots: activeSpots,
        isCurved: true,
        preventCurveOverShooting: true,
        color: ft.activePlanColor,
        barWidth: 3.0,
        dotData: FlDotData(
          show: true,
          getDotPainter: (spot, percent, bar, idx) {
            final isTrough = idx == troughIndex;
            final isNeg = buckets[idx].endingCashMinor < 0;
            return FlDotCirclePainter(
              radius: isTrough ? 6 : 3.5,
              color: isNeg ? ft.negativeTextColor : ft.activePlanColor,
              strokeWidth: isTrough ? 2.5 : 1.5,
              strokeColor: theme.colorScheme.surface,
            );
          },
        ),
        aboveBarData: BarAreaData(
          show: true,
          color: ft.negativeZoneFill,
          cutOffY: 0,
          applyCutOffY: true,
        ),
      ),
      // 1: Break-Even Cap (amber)
      LineChartBarData(
        spots: breakEvenSpots,
        isCurved: true,
        preventCurveOverShooting: true,
        color: ft.breakEvenColor,
        barWidth: 2.2,
        dotData: const FlDotData(show: false),
      ),
      if (showFixedOnly)
        // 2: Fixed + Loans Only (dashed green)
        LineChartBarData(
          spots: fixedOnlySpots,
          isCurved: true,
          preventCurveOverShooting: true,
          color: ft.fixedOnlyColor,
          barWidth: 2.0,
          dashArray: [6, 4],
          dotData: const FlDotData(show: false),
        ),
    ];

    final troughBucket = result.troughBucket;
    final troughIsNeg = troughBucket.endingCashMinor < 0;

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Projected Month-End Cash Runway',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Cumulative month-end balance vs. break-even cap',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: (troughIsNeg ? ft.negativeTextColor : ft.activePlanColor)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Trough (${troughBucket.shortLabel}): ${CashFlowForecastTheme.formatCompact(troughBucket.endingCashMinor, spec)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: troughIsNeg ? ft.negativeTextColor : ft.activePlanColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _LegendDot(color: ft.activePlanColor, label: 'Active Plan', isLine: true),
              _LegendDot(color: ft.breakEvenColor, label: 'Break-Even Cap', isLine: true),
              if (showFixedOnly)
                _LegendDot(
                  color: ft.fixedOnlyColor,
                  label: 'Fixed + Loans Only',
                  isLine: true,
                ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: ft.chartHeight,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: math.max(1, buckets.length - 1).toDouble(),
                minY: minY,
                maxY: maxY,
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: 0,
                      color: ft.zeroLineColor,
                      strokeWidth: 1.5,
                      dashArray: [6, 4],
                    ),
                  ],
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: ft.gridLineColor,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 54,
                      getTitlesWidget: (value, meta) {
                        final minor = (value * spec.minorUnitFactor).round();
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            CashFlowForecastTheme.formatCompact(minor, spec),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final idx = value.round();
                        if (idx < 0 || idx >= buckets.length) {
                          return const SizedBox.shrink();
                        }
                        if (buckets.length > 8 &&
                            idx.isOdd &&
                            idx != buckets.length - 1) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            buckets[idx].shortLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => ft.tooltipBackground,
                    tooltipBorder: BorderSide(color: ft.tooltipBorder),
                    getTooltipItems: (spots) {
                      if (spots.isEmpty) return [];
                      final idx = spots.first.x.round().clamp(0, buckets.length - 1);
                      final b = buckets[idx];
                      return spots.map((s) {
                        final isFirst = s.barIndex == 0;
                        final label = switch (s.barIndex) {
                          0 => 'Active',
                          1 => 'Break-Even',
                          _ => 'Fixed Only',
                        };
                        final minor = switch (s.barIndex) {
                          0 => b.endingCashMinor,
                          1 => b.breakEvenEndingCashMinor,
                          _ => b.fixedOnlyEndingCashMinor,
                        };
                        final prefix = isFirst ? '${b.label}\n' : '';
                        return LineTooltipItem(
                          '$prefix$label: ${CashFlowForecastTheme.formatCompact(minor, spec)}',
                          theme.textTheme.labelSmall!.copyWith(
                            color: s.bar.color ?? theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: bars,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final bool isLine;

  const _LegendDot({
    required this.color,
    required this.label,
    this.isLine = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: isLine ? 14 : 10,
          height: isLine ? 3 : 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}
