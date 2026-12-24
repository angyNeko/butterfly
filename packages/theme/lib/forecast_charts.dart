// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'forecast_theme.dart';
import 'hyper_glass.dart';

/// Computes clean, collision-free Y-axis bounds and tick intervals rounded to
/// exact multiples (e.g., 10k, 20k, 50k).
class _NiceAxisScale {
  final double minY;
  final double maxY;
  final double interval;

  const _NiceAxisScale({
    required this.minY,
    required this.maxY,
    required this.interval,
  });

  static _NiceAxisScale compute({
    required double rawMin,
    required double rawMax,
    int targetTicks = 4,
    bool clampMinToZero = false,
  }) {
    final minVal = clampMinToZero ? 0.0 : math.min(0.0, rawMin);
    var maxVal = math.max(0.0, rawMax);

    if (maxVal - minVal < 1.0) {
      maxVal = minVal + 1000.0;
    }

    final span = maxVal - minVal;
    final paddedMax = maxVal > 0 ? maxVal + span * 0.08 : 0.0;
    final paddedMin =
        clampMinToZero ? 0.0 : (minVal < 0 ? minVal - span * 0.08 : 0.0);

    final interval = _niceStep((paddedMax - paddedMin) / targetTicks);
    final roundedMax = (paddedMax / interval).ceil() * interval;
    final roundedMin =
        clampMinToZero ? 0.0 : (paddedMin / interval).floor() * interval;

    if (roundedMax <= roundedMin) {
      return _NiceAxisScale(
        minY: roundedMin,
        maxY: roundedMin + interval,
        interval: interval,
      );
    }

    return _NiceAxisScale(
      minY: roundedMin,
      maxY: roundedMax,
      interval: interval,
    );
  }

  static double _niceStep(double rawStep) {
    if (rawStep <= 0 || !rawStep.isFinite) return 1000;
    final exp = (math.log(rawStep) / math.ln10).floor();
    final mag = math.pow(10, exp).toDouble();
    final norm = rawStep / mag;
    final double mult;
    if (norm <= 1.2) {
      mult = 1.0;
    } else if (norm <= 2.5) {
      mult = 2.0;
    } else if (norm <= 5.0) {
      mult = 5.0;
    } else {
      mult = 10.0;
    }
    return mult * mag;
  }

  bool isExactMultiple(double value) {
    if (interval <= 0) return true;
    final ratio = value / interval;
    return (ratio - ratio.round()).abs() < 1e-4;
  }
}

bool _isActiveChartInteraction(FlTouchEvent event) =>
    event is FlTapDownEvent ||
    event is FlTapUpEvent ||
    event is FlPointerHoverEvent ||
    event is FlPanUpdateEvent ||
    event is FlLongPressStart ||
    event is FlLongPressMoveUpdate;

Widget _buildCleanLeftTitle({
  required double value,
  required TitleMeta meta,
  required _NiceAxisScale scale,
  required CurrencySpec spec,
  required CashFlowForecastTheme ft,
  bool hideNegative = false,
}) {
  if (hideNegative && value < 0) return const SizedBox.shrink();
  if ((value == meta.max || value == meta.min) &&
      !scale.isExactMultiple(value)) {
    return const SizedBox.shrink();
  }
  if (!scale.isExactMultiple(value)) {
    return const SizedBox.shrink();
  }
  final minor = (value * spec.minorUnitFactor).round();
  return SideTitleWidget(
    meta: meta,
    space: 6,
    child: Text(
      CashFlowForecastTheme.formatCompact(minor, spec),
      maxLines: 1,
      overflow: TextOverflow.visible,
      style: ft.axisLabelStyle,
    ),
  );
}

/// Unified 2-panel synchronized Cash Forecast chart:
/// - **Top Panel:** Start Balance vs. Ending Balance line chart (+ Safe Limit
///   and optional Bills Only curve, `₱0` reference line, and deficit fill).
/// - **Bottom Panel:** Grouped side-by-side Income vs. stacked Outflows bars
///   sharing the exact same X-axis slots and reserved left/right margins.
/// - **Synchronized Selection:** Tapping or hovering any month in either panel
///   highlights that month across both panels and displays a single unified
///   summary card (`Start Bal → +Income → -Bills/-Loans/-Extras/-Daily → End Bal`).
class UnifiedCashForecastChart extends StatefulWidget {
  final ForecastResult result;
  final bool showFixedOnly;

