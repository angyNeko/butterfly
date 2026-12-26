// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

const List<String> _reportShortMonths = [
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

const List<String> _reportShortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

String _fmtReportMoney(int minor, CurrencySpec spec, {bool showSign = false}) =>
    Money(minor, spec.code).format(spec, showSign: showSign);

String _fmtReportCompact(int minor, CurrencySpec spec) {
  final value = minor / spec.minorUnitFactor;
  final absVal = value.abs();
  final sign = value < 0 ? '-' : '';
  if (absVal >= 1000000) {
    return '$sign${spec.symbol}${(absVal / 1000000).toStringAsFixed(1)}M';
  }
  if (absVal >= 1000) {
    return '$sign${spec.symbol}${(absVal / 1000).toStringAsFixed(1)}k';
  }
  return '$sign${spec.symbol}${absVal.round()}';
}

// ===========================================================================
// 1. ForecastDailyBarChart (7-Day Actual + Projected Stacked Bar Chart)
// ===========================================================================

/// Interactive 7-day spending bar chart combining solid **Actual** spend bars
/// with stacked **Dues** (amber) and **Avg Spend / Daily Limit** (indigo)
/// projected segments for remaining/future days, plus a dashed daily-limit
/// reference line and tap-to-inspect component breakdown.
class ForecastDailyBarChart extends StatefulWidget {
  final List<ReportDayPoint> days;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int dailyLimitMinor;
  final int averageMinor;
  final String projectionLabel;
  final double height;

  const ForecastDailyBarChart({
    super.key,
    required this.days,
    required this.spendMode,
    required this.currency,
    this.dailyLimitMinor = 0,
    this.averageMinor = 0,
    this.projectionLabel = 'Avg Spend',
    this.height = 148,
  });

  @override
  State<ForecastDailyBarChart> createState() => _ForecastDailyBarChartState();
}

class _ForecastDailyBarChartState extends State<ForecastDailyBarChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant ForecastDailyBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.days.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (widget.days.isEmpty) return const SizedBox.shrink();

    var maxVal = 0;
    var hasProjectedDues = false;
    var hasProjectedAvg = false;
    for (final d in widget.days) {
      final total = d.totalCombinedSpendFor(widget.spendMode);
      if (total > maxVal) maxVal = total;
      if (widget.spendMode == ReportSpendMode.actual &&
          d.projectedBillsMinor > 0) {
        hasProjectedDues = true;
      }
      if (d.projectedDiscretionaryMinor > 0) {
        hasProjectedAvg = true;
      }
    }
    if (widget.dailyLimitMinor > maxVal) maxVal = widget.dailyLimitMinor;
    if (widget.averageMinor > maxVal) maxVal = widget.averageMinor;

    final selected = _selectedIndex != null
        ? widget.days[_selectedIndex!]
        : widget.days.where((d) => d.isToday).firstOrNull;

    final actualColor = theme.colorScheme.primary;
    final overLimitColor =
        isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final duesColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final projectedColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF6366F1);
    final limitLineColor =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Legend + inspected day pill
        Wrap(
          spacing: 12,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ChartLegendChip(color: actualColor, label: 'Actual'),
                if (hasProjectedDues ||
                    widget.spendMode == ReportSpendMode.actual)
                  _ChartLegendChip(
                    color: duesColor,
                    label: 'Dues',
                    outlined: true,
                    fillAlpha: 0.42,
                  ),
                if (hasProjectedAvg ||
                    widget.days.any((d) => d.isFuture))
                  _ChartLegendChip(
                    color: projectedColor,
                    label: widget.projectionLabel,
                    outlined: true,
                  ),
                if (widget.dailyLimitMinor > 0)
                  _ChartLegendChip(
                    color: limitLineColor,
                    label:
                        'Limit ${_fmtReportCompact(widget.dailyLimitMinor, widget.currency)}',
                    dashed: true,
                  ),
              ],
            ),
            if (selected != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.65 : 0.8),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _buildCalloutText(selected),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const topValueH = 18.0;
              const bottomLabelH = 26.0;
              final barAreaH =
                  math.max(36.0, constraints.maxHeight - topValueH - bottomLabelH);
              final limitRatio = (maxVal > 0 && widget.dailyLimitMinor > 0)
                  ? (widget.dailyLimitMinor / maxVal).clamp(0.0, 1.0)
                  : null;

              return Stack(
                children: [
                  if (limitRatio != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: topValueH + barAreaH * (1 - limitRatio),
                      child: IgnorePointer(
                        child: CustomPaint(
                          size: Size(constraints.maxWidth, 1.5),
                          painter: _HorizontalDashedPainter(
                            color: limitLineColor.withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < widget.days.length; i++)
                        Expanded(
                          child: _ForecastBarColumn(
                            day: widget.days[i],
                            spendMode: widget.spendMode,
                            currency: widget.currency,
                            maxVal: maxVal,
                            barAreaH: barAreaH,
                            dailyLimitMinor: widget.dailyLimitMinor,
                            isSelected: _selectedIndex == i,
                            actualColor: actualColor,
                            overLimitColor: overLimitColor,
                            duesColor: duesColor,
                            projectedColor: projectedColor,
                            onTap: () => setState(() {
                              _selectedIndex = _selectedIndex == i ? null : i;
                            }),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  String _buildCalloutText(ReportDayPoint d) {
    final dayName = _reportShortWeekdays[d.date.weekday - 1];
    final dateTag = '$dayName ${d.date.day}';
    final actual = d.actualSpendFor(widget.spendMode);
    final dues = widget.spendMode == ReportSpendMode.actual
        ? d.projectedBillsMinor
        : 0;
    final avg = d.projectedDiscretionaryMinor;
    final parts = <String>[];
    if (actual > 0 || (dues == 0 && avg == 0)) {
      parts.add('Actual ${_fmtReportMoney(actual, widget.currency)}');
    }
    if (dues > 0) {
      parts.add('Dues ${_fmtReportCompact(dues, widget.currency)}');
    }
    if (avg > 0) {
      parts.add(
        '${widget.projectionLabel} ${_fmtReportCompact(avg, widget.currency)}',
      );
    }
    return '$dateTag · ${parts.join(' + ')}';
  }
}

class _ForecastBarColumn extends StatelessWidget {
  final ReportDayPoint day;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int maxVal;
  final double barAreaH;
  final int dailyLimitMinor;
  final bool isSelected;
  final Color actualColor;
  final Color overLimitColor;
  final Color duesColor;
  final Color projectedColor;
  final VoidCallback onTap;

  const _ForecastBarColumn({
    required this.day,
    required this.spendMode,
    required this.currency,
    required this.maxVal,
    required this.barAreaH,
    required this.dailyLimitMinor,
    required this.isSelected,
    required this.actualColor,
    required this.overLimitColor,
    required this.duesColor,
    required this.projectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actual = day.actualSpendFor(spendMode);
    final dues = spendMode == ReportSpendMode.actual
        ? day.projectedBillsMinor
        : 0;
    final avg = day.projectedDiscretionaryMinor;
    final combined = actual + dues + avg;

    // Stacked bottom -> top: [actual, dues, avg]
    final heights = _stackedSegmentHeights(
      [actual, dues, avg],
      maxVal,
      barAreaH,
      minSegmentH: 4.0,
    );
    final actualH = heights[0];
    final duesH = heights[1];
    final avgH = heights[2];

    final isOverLimit = dailyLimitMinor > 0 &&
        day.actualDiscretionaryMinor > dailyLimitMinor;
    final barColor = isOverLimit ? overLimitColor : actualColor;

    final weekdayLabel = _reportShortWeekdays[day.date.weekday - 1];
    final barW = isSelected ? 24.0 : 20.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              height: 18,
              child: combined > 0
                  ? Center(
                      child: Text(
                        _fmtReportCompact(combined, currency),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
                          fontWeight:
                              (day.isToday || isSelected)
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                          color: day.isFuture
                              ? (dues > 0 ? duesColor : projectedColor)
                              : (isOverLimit
                                  ? overLimitColor
                                  : theme.colorScheme.onSurfaceVariant),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    )
                  : null,
            ),
            SizedBox(
              height: barAreaH,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (avgH > 0)
                      Container(
                        width: barW,
                        height: avgH,
                        decoration: BoxDecoration(
                          color: projectedColor.withValues(
                            alpha: isSelected ? 0.34 : 0.18,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: const Radius.circular(6),
                            bottom: (duesH > 0 || actualH > 0)
                                ? Radius.zero
                                : const Radius.circular(6),
                          ),
                          border: Border.all(
                            color: projectedColor.withValues(alpha: 0.72),
                            width: 1.1,
                          ),
                        ),
                      ),
                    if (duesH > 0)
                      Container(
                        width: barW,
                        height: duesH,
                        decoration: BoxDecoration(
                          color: duesColor.withValues(
                            alpha: isSelected ? 0.56 : 0.38,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: avgH > 0
                                ? Radius.zero
                                : const Radius.circular(6),
                            bottom: actualH > 0
                                ? Radius.zero
                                : const Radius.circular(6),
                          ),
                          border: Border.all(
                            color: duesColor.withValues(alpha: 0.88),
                            width: 1.1,
                          ),
                        ),
                      ),
                    if (actualH > 0)
                      Container(
                        width: barW,
                        height: actualH,
                        decoration: BoxDecoration(
                          color: barColor.withValues(
                            alpha: (day.isToday || isSelected) ? 1.0 : 0.80,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: (avgH > 0 || duesH > 0)
                                ? Radius.zero
                                : const Radius.circular(6),
                            bottom: const Radius.circular(6),
                          ),
                        ),
                      ),
                    if (actualH == 0 && duesH == 0 && avgH == 0)
                      Container(
                        width: 18,
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
              decoration: day.isToday || isSelected
                  ? BoxDecoration(
                      color: (day.isFuture ? projectedColor : actualColor)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    )
                  : null,
              child: Text(
                weekdayLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  fontWeight: (day.isToday || isSelected)
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: day.isToday
                      ? actualColor
                      : (day.isFuture
                          ? projectedColor
                          : theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// 2. CumulativePaceLineChart (Actual + Projected Burn-Up vs. Budget Pace)
// ===========================================================================

/// Dual-trajectory cumulative spending line chart:
/// - **Solid blue curve**: cumulative actual spend up to today/period end
/// - **Dashed indigo curve**: projected daily average trajectory
/// - **Amber shaded band + curve**: scheduled monthly dues stacked on top of
///   the daily average projection
/// - **Dashed teal reference line**: linear daily budget pace (`dailyLimitMinor × day`)
class CumulativePaceLineChart extends StatefulWidget {
  final List<ReportDayPoint> days;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int dailyLimitMinor;
  final String projectionLabel;
  final double height;

  const CumulativePaceLineChart({
    super.key,
    required this.days,
    required this.spendMode,
    required this.currency,
    required this.dailyLimitMinor,
    this.projectionLabel = 'Avg Spend',
    this.height = 152,
  });

  @override
  State<CumulativePaceLineChart> createState() =>
      _CumulativePaceLineChartState();
}

class _CumulativePaceLineChartState extends State<CumulativePaceLineChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant CumulativePaceLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.days.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final n = widget.days.length;
    if (n == 0) return const SizedBox.shrink();

    final actualCum = <int?>[];
    final actualOnlyCum = <int>[];
    final avgOnlyCum = <int>[];
    final duesOnlyCum = <int>[];
    final avgStackedCum = <int>[];
    final forecastCum = <int>[];
    final paceCum = <int>[];
    var runningActual = 0;
    var runningProjAvg = 0;
    var runningProjDues = 0;
    var lastActualIdx = -1;

    for (var i = 0; i < n; i++) {
      final d = widget.days[i];
      final a = d.actualSpendFor(widget.spendMode);
      final pAvg = d.projectedDiscretionaryMinor;
      final pDues = widget.spendMode == ReportSpendMode.actual
          ? d.projectedBillsMinor
          : 0;
      if (!d.isFuture) {
        runningActual += a;
        actualCum.add(runningActual);
        lastActualIdx = i;
      } else {
        actualCum.add(null);
      }
      runningProjAvg += pAvg;
      runningProjDues += pDues;
      actualOnlyCum.add(runningActual);
      avgOnlyCum.add(runningProjAvg);
      duesOnlyCum.add(runningProjDues);
      avgStackedCum.add(runningActual + runningProjAvg);
      forecastCum.add(runningActual + runningProjAvg + runningProjDues);
      paceCum.add(widget.dailyLimitMinor * (i + 1));
    }

    final hasProjectedDues = runningProjDues > 0;
    final hasProjectedAvg = runningProjAvg > 0;

    var maxY = 0;
    for (var i = 0; i < n; i++) {
      if (forecastCum[i] > maxY) maxY = forecastCum[i];
      if (paceCum[i] > maxY) maxY = paceCum[i];
    }
    if (maxY <= 0) maxY = 1;

    final activeIdx =
        _selectedIndex ?? (lastActualIdx >= 0 ? lastActualIdx : n - 1);
    final activeDay = widget.days[activeIdx];
    final activeVal = activeDay.isFuture
        ? forecastCum[activeIdx]
        : (actualCum[activeIdx] ?? forecastCum[activeIdx]);
    final activePace = paceCum[activeIdx];
    final activeActual = actualOnlyCum[activeIdx];
    final activeDues = duesOnlyCum[activeIdx];
    final activeAvg = avgOnlyCum[activeIdx];

    final actualColor = theme.colorScheme.primary;
    final duesColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final forecastColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF6366F1);
    final paceColor =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ChartLegendChip(color: actualColor, label: 'Actual'),
                if (hasProjectedDues)
                  _ChartLegendChip(
                    color: duesColor,
                    label: 'Dues',
                    outlined: true,
                    fillAlpha: 0.42,
                  ),
                if (hasProjectedAvg || !hasProjectedDues)
                  _ChartLegendChip(
                    color: forecastColor,
                    label: widget.projectionLabel,
                    dashed: true,
                  ),
                if (widget.dailyLimitMinor > 0)
                  _ChartLegendChip(
                    color: paceColor,
                    label: 'Budget Pace',
                    dashed: true,
                  ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: isDark ? 0.65 : 0.8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${_reportShortMonths[activeDay.date.month - 1]} ${activeDay.date.day}: '
                '${activeDay.isFuture ? 'Est. ' : ''}${_fmtReportMoney(activeVal, widget.currency)}'
                '${widget.dailyLimitMinor > 0 ? ' / ${_fmtReportCompact(activePace, widget.currency)}' : ''}',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        if (activeDues > 0 || activeAvg > 0) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              if (activeActual > 0)
                _ComponentInlinePill(
                  color: actualColor,
                  label: 'Actual',
                  value: _fmtReportCompact(activeActual, widget.currency),
                ),
              if (activeDues > 0)
                _ComponentInlinePill(
                  color: duesColor,
                  label: 'Dues',
                  value: _fmtReportCompact(activeDues, widget.currency),
                ),
              if (activeAvg > 0)
                _ComponentInlinePill(
                  color: forecastColor,
                  label: widget.projectionLabel,
                  value: _fmtReportCompact(activeAvg, widget.currency),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              void selectAtDx(double dx) {
                if (n <= 1) return;
                const padL = 8.0;
                const padR = 8.0;
                final usableW =
                    math.max(1.0, constraints.maxWidth - padL - padR);
                final frac = ((dx - padL) / usableW).clamp(0.0, 1.0);
                final idx = (frac * (n - 1)).round().clamp(0, n - 1);
                if (_selectedIndex != idx) {
                  setState(() => _selectedIndex = idx);
                }
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => selectAtDx(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => selectAtDx(d.localPosition.dx),
                child: CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: _CumulativePacePainter(
                    actualCum: actualCum,
                    avgStackedCum: avgStackedCum,
                    forecastCum: forecastCum,
                    paceCum: paceCum,
                    maxY: maxY,
                    lastActualIdx: lastActualIdx,
                    selectedIdx: activeIdx,
                    showPace: widget.dailyLimitMinor > 0,
                    hasProjectedDues: hasProjectedDues,
                    actualColor: actualColor,
                    duesColor: duesColor,
                    forecastColor: forecastColor,
                    paceColor: paceColor,
                    gridColor: theme.colorScheme.outlineVariant
                        .withValues(alpha: isDark ? 0.24 : 0.36),
                    labelColor: theme.colorScheme.onSurfaceVariant,
                    startLabel:
                        '${_reportShortMonths[widget.days.first.date.month - 1]} ${widget.days.first.date.day}',
                    endLabel:
                        '${_reportShortMonths[widget.days.last.date.month - 1]} ${widget.days.last.date.day}',
                    maxLabel: _fmtReportCompact(maxY, widget.currency),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CumulativePacePainter extends CustomPainter {
  final List<int?> actualCum;
  final List<int> avgStackedCum;
  final List<int> forecastCum;
  final List<int> paceCum;
  final int maxY;
  final int lastActualIdx;
  final int selectedIdx;
  final bool showPace;
  final bool hasProjectedDues;
  final Color actualColor;
  final Color duesColor;
  final Color forecastColor;
  final Color paceColor;
  final Color gridColor;
  final Color labelColor;
  final String startLabel;
  final String endLabel;
  final String maxLabel;

  _CumulativePacePainter({
    required this.actualCum,
    required this.avgStackedCum,
    required this.forecastCum,
    required this.paceCum,
    required this.maxY,
    required this.lastActualIdx,
    required this.selectedIdx,
    required this.showPace,
    required this.hasProjectedDues,
    required this.actualColor,
    required this.duesColor,
    required this.forecastColor,
    required this.paceColor,
    required this.gridColor,
    required this.labelColor,
    required this.startLabel,
    required this.endLabel,
    required this.maxLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = forecastCum.length;
    if (n == 0) return;

    const padL = 8.0;
    const padR = 8.0;
    const padT = 14.0;
    const padB = 22.0;
    final chartW = math.max(1.0, size.width - padL - padR);
    final chartH = math.max(1.0, size.height - padT - padB);

    double xFor(int i) =>
        n == 1 ? padL + chartW / 2 : padL + (i / (n - 1)) * chartW;
    double yFor(int v) => padT + chartH * (1 - (v / maxY).clamp(0.0, 1.0));

    // Subtle horizontal grid lines
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final frac in const [0.0, 0.5, 1.0]) {
      final y = padT + chartH * frac;
      canvas.drawLine(Offset(padL, y), Offset(size.width - padR, y), gridPaint);
    }

    // 1. Linear budget pace dashed line
    if (showPace && paceCum.isNotEmpty) {
      final pacePath = Path()
        ..moveTo(xFor(0), yFor(paceCum.first))
        ..lineTo(xFor(n - 1), yFor(paceCum.last));
      _drawDashedPath(
        canvas,
        pacePath,
        Paint()
          ..color = paceColor.withValues(alpha: 0.72)
          ..strokeWidth = 1.6
          ..style = PaintingStyle.stroke,
        dashLength: 5,
        gapLength: 4,
      );
    }

    // 2. Projected components:
    //    - Lower indigo curve/fill: Actual + Avg Spend (smooth daily pace)
    //    - Upper amber band/curve: + Monthly Dues stacked on top (step-ups on due dates)
    final forecastStartIdx = lastActualIdx >= 0 ? lastActualIdx : 0;
    if (forecastStartIdx < n - 1 || lastActualIdx < 0) {
      final avgStartY = lastActualIdx >= 0
          ? (actualCum[lastActualIdx] ?? avgStackedCum[lastActualIdx])
          : avgStackedCum[0];

      final avgPath = Path()..moveTo(xFor(forecastStartIdx), yFor(avgStartY));
      for (var i = forecastStartIdx + 1; i < n; i++) {
        avgPath.lineTo(xFor(i), yFor(avgStackedCum[i]));
      }
      if (lastActualIdx < 0 && n == 1) {
        avgPath.lineTo(xFor(0) + 1, yFor(avgStackedCum[0]));
      }

      // Soft indigo fill under Avg Spend curve
      final avgFillPath = Path.from(avgPath)
        ..lineTo(xFor(n - 1), padT + chartH)
        ..lineTo(xFor(forecastStartIdx), padT + chartH)
        ..close();
      canvas.drawPath(
        avgFillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              forecastColor.withValues(alpha: 0.16),
              forecastColor.withValues(alpha: 0.01),
            ],
          ).createShader(Rect.fromLTWH(padL, padT, chartW, chartH)),
      );

      // Amber band between avgStackedCum and forecastCum showing Monthly Dues
      if (hasProjectedDues) {
        final totalStartY = lastActualIdx >= 0
            ? (actualCum[lastActualIdx] ?? forecastCum[lastActualIdx])
            : forecastCum[0];
        final totalPath = Path()
          ..moveTo(xFor(forecastStartIdx), yFor(totalStartY));
        for (var i = forecastStartIdx + 1; i < n; i++) {
          totalPath.lineTo(xFor(i), yFor(forecastCum[i]));
        }

        final duesBandPath = Path()
          ..moveTo(xFor(forecastStartIdx), yFor(totalStartY));
        for (var i = forecastStartIdx + 1; i < n; i++) {
          duesBandPath.lineTo(xFor(i), yFor(forecastCum[i]));
        }
        for (var i = n - 1; i >= forecastStartIdx; i--) {
          final lowerY = i == forecastStartIdx ? avgStartY : avgStackedCum[i];
          duesBandPath.lineTo(xFor(i), yFor(lowerY));
        }
        duesBandPath.close();

        canvas.drawPath(
          duesBandPath,
          Paint()..color = duesColor.withValues(alpha: 0.22),
        );

        _drawDashedPath(
          canvas,
          totalPath,
          Paint()
            ..color = duesColor
            ..strokeWidth = 2.2
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round,
          dashLength: 6,
          gapLength: 3,
        );
      }

      _drawDashedPath(
        canvas,
        avgPath,
        Paint()
          ..color = forecastColor
          ..strokeWidth = 2.1
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
        dashLength: 6,
        gapLength: 4,
      );
    }

    // 3. Solid actual cumulative curve + area fill
    if (lastActualIdx >= 0) {
      final actualPath = Path()..moveTo(xFor(0), yFor(actualCum[0] ?? 0));
      for (var i = 1; i <= lastActualIdx; i++) {
        actualPath.lineTo(xFor(i), yFor(actualCum[i] ?? 0));
      }
      final fillPath = Path.from(actualPath)
        ..lineTo(xFor(lastActualIdx), padT + chartH)
        ..lineTo(xFor(0), padT + chartH)
        ..close();
      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              actualColor.withValues(alpha: 0.24),
              actualColor.withValues(alpha: 0.02),
            ],
          ).createShader(Rect.fromLTWH(padL, padT, chartW, chartH)),
      );
      canvas.drawPath(
        actualPath,
        Paint()
          ..color = actualColor
          ..strokeWidth = 2.6
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 4. Selected day scrubber indicator
    final selX = xFor(selectedIdx);
    final isSelFuture = actualCum[selectedIdx] == null;
    final selVal = isSelFuture
        ? forecastCum[selectedIdx]
        : (actualCum[selectedIdx] ?? 0);
    final selY = yFor(selVal);
    final dotColor = isSelFuture
        ? (hasProjectedDues ? duesColor : forecastColor)
        : actualColor;

    canvas.drawLine(
      Offset(selX, padT),
      Offset(selX, padT + chartH),
      Paint()
        ..color = dotColor.withValues(alpha: 0.35)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      Offset(selX, selY),
      5.5,
      Paint()..color = dotColor.withValues(alpha: 0.24),
    );
    canvas.drawCircle(
      Offset(selX, selY),
      3.5,
      Paint()..color = dotColor,
    );

    // Axis labels
    _paintText(
      canvas,
      maxLabel,
      Offset(padL + 2, 0),
      labelColor,
      9.5,
    );
    _paintText(
      canvas,
      startLabel,
      Offset(padL, size.height - 14),
      labelColor,
      10,
    );
    final endPainter = TextPainter(
      text: TextSpan(
        text: endLabel,
        style: TextStyle(
          color: labelColor,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    endPainter.paint(
      canvas,
      Offset(size.width - padR - endPainter.width, size.height - 14),
    );
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset offset,
    Color color,
    double fontSize,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    required double dashLength,
    required double gapLength,
  }) {
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist = next + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CumulativePacePainter oldDelegate) =>
      !listEquals(oldDelegate.actualCum, actualCum) ||
      !listEquals(oldDelegate.avgStackedCum, avgStackedCum) ||
      !listEquals(oldDelegate.forecastCum, forecastCum) ||
      !listEquals(oldDelegate.paceCum, paceCum) ||
      oldDelegate.selectedIdx != selectedIdx ||
      oldDelegate.lastActualIdx != lastActualIdx ||
      oldDelegate.maxY != maxY ||
      oldDelegate.showPace != showPace ||
      oldDelegate.hasProjectedDues != hasProjectedDues ||
      oldDelegate.actualColor != actualColor ||
      oldDelegate.duesColor != duesColor ||
      oldDelegate.forecastColor != forecastColor ||
      oldDelegate.paceColor != paceColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.labelColor != labelColor ||
      oldDelegate.startLabel != startLabel ||
      oldDelegate.endLabel != endLabel ||
      oldDelegate.maxLabel != maxLabel;
}

// ===========================================================================
// 3. MultiMonthCashflowChart (3M / 6M / 9M / 12M Actual + Projected Cashflow)
// ===========================================================================

/// Interactive multi-month Spending vs. Income grouped bar chart designed for
/// `3M`, `6M`, `9M`, and `12M` windows, stacking each month's spend bar into
/// its visible components:
/// - **Actual** (solid primary) — recorded spending so far
/// - **Monthly Dues** (amber) — upcoming scheduled bills & loans
/// - **Avg Spend / Daily Limit** (indigo) — projected daily spend
class MultiMonthCashflowChart extends StatefulWidget {
  final List<MonthlyBucketPoint> months;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int focusedYear;
  final int focusedMonth;
  final void Function(int year, int month)? onSelectMonth;
  final String projectionLabel;
  final double height;

  const MultiMonthCashflowChart({
    super.key,
    required this.months,
    required this.spendMode,
    required this.currency,
    required this.focusedYear,
    required this.focusedMonth,
    this.onSelectMonth,
    this.projectionLabel = 'Avg Spend',
    this.height = 176,
  });

  @override
  State<MultiMonthCashflowChart> createState() =>
      _MultiMonthCashflowChartState();
}

class _MultiMonthCashflowChartState extends State<MultiMonthCashflowChart> {
  final ScrollController _scrollController = ScrollController();
  double _lastColWidth = 50.0;
  double _lastViewportWidth = 0.0;

  @override
  void initState() {
    super.initState();
    _scheduleScrollToFocused(animate: false, force: true);
  }

  @override
  void didUpdateWidget(covariant MultiMonthCashflowChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final windowChanged = oldWidget.months.length != widget.months.length ||
        (oldWidget.months.isNotEmpty &&
            widget.months.isNotEmpty &&
            (oldWidget.months.first.year != widget.months.first.year ||
                oldWidget.months.first.month != widget.months.first.month ||
                oldWidget.months.last.year != widget.months.last.year ||
                oldWidget.months.last.month != widget.months.last.month));
    final focusChanged = oldWidget.focusedYear != widget.focusedYear ||
        oldWidget.focusedMonth != widget.focusedMonth;
    if (windowChanged) {
      _scheduleScrollToFocused(animate: false, force: true);
    } else if (focusChanged) {
      _scheduleScrollToFocused(animate: true, force: false);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleScrollToFocused({
    required bool animate,
    required bool force,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients || widget.months.isEmpty) {
        return;
      }
      final idx = widget.months.indexWhere(
        (m) => m.year == widget.focusedYear && m.month == widget.focusedMonth,
      );
      final targetIdx = idx >= 0 ? idx : widget.months.length - 1;
      final viewportW = _lastViewportWidth > 0
          ? _lastViewportWidth
          : _scrollController.position.viewportDimension;
      final itemLeft = targetIdx * _lastColWidth;
      final itemRight = itemLeft + _lastColWidth;
      final currentOffset = _scrollController.offset;

      if (!force &&
          itemLeft >= currentOffset &&
          itemRight <= currentOffset + viewportW) {
        return;
      }

      final desired = (itemLeft + (_lastColWidth / 2) - (viewportW / 2))
          .clamp(0.0, _scrollController.position.maxScrollExtent)
          .toDouble();
      if (animate) {
        _scrollController.animateTo(
          desired,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollController.jumpTo(desired);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (widget.months.isEmpty) return const SizedBox.shrink();

    var maxVal = 0;
    for (final m in widget.months) {
      final spend = m.combinedSpendFor(widget.spendMode);
      final inc = m.combinedIncomeMinor;
      if (spend > maxVal) maxVal = spend;
      if (inc > maxVal) maxVal = inc;
    }

    final focused = widget.months.firstWhere(
      (m) => m.year == widget.focusedYear && m.month == widget.focusedMonth,
      orElse: () => widget.months.last,
    );

    final spendColor = theme.colorScheme.primary;
    final incomeColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
    final duesColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final projSpendColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF6366F1);

    final focusedLabel =
        '${_reportShortMonths[focused.month - 1]} ${focused.year}';
    final focusedActualSpend = focused.actualSpendFor(widget.spendMode);
    final focusedProjDues = widget.spendMode == ReportSpendMode.actual
        ? focused.projectedBillsMinor
        : 0;
    final focusedProjAvg = focused.projectedDiscretionaryMinor;
    final focusedSpend = focused.combinedSpendFor(widget.spendMode);
    final focusedInc = focused.combinedIncomeMinor;
    final focusedNet = focusedInc - focused.combinedSpendMinor;
    final focusedPaidDues = widget.spendMode == ReportSpendMode.actual
        ? focused.actualBillsMinor
        : 0;
    final focusedBillsPct = (focused.billsShareFraction * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Focused month detail strip with color-coded bar components
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: isDark ? 0.55 : 0.72),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            focusedLabel,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (focused.isFutureMonth ||
                              focused.isCurrentMonth) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: projSpendColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                focused.isFutureMonth
                                    ? 'Forecast'
                                    : 'Live + Est.',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 9.5,
                                  color: projSpendColor,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Net ${_fmtReportMoney(focusedNet, widget.currency, showSign: true)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: focusedNet >= 0
                              ? incomeColor
                              : theme.colorScheme.error,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Spend ${_fmtReportMoney(focusedSpend, widget.currency)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: spendColor,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Income ${_fmtReportMoney(focusedInc, widget.currency)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: incomeColor,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (focusedSpend > 0) ...[
                const SizedBox(height: 7),
                Divider(
                  height: 1,
                  color: theme.colorScheme.outlineVariant
                      .withValues(alpha: isDark ? 0.28 : 0.4),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 10,
                  runSpacing: 5,
                  children: [
                    if (focusedActualSpend > 0)
                      _ComponentInlinePill(
                        color: spendColor,
                        label: 'Actual',
                        value: _fmtReportMoney(
                          focusedActualSpend,
                          widget.currency,
                        ),
                      ),
                    if (focusedProjDues > 0)
                      _ComponentInlinePill(
                        color: duesColor,
                        label: 'Monthly Dues',
                        value:
                            '${_fmtReportMoney(focusedProjDues, widget.currency)}'
                            '${focusedPaidDues == 0 ? ' ($focusedBillsPct%)' : ''}',
                      ),
                    if (focusedProjAvg > 0)
                      _ComponentInlinePill(
                        color: projSpendColor,
                        label: widget.projectionLabel,
                        value:
                            '${_fmtReportMoney(focusedProjAvg, widget.currency)}'
                            ' (${focused.remainingFutureDays}d)',
                      ),
                    if (focusedPaidDues > 0)
                      _ComponentInlinePill(
                        color: duesColor,
                        label: 'Paid Dues',
                        value:
                            '${_fmtReportMoney(focusedPaidDues, widget.currency)}'
                            '${focusedProjDues == 0 ? ' ($focusedBillsPct%)' : ''}',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _ChartLegendChip(color: spendColor, label: 'Actual'),
            if (widget.spendMode == ReportSpendMode.actual)
              _ChartLegendChip(
                color: duesColor,
                label: 'Monthly Dues',
                outlined: true,
                fillAlpha: 0.44,
              ),
            _ChartLegendChip(
              color: projSpendColor,
              label: widget.projectionLabel,
              outlined: true,
            ),
            _ChartLegendChip(color: incomeColor, label: 'Income'),
          ],
        ),
        const SizedBox(height: 10),

        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const minScrollColWidth = 50.0;
              final needsScroll = widget.months.length > 6 &&
                  (widget.months.length * minScrollColWidth) >
                      constraints.maxWidth;
              final colWidth = needsScroll
                  ? minScrollColWidth
                  : (constraints.maxWidth / widget.months.length);
              _lastColWidth = colWidth;
              _lastViewportWidth = constraints.maxWidth;
              const labelH = 44.0;
              const topH = 16.0;
              final barAreaH =
                  math.max(40.0, constraints.maxHeight - labelH - topH);

              final row = Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final m in widget.months)
                    SizedBox(
                      width: colWidth,
                      child: _MonthForecastColumn(
                        point: m,
                        spendMode: widget.spendMode,
                        currency: widget.currency,
                        maxVal: maxVal,
                        barAreaH: barAreaH,
                        barWidth: colWidth < 52 ? 12.0 : 14.0,
                        isFocused: m.year == widget.focusedYear &&
                            m.month == widget.focusedMonth,
                        spendColor: spendColor,
                        duesColor: duesColor,
                        projSpendColor: projSpendColor,
                        incomeColor: incomeColor,
                        onTap: () =>
                            widget.onSelectMonth?.call(m.year, m.month),
                      ),
                    ),
                ],
              );

              if (!needsScroll) return row;
              return SingleChildScrollView(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                child: row,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MonthForecastColumn extends StatelessWidget {
  final MonthlyBucketPoint point;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int maxVal;
  final double barAreaH;
  final double barWidth;
  final bool isFocused;
  final Color spendColor;
  final Color duesColor;
  final Color projSpendColor;
  final Color incomeColor;
  final VoidCallback onTap;

  const _MonthForecastColumn({
    required this.point,
    required this.spendMode,
    required this.currency,
    required this.maxVal,
    required this.barAreaH,
    this.barWidth = 14.0,
    required this.isFocused,
    required this.spendColor,
    required this.duesColor,
    required this.projSpendColor,
    required this.incomeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aSpend = point.actualSpendFor(spendMode);
    final pDues = spendMode == ReportSpendMode.actual
        ? point.projectedBillsMinor
        : 0;
    final pAvg = point.projectedDiscretionaryMinor;
    final aInc = point.actualIncomeMinor;
    final pInc = point.projectedIncomeMinor;

    // Stacked spend segments bottom -> top: [Actual, Monthly Dues, Avg Spend]
    final spendHeights = _stackedSegmentHeights(
      [aSpend, pDues, pAvg],
      maxVal,
      barAreaH,
      minSegmentH: 3.5,
    );
    final aSpendH = spendHeights[0];
    final pDuesH = spendHeights[1];
    final pAvgH = spendHeights[2];

    final incHeights = _stackedSegmentHeights(
      [aInc, pInc],
      maxVal,
      barAreaH,
      minSegmentH: 3.5,
    );
    final aIncH = incHeights[0];
    final pIncH = incHeights[1];

    final topSpend = aSpend + pDues + pAvg;
    final shortM = _reportShortMonths[point.month - 1];
    final yrShort = (point.year % 100).toString().padLeft(2, '0');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          SizedBox(
            height: 16,
            child: topSpend > 0
                ? Center(
                    child: Text(
                      _fmtReportCompact(topSpend, currency),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9,
                        fontWeight:
                            isFocused ? FontWeight.w800 : FontWeight.w600,
                        color: point.isFutureMonth
                            ? projSpendColor
                            : theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  )
                : null,
          ),
          SizedBox(
            height: barAreaH,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Spend bar stacked: Avg Spend (top) + Monthly Dues (mid) + Actual (bottom)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pAvgH > 0)
                      Container(
                        width: barWidth,
                        height: pAvgH,
                        decoration: BoxDecoration(
                          color: projSpendColor.withValues(
                            alpha: isFocused ? 0.32 : 0.18,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: const Radius.circular(4),
                            bottom: (pDuesH > 0 || aSpendH > 0)
                                ? Radius.zero
                                : const Radius.circular(4),
                          ),
                          border: Border.all(
                            color: projSpendColor.withValues(alpha: 0.72),
                            width: 1,
                          ),
                        ),
                      ),
                    if (pDuesH > 0)
                      Container(
                        width: barWidth,
                        height: pDuesH,
                        decoration: BoxDecoration(
                          color: duesColor.withValues(
                            alpha: isFocused ? 0.56 : 0.36,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: pAvgH > 0
                                ? Radius.zero
                                : const Radius.circular(4),
                            bottom: aSpendH > 0
                                ? Radius.zero
                                : const Radius.circular(4),
                          ),
                          border: Border.all(
                            color: duesColor.withValues(alpha: 0.88),
                            width: 1,
                          ),
                        ),
                      ),
                    if (aSpendH > 0)
                      Container(
                        width: barWidth,
                        height: aSpendH,
                        decoration: BoxDecoration(
                          color: spendColor.withValues(
                            alpha: isFocused ? 1.0 : 0.76,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: (pAvgH > 0 || pDuesH > 0)
                                ? Radius.zero
                                : const Radius.circular(4),
                            bottom: const Radius.circular(4),
                          ),
                        ),
                      ),
                    if (aSpendH == 0 && pDuesH == 0 && pAvgH == 0)
                      Container(
                        width: barWidth,
                        height: 3,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 3),
                // Income bar (actual + projected cap)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pIncH > 0)
                      Container(
                        width: barWidth,
                        height: pIncH,
                        decoration: BoxDecoration(
                          color: incomeColor.withValues(
                            alpha: isFocused ? 0.32 : 0.18,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: const Radius.circular(4),
                            bottom: aIncH > 0
                                ? Radius.zero
                                : const Radius.circular(4),
                          ),
                          border: Border.all(
                            color: incomeColor.withValues(alpha: 0.72),
                            width: 1,
                          ),
                        ),
                      ),
                    if (aIncH > 0)
                      Container(
                        width: barWidth,
                        height: aIncH,
                        decoration: BoxDecoration(
                          color: incomeColor.withValues(
                            alpha: isFocused ? 0.96 : 0.68,
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: pIncH > 0
                                ? Radius.zero
                                : const Radius.circular(4),
                            bottom: const Radius.circular(4),
                          ),
                        ),
                      ),
                    if (aIncH == 0 && pIncH == 0)
                      Container(
                        width: barWidth,
                        height: 3,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: isFocused
                ? BoxDecoration(
                    color: spendColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  )
                : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  shortM,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    height: 1.15,
                    fontWeight: isFocused ? FontWeight.w800 : FontWeight.w600,
                    color: isFocused
                        ? spendColor
                        : (point.isFutureMonth
                            ? projSpendColor
                            : theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                Text(
                  "'$yrShort",
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 8.5,
                    height: 1.15,
                    color: theme.colorScheme.onSurfaceVariant
                        .withValues(alpha: 0.72),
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

// ===========================================================================
// 4. MonthlySpendingHeatmap (Calendar Intensity Grid for Focused Month)
// ===========================================================================

/// Calendar grid for a single month coloring each day relative to the daily
/// spend limit, with scheduled bill/income markers on future days and
/// tap-to-inspect details.
class MonthlySpendingHeatmap extends StatefulWidget {
  final List<ReportDayPoint> days;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int dailyLimitMinor;
  final List<ProjectedScheduleItem> scheduledItems;
  final int weekStartDay;

  const MonthlySpendingHeatmap({
    super.key,
    required this.days,
    required this.spendMode,
    required this.currency,
    required this.dailyLimitMinor,
    this.scheduledItems = const [],
    this.weekStartDay = DateTime.monday,
  });

  @override
  State<MonthlySpendingHeatmap> createState() => _MonthlySpendingHeatmapState();
}

class _MonthlySpendingHeatmapState extends State<MonthlySpendingHeatmap> {
  int? _selectedDayIndex;

  @override
  void didUpdateWidget(covariant MonthlySpendingHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedDayIndex != null && _selectedDayIndex! >= widget.days.length) {
      _selectedDayIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (widget.days.isEmpty) return const SizedBox.shrink();

    final safeStart = widget.weekStartDay.clamp(DateTime.monday, DateTime.sunday);
    final firstWeekdayOffset =
        (widget.days.first.date.weekday - safeStart + 7) % 7;
    final rotatedWeekdays = List<String>.generate(
      7,
      (i) => _reportShortWeekdays[(safeStart - 1 + i) % 7],
    );
    final totalCells = firstWeekdayOffset + widget.days.length;
    final rows = (totalCells / 7).ceil();

    final selected =
        _selectedDayIndex != null ? widget.days[_selectedDayIndex!] : null;

    final lowColor = isDark ? const Color(0xFF065F46) : const Color(0xFFA7F3D0);
    final midColor = isDark ? const Color(0xFF92400E) : const Color(0xFFFDE68A);
    final highColor =
        isDark ? const Color(0xFF991B1B) : const Color(0xFFFECACA);
    final billDotColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF6366F1);
    final incDotColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF10B981);

    Color cellBgFor(ReportDayPoint d) {
      if (d.isFuture) {
        return theme.colorScheme.surfaceContainerHighest
            .withValues(alpha: isDark ? 0.28 : 0.40);
      }
      final spend = d.actualSpendFor(widget.spendMode);
      if (spend <= 0) {
        return theme.colorScheme.surfaceContainerHighest
            .withValues(alpha: isDark ? 0.45 : 0.65);
      }
      if (widget.dailyLimitMinor <= 0) return lowColor;
      final ratio = spend / widget.dailyLimitMinor;
      if (ratio <= 0.6) return lowColor;
      if (ratio <= 1.0) return midColor;
      return highColor;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Weekday header
        Row(
          children: [
            for (final wd in rotatedWeekdays)
              Expanded(
                child: Center(
                  child: Text(
                    wd.substring(0, 1),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),

        for (var r = 0; r < rows; r++) ...[
          if (r > 0) const SizedBox(height: 5),
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final cellIdx = r * 7 + c;
                      final dayIdx = cellIdx - firstWeekdayOffset;
                      if (dayIdx < 0 || dayIdx >= widget.days.length) {
                        return const SizedBox(height: 36);
                      }
                      final d = widget.days[dayIdx];
                      final isSel = _selectedDayIndex == dayIdx;
                      final hasScheduledBill = d.projectedBillsMinor > 0;
                      final hasScheduledInc = d.projectedIncomeMinor > 0;

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5),
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _selectedDayIndex = isSel ? null : dayIdx;
                          }),
                          child: Container(
                            height: 36,
                            decoration: BoxDecoration(
                              color: cellBgFor(d),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: isSel
                                    ? theme.colorScheme.primary
                                    : (d.isToday
                                        ? theme.colorScheme.primary
                                            .withValues(alpha: 0.7)
                                        : Colors.transparent),
                                width: isSel ? 1.8 : 1.2,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${d.date.day}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 11,
                                    fontWeight: d.isToday || isSel
                                        ? FontWeight.w900
                                        : FontWeight.w700,
                                    color: d.isFuture
                                        ? theme.colorScheme.onSurfaceVariant
                                            .withValues(alpha: 0.65)
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                                if (hasScheduledBill || hasScheduledInc)
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (hasScheduledBill)
                                        Container(
                                          width: 4.5,
                                          height: 4.5,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: billDotColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      if (hasScheduledInc)
                                        Container(
                                          width: 4.5,
                                          height: 4.5,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: incDotColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ],

        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            _ChartLegendChip(color: lowColor, label: 'Low'),
            _ChartLegendChip(color: midColor, label: 'Near limit'),
            _ChartLegendChip(color: highColor, label: 'Over limit'),
            _ChartLegendChip(color: billDotColor, label: 'Bill due'),
          ],
        ),

        if (selected != null) ...[
          const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final daySchedules = widget.scheduledItems
                  .where((s) => s.date == selected.isoDate)
                  .toList(growable: false);
              final hasBaselineAndSchedules = selected.isFuture &&
                  selected.projectedDiscretionaryMinor > 0 &&
                  daySchedules.isNotEmpty;
              final hasActualIncome =
                  !selected.isFuture && selected.actualIncomeMinor > 0;
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.55 : 0.72),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${_reportShortMonths[selected.date.month - 1]} ${selected.date.day} (${_reportShortWeekdays[selected.date.weekday - 1]})',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          selected.isFuture
                              ? 'Est. ${_fmtReportMoney(selected.projectedSpendFor(widget.spendMode), widget.currency)}'
                              : _fmtReportMoney(
                                  selected.actualSpendFor(widget.spendMode),
                                  widget.currency,
                                ),
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    if (hasBaselineAndSchedules ||
                        daySchedules.isNotEmpty ||
                        hasActualIncome) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Divider(height: 1),
                      ),
                      if (hasBaselineAndSchedules)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Daily baseline (est.)',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                _fmtReportMoney(
                                  selected.projectedDiscretionaryMinor,
                                  widget.currency,
                                ),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (hasActualIncome)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: incDotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Recorded income',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                '+${_fmtReportMoney(selected.actualIncomeMinor, widget.currency)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: incDotColor,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final item in daySchedules)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: item.isInflow
                                      ? incDotColor
                                      : billDotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _fmtReportMoney(
                                  item.isInflow
                                      ? item.amountMinor
                                      : -item.amountMinor,
                                  widget.currency,
                                  showSign: true,
                                ),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: item.isInflow
                                      ? incDotColor
                                      : billDotColor,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

// ===========================================================================
// 5. WeekdayPatternBarChart (Mon–Sun Average Spend Rhythm)
// ===========================================================================

/// Shows average spending by day of the week (Mon–Sun) across the selected
/// multi-month report window, highlighting the highest-spending weekday and
/// supporting tap-to-inspect details.
class WeekdayPatternBarChart extends StatefulWidget {
  final List<WeekdayAvgPoint> points;
  final CurrencySpec currency;
  final double height;

  const WeekdayPatternBarChart({
    super.key,
    required this.points,
    required this.currency,
    this.height = 124,
  });

  @override
  State<WeekdayPatternBarChart> createState() => _WeekdayPatternBarChartState();
}

class _WeekdayPatternBarChartState extends State<WeekdayPatternBarChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant WeekdayPatternBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.points.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (widget.points.isEmpty) return const SizedBox.shrink();

    var maxAvg = 0;
    var peakIdx = -1;
    for (var i = 0; i < widget.points.length; i++) {
      if (widget.points[i].averageSpendMinor > maxAvg) {
        maxAvg = widget.points[i].averageSpendMinor;
        peakIdx = i;
      }
    }

    final barColor = theme.colorScheme.primary;
    final peakColor = isDark
        ? const Color(0xFFF97316)
        : const Color(0xFFEA580C);
    final selected =
        _selectedIndex != null ? widget.points[_selectedIndex!] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const topH = 18.0;
              const bottomH = 22.0;
              final areaH =
                  math.max(32.0, constraints.maxHeight - topH - bottomH);

              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < widget.points.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() {
                            _selectedIndex = _selectedIndex == i ? null : i;
                          });
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            SizedBox(
                              height: topH,
                              child: widget.points[i].averageSpendMinor > 0
                                  ? Center(
                                      child: Text(
                                        _fmtReportCompact(
                                          widget.points[i].averageSpendMinor,
                                          widget.currency,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          fontSize: 9.5,
                                          fontWeight: (_selectedIndex == i ||
                                                  i == peakIdx)
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: _selectedIndex == i
                                              ? barColor
                                              : (i == peakIdx
                                                  ? peakColor
                                                  : theme.colorScheme
                                                      .onSurfaceVariant),
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                            SizedBox(
                              height: areaH,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  width: _selectedIndex == i ? 24 : 20,
                                  height: (maxAvg > 0 &&
                                          widget.points[i].averageSpendMinor >
                                              0)
                                      ? math.max(
                                          5.0,
                                          (widget.points[i].averageSpendMinor /
                                                  maxAvg) *
                                              areaH,
                                        )
                                      : 4.0,
                                  decoration: BoxDecoration(
                                    color:
                                        widget.points[i].averageSpendMinor == 0
                                            ? theme.colorScheme
                                                .surfaceContainerHighest
                                            : (i == peakIdx
                                                ? peakColor
                                                : barColor.withValues(
                                                    alpha: _selectedIndex == i
                                                        ? 1.0
                                                        : 0.65,
                                                  )),
                                    borderRadius: BorderRadius.circular(6),
                                    border: _selectedIndex == i
                                        ? Border.all(
                                            color: theme.colorScheme.onSurface,
                                            width: 1.5,
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _reportShortWeekdays[
                                  (widget.points[i].weekday - 1).clamp(0, 6)],
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10.5,
                                fontWeight:
                                    (_selectedIndex == i || i == peakIdx)
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                color: _selectedIndex == i
                                    ? barColor
                                    : (i == peakIdx
                                        ? peakColor
                                        : theme.colorScheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (selected != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: isDark ? 0.55 : 0.72),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${_reportShortWeekdays[(selected.weekday - 1).clamp(0, 6)]} · '
                  'Avg ${_fmtReportMoney(selected.averageSpendMinor, widget.currency)}/day',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  'Total ${_fmtReportMoney(selected.totalSpendMinor, widget.currency)} '
                  '(${selected.dayCount} ${selected.dayCount == 1 ? 'day' : 'days'})',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ===========================================================================
// Shared Small Helpers
// ===========================================================================

/// Computes proportional pixel heights for vertically stacked bar segments while
/// guaranteeing each non-zero segment stays visible (at least [minSegmentH]
/// when space allows) and the total strictly never exceeds [maxHeight].
List<double> _stackedSegmentHeights(
  List<int> values,
  int maxVal,
  double maxHeight, {
  double minSegmentH = 3.5,
}) {
  final n = values.length;
  final result = List<double>.filled(n, 0.0);
  if (maxVal <= 0 || maxHeight <= 0) return result;

  var total = 0;
  var nonZeroCount = 0;
  for (final v in values) {
    if (v > 0) {
      total += v;
      nonZeroCount++;
    }
  }
  if (total <= 0) return result;

  final totalH = math
      .max(
        minSegmentH * nonZeroCount,
        (total / maxVal).clamp(0.0, 1.0) * maxHeight,
      )
      .clamp(0.0, maxHeight)
      .toDouble();
  final effectiveMin = math.min(minSegmentH, totalH / nonZeroCount);

  for (var i = 0; i < n; i++) {
    if (values[i] > 0) {
      result[i] = math.max(effectiveMin, (values[i] / total) * totalH);
    }
  }

  final sumH = result.fold<double>(0.0, (a, b) => a + b);
  if (sumH > maxHeight && sumH > 0) {
    final scale = maxHeight / sumH;
    for (var i = 0; i < n; i++) {
      result[i] = result[i] * scale;
    }
  }
  return result;
}

class _ComponentInlinePill extends StatelessWidget {
  final Color color;
  final String label;
  final String value;

  const _ComponentInlinePill({
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          '$label ',
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            color: color,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _ChartLegendChip extends StatelessWidget {
  final Color color;
  final String label;
  final bool outlined;
  final bool dashed;
  final double fillAlpha;

  const _ChartLegendChip({
    required this.color,
    required this.label,
    this.outlined = false,
    this.dashed = false,
    this.fillAlpha = 0.22,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed)
          SizedBox(
            width: 14,
            height: 2,
            child: CustomPaint(
              painter: _HorizontalDashedPainter(color: color),
            ),
          )
        else
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: outlined ? color.withValues(alpha: fillAlpha) : color,
              borderRadius: BorderRadius.circular(3),
              border: outlined ? Border.all(color: color, width: 1.2) : null,
            ),
          ),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _HorizontalDashedPainter extends CustomPainter {
  final Color color;
  const _HorizontalDashedPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    var x = 0.0;
    const dash = 4.0;
    const gap = 3.0;
    final y = size.height / 2;
    while (x < size.width) {
      final end = math.min(x + dash, size.width);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x = end + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _HorizontalDashedPainter oldDelegate) =>
      oldDelegate.color != color;
}

// ===========================================================================
// 6. Daily30DayActivityChart (30-Day Interactive Daily Activity Bar Chart)
// ===========================================================================

/// Interactive 30-day daily spending activity bar chart with daily-limit
/// threshold coloring, tap-to-inspect callout pill (with optional jump-to-day),
/// clean 5-tick X-axis labels, and a compact summary strip.
class Daily30DayActivityChart extends StatefulWidget {
  final List<ReportDayPoint> days;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int dailyLimitMinor;
  final int averageMinor;
  final double height;
  final ValueChanged<DateTime>? onSelectDay;

  const Daily30DayActivityChart({
    super.key,
    required this.days,
    required this.spendMode,
    required this.currency,
    this.dailyLimitMinor = 0,
    this.averageMinor = 0,
    this.height = 140,
    this.onSelectDay,
  });

  @override
  State<Daily30DayActivityChart> createState() =>
      _Daily30DayActivityChartState();
}

class _Daily30DayActivityChartState extends State<Daily30DayActivityChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant Daily30DayActivityChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.days.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (widget.days.isEmpty) return const SizedBox.shrink();

    var maxVal = 0;
    var totalMinor = 0;
    var activeDays = 0;
    var peakMinor = 0;
    for (final d in widget.days) {
      final actual = d.actualSpendFor(widget.spendMode);
      final total = d.totalCombinedSpendFor(widget.spendMode);
      if (total > maxVal) maxVal = total;
      totalMinor += actual;
      if (actual > 0) activeDays++;
      if (actual > peakMinor) peakMinor = actual;
    }
    if (widget.dailyLimitMinor > maxVal) maxVal = widget.dailyLimitMinor;
    if (widget.averageMinor > maxVal) maxVal = widget.averageMinor;

    final selectedIdx = _selectedIndex ?? (widget.days.length - 1);
    final selected = widget.days[selectedIdx];
    final canOpenSelected = widget.onSelectDay != null &&
        selectedIdx != widget.days.length - 1;

    final actualColor = theme.colorScheme.primary;
    final overLimitColor =
        isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final projectedColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF6366F1);
    final limitLineColor =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);

    final dayCount = widget.days.length;
    final avgMinor = dayCount > 0 ? (totalMinor / dayCount).round() : 0;

    final tickIndices = <int>{
      0,
      if (dayCount > 8) (dayCount - 1) ~/ 4,
      if (dayCount > 4) (dayCount - 1) ~/ 2,
      if (dayCount > 8) ((dayCount - 1) * 3) ~/ 4,
      dayCount - 1,
    }.toList()
      ..sort();

    final selWeekday = _reportShortWeekdays[selected.date.weekday - 1];
    final selMonth = _reportShortMonths[selected.date.month - 1];
    final selSpend = selected.isFuture
        ? selected.totalCombinedSpendFor(widget.spendMode)
        : selected.actualSpendFor(widget.spendMode);
    final calloutText =
        '$selWeekday, $selMonth ${selected.date.day} · ${_fmtReportMoney(selSpend, widget.currency)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ChartLegendChip(color: actualColor, label: 'Actual'),
                if (widget.dailyLimitMinor > 0) ...[
                  _ChartLegendChip(color: overLimitColor, label: 'Over limit'),
                  _ChartLegendChip(
                    color: limitLineColor,
                    label:
                        'Limit ${_fmtReportCompact(widget.dailyLimitMinor, widget.currency)}',
                    dashed: true,
                  ),
                ],
              ],
            ),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: canOpenSelected
                  ? () => widget.onSelectDay!(selected.date)
                  : null,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: canOpenSelected
                      ? theme.colorScheme.primary.withValues(alpha: 0.14)
                      : theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: isDark ? 0.65 : 0.8),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      calloutText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: canOpenSelected
                            ? theme.colorScheme.primary
                            : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (canOpenSelected) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 12,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const bottomLabelH = 20.0;
              const topPad = 6.0;
              final barAreaH = math.max(
                36.0,
                constraints.maxHeight - bottomLabelH - topPad,
              );
              final limitRatio = (maxVal > 0 && widget.dailyLimitMinor > 0)
                  ? (widget.dailyLimitMinor / maxVal).clamp(0.0, 1.0)
                  : null;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: topPad + barAreaH,
                    child: Stack(
                      children: [
                        if (limitRatio != null)
                          Positioned(
                            left: 0,
                            right: 0,
                            top: topPad + barAreaH * (1 - limitRatio),
                            child: IgnorePointer(
                              child: CustomPaint(
                                size: Size(constraints.maxWidth, 1.5),
                                painter: _HorizontalDashedPainter(
                                  color: limitLineColor.withValues(alpha: 0.72),
                                ),
                              ),
                            ),
                          ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < dayCount; i++)
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => setState(() {
                                    _selectedIndex =
                                        _selectedIndex == i ? null : i;
                                  }),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 1,
                                    ),
                                    child: () {
                                      final d = widget.days[i];
                                      final actual =
                                          d.actualSpendFor(widget.spendMode);
                                      final combined = d.totalCombinedSpendFor(
                                        widget.spendMode,
                                      );
                                      final val = d.isFuture ? combined : actual;
                                      final frac = maxVal > 0
                                          ? (val / maxVal).clamp(0.0, 1.0)
                                          : 0.0;
                                      final barH = val > 0
                                          ? math.max(4.0, barAreaH * frac)
                                          : 2.0;
                                      final isOver = widget.dailyLimitMinor >
                                              0 &&
                                          actual > widget.dailyLimitMinor;
                                      final isSel = selectedIdx == i;
                                      final barColor = val <= 0
                                          ? theme.colorScheme.onSurface
                                              .withValues(
                                              alpha: isDark ? 0.14 : 0.10,
                                            )
                                          : (d.isFuture
                                              ? projectedColor.withValues(
                                                  alpha: 0.55,
                                                )
                                              : (isOver
                                                  ? overLimitColor
                                                  : actualColor));

                                      return Container(
                                        height: barAreaH,
                                        alignment: Alignment.bottomCenter,
                                        decoration: isSel
                                            ? BoxDecoration(
                                                color: theme.colorScheme.primary
                                                    .withValues(alpha: 0.10),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              )
                                            : null,
                                        child: Container(
                                          height: barH,
                                          decoration: BoxDecoration(
                                            color: barColor,
                                            borderRadius:
                                                BorderRadius.circular(3),
                                            border: isSel && val > 0
                                                ? Border.all(
                                                    color: theme
                                                        .colorScheme.onSurface
                                                        .withValues(
                                                            alpha: 0.55),
                                                    width: 1,
                                                  )
                                                : null,
                                          ),
                                        ),
                                      );
                                    }(),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: bottomLabelH - 4,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final idx in tickIndices)
                          Text(
                            '${_reportShortMonths[widget.days[idx].date.month - 1]} ${widget.days[idx].date.day}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9.5,
                              color: idx == selectedIdx
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: idx == selectedIdx
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        const Divider(height: 1),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _Daily30StatCell(
                label: '30-Day Total',
                value: _fmtReportCompact(totalMinor, widget.currency),
              ),
            ),
            Expanded(
              child: _Daily30StatCell(
                label: 'Daily Avg',
                value: _fmtReportCompact(avgMinor, widget.currency),
              ),
            ),
            Expanded(
              child: _Daily30StatCell(
                label: 'Active Days',
                value: '$activeDays/$dayCount',
              ),
            ),
            Expanded(
              child: _Daily30StatCell(
                label: 'Peak',
                value: _fmtReportCompact(peakMinor, widget.currency),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Daily30StatCell extends StatelessWidget {
  final String label;
  final String value;

  const _Daily30StatCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// 7. MultiMonthSpendLineChart (Past Actuals + Current Partial/Proj + Future)
// ===========================================================================

/// Interactive multi-month spending trend line chart:
/// - **Past months**: solid line & dots at actual spend.
/// - **Current month**: solid dot for actual spent so far, vertical dotted stem
///   up to an outlined projected month-end dot.
/// - **Future months**: dashed line & outlined dots for projected spend.
class MultiMonthSpendLineChart extends StatelessWidget {
  final List<MonthlyBucketPoint> months;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int focusedYear;
  final int focusedMonth;
  final void Function(int year, int month)? onSelectMonth;
  final int monthlyAverageMinor;
  final double height;

  const MultiMonthSpendLineChart({
    super.key,
    required this.months,
    required this.spendMode,
    required this.currency,
    required this.focusedYear,
    required this.focusedMonth,
    this.onSelectMonth,
    this.monthlyAverageMinor = 0,
    this.height = 168,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (months.isEmpty) return const SizedBox.shrink();

    var maxVal = monthlyAverageMinor;
    var hasProjected = false;
    var focusedIdx = months.length - 1;
    for (var i = 0; i < months.length; i++) {
      final m = months[i];
      if (m.year == focusedYear && m.month == focusedMonth) {
        focusedIdx = i;
      }
      final combined = m.combinedSpendFor(spendMode);
      final actual = m.actualSpendFor(spendMode);
      if (combined > maxVal) maxVal = combined;
      if (actual > maxVal) maxVal = actual;
      if (m.isCurrentMonth || m.isFutureMonth || m.hasProjection) {
        hasProjected = true;
      }
    }

    final actualColor = theme.colorScheme.primary;
    final projectedColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF6366F1);
    final avgColor =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);

    final focused = months[focusedIdx];
    final fActual = focused.actualSpendFor(spendMode);
    final fCombined = focused.combinedSpendFor(spendMode);
    final mLabel = '${_reportShortMonths[focused.month - 1]} ${focused.year}';
    final calloutText = focused.isFutureMonth
        ? '$mLabel · Est. ${_fmtReportCompact(fCombined, currency)}'
        : (focused.isCurrentMonth && fCombined > fActual
            ? '$mLabel · So far ${_fmtReportCompact(fActual, currency)} → Est. ${_fmtReportCompact(fCombined, currency)}'
            : '$mLabel · Actual ${_fmtReportCompact(fActual, currency)}');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ChartLegendChip(color: actualColor, label: 'Actual'),
                if (hasProjected)
                  _ChartLegendChip(
                    color: projectedColor,
                    label: 'Projected',
                    dashed: true,
                  ),
                if (monthlyAverageMinor > 0)
                  _ChartLegendChip(
                    color: avgColor,
                    label: 'Avg ${_fmtReportCompact(monthlyAverageMinor, currency)}',
                    dashed: true,
                  ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: isDark ? 0.65 : 0.8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                calloutText,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const leftAxisW = 46.0;
              const rightPad = 10.0;
              const topPad = 10.0;
              const bottomLabelH = 22.0;
              final plotW =
                  math.max(40.0, constraints.maxWidth - leftAxisW - rightPad);

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: onSelectMonth == null
                    ? null
                    : (details) {
                        final localX = details.localPosition.dx - leftAxisW;
                        final idx = months.length == 1
                            ? 0
                            : ((localX / plotW) * (months.length - 1))
                                .round()
                                .clamp(0, months.length - 1);
                        final picked = months[idx];
                        onSelectMonth!(picked.year, picked.month);
                      },
                child: CustomPaint(
                  size: Size(constraints.maxWidth, height),
                  painter: _MultiMonthSpendLinePainter(
                    months: months,
                    spendMode: spendMode,
                    currency: currency,
                    focusedIndex: focusedIdx,
                    maxVal: maxVal,
                    monthlyAverageMinor: monthlyAverageMinor,
                    actualColor: actualColor,
                    projectedColor: projectedColor,
                    avgColor: avgColor,
                    gridColor: theme.colorScheme.onSurface
                        .withValues(alpha: isDark ? 0.10 : 0.08),
                    labelColor: theme.colorScheme.onSurfaceVariant,
                    surfaceColor: theme.colorScheme.surface,
                    leftAxisW: leftAxisW,
                    rightPad: rightPad,
                    topPad: topPad,
                    bottomLabelH: bottomLabelH,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MultiMonthSpendLinePainter extends CustomPainter {
  final List<MonthlyBucketPoint> months;
  final ReportSpendMode spendMode;
  final CurrencySpec currency;
  final int focusedIndex;
  final int maxVal;
  final int monthlyAverageMinor;
  final Color actualColor;
  final Color projectedColor;
  final Color avgColor;
  final Color gridColor;
  final Color labelColor;
  final Color surfaceColor;
  final double leftAxisW;
  final double rightPad;
  final double topPad;
  final double bottomLabelH;

  const _MultiMonthSpendLinePainter({
    required this.months,
    required this.spendMode,
    required this.currency,
    required this.focusedIndex,
    required this.maxVal,
    required this.monthlyAverageMinor,
    required this.actualColor,
    required this.projectedColor,
    required this.avgColor,
    required this.gridColor,
    required this.labelColor,
    required this.surfaceColor,
    required this.leftAxisW,
    required this.rightPad,
    required this.topPad,
    required this.bottomLabelH,
  });

  double _xFor(int idx, double plotW) {
    if (months.length <= 1) return leftAxisW + plotW / 2;
    return leftAxisW + (idx / (months.length - 1)) * plotW;
  }

  double _yFor(int minor, double plotH) {
    if (maxVal <= 0) return topPad + plotH;
    final frac = (minor / maxVal).clamp(0.0, 1.0);
    return topPad + plotH * (1 - frac);
  }

  void _drawDashedSegment(
    Canvas canvas,
    Offset p1,
    Offset p2,
    Paint paint, {
    double dash = 5.0,
    double gap = 4.0,
  }) {
    final dx = p2.dx - p1.dx;
    final dy = p2.dy - p1.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist <= 0.1) return;
    final ux = dx / dist;
    final uy = dy / dist;
    var traveled = 0.0;
    while (traveled < dist) {
      final end = math.min(traveled + dash, dist);
      canvas.drawLine(
        Offset(p1.dx + ux * traveled, p1.dy + uy * traveled),
        Offset(p1.dx + ux * end, p1.dy + uy * end),
        paint,
      );
      traveled = end + gap;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = math.max(20.0, size.width - leftAxisW - rightPad);
    final plotH = math.max(30.0, size.height - topPad - bottomLabelH);
    final bottomY = topPad + plotH;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // Horizontal grid & Y-axis ticks (0, mid, max)
    final ticks = maxVal > 0 ? [0, (maxVal / 2).round(), maxVal] : [0];
    for (final v in ticks) {
      final y = _yFor(v, plotH);
      canvas.drawLine(Offset(leftAxisW, y), Offset(leftAxisW + plotW, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: _fmtReportCompact(v, currency),
          style: TextStyle(
            fontSize: 9.5,
            color: labelColor,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftAxisW - 6);
      tp.paint(
        canvas,
        Offset(leftAxisW - 6 - tp.width, y - tp.height / 2),
      );
    }

    // Focused column highlight band
    if (focusedIndex >= 0 && focusedIndex < months.length) {
      final fx = _xFor(focusedIndex, plotW);
      final colW = months.length > 1 ? plotW / (months.length - 1) : plotW;
      final bandW = math.min(28.0, colW * 0.72);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(fx - bandW / 2, topPad, bandW, plotH),
        const Radius.circular(8),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = actualColor.withValues(alpha: 0.08),
      );
    }

    // Monthly average dashed horizontal reference line
    if (monthlyAverageMinor > 0 && maxVal > 0) {
      final avgY = _yFor(monthlyAverageMinor, plotH);
      _drawDashedSegment(
        canvas,
        Offset(leftAxisW, avgY),
        Offset(leftAxisW + plotW, avgY),
        Paint()
          ..color = avgColor.withValues(alpha: 0.72)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
        dash: 4,
        gap: 3,
      );
    }

    // Collect actual points (past + current) and projected points (current + future)
    final actualPts = <({int idx, Offset pt})>[];
    final projPts = <({int idx, Offset pt})>[];
    int? lastPastIdx;
    int? currentIdx;

    for (var i = 0; i < months.length; i++) {
      final m = months[i];
      final x = _xFor(i, plotW);
      if (!m.isFutureMonth) {
        actualPts.add((
          idx: i,
          pt: Offset(x, _yFor(m.actualSpendFor(spendMode), plotH)),
        ));
        if (m.isCurrentMonth) {
          currentIdx = i;
        } else {
          lastPastIdx = i;
        }
      }
      if (m.isCurrentMonth || m.isFutureMonth || m.hasProjection) {
        projPts.add((
          idx: i,
          pt: Offset(x, _yFor(m.combinedSpendFor(spendMode), plotH)),
        ));
      }
    }

    // Gradient fill under actual line
    if (actualPts.length >= 2) {
      final area = Path()..moveTo(actualPts.first.pt.dx, bottomY);
      for (final p in actualPts) {
        area.lineTo(p.pt.dx, p.pt.dy);
      }
      area.lineTo(actualPts.last.pt.dx, bottomY);
      area.close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              actualColor.withValues(alpha: 0.22),
              actualColor.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromLTWH(leftAxisW, topPad, plotW, plotH)),
      );
    }

    // Solid actual line
    if (actualPts.length >= 2) {
      final line = Path()..moveTo(actualPts.first.pt.dx, actualPts.first.pt.dy);
      for (var i = 1; i < actualPts.length; i++) {
        line.lineTo(actualPts[i].pt.dx, actualPts[i].pt.dy);
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = actualColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Vertical dotted stem on current month from Actual So Far -> Est. Month-End
    if (currentIdx != null) {
      final currMonth = months[currentIdx];
      final actualVal = currMonth.actualSpendFor(spendMode);
      final combinedVal = currMonth.combinedSpendFor(spendMode);
      if (combinedVal > actualVal) {
        final cx = _xFor(currentIdx, plotW);
        _drawDashedSegment(
          canvas,
          Offset(cx, _yFor(actualVal, plotH)),
          Offset(cx, _yFor(combinedVal, plotH)),
          Paint()
            ..color = projectedColor.withValues(alpha: 0.65)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round,
          dash: 2.5,
          gap: 2.5,
        );
      }
    }

    // Dashed projection line: anchor from last past month (or current So Far) -> Est. Month-End -> Future months
    if (projPts.isNotEmpty) {
      final dashedSeries = <Offset>[];
      if (lastPastIdx != null) {
        dashedSeries.add(
          Offset(
            _xFor(lastPastIdx, plotW),
            _yFor(months[lastPastIdx].actualSpendFor(spendMode), plotH),
          ),
        );
      } else if (currentIdx != null) {
        dashedSeries.add(
          Offset(
            _xFor(currentIdx, plotW),
            _yFor(months[currentIdx].actualSpendFor(spendMode), plotH),
          ),
        );
      }
      for (final p in projPts) {
        if (dashedSeries.isEmpty || dashedSeries.last != p.pt) {
          dashedSeries.add(p.pt);
        }
      }
      final dashPaint = Paint()
        ..color = projectedColor
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < dashedSeries.length - 1; i++) {
        _drawDashedSegment(
          canvas,
          dashedSeries[i],
          dashedSeries[i + 1],
          dashPaint,
        );
      }
    }

    // Draw projected outlined dots (current Est. Month-End + future months)
    for (final p in projPts) {
      final isFocus = p.idx == focusedIndex;
      if (isFocus) {
        canvas.drawCircle(
          p.pt,
          6.5,
          Paint()..color = projectedColor.withValues(alpha: 0.22),
        );
      }
      canvas.drawCircle(p.pt, isFocus ? 4.2 : 3.4, Paint()..color = surfaceColor);
      canvas.drawCircle(
        p.pt,
        isFocus ? 4.2 : 3.4,
        Paint()
          ..color = projectedColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Draw solid actual dots (past months + current So Far)
    for (final p in actualPts) {
      final isFocus = p.idx == focusedIndex;
      if (isFocus) {
        canvas.drawCircle(
          p.pt,
          6.5,
          Paint()..color = actualColor.withValues(alpha: 0.22),
        );
      }
      canvas.drawCircle(
        p.pt,
        isFocus ? 4.2 : 3.2,
        Paint()..color = actualColor,
      );
    }

    // X-axis month labels (prevent crowding on 12M)
    final skipOdd = months.length > 9;
    for (var i = 0; i < months.length; i++) {
      final isFocus = i == focusedIndex;
      final isEdge = i == 0 || i == months.length - 1;
      if (skipOdd && !isFocus && !isEdge && i.isOdd) continue;
      final m = months[i];
      final tp = TextPainter(
        text: TextSpan(
          text: _reportShortMonths[m.month - 1],
          style: TextStyle(
            fontSize: skipOdd ? 9.0 : 10.0,
            color: isFocus ? actualColor : labelColor,
            fontWeight: isFocus ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (_xFor(i, plotW) - tp.width / 2)
          .clamp(leftAxisW - 4, size.width - tp.width);
      tp.paint(canvas, Offset(x, bottomY + 5));
    }
  }

  @override
  bool shouldRepaint(covariant _MultiMonthSpendLinePainter oldDelegate) =>
      oldDelegate.months != months ||
      oldDelegate.spendMode != spendMode ||
      oldDelegate.focusedIndex != focusedIndex ||
      oldDelegate.maxVal != maxVal ||
      oldDelegate.monthlyAverageMinor != monthlyAverageMinor ||
      oldDelegate.actualColor != actualColor;
}

// ===========================================================================
// 8. MonthlyDuesBarChart (Fixed Bills vs Installments per Month)
// ===========================================================================

/// Interactive stacked bar chart of monthly scheduled dues separated into
/// **Fixed Bills** (amber) and **Installments** (violet).
class MonthlyDuesBarChart extends StatelessWidget {
  final List<MonthlyDuesPoint> months;
  final CurrencySpec currency;
  final int focusedYear;
  final int focusedMonth;
  final void Function(int year, int month)? onSelectMonth;
  final double height;

  const MonthlyDuesBarChart({
    super.key,
    required this.months,
    required this.currency,
    required this.focusedYear,
    required this.focusedMonth,
    this.onSelectMonth,
    this.height = 160,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (months.isEmpty) return const SizedBox.shrink();

    const billsColor = Color(0xFFF59E0B);
    const installmentsColor = Color(0xFF8B5CF6);
    const cardColor = Color(0xFF0EA5E9);

    var maxVal = 0;
    var windowTotal = 0;
    var hasCardDues = false;
    var focusedIdx = months.length - 1;
    for (var i = 0; i < months.length; i++) {
      final m = months[i];
      if (m.year == focusedYear && m.month == focusedMonth) {
        focusedIdx = i;
      }
      if (m.totalDuesMinor > maxVal) maxVal = m.totalDuesMinor;
      if (m.cardPaymentsMinor > 0) hasCardDues = true;
      windowTotal += m.totalDuesMinor;
    }
    final avgPerMonth = (windowTotal / months.length).round();
    final f = months[focusedIdx];
    final calloutText =
        '${_reportShortMonths[f.month - 1]} ${f.year} · ${_fmtReportCompact(f.totalDuesMinor, currency)} (${f.items.length} due${f.items.length == 1 ? '' : 's'})';
    final skipOdd = months.length > 9;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const _ChartLegendChip(color: billsColor, label: 'Fixed Bills'),
                const _ChartLegendChip(
                  color: installmentsColor,
                  label: 'Installments',
                ),
                if (hasCardDues)
                  const _ChartLegendChip(
                    color: cardColor,
                    label: 'Card Dues',
                  ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: isDark ? 0.65 : 0.8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                calloutText,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const bottomLabelH = 22.0;
              const topValueH = 16.0;
              final barAreaH = math.max(
                36.0,
                constraints.maxHeight - bottomLabelH - topValueH,
              );

              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < months.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onSelectMonth == null
                            ? null
                            : () => onSelectMonth!(
                                  months[i].year,
                                  months[i].month,
                                ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: () {
                            final m = months[i];
                            final isFocus = i == focusedIdx;
                            final total = m.totalDuesMinor;
                            final totalH = (maxVal > 0 && total > 0)
                                ? math.max(6.0, (total / maxVal) * barAreaH)
                                : 2.0;
                            final billsH = total > 0
                                ? totalH * (m.billsMinor / total)
                                : 0.0;
                            final instH = total > 0
                                ? totalH * (m.installmentsMinor / total)
                                : 0.0;
                            final cardH = total > 0
                                ? totalH * (m.cardPaymentsMinor / total)
                                : 0.0;
                            final showLabel = !skipOdd ||
                                isFocus ||
                                i == 0 ||
                                i == months.length - 1 ||
                                i.isEven;

                            return Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                SizedBox(
                                  height: topValueH,
                                  child: isFocus && total > 0
                                      ? FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            _fmtReportCompact(total, currency),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: theme.colorScheme.primary,
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                                Container(
                                  height: barAreaH,
                                  alignment: Alignment.bottomCenter,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  decoration: isFocus
                                      ? BoxDecoration(
                                          color: theme.colorScheme.primary
                                              .withValues(alpha: 0.10),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        )
                                      : null,
                                  child: total <= 0
                                      ? Container(
                                          height: 2,
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.onSurface
                                                .withValues(
                                              alpha: isDark ? 0.14 : 0.10,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(2),
                                          ),
                                        )
                                      : ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (cardH > 0)
                                                Container(
                                                  height: cardH,
                                                  color: cardColor,
                                                ),
                                              if (instH > 0)
                                                Container(
                                                  height: instH,
                                                  color: installmentsColor,
                                                ),
                                              if (billsH > 0)
                                                Container(
                                                  height: billsH,
                                                  color: billsColor,
                                                ),
                                            ],
                                          ),
                                        ),
                                ),
                                SizedBox(
                                  height: bottomLabelH,
                                  child: Center(
                                    child: showLabel
                                        ? Text(
                                            _reportShortMonths[m.month - 1],
                                            maxLines: 1,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              fontSize: skipOdd ? 9.0 : 10.0,
                                              color: isFocus
                                                  ? theme.colorScheme.primary
                                                  : theme.colorScheme
                                                      .onSurfaceVariant,
                                              fontWeight: isFocus
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                            ),
                                          )
                                        : null,
                                  ),
                                ),
                              ],
                            );
                          }(),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Total ${_fmtReportCompact(windowTotal, currency)} · Avg ${_fmtReportCompact(avgPerMonth, currency)}/mo',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

// ===========================================================================
// 9. CutoffDuesBarChart (15th vs Month-End Cutoff Dues per Month)
// ===========================================================================

/// Interactive grouped bar chart comparing **15th (days 1–15)** vs
/// **Month-End (days 16–End)** scheduled dues per month.
class CutoffDuesBarChart extends StatelessWidget {
  final List<CutoffDuesMonthPoint> months;
  final CurrencySpec currency;
  final int focusedYear;
  final int focusedMonth;
  final void Function(int year, int month)? onSelectMonth;
  final double height;

  const CutoffDuesBarChart({
    super.key,
    required this.months,
    required this.currency,
    required this.focusedYear,
    required this.focusedMonth,
    this.onSelectMonth,
    this.height = 152,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (months.isEmpty) return const SizedBox.shrink();

    const firstHalfColor = Color(0xFF6366F1);
    const secondHalfColor = Color(0xFFF59E0B);

    var maxCutoffVal = 0;
    var focusedIdx = 0;
    for (var i = 0; i < months.length; i++) {
      final m = months[i];
      if (m.year == focusedYear && m.month == focusedMonth) {
        focusedIdx = i;
      }
      if (m.firstHalfMinor > maxCutoffVal) maxCutoffVal = m.firstHalfMinor;
      if (m.secondHalfMinor > maxCutoffVal) maxCutoffVal = m.secondHalfMinor;
    }

    final f = months[focusedIdx];
    final skipOdd = months.length > 9;
    final calloutText =
        '${_reportShortMonths[f.month - 1]} ${f.year} · ${_fmtReportCompact(f.totalMinor, currency)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ChartLegendChip(color: firstHalfColor, label: '15th (1–15)'),
                _ChartLegendChip(
                  color: secondHalfColor,
                  label: 'Month-End (16–End)',
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: isDark ? 0.65 : 0.8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                calloutText,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const bottomLabelH = 22.0;
              const topValueH = 16.0;
              final barAreaH = math.max(
                36.0,
                constraints.maxHeight - bottomLabelH - topValueH,
              );

              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < months.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onSelectMonth == null
                            ? null
                            : () => onSelectMonth!(
                                  months[i].year,
                                  months[i].month,
                                ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: () {
                            final m = months[i];
                            final isFocus = i == focusedIdx;
                            final h1 = (maxCutoffVal > 0 && m.firstHalfMinor > 0)
                                ? math.max(
                                    4.0,
                                    (m.firstHalfMinor / maxCutoffVal) * barAreaH,
                                  )
                                : 2.0;
                            final h2 =
                                (maxCutoffVal > 0 && m.secondHalfMinor > 0)
                                    ? math.max(
                                        4.0,
                                        (m.secondHalfMinor / maxCutoffVal) *
                                            barAreaH,
                                      )
                                    : 2.0;
                            final showLabel = !skipOdd ||
                                isFocus ||
                                i == 0 ||
                                i == months.length - 1 ||
                                i.isEven;

                            return Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                SizedBox(
                                  height: topValueH,
                                  child: isFocus && m.totalMinor > 0
                                      ? FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            _fmtReportCompact(
                                              m.totalMinor,
                                              currency,
                                            ),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: theme.colorScheme.primary,
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                                Container(
                                  height: barAreaH,
                                  alignment: Alignment.bottomCenter,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  decoration: isFocus
                                      ? BoxDecoration(
                                          color: theme.colorScheme.primary
                                              .withValues(alpha: 0.10),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        )
                                      : null,
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Expanded(
                                        child: Container(
                                          height: h1,
                                          decoration: BoxDecoration(
                                            color: m.firstHalfMinor > 0
                                                ? firstHalfColor
                                                : theme.colorScheme.onSurface
                                                    .withValues(
                                                    alpha: isDark ? 0.14 : 0.10,
                                                  ),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                              top: Radius.circular(3),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Expanded(
                                        child: Container(
                                          height: h2,
                                          decoration: BoxDecoration(
                                            color: m.secondHalfMinor > 0
                                                ? secondHalfColor
                                                : theme.colorScheme.onSurface
                                                    .withValues(
                                                    alpha: isDark ? 0.14 : 0.10,
                                                  ),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                              top: Radius.circular(3),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(
                                  height: bottomLabelH,
                                  child: Center(
                                    child: showLabel
                                        ? Text(
                                            _reportShortMonths[m.month - 1],
                                            maxLines: 1,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              fontSize: skipOdd ? 9.0 : 10.0,
                                              color: isFocus
                                                  ? theme.colorScheme.primary
                                                  : theme.colorScheme
                                                      .onSurfaceVariant,
                                              fontWeight: isFocus
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                            ),
                                          )
                                        : null,
                                  ),
                                ),
                              ],
                            );
                          }(),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: firstHalfColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '15th (1–15) · ${f.firstHalfCount} ${f.firstHalfCount == 1 ? 'bill' : 'bills'}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: firstHalfColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _fmtReportMoney(f.firstHalfMinor, currency),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color:
                      secondHalfColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Month-End (16–End) · ${f.secondHalfCount} ${f.secondHalfCount == 1 ? 'bill' : 'bills'}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: secondHalfColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _fmtReportMoney(f.secondHalfMinor, currency),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
