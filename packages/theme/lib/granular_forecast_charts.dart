// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'forecast_theme.dart';
import 'hyper_glass.dart';

const List<String> _shortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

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

/// Dedicated **Weekly Cash Forecast** chart card.
///
/// By default shows only two clean lines — **Your Plan** (week-end balance) and
/// **Weekly-Safe** (stays ≥ 0 at every week-end) — with optional toggle chips
/// to overlay **Mid-Week Lows** or the **Monthly Safe Limit** for comparison.
class WeeklyCashForecastChart extends StatefulWidget {
  final GranularForecastResult result;

  const WeeklyCashForecastChart({
    super.key,
    required this.result,
  });

  @override
  State<WeeklyCashForecastChart> createState() =>
      _WeeklyCashForecastChartState();
}

class _WeeklyCashForecastChartState extends State<WeeklyCashForecastChart> {
  int? _selectedIndex;
  bool _showMidWeekLows = false;
  bool _showMonthlySafe = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = widget.result.currencySpec;
    final weeks = widget.result.weeks;

    if (weeks.isEmpty) {
      return HyperGlassCard(
        padding: EdgeInsets.all(ft.cardPadding),
        child: Text(
          'No projected weeks available for this timeframe.',
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    final adj = widget.result.limitAdjustment;
    final factor = spec.minorUnitFactor.toDouble();
    double toMajor(int minor) => minor / factor;

    final showWeeklySafe =
        adj.weeklySafe.isFeasible || adj.weeklyUniformFallbackCapMinor != null;
    final canShowMidWeekLows =
        weeks.any((w) => w.lowestIntradayBalanceMinor < w.endingCashMinor);
    final canShowMonthlySafe = adj.monthlySafe.isFeasible;

    final planSpots = <FlSpot>[];
    final weeklySafeSpots = <FlSpot>[];
    final midWeekLowSpots = <FlSpot>[];
    final monthlySafeSpots = <FlSpot>[];

    var rawMin = 0.0;
    var rawMax = 0.0;
    void track(double v) {
      if (v < rawMin) rawMin = v;
      if (v > rawMax) rawMax = v;
    }

    var lowestWeekEnd = weeks.first;
    for (var i = 0; i < weeks.length; i++) {
      final w = weeks[i];
      if (w.endingCashMinor < lowestWeekEnd.endingCashMinor) {
        lowestWeekEnd = w;
      }
      final x = i.toDouble();
      final plan = toMajor(w.endingCashMinor);
      final wSafe = toMajor(w.weeklySafeEndingCashMinor);
      final low = toMajor(w.lowestIntradayBalanceMinor);
      final mSafe = toMajor(w.monthlySafeEndingCashMinor);

      planSpots.add(FlSpot(x, plan));
      weeklySafeSpots.add(FlSpot(x, wSafe));
      midWeekLowSpots.add(FlSpot(x, low));
      monthlySafeSpots.add(FlSpot(x, mSafe));

      track(plan);
      if (showWeeklySafe) track(wSafe);
      if (_showMidWeekLows && canShowMidWeekLows) track(low);
      if (_showMonthlySafe && canShowMonthlySafe) track(mSafe);
    }

    final scale = _GranularAxisScale.compute(rawMin: rawMin, rawMax: rawMax);
    final safeIdx = _selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < weeks.length
        ? _selectedIndex!
        : null;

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
                    Text(
                      'Weekly Cash Forecast',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Week-end balance vs. weekly-safe limit (${weeks.length} weeks)',
                      style: ft.panelSubtitleStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _LowBadgePill(
                label:
                    'Low (${lowestWeekEnd.shortLabel}): ${CashFlowForecastTheme.formatCompact(lowestWeekEnd.endingCashMinor, spec)}',
                isNegative: lowestWeekEnd.endingCashMinor < 0,
                ft: ft,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _LegendItem(color: ft.activePlanColor, label: 'Your Plan'),
              if (showWeeklySafe)
                _LegendItem(color: ft.positiveTextColor, label: 'Weekly-Safe'),
              if (_showMidWeekLows && canShowMidWeekLows)
                _LegendItem(
                  color: ft.variableSpendColor,
                  label: 'Mid-Week Low',
                  dashed: true,
                ),
              if (_showMonthlySafe && canShowMonthlySafe)
                _LegendItem(
                  color: ft.breakEvenColor,
                  label: 'Monthly Safe',
                  dashed: true,
                ),
            ],
          ),
          if (canShowMidWeekLows || canShowMonthlySafe) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (canShowMidWeekLows)
                  _OverlayToggleChip(
                    label: 'Mid-Week Lows',
                    selected: _showMidWeekLows,
                    accent: ft.variableSpendColor,
                    ft: ft,
                    onTap: () =>
                        setState(() => _showMidWeekLows = !_showMidWeekLows),
                  ),
                if (canShowMonthlySafe)
                  _OverlayToggleChip(
                    label: 'Monthly Safe',
                    selected: _showMonthlySafe,
                    accent: ft.breakEvenColor,
                    ft: ft,
                    onTap: () =>
                        setState(() => _showMonthlySafe = !_showMonthlySafe),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: SizedBox(
              height: 215,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: math.max(0, weeks.length - 1).toDouble(),
                  minY: scale.minY,
                  maxY: scale.maxY,
                  clipData: const FlClipData.all(),
                  gridData: _buildGridData(scale, ft),
                  rangeAnnotations: _buildNegativeZone(scale, ft),
                  extraLinesData: _buildExtraLines(safeIdx, ft),
                  borderData: FlBorderData(show: false),
                  titlesData: _buildTitlesData(
                    scale: scale,
                    pointCount: weeks.length,
                    factor: factor,
                    spec: spec,
                    ft: ft,
                    labelForIndex: (idx) => weeks[idx].shortLabel,
                  ),
                  lineTouchData: LineTouchData(
                    enabled: true,
                    handleBuiltInTouches: false,
                    touchCallback: (event, response) {
                      if (!_isTouchActive(event)) return;
                      final spots = response?.lineBarSpots;
                      if (spots == null || spots.isEmpty) return;
                      final idx =
                          spots.first.x.round().clamp(0, weeks.length - 1);
                      if (_selectedIndex != idx) {
                        setState(() => _selectedIndex = idx);
                      }
                    },
                  ),
                  lineBarsData: [
                    if (_showMonthlySafe && canShowMonthlySafe)
                      LineChartBarData(
                        spots: monthlySafeSpots,
                        isCurved: false,
                        color: ft.breakEvenColor,
                        barWidth: 2,
                        dashArray: const [6, 4],
                        dotData: const FlDotData(show: false),
                      ),
                    if (_showMidWeekLows && canShowMidWeekLows)
                      LineChartBarData(
                        spots: midWeekLowSpots,
                        isCurved: false,
                        color: ft.variableSpendColor,
                        barWidth: 2,
                        dashArray: const [4, 4],
                        dotData: const FlDotData(show: false),
                      ),
                    if (showWeeklySafe)
                      LineChartBarData(
                        spots: weeklySafeSpots,
                        isCurved: false,
                        color: ft.positiveTextColor,
                        barWidth: 2.4,
                        dotData: const FlDotData(show: false),
                      ),
                    LineChartBarData(
                      spots: planSpots,
                      isCurved: false,
                      color: ft.activePlanColor,
                      barWidth: 2.8,
                      dotData: FlDotData(
                        show: true,
                        checkToShowDot: (spot, _) {
                          if (spot.x.round() == safeIdx) return true;
                          return weeks.length <= 14 || spot.y < 0;
                        },
                        getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                          radius: spot.x.round() == safeIdx ? 5 : 3.2,
                          color: spot.y < 0
                              ? ft.negativeTextColor
                              : ft.activePlanColor,
                          strokeWidth: 1.5,
                          strokeColor: theme.colorScheme.surface,
                        ),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: ft.activePlanColor.withValues(alpha: 0.08),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (safeIdx != null) ...[
            const SizedBox(height: 12),
            _WeekInspectionCard(
              week: weeks[safeIdx],
              spec: spec,
              ft: ft,
              onDismiss: () => setState(() => _selectedIndex = null),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dedicated **Daily Cash Forecast** chart card.
///
/// By default shows only two clean lines — **Your Plan** (exact daily balance)
/// and **Daily-Safe** (stays ≥ 0 on every single day) — with month zoom chips
/// and an optional toggle chip to overlay the **Monthly Safe Limit**.
class DailyCashForecastChart extends StatefulWidget {
  final GranularForecastResult result;
  final String? selectedMonthKey;
  final ValueChanged<String?>? onSelectMonthKey;

  const DailyCashForecastChart({
    super.key,
    required this.result,
    this.selectedMonthKey,
    this.onSelectMonthKey,
  });

  @override
  State<DailyCashForecastChart> createState() => _DailyCashForecastChartState();
}

class _DailyCashForecastChartState extends State<DailyCashForecastChart> {
  int? _selectedIndex;
  bool _showMonthlySafe = false;

  @override
  void didUpdateWidget(covariant DailyCashForecastChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMonthKey != widget.selectedMonthKey) {
      _selectedIndex = null;
    }
  }

  List<DailyForecastPoint> _visibleDays() {
    final key = widget.selectedMonthKey;
    if (key == null) return widget.result.days;
    final filtered =
        widget.result.days.where((d) => d.monthKey == key).toList();
    return filtered.isEmpty ? widget.result.days : filtered;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = widget.result.currencySpec;
    final visibleDays = _visibleDays();

    if (visibleDays.isEmpty) {
      return HyperGlassCard(
        padding: EdgeInsets.all(ft.cardPadding),
        child: Text(
          'No projected days available for this timeframe.',
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    final adj = widget.result.limitAdjustment;
    final factor = spec.minorUnitFactor.toDouble();
    double toMajor(int minor) => minor / factor;

    final showDailySafe = adj.hasFeasibleUniformDailyCap;
    final canShowMonthlySafe = adj.monthlySafe.isFeasible;

    final planSpots = <FlSpot>[];
    final dailySafeSpots = <FlSpot>[];
    final monthlySafeSpots = <FlSpot>[];

    var rawMin = 0.0;
    var rawMax = 0.0;
    void track(double v) {
      if (v < rawMin) rawMin = v;
      if (v > rawMax) rawMax = v;
    }

    var lowestVisibleDay = visibleDays.first;
    for (var i = 0; i < visibleDays.length; i++) {
      final d = visibleDays[i];
      if (d.endingCashMinor < lowestVisibleDay.endingCashMinor) {
        lowestVisibleDay = d;
      }
      final x = i.toDouble();
      final plan = toMajor(d.endingCashMinor);
      final dSafe = toMajor(d.dailySafeEndingCashMinor);
      final mSafe = toMajor(d.monthlySafeEndingCashMinor);

      planSpots.add(FlSpot(x, plan));
      dailySafeSpots.add(FlSpot(x, dSafe));
      monthlySafeSpots.add(FlSpot(x, mSafe));

      track(plan);
      if (showDailySafe) track(dSafe);
      if (_showMonthlySafe && canShowMonthlySafe) track(mSafe);
    }

    final scale = _GranularAxisScale.compute(rawMin: rawMin, rawMax: rawMax);
    final safeIdx = _selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < visibleDays.length
        ? _selectedIndex!
        : null;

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
                    Text(
                      'Daily Cash Forecast',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Day-by-day balance vs. daily-safe limit (${visibleDays.length} days)',
                      style: ft.panelSubtitleStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _LowBadgePill(
                label:
                    'Low (${_formatShortMonthDay(lowestVisibleDay.date)}): ${CashFlowForecastTheme.formatCompact(lowestVisibleDay.endingCashMinor, spec)}',
                isNegative: lowestVisibleDay.isNegative,
                ft: ft,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _LegendItem(color: ft.activePlanColor, label: 'Your Plan'),
              if (showDailySafe)
                _LegendItem(color: ft.positiveTextColor, label: 'Daily-Safe'),
              if (_showMonthlySafe && canShowMonthlySafe)
                _LegendItem(
                  color: ft.breakEvenColor,
                  label: 'Monthly Safe',
                  dashed: true,
                ),
            ],
          ),
          if (widget.onSelectMonthKey != null || canShowMonthlySafe) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (widget.onSelectMonthKey != null) ...[
                    _MonthZoomChip(
                      label: 'All (${widget.result.days.length}d)',
                      selected: widget.selectedMonthKey == null,
                      hasNegative: widget.result.hasNegativeDay,
                      ft: ft,
                      onTap: () => widget.onSelectMonthKey!(null),
                    ),
                    for (final b in widget.result.monthly.buckets) ...[
                      const SizedBox(width: 6),
                      _MonthZoomChip(
                        label: b.shortLabel,
                        selected: widget.selectedMonthKey == b.monthKey,
                        hasNegative: widget.result.days.any(
                          (d) =>
                              d.monthKey == b.monthKey &&
                              (d.isNegative || d.isMonthlySafeNegative),
                        ),
                        ft: ft,
                        onTap: () => widget.onSelectMonthKey!(b.monthKey),
                      ),
                    ],
                  ],
                  if (canShowMonthlySafe) ...[
                    if (widget.onSelectMonthKey != null)
                      const SizedBox(width: 8),
                    _OverlayToggleChip(
                      label: 'Monthly Safe',
                      selected: _showMonthlySafe,
                      accent: ft.breakEvenColor,
                      ft: ft,
                      onTap: () =>
                          setState(() => _showMonthlySafe = !_showMonthlySafe),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: SizedBox(
              height: 215,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: math.max(0, visibleDays.length - 1).toDouble(),
                  minY: scale.minY,
                  maxY: scale.maxY,
                  clipData: const FlClipData.all(),
                  gridData: _buildGridData(scale, ft),
                  rangeAnnotations: _buildNegativeZone(scale, ft),
                  extraLinesData: _buildExtraLines(safeIdx, ft),
                  borderData: FlBorderData(show: false),
                  titlesData: _buildTitlesData(
                    scale: scale,
                    pointCount: visibleDays.length,
                    factor: factor,
                    spec: spec,
                    ft: ft,
                    labelForIndex: (idx) =>
                        _formatShortMonthDay(visibleDays[idx].date),
                  ),
                  lineTouchData: LineTouchData(
                    enabled: true,
                    handleBuiltInTouches: false,
                    touchCallback: (event, response) {
                      if (!_isTouchActive(event)) return;
                      final spots = response?.lineBarSpots;
                      if (spots == null || spots.isEmpty) return;
                      final idx = spots.first.x
                          .round()
                          .clamp(0, visibleDays.length - 1);
                      if (_selectedIndex != idx) {
                        setState(() => _selectedIndex = idx);
                      }
                    },
                  ),
                  lineBarsData: [
                    if (_showMonthlySafe && canShowMonthlySafe)
                      LineChartBarData(
                        spots: monthlySafeSpots,
                        isCurved: false,
                        color: ft.breakEvenColor,
                        barWidth: 2,
                        dashArray: const [6, 4],
                        dotData: const FlDotData(show: false),
                      ),
                    if (showDailySafe)
                      LineChartBarData(
                        spots: dailySafeSpots,
                        isCurved: false,
                        color: ft.positiveTextColor,
                        barWidth: 2.4,
                        dotData: const FlDotData(show: false),
                      ),
                    LineChartBarData(
                      spots: planSpots,
                      isCurved: false,
                      color: ft.activePlanColor,
                      barWidth: 2.6,
                      dotData: FlDotData(
                        show: safeIdx != null,
                        checkToShowDot: (spot, _) => spot.x.round() == safeIdx,
                        getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                          radius: 5,
                          color: spot.y < 0
                              ? ft.negativeTextColor
                              : ft.activePlanColor,
                          strokeWidth: 1.5,
                          strokeColor: theme.colorScheme.surface,
                        ),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: ft.activePlanColor.withValues(alpha: 0.08),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (safeIdx != null) ...[
            const SizedBox(height: 12),
            _DayInspectionCard(
              day: visibleDays[safeIdx],
              spec: spec,
              ft: ft,
              onDismiss: () => setState(() => _selectedIndex = null),
            ),
          ],
        ],
      ),
    );
  }
}

/// Convenience wrapper routing to [WeeklyCashForecastChart] or
/// [DailyCashForecastChart] based on [granularity].
class GranularCashForecastChart extends StatelessWidget {
  final GranularForecastResult result;
  final GranularForecastGranularity granularity;
  final String? selectedMonthKey;
  final ValueChanged<String?>? onSelectMonthKey;

  const GranularCashForecastChart({
    super.key,
    required this.result,
    required this.granularity,
    this.selectedMonthKey,
    this.onSelectMonthKey,
  });

  @override
  Widget build(BuildContext context) {
    if (granularity == GranularForecastGranularity.weekly) {
      return WeeklyCashForecastChart(result: result);
    }
    return DailyCashForecastChart(
      result: result,
      selectedMonthKey: selectedMonthKey,
      onSelectMonthKey: onSelectMonthKey,
    );
  }
}

FlGridData _buildGridData(
  _GranularAxisScale scale,
  CashFlowForecastTheme ft,
) =>
    FlGridData(
      show: true,
      drawVerticalLine: false,
      horizontalInterval: scale.interval,
      getDrawingHorizontalLine: (value) => FlLine(
        color: value == 0 ? ft.zeroLineColor : ft.gridLineColor,
        strokeWidth: value == 0 ? 1.5 : 0.8,
        dashArray: value == 0 ? null : const [4, 4],
      ),
    );

RangeAnnotations _buildNegativeZone(
  _GranularAxisScale scale,
  CashFlowForecastTheme ft,
) =>
    scale.minY < 0
        ? RangeAnnotations(
            horizontalRangeAnnotations: [
              HorizontalRangeAnnotation(
                y1: scale.minY,
                y2: 0,
                color: ft.negativeZoneFill,
              ),
            ],
          )
        : const RangeAnnotations();

ExtraLinesData _buildExtraLines(int? safeIdx, CashFlowForecastTheme ft) =>
    ExtraLinesData(
      horizontalLines: [
        HorizontalLine(
          y: 0,
          color: ft.zeroLineColor,
          strokeWidth: 1.5,
        ),
      ],
      verticalLines: safeIdx != null
          ? [
              VerticalLine(
                x: safeIdx.toDouble(),
                color: ft.selectedColumnBorder,
                strokeWidth: 1.4,
                dashArray: const [4, 4],
              ),
            ]
          : const [],
    );

FlTitlesData _buildTitlesData({
  required _GranularAxisScale scale,
  required int pointCount,
  required double factor,
  required CurrencySpec spec,
  required CashFlowForecastTheme ft,
  required String Function(int idx) labelForIndex,
}) {
  // Guarantees at most 5 evenly-spaced X labels and prevents the penultimate
  // tick from ever colliding with the final tick (e.g. `Feb 15` / `Feb 22`).
  final lastIdx = pointCount - 1;
  final labelStep = pointCount <= 1 ? 1 : math.max(1, (lastIdx / 4).ceil());

  bool shouldShowBottomTick(int idx) {
    if (idx < 0 || idx > lastIdx) return false;
    if (idx == 0) return true;
    if (idx == lastIdx) return pointCount > 1;
    if (idx % labelStep != 0) return false;
    return (lastIdx - idx) >= (labelStep * 0.7);
  }

  return FlTitlesData(
    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: ft.leftAxisReservedSize,
        interval: scale.interval,
        getTitlesWidget: (value, meta) {
          if (!scale.isExactMultiple(value)) return const SizedBox.shrink();
          final minor = (value * factor).round();
          return SideTitleWidget(
            meta: meta,
            space: 6,
            child: Text(
              CashFlowForecastTheme.formatCompact(minor, spec),
              maxLines: 1,
              overflow: TextOverflow.visible,
              style: ft.axisLabelStyle.copyWith(
                color: minor < 0 ? ft.negativeTextColor : null,
              ),
            ),
          );
        },
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: ft.bottomAxisReservedSize,
        interval: 1,
        getTitlesWidget: (value, meta) {
          final idx = value.round();
          if ((value - idx).abs() > 0.01) return const SizedBox.shrink();
          if (!shouldShowBottomTick(idx)) return const SizedBox.shrink();
          return SideTitleWidget(
            meta: meta,
            space: 6,
            child: Text(
              labelForIndex(idx),
              maxLines: 1,
              style: ft.axisBottomLabelStyle,
            ),
          );
        },
      ),
    ),
  );
}

class _LowBadgePill extends StatelessWidget {
  final String label;
  final bool isNegative;
  final CashFlowForecastTheme ft;

  const _LowBadgePill({
    required this.label,
    required this.isNegative,
    required this.ft,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isNegative ? ft.negativeTextColor : ft.positiveTextColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _OverlayToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final CashFlowForecastTheme ft;
  final VoidCallback onTap;

  const _OverlayToggleChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.ft,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FilterChip(
      visualDensity: VisualDensity.compact,
      selected: selected,
      showCheckmark: false,
      avatar: Icon(
        selected ? Icons.visibility_rounded : Icons.add_rounded,
        size: 15,
        color: selected ? accent : theme.colorScheme.onSurfaceVariant,
      ),
      label: Text(label),
      selectedColor: accent.withValues(alpha: 0.16),
      side: BorderSide(
        color: selected
            ? accent.withValues(alpha: 0.55)
            : theme.colorScheme.outlineVariant,
      ),
      labelStyle: theme.textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: selected ? accent : theme.colorScheme.onSurfaceVariant,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _MonthZoomChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool hasNegative;
  final CashFlowForecastTheme ft;
  final VoidCallback onTap;

  const _MonthZoomChip({
    required this.label,
    required this.selected,
    required this.hasNegative,
    required this.ft,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      selected: selected,
      selectedColor: ft.selectedChipBackground,
      checkmarkColor: ft.selectedChipForeground,
      labelStyle:
          selected ? ft.selectedChipLabelStyle : ft.unselectedChipLabelStyle,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          if (hasNegative) ...[
            const SizedBox(width: 5),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color:
                    selected ? ft.selectedChipForeground : ft.negativeTextColor,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;

  const _LegendItem({
    required this.color,
    required this.label,
    this.dashed = false,
  });

  @override
  Widget build(BuildContext context) {
    final ft = CashFlowForecastTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed)
          Row(
            children: [
              Container(width: 5, height: 2.5, color: color),
              const SizedBox(width: 2),
              Container(width: 5, height: 2.5, color: color),
            ],
          )
        else
          Container(
            width: 12,
            height: 3,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        const SizedBox(width: 6),
        Text(label, style: ft.legendLabelStyle),
      ],
    );
  }
}

class _WeekInspectionCard extends StatelessWidget {
  final WeeklyForecastBucket week;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final VoidCallback onDismiss;

  const _WeekInspectionCard({
    required this.week,
    required this.spec,
    required this.ft,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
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
                child: Text(
                  week.label,
                  style: ft.summaryMonthStyle,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              _InspectMetric(
                label: 'Week End',
                value: CashFlowForecastTheme.formatMoney(
                  week.endingCashMinor,
                  spec,
                ),
                valueColor: week.endingCashMinor < 0
                    ? ft.negativeTextColor
                    : ft.positiveTextColor,
              ),
              _InspectMetric(
                label:
                    'Mid-Week Low (${week.lowestIntradayIsoDate.substring(5)})',
                value: CashFlowForecastTheme.formatMoney(
                  week.lowestIntradayBalanceMinor,
                  spec,
                ),
                valueColor: week.lowestIntradayBalanceMinor < 0
                    ? ft.negativeTextColor
                    : null,
              ),
              _InspectMetric(
                label: 'Weekly-Safe End',
                value: CashFlowForecastTheme.formatMoney(
                  week.weeklySafeEndingCashMinor,
                  spec,
                ),
                valueColor: ft.positiveTextColor,
              ),
              _InspectMetric(
                label: 'Money In',
                value: CashFlowForecastTheme.formatCompact(
                  week.totalInflowsMinor,
                  spec,
                ),
                valueColor: ft.inflowsColor,
              ),
              _InspectMetric(
                label: 'Bills & Loans',
                value: CashFlowForecastTheme.formatCompact(
                  week.fixedOutflowsMinor,
                  spec,
                ),
              ),
              if (week.weekSafeDailyCapMinor != null)
                _InspectMetric(
                  label: 'Safe Cap Thru Wk',
                  value:
                      '${CashFlowForecastTheme.formatMoney(week.weekSafeDailyCapMinor!, spec)}/day',
                  valueColor: (week.deltaDailyVsMonthlySafeMinor ?? 0) < 0
                      ? ft.breakEvenColor
                      : ft.positiveTextColor,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayInspectionCard extends StatelessWidget {
  final DailyForecastPoint day;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final VoidCallback onDismiss;

  const _DayInspectionCard({
    required this.day,
    required this.spec,
    required this.ft,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final wd = _shortWeekdays[day.weekday - 1];
    return Container(
      padding: const EdgeInsets.all(12),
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
                child: Text(
                  '$wd, ${_formatShortMonthDay(day.date)}, ${day.date.year}',
                  style: ft.summaryMonthStyle,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              _InspectMetric(
                label: 'End Balance',
                value: CashFlowForecastTheme.formatMoney(
                  day.endingCashMinor,
                  spec,
                ),
                valueColor: day.isNegative
                    ? ft.negativeTextColor
                    : ft.positiveTextColor,
              ),
              _InspectMetric(
                label: 'Daily-Safe Bal',
                value: CashFlowForecastTheme.formatMoney(
                  day.dailySafeEndingCashMinor,
                  spec,
                ),
                valueColor: ft.positiveTextColor,
              ),
              _InspectMetric(
                label: 'Monthly-Safe Bal',
                value: CashFlowForecastTheme.formatMoney(
                  day.monthlySafeEndingCashMinor,
                  spec,
                ),
                valueColor: day.isMonthlySafeNegative
                    ? ft.negativeTextColor
                    : ft.breakEvenColor,
              ),
              _InspectMetric(
                label: 'Planned Spend',
                value: CashFlowForecastTheme.formatMoney(
                  day.plannedVariableSpendMinor,
                  spec,
                ),
              ),
              _InspectMetric(
                label: 'Safe Spend',
                value: CashFlowForecastTheme.formatMoney(
                  day.dailySafeVariableSpendMinor,
                  spec,
                ),
              ),
              if (day.totalInflowsMinor > 0)
                _InspectMetric(
                  label: 'Inflows',
                  value:
                      '+${CashFlowForecastTheme.formatMoney(day.totalInflowsMinor, spec)}',
                  valueColor: ft.inflowsColor,
                ),
              if (day.fixedOutflowsMinor > 0)
                _InspectMetric(
                  label: 'Bills & Loans',
                  value:
                      '-${CashFlowForecastTheme.formatMoney(day.fixedOutflowsMinor, spec)}',
                  valueColor: ft.negativeTextColor,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InspectMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _InspectMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final ft = CashFlowForecastTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: ft.summaryMetricLabelStyle),
        const SizedBox(height: 1),
        Text(
          value,
          style: ft.summaryMetricValueStyle.copyWith(color: valueColor),
        ),
      ],
    );
  }
}

bool _isTouchActive(FlTouchEvent event) =>
    event is FlTapDownEvent ||
    event is FlTapUpEvent ||
    event is FlPointerHoverEvent ||
    event is FlPanUpdateEvent ||
    event is FlLongPressStart ||
    event is FlLongPressMoveUpdate;

String _formatShortMonthDay(DateTime d) =>
    '${_shortMonths[d.month - 1]} ${d.day}';

class _GranularAxisScale {
  final double minY;
  final double maxY;
  final double interval;

  const _GranularAxisScale({
    required this.minY,
    required this.maxY,
    required this.interval,
  });

  static _GranularAxisScale compute({
    required double rawMin,
    required double rawMax,
    int targetTicks = 4,
  }) {
    final minVal = math.min(0.0, rawMin);
    var maxVal = math.max(0.0, rawMax);
    if (maxVal - minVal < 1.0) maxVal = minVal + 1000.0;

    final span = maxVal - minVal;
    final paddedMax = maxVal > 0 ? maxVal + span * 0.08 : 0.0;
    final paddedMin = minVal < 0 ? minVal - span * 0.08 : 0.0;

    final interval = _niceStep((paddedMax - paddedMin) / targetTicks);
    final roundedMax = (paddedMax / interval).ceil() * interval;
    final roundedMin = (paddedMin / interval).floor() * interval;
    if (roundedMax <= roundedMin) {
      return _GranularAxisScale(
        minY: roundedMin,
        maxY: roundedMin + interval,
        interval: interval,
      );
    }
    return _GranularAxisScale(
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