  const UnifiedCashForecastChart({
    super.key,
    required this.result,
    required this.showFixedOnly,
  });

  @override
  State<UnifiedCashForecastChart> createState() =>
      _UnifiedCashForecastChartState();
}

class _UnifiedCashForecastChartState extends State<UnifiedCashForecastChart> {
  int? _selectedIndex;

  void _selectIndex(int index) {
    if (_selectedIndex != index) {
      setState(() => _selectedIndex = index);
    }
  }

  void _clearSelection() {
    if (_selectedIndex != null) {
      setState(() => _selectedIndex = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ft = CashFlowForecastTheme.of(context);
    final theme = Theme.of(context);
    final buckets = widget.result.buckets;
    final spec = widget.result.currencySpec;
    if (buckets.isEmpty) return const SizedBox.shrink();

    final selectedIdx = _selectedIndex != null && _selectedIndex! < buckets.length
        ? _selectedIndex
        : null;
    final factor = spec.minorUnitFactor;

    // --- Top Panel Data (Start vs Ending Balance + Safe Limit + Optional Bills Only) ---
    final startSpots = <FlSpot>[];
    final endSpots = <FlSpot>[];
    final breakEvenSpots = <FlSpot>[];
    final fixedOnlySpots = <FlSpot>[];

    var topRawMin = 0.0;
    var topRawMax = 0.0;
    var troughIndex = 0;
    var troughMinor = buckets.first.endingCashMinor;

    // --- Bottom Panel Data (Grouped Income vs Stacked Outflows) ---
    var bottomRawMax = 0.0;

    for (var i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      if (b.endingCashMinor < troughMinor) {
        troughMinor = b.endingCashMinor;
        troughIndex = i;
      }

      final startY = b.startingCashMinor / factor;
      final endY = b.endingCashMinor / factor;
      final beY = b.breakEvenEndingCashMinor / factor;
      final fixedOnlyY = b.fixedOnlyEndingCashMinor / factor;

      for (final y in [
        startY,
        endY,
        beY,
        if (widget.showFixedOnly) fixedOnlyY,
      ]) {
        if (y < topRawMin) topRawMin = y;
        if (y > topRawMax) topRawMax = y;
      }

      startSpots.add(FlSpot(i.toDouble(), startY));
      endSpots.add(FlSpot(i.toDouble(), endY));
      breakEvenSpots.add(FlSpot(i.toDouble(), beY));
      if (widget.showFixedOnly) {
        fixedOnlySpots.add(FlSpot(i.toDouble(), fixedOnlyY));
      }

      final incY = b.totalInflowsMinor / factor;
      final expY = b.totalExpensesMinor / factor;
      if (incY > bottomRawMax) bottomRawMax = incY;
      if (expY > bottomRawMax) bottomRawMax = expY;
    }

    final topScale = _NiceAxisScale.compute(
      rawMin: topRawMin,
      rawMax: topRawMax,
      targetTicks: 4,
      clampMinToZero: false,
    );
    final bottomScale = _NiceAxisScale.compute(
      rawMin: 0,
      rawMax: bottomRawMax,
      targetTicks: 4,
      clampMinToZero: true,
    );

    final topBars = <LineChartBarData>[
      // 0: Start Balance (dashed muted-blue/grey)
      LineChartBarData(
        spots: startSpots,
        isCurved: true,
        preventCurveOverShooting: true,
        color: ft.startBalanceColor,
        barWidth: 2.0,
        dashArray: [5, 4],
        dotData: FlDotData(
          show: true,
          getDotPainter: (spot, percent, bar, idx) {
            final isSel = idx == selectedIdx;
            return FlDotCirclePainter(
              radius: isSel ? 4.5 : 2.5,
              color: ft.startBalanceColor,
              strokeWidth: isSel ? 2.0 : 1.0,
              strokeColor: theme.colorScheme.surface,
            );
          },
        ),
      ),
      // 1: Ending Balance (solid primary blue + negative-zone fill)
      LineChartBarData(
        spots: endSpots,
        isCurved: true,
        preventCurveOverShooting: true,
        color: ft.activePlanColor,
        barWidth: 3.0,
        dotData: FlDotData(
          show: true,
          getDotPainter: (spot, percent, bar, idx) {
            final isSel = idx == selectedIdx;
            final isTrough = idx == troughIndex;
            final isNeg = buckets[idx].endingCashMinor < 0;
            return FlDotCirclePainter(
              radius: isSel ? 6.5 : (isTrough ? 5.5 : 3.5),
              color: isNeg ? ft.negativeTextColor : ft.activePlanColor,
              strokeWidth: (isSel || isTrough) ? 2.4 : 1.5,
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
      // 2: Safe Limit (amber)
      LineChartBarData(
        spots: breakEvenSpots,
        isCurved: true,
        preventCurveOverShooting: true,
        color: ft.breakEvenColor,
        barWidth: 2.0,
        dotData: const FlDotData(show: false),
      ),
      if (widget.showFixedOnly)
        // 3: Bills Only (dashed green)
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

    final double barWidth =
        buckets.length <= 4 ? 14.0 : (buckets.length <= 7 ? 10.0 : 5.5);
    final double barsSpace =
        buckets.length <= 4 ? 4.0 : (buckets.length <= 7 ? 3.0 : 2.0);

    final barGroups = <BarChartGroupData>[];
    for (var i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      final isSel = i == selectedIdx;
      final incomeY = b.totalInflowsMinor / factor;
      final fixedY = b.fixedBillsMinor / factor;
      final loansY = (b.loansInstallmentsMinor + b.cardBalancesDueMinor) / factor;
      final oneOffsY = b.whatIfOutflowsMinor / factor;
      final variableY = b.variableSpendMinor / factor;
      final totalOutY = fixedY + loansY + oneOffsY + variableY;

      final stackItems = <BarChartRodStackItem>[];
      var cursor = 0.0;
      if (fixedY > 0) {
        stackItems
            .add(BarChartRodStackItem(cursor, cursor + fixedY, ft.fixedBillsColor));
        cursor += fixedY;
      }
      if (loansY > 0) {
        stackItems
            .add(BarChartRodStackItem(cursor, cursor + loansY, ft.loansColor));
        cursor += loansY;
      }
      if (oneOffsY > 0) {
        stackItems
            .add(BarChartRodStackItem(cursor, cursor + oneOffsY, ft.oneOffsColor));
        cursor += oneOffsY;
      }
      if (variableY > 0) {
        stackItems.add(
          BarChartRodStackItem(cursor, cursor + variableY, ft.variableSpendColor),
        );
      }

      final rodBorder = isSel
          ? BorderSide(color: ft.selectedColumnBorder, width: 1.4)
          : BorderSide.none;

      barGroups.add(
        BarChartGroupData(
          x: i,
          barsSpace: barsSpace,
          barRods: [
            // Bar 1: Income (green)
            BarChartRodData(
              toY: incomeY,
              width: barWidth,
              color: ft.inflowsColor,
              borderSide: rodBorder,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(4)),
              backDrawRodData: BackgroundBarChartRodData(
                show: true,
                toY: bottomScale.maxY,
                color: Colors.transparent,
              ),
            ),
            // Bar 2: Stacked Outflows (Bills + Loans + Extras + Daily)
            BarChartRodData(
              toY: totalOutY,
              width: barWidth,
              color: Colors.transparent,
              borderSide: rodBorder,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(4)),
              rodStackItems: stackItems,
              backDrawRodData: BackgroundBarChartRodData(
                show: true,
                toY: bottomScale.maxY,
                color: Colors.transparent,
              ),
            ),
          ],
        ),
      );
    }

    final troughBucket = widget.result.troughBucket;
    final troughIsNeg = troughBucket.endingCashMinor < 0;
    final count = buckets.length;

    return HyperGlassCard(
      padding: EdgeInsets.all(ft.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header + Lowest Balance Pill
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Start vs. Ending Balance',
                      style: ft.panelTitleStyle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Month-by-month balance trajectory',
                      style: ft.panelSubtitleStyle,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color:
                      (troughIsNeg ? ft.negativeTextColor : ft.activePlanColor)
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Lowest (${troughBucket.shortLabel}): ${CashFlowForecastTheme.formatCompact(troughBucket.endingCashMinor, spec)}',
                  style: ft.legendLabelStyle.copyWith(
                    color: troughIsNeg
                        ? ft.negativeTextColor
                        : ft.activePlanColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Top Panel Legend
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _LegendDot(
                color: ft.startBalanceColor,
                label: 'Start Bal',
                isLine: true,
                isDashed: true,
              ),
              _LegendDot(
                color: ft.activePlanColor,
                label: 'End Bal',
                isLine: true,
              ),
              _LegendDot(
                color: ft.breakEvenColor,
                label: 'Safe Limit',
                isLine: true,
              ),
              if (widget.showFixedOnly)
                _LegendDot(
                  color: ft.fixedOnlyColor,
                  label: 'Bills Only',
                  isLine: true,
                  isDashed: true,
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Unified Summary Card (synchronized across both panels)
          if (selectedIdx != null) ...[
            _UnifiedMonthSummaryCard(
              bucket: buckets[selectedIdx],
              spec: spec,
              ft: ft,
              onClose: _clearSelection,
            ),
            SizedBox(height: ft.panelGap),
          ] else ...[
            Text(
              'Tap or hover any month below to inspect its cash flow',
              style: ft.panelSubtitleStyle,
            ),
            const SizedBox(height: 10),
          ],

          // TOP PANEL: Start vs Ending Balance Line Chart
          SizedBox(
            height: ft.topPanelHeight,
            child: LineChart(
              LineChartData(
                minX: -0.5,
                maxX: count - 0.5,
                minY: topScale.minY,
                maxY: topScale.maxY,
                rangeAnnotations: RangeAnnotations(
                  verticalRangeAnnotations: [
                    if (selectedIdx != null)
                      VerticalRangeAnnotation(
                        x1: selectedIdx - 0.42,
                        x2: selectedIdx + 0.42,
                        color: ft.selectedColumnHighlight,
                      ),
                  ],
                ),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: 0,
                      color: ft.zeroLineColor,
                      strokeWidth: 1.5,
                      dashArray: [6, 4],
                    ),
                  ],
                  verticalLines: [
                    if (selectedIdx != null)
                      VerticalLine(
                        x: selectedIdx.toDouble(),
                        color: ft.selectedColumnBorder,
                        strokeWidth: 1.2,
                        dashArray: [4, 3],
                      ),
                  ],
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: topScale.interval,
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
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: ft.rightAxisReservedSize,
                      getTitlesWidget: _emptyTitle,
                    ),
                  ),
                  bottomTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: ft.leftAxisReservedSize,
                      interval: topScale.interval,
                      getTitlesWidget: (value, meta) => _buildCleanLeftTitle(
                        value: value,
                        meta: meta,
                        scale: topScale,
                        spec: spec,
                        ft: ft,
                      ),
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  handleBuiltInTouches: false,
                  touchCallback: (event, response) {
                    if (!_isActiveChartInteraction(event)) return;
                    final spots = response?.lineBarSpots;
                    if (spots == null || spots.isEmpty) return;
                    final idx = spots.first.x.round().clamp(0, count - 1);
                    _selectIndex(idx);
                  },
                ),
                lineBarsData: topBars,
              ),
            ),
          ),

          SizedBox(height: ft.panelGap),
          Divider(height: 1, color: ft.gridLineColor),
          SizedBox(height: ft.panelGap),

          // Bottom Panel Header + Legend
          Text(
            'Income vs. Outflows',
            style: ft.panelTitleStyle,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _LegendDot(color: ft.inflowsColor, label: 'Income'),
              _LegendDot(color: ft.fixedBillsColor, label: 'Bills'),
              _LegendDot(color: ft.loansColor, label: 'Cards & Loans'),
              _LegendDot(color: ft.oneOffsColor, label: 'Extras'),
              _LegendDot(color: ft.variableSpendColor, label: 'Daily'),
            ],
          ),
          const SizedBox(height: 10),

          // BOTTOM PANEL: Grouped Income vs Stacked Outflows (Same X-Axis)
          SizedBox(
            height: ft.bottomPanelHeight,
            child: BarChart(
              BarChartData(
                minY: bottomScale.minY,
                maxY: bottomScale.maxY,
                alignment: BarChartAlignment.spaceAround,
                rangeAnnotations: RangeAnnotations(
                  verticalRangeAnnotations: [
                    if (selectedIdx != null)
                      VerticalRangeAnnotation(
                        x1: (selectedIdx + 0.08) / count,
                        x2: (selectedIdx + 0.92) / count,
                        color: ft.selectedColumnHighlight,
                      ),
                  ],
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: bottomScale.interval,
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
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: ft.rightAxisReservedSize,
                      getTitlesWidget: _emptyTitle,
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: ft.leftAxisReservedSize,
                      interval: bottomScale.interval,
                      getTitlesWidget: (value, meta) => _buildCleanLeftTitle(
                        value: value,
                        meta: meta,
                        scale: bottomScale,
                        spec: spec,
                        ft: ft,
                        hideNegative: true,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: ft.bottomAxisReservedSize,
                      getTitlesWidget: (value, meta) {
                        final idx = value.round();
                        if (idx < 0 || idx >= count) {
                          return const SizedBox.shrink();
                        }
                        final isSel = idx == selectedIdx;
                        if (!shouldShowForecastMonthLabel(
                          index: idx,
                          count: count,
                          selectedIndex: selectedIdx,
                        )) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            buckets[idx].shortLabel,
                            style: isSel
                                ? ft.axisBottomLabelStyle.copyWith(
                                    color: ft.activePlanColor,
                                    fontWeight: FontWeight.w800,
                                  )
                                : ft.axisBottomLabelStyle,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  enabled: true,
                  handleBuiltInTouches: false,
                  touchCallback: (event, response) {
                    if (!_isActiveChartInteraction(event)) return;
                    final spot = response?.spot;
                    if (spot == null) return;
                    final idx = spot.touchedBarGroupIndex.clamp(0, count - 1);
                    _selectIndex(idx);
                  },
                ),
                barGroups: barGroups,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _emptyTitle(double value, TitleMeta meta) =>
      const SizedBox.shrink();
}

/// Single synchronized month breakdown card shown when a month is selected in
/// either panel of [UnifiedCashForecastChart]:
/// `Start Bal → +Income → -Bills / -Loans / -Extras / -Daily → End Bal (Net Δ)`.
class _UnifiedMonthSummaryCard extends StatelessWidget {
  final MonthlyForecastBucket bucket;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final VoidCallback onClose;

  const _UnifiedMonthSummaryCard({
    required this.bucket,
    required this.spec,
    required this.ft,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final isNegNet = bucket.netFlowMinor < 0;
    final isNegEnd = bucket.endingCashMinor < 0;
    final netSign = bucket.netFlowMinor >= 0 ? '+' : '';
    final netColor = isNegNet ? ft.negativeTextColor : ft.positiveTextColor;
    final endColor = isNegEnd ? ft.negativeTextColor : ft.activePlanColor;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: ft.summaryCardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ft.summaryCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(bucket.label, style: ft.summaryMonthStyle),
                    if (bucket.isPartialFirstMonth)
                      Text(
                        '${bucket.totalDays} days left',
                        style: ft.summaryMetricLabelStyle.copyWith(
                          color: ft.activePlanColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: netColor.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Net $netSign${CashFlowForecastTheme.formatCompact(bucket.netFlowMinor, spec)}',
                        style: ft.summaryMetricLabelStyle.copyWith(
                          color: netColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, size: 16),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: 'Clear selection',
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SummaryStep(
                label: 'Start Bal',
                value: CashFlowForecastTheme.formatCompact(
                  bucket.startingCashMinor,
                  spec,
                ),
                color: ft.startBalanceColor,
                ft: ft,
              ),
              Text('→', style: ft.summaryMetricLabelStyle),
              _SummaryStep(
                label: '+Income',
                value:
                    '+${CashFlowForecastTheme.formatCompact(bucket.totalInflowsMinor, spec)}',
                color: ft.inflowsColor,
                ft: ft,
              ),
              Text('→', style: ft.summaryMetricLabelStyle),
              _SummaryStep(
                label: '-Bills',
                value:
                    '-${CashFlowForecastTheme.formatCompact(bucket.fixedBillsMinor, spec)}',
                color: ft.fixedBillsColor,
                ft: ft,
              ),
              _SummaryStep(
                label: '-Loans',
                value:
                    '-${CashFlowForecastTheme.formatCompact(bucket.loansInstallmentsMinor + bucket.cardBalancesDueMinor, spec)}',
                color: ft.loansColor,
                ft: ft,
              ),
              _SummaryStep(
                label: '-Extras',
                value:
                    '-${CashFlowForecastTheme.formatCompact(bucket.whatIfOutflowsMinor, spec)}',
                color: ft.oneOffsColor,
                ft: ft,
              ),
              _SummaryStep(
                label: '-Daily',
                value:
                    '-${CashFlowForecastTheme.formatCompact(bucket.variableSpendMinor, spec)}',
                color: ft.variableSpendColor,
                ft: ft,
              ),
              Text('→', style: ft.summaryMetricLabelStyle),
              _SummaryStep(
                label: 'End Bal',
                value: CashFlowForecastTheme.formatCompact(
                  bucket.endingCashMinor,
                  spec,
                ),
                color: endColor,
                ft: ft,
                emphasized: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryStep extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final CashFlowForecastTheme ft;
  final bool emphasized;

  const _SummaryStep({
    required this.label,
    required this.value,
    required this.color,
    required this.ft,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: emphasized ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label ', style: ft.summaryMetricLabelStyle),
          Text(
            value,
            style: ft.summaryMetricValueStyle.copyWith(
              color: color,
              fontWeight: emphasized ? FontWeight.w900 : FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Standalone Monthly Money In vs. Out Combo Chart (retained for reuse).
class CashFlowComboChart extends StatelessWidget {
  final ForecastResult result;

  const CashFlowComboChart({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final buckets = result.buckets;
    final spec = result.currencySpec;

    if (buckets.isEmpty) return const SizedBox.shrink();

    var rawMax = 0.0;
    for (final b in buckets) {
      final exp = b.totalExpensesMinor / spec.minorUnitFactor;
      final inc = b.totalInflowsMinor / spec.minorUnitFactor;
      if (exp > rawMax) rawMax = exp;
      if (inc > rawMax) rawMax = inc;
    }
    final scale = _NiceAxisScale.compute(
      rawMin: 0,
      rawMax: rawMax,
      targetTicks: 4,
      clampMinToZero: true,
    );
    final barWidth =
        buckets.length <= 4 ? 28.0 : (buckets.length <= 6 ? 22.0 : 13.0);

    final barGroups = <BarChartGroupData>[];
    final inflowSpots = <FlSpot>[];

    for (var i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      final fixed = b.fixedBillsMinor / spec.minorUnitFactor;
      final loans =
          (b.loansInstallmentsMinor + b.cardBalancesDueMinor) / spec.minorUnitFactor;
      final oneOffs = b.whatIfOutflowsMinor / spec.minorUnitFactor;
      final variable = b.variableSpendMinor / spec.minorUnitFactor;
      final totalExp = fixed + loans + oneOffs + variable;

      final items = <BarChartRodStackItem>[];
      var cursor = 0.0;
      if (fixed > 0) {
        items.add(
          BarChartRodStackItem(cursor, cursor + fixed, ft.fixedBillsColor),
        );
        cursor += fixed;
      }
      if (loans > 0) {
        items.add(BarChartRodStackItem(cursor, cursor + loans, ft.loansColor));
        cursor += loans;
      }
      if (oneOffs > 0) {
        items.add(
          BarChartRodStackItem(cursor, cursor + oneOffs, ft.oneOffsColor),
        );
        cursor += oneOffs;
      }
      if (variable > 0) {
        items.add(
          BarChartRodStackItem(
            cursor,
            cursor + variable,
            ft.variableSpendColor,
          ),
        );
      }

      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: totalExp,
              width: barWidth,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(6)),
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
      if (!shouldShowForecastMonthLabel(
        index: idx,
        count: buckets.length,
      )) {
        return const SizedBox.shrink();
      }
      return SideTitleWidget(
        meta: meta,
        space: 6,
        child: Text(buckets[idx].shortLabel, style: ft.axisBottomLabelStyle),
      );
    }

    return HyperGlassCard(
      padding: EdgeInsets.all(ft.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Monthly Money In vs. Out', style: ft.panelTitleStyle),
          const SizedBox(height: 2),
          Text(
            'How each month\u2019s spending compares to income',
            style: ft.panelSubtitleStyle,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _LegendDot(
                color: ft.inflowsColor,
                label: 'Money In',
                isLine: true,
              ),
              _LegendDot(color: ft.fixedBillsColor, label: 'Bills'),
              _LegendDot(color: ft.loansColor, label: 'Cards & Loans'),
              _LegendDot(color: ft.oneOffsColor, label: 'Extras'),
              _LegendDot(color: ft.variableSpendColor, label: 'Daily Spend'),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: ft.chartHeight,
            child: Stack(
              children: [
                BarChart(
                  BarChartData(
                    minY: scale.minY,
                    maxY: scale.maxY,
                    alignment: BarChartAlignment.spaceAround,
                    barTouchData: BarTouchData(enabled: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: scale.interval,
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
                      rightTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: ft.rightAxisReservedSize,
                          getTitlesWidget: _emptyTitle,
                        ),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: ft.leftAxisReservedSize,
                          interval: scale.interval,
                          getTitlesWidget: (value, meta) => _buildCleanLeftTitle(
                            value: value,
                            meta: meta,
                            scale: scale,
                            spec: spec,
                            ft: ft,
                            hideNegative: true,
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: ft.bottomAxisReservedSize,
                          getTitlesWidget: bottomTitle,
                        ),
                      ),
                    ),
                    barGroups: barGroups,
                  ),
                ),
                LineChart(
                  LineChartData(
                    minX: -0.5,
                    maxX: buckets.length - 0.5,
                    minY: scale.minY,
                    maxY: scale.maxY,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: ft.rightAxisReservedSize,
                          getTitlesWidget: _emptyTitle,
                        ),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: ft.leftAxisReservedSize,
                          getTitlesWidget: _emptyTitle,
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: ft.bottomAxisReservedSize,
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
                            'Money In: ${CashFlowForecastTheme.formatCompact(b.totalInflowsMinor, spec)}\n'
                            'Bills: ${CashFlowForecastTheme.formatCompact(b.fixedBillsMinor, spec)}\n'
                            'Cards & Loans: ${CashFlowForecastTheme.formatCompact(b.cardAndLoanPaymentsMinor, spec)}\n'
                            'Extras: ${CashFlowForecastTheme.formatCompact(b.whatIfOutflowsMinor, spec)}\n'
                            'Daily Spend: ${CashFlowForecastTheme.formatCompact(b.variableSpendMinor, spec)}\n'
                            'Left Over: $netSign${CashFlowForecastTheme.formatCompact(b.netFlowMinor, spec)}',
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

/// Standalone Projected Balance Line Chart (retained for reuse).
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

    var rawMin = 0.0;
    var rawMax = 0.0;
    var troughIndex = 0;
    var troughMinor = buckets.first.endingCashMinor;

    for (var i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      if (b.endingCashMinor < troughMinor) {
        troughMinor = b.endingCashMinor;
        troughIndex = i;
      }
      final activeY = b.endingCashMinor / spec.minorUnitFactor;
      final beY = b.breakEvenEndingCashMinor / spec.minorUnitFactor;
      final fixedY = b.fixedOnlyEndingCashMinor / spec.minorUnitFactor;
      for (final y in [activeY, beY, if (showFixedOnly) fixedY]) {
        if (y < rawMin) rawMin = y;
        if (y > rawMax) rawMax = y;
      }
      activeSpots.add(FlSpot(i.toDouble(), activeY));
      breakEvenSpots.add(FlSpot(i.toDouble(), beY));
      if (showFixedOnly) {
        fixedOnlySpots.add(FlSpot(i.toDouble(), fixedY));
      }
    }

    final scale = _NiceAxisScale.compute(
      rawMin: rawMin,
      rawMax: rawMax,
      targetTicks: 4,
      clampMinToZero: false,
    );

    final bars = <LineChartBarData>[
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
      LineChartBarData(
        spots: breakEvenSpots,
        isCurved: true,
        preventCurveOverShooting: true,
        color: ft.breakEvenColor,
        barWidth: 2.2,
        dotData: const FlDotData(show: false),
      ),
      if (showFixedOnly)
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
      padding: EdgeInsets.all(ft.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Projected Balance', style: ft.panelTitleStyle),
                    const SizedBox(height: 2),
                    Text(
                      'Estimated cash left at the end of each month',
                      style: ft.panelSubtitleStyle,
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color:
                      (troughIsNeg ? ft.negativeTextColor : ft.activePlanColor)
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Lowest (${troughBucket.shortLabel}): ${CashFlowForecastTheme.formatCompact(troughBucket.endingCashMinor, spec)}',
                  style: ft.legendLabelStyle.copyWith(
                    color: troughIsNeg
                        ? ft.negativeTextColor
                        : ft.activePlanColor,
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
              _LegendDot(
                color: ft.activePlanColor,
                label: 'Your Plan',
                isLine: true,
              ),
              _LegendDot(
                color: ft.breakEvenColor,
                label: 'Safe Limit',
                isLine: true,
              ),
              if (showFixedOnly)
                _LegendDot(
                  color: ft.fixedOnlyColor,
                  label: 'Bills Only',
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
                minY: scale.minY,
                maxY: scale.maxY,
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
                  horizontalInterval: scale.interval,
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
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: ft.rightAxisReservedSize,
                      getTitlesWidget: (v, m) => const SizedBox.shrink(),
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: ft.leftAxisReservedSize,
                      interval: scale.interval,
                      getTitlesWidget: (value, meta) => _buildCleanLeftTitle(
                        value: value,
                        meta: meta,
                        scale: scale,
                        spec: spec,
                        ft: ft,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: ft.bottomAxisReservedSize,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final idx = value.round();
                        if (idx < 0 || idx >= buckets.length) {
                          return const SizedBox.shrink();
                        }
                        if (!shouldShowForecastMonthLabel(
                          index: idx,
                          count: buckets.length,
                        )) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            buckets[idx].shortLabel,
                            style: ft.axisBottomLabelStyle,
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
                      final idx =
                          spots.first.x.round().clamp(0, buckets.length - 1);
                      final b = buckets[idx];
                      return spots.map((s) {
                        final isFirst = s.barIndex == 0;
                        final label = switch (s.barIndex) {
                          0 => 'Your Plan',
                          1 => 'Safe Limit',
                          _ => 'Bills Only',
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
  final bool isDashed;

  const _LegendDot({
    required this.color,
    required this.label,
    this.isLine = false,
    this.isDashed = false,
  });

  @override
  Widget build(BuildContext context) {
    final ft = CashFlowForecastTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLine && isDashed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 2.5,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 2),
              Container(
                width: 6,
                height: 2.5,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          )
        else
          Container(
            width: isLine ? 14 : 10,
            height: isLine ? 3 : 10,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        const SizedBox(width: 5),
        Text(label, style: ft.legendLabelStyle),
      ],
    );
  }
}

/// Decides whether the X-axis month label at [index] should render without
/// colliding with adjacent labels when plotting longer horizons (e.g. `12M`).
///
/// For `count <= 8`, every month renders. For `count > 8`, only even indices
/// render by default (`0, 2, 4, 6, 8, 10` for 12M — avoiding the `10`/`11`
/// collision). When an odd [selectedIndex] is active, it renders in place of
/// its immediate even neighbors so no two labels ever sit adjacent.
bool shouldShowForecastMonthLabel({
  required int index,
  required int count,
  int? selectedIndex,
}) {
  if (index < 0 || index >= count) return false;
  if (count <= 8) return true;
  if (selectedIndex != null && index == selectedIndex) return true;
  if (selectedIndex != null &&
      selectedIndex.isOdd &&
      (index - selectedIndex).abs() == 1) {
    return false;
  }
  return index.isEven;
}
