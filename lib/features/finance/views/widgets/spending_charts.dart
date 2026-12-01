// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/money_format.dart';
import '../../models/finance_summary.dart';

/// Half-circle (180°) daily spending gauge with a smooth gradient from
/// Green → Yellow → Red → Darker Red (when over budget):
/// - `< 50%`: Green (on track)
/// - `50%–79%`: Yellow (mid-budget)
/// - `80%–100%`: Red (approaching / at limit)
/// - `> 100%`: Darker Red (over budget!)
class DailySpendGaugeChart extends StatelessWidget {
  final double spentToday;
  final double dailyLimit;
  final String currency;
  final bool onDarkHero;
  final VoidCallback? onEditLimit;

  const DailySpendGaugeChart({
    super.key,
    required this.spentToday,
    required this.dailyLimit,
    required this.currency,
    this.onDarkHero = true,
    this.onEditLimit,
  });

  static const Color gradientGreen = Color(0xFF4ADE80);
  static const Color gradientYellow = Color(0xFFFACC15);
  static const Color gradientRed = Color(0xFFEF4444);
  static const Color gradientDarkRed = Color(0xFFB91C1C);
  static const Color gradientDeepDarkRed = Color(0xFF7F1D1D);

  static Color gaugeColorForRatio(double ratio, {bool onDark = true}) {
    if (ratio > 1.0001) {
      return onDark ? gradientDarkRed : const Color(0xFF991B1B);
    }
    if (ratio >= 0.80) {
      return onDark ? gradientRed : const Color(0xFFDC2626);
    }
    if (ratio >= 0.50) {
      return onDark ? gradientYellow : const Color(0xFFCA8A04);
    }
    return onDark ? gradientGreen : const Color(0xFF16A34A);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final safeLimit = dailyLimit > 0 ? dailyLimit : 1000.0;
    final ratio = (spentToday / safeLimit).clamp(0.0, 2.0);
    final sweepFraction = ratio.clamp(0.0, 1.0);
    final isOver = spentToday > safeLimit + 0.005;
    final delta = (safeLimit - spentToday).abs();
    final arcColor = gaugeColorForRatio(ratio, onDark: onDarkHero);
    final trackColor = onDarkHero
        ? Colors.white.withValues(alpha: 0.16)
        : theme.colorScheme.surfaceContainerHighest;
    final primaryText = onDarkHero ? Colors.white : theme.colorScheme.onSurface;
    final secondaryText = onDarkHero
        ? Colors.white.withValues(alpha: 0.78)
        : theme.colorScheme.onSurfaceVariant;

    final pctLabel = '${(ratio * 100).round()}%';
    final statusText = isOver
        ? 'Over by ${formatMoney(delta, currency)}'
        : ratio >= 0.70
        ? 'Close · ${formatMoney(delta, currency)} left'
        : '${formatMoney(delta, currency)} left today';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 248,
          height: 138,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              CustomPaint(
                size: const Size(248, 138),
                painter: _HalfCircleGaugePainter(
                  fraction: sweepFraction,
                  arcColor: arcColor,
                  trackColor: trackColor,
                  isOver: isOver,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 26, right: 26),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatMoney(spentToday, currency),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: primaryText,
                          letterSpacing: -0.6,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    InkWell(
                      onTap: onEditLimit,
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'of ${formatMoney(safeLimit, currency)} · $pctLabel',
                                maxLines: 1,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: secondaryText,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              if (onEditLimit != null) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.edit_outlined,
                                  size: 12,
                                  color: secondaryText,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: arcColor.withValues(alpha: onDarkHero ? 0.22 : 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: arcColor.withValues(alpha: onDarkHero ? 0.65 : 0.45),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isOver
                      ? Icons.warning_amber_rounded
                      : (ratio >= 0.70
                            ? Icons.trending_up_rounded
                            : Icons.check_circle_outline_rounded),
                  size: 14,
                  color: onDarkHero ? Colors.white : arcColor,
                ),
                const SizedBox(width: 5),
                Text(
                  statusText,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: onDarkHero ? Colors.white : arcColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HalfCircleGaugePainter extends CustomPainter {
  final double fraction;
  final Color arcColor;
  final Color trackColor;
  final bool isOver;

  const _HalfCircleGaugePainter({
    required this.fraction,
    required this.arcColor,
    required this.trackColor,
    required this.isOver,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 18.0;
    final radius = math.min(
      size.width / 2 - strokeWidth,
      size.height - strokeWidth,
    );
    final center = Offset(size.width / 2, size.height - strokeWidth * 0.65);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, trackPaint);

    if (fraction > 0.002) {
      if (isOver) {
        final glowPaint = Paint()
          ..color = DailySpendGaugeChart.gradientDarkRed.withValues(alpha: 0.42)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth + 8
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(rect, math.pi, math.pi, false, glowPaint);
      }

      // Rotate SweepGradient by +90° so the 0°/360° seam sits safely at
      // 6 o'clock (unused bottom), placing 0.25 at 9 o'clock (left 0%),
      // 0.50 at 12 o'clock (top 50%), and 0.75 at 3 o'clock (right 100%).
      final gradient = SweepGradient(
        startAngle: 0.0,
        endAngle: math.pi * 2,
        transform: const GradientRotation(math.pi / 2),
        colors: isOver
            ? const [
                DailySpendGaugeChart.gradientGreen,
                DailySpendGaugeChart.gradientGreen,
                DailySpendGaugeChart.gradientYellow,
                DailySpendGaugeChart.gradientRed,
                DailySpendGaugeChart.gradientDarkRed,
                DailySpendGaugeChart.gradientDeepDarkRed,
                DailySpendGaugeChart.gradientDeepDarkRed,
              ]
            : const [
                DailySpendGaugeChart.gradientGreen,
                DailySpendGaugeChart.gradientGreen,
                DailySpendGaugeChart.gradientYellow,
                DailySpendGaugeChart.gradientRed,
                DailySpendGaugeChart.gradientRed,
              ],
        stops: isOver
            ? const [0.0, 0.25, 0.40, 0.56, 0.68, 0.75, 1.0]
            : const [0.0, 0.25, 0.50, 0.75, 1.0],
      );

      final arcPaint = Paint()
        ..shader = gradient.createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, math.pi, math.pi * fraction, false, arcPaint);
    }

    // Subtle 70% threshold tick mark on the track so the user sees the warning zone.
    const warnAngle = math.pi + math.pi * 0.70;
    final innerTick = Offset(
      center.dx + (radius - strokeWidth * 0.55) * math.cos(warnAngle),
      center.dy + (radius - strokeWidth * 0.55) * math.sin(warnAngle),
    );
    final outerTick = Offset(
      center.dx + (radius + strokeWidth * 0.55) * math.cos(warnAngle),
      center.dy + (radius + strokeWidth * 0.55) * math.sin(warnAngle),
    );
    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(innerTick, outerTick, tickPaint);
  }

  @override
  bool shouldRepaint(covariant _HalfCircleGaugePainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.arcColor != arcColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.isOver != isOver;
}

/// Compact, at-a-glance 7-day daily spending bar chart with Today highlighted,
/// subtle average line, and tap-to-inspect daily amounts.
class DailySpendingBarChart extends StatefulWidget {
  final List<DailySpendPoint> points;
  final String currency;
  final double average;
  final bool onDarkHero;
  final double height;

  const DailySpendingBarChart({
    super.key,
    required this.points,
    required this.currency,
    this.average = 0.0,
    this.onDarkHero = false,
    this.height = 112,
  });

  @override
  State<DailySpendingBarChart> createState() => _DailySpendingBarChartState();
}

class _DailySpendingBarChartState extends State<DailySpendingBarChart> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.points.isEmpty) return const SizedBox.shrink();

    final maxVal = widget.points.fold<double>(
      0.0,
      (m, p) => p.amount > m ? p.amount : m,
    );
    final effectiveMax = math.max(maxVal, widget.average);

    final activeBarColor = widget.onDarkHero
        ? Colors.amberAccent.shade200
        : theme.colorScheme.primary;
    final mutedBarColor = widget.onDarkHero
        ? Colors.white.withValues(alpha: 0.34)
        : theme.colorScheme.primary.withValues(alpha: 0.35);
    final emptyBarColor = widget.onDarkHero
        ? Colors.white.withValues(alpha: 0.12)
        : theme.colorScheme.surfaceContainerHighest;
    final labelColor = widget.onDarkHero
        ? Colors.white.withValues(alpha: 0.80)
        : theme.colorScheme.onSurfaceVariant;
    final highlightLabelColor = widget.onDarkHero
        ? Colors.white
        : theme.colorScheme.primary;

    final selectedPoint =
        (_selectedIndex != null &&
            _selectedIndex! >= 0 &&
            _selectedIndex! < widget.points.length)
        ? widget.points[_selectedIndex!]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selectedPoint != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  selectedPoint.isToday
                      ? 'Today · ${DateFormat.MMMd().format(selectedPoint.date)}'
                      : DateFormat.E().add_MMMd().format(selectedPoint.date),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: labelColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  formatMoney(selectedPoint.amount, widget.currency),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: highlightLabelColor,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const topLabelHeight = 16.0;
              const bottomLabelHeight = 20.0;
              final chartHeight = math.max(
                28.0,
                constraints.maxHeight - topLabelHeight - bottomLabelHeight,
              );
              final avgFraction = effectiveMax > 0
                  ? (widget.average / effectiveMax).clamp(0.0, 1.0)
                  : 0.0;

              return Stack(
                children: [
                  if (widget.average > 0.005 && effectiveMax > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: bottomLabelHeight + chartHeight * avgFraction,
                      child: CustomPaint(
                        size: Size(constraints.maxWidth, 1),
                        painter: _DashedLinePainter(
                          color: widget.onDarkHero
                              ? Colors.white.withValues(alpha: 0.28)
                              : theme.colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                  Row(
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
                            child: _DailyBarColumn(
                              point: widget.points[i],
                              currency: widget.currency,
                              maxAmount: effectiveMax,
                              chartHeight: chartHeight,
                              isSelected: _selectedIndex == i,
                              activeColor: activeBarColor,
                              mutedColor: mutedBarColor,
                              emptyColor: emptyBarColor,
                              labelColor: labelColor,
                              highlightLabelColor: highlightLabelColor,
                            ),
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
}

class _DailyBarColumn extends StatelessWidget {
  final DailySpendPoint point;
  final String currency;
  final double maxAmount;
  final double chartHeight;
  final bool isSelected;
  final Color activeColor;
  final Color mutedColor;
  final Color emptyColor;
  final Color labelColor;
  final Color highlightLabelColor;

  const _DailyBarColumn({
    required this.point,
    required this.currency,
    required this.maxAmount,
    required this.chartHeight,
    required this.isSelected,
    required this.activeColor,
    required this.mutedColor,
    required this.emptyColor,
    required this.labelColor,
    required this.highlightLabelColor,
  });

  String _compactAmount(double amount) {
    if (amount >= 100000) {
      return '${(amount / 1000).toStringAsFixed(0)}k';
    }
    if (amount >= 1000) {
      final k = amount / 1000;
      return k == k.roundToDouble()
          ? '${k.toStringAsFixed(0)}k'
          : '${k.toStringAsFixed(1)}k';
    }
    return amount.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final hasSpend = point.amount > 0.005;
    final ratio = (hasSpend && maxAmount > 0)
        ? (point.amount / maxAmount).clamp(0.08, 1.0)
        : 0.0;
    final barHeight = hasSpend ? math.max(6.0, chartHeight * ratio) : 4.0;
    final emphasized = point.isToday || isSelected;
    final dayLabel = point.isToday
        ? 'Today'
        : DateFormat.E().format(point.date).substring(0, 3);

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          height: 16,
          child: hasSpend
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _compactAmount(point.amount),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: emphasized
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: emphasized ? highlightLabelColor : labelColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                )
              : null,
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: emphasized ? 22 : 18,
          height: barHeight,
          decoration: BoxDecoration(
            color: !hasSpend
                ? emptyColor
                : (emphasized ? activeColor : mutedColor),
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 15,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              dayLabel,
              style: TextStyle(
                fontSize: 10,
                fontWeight: emphasized ? FontWeight.w800 : FontWeight.w500,
                color: emphasized ? highlightLabelColor : labelColor,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  final Color color;

  const _DashedLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const dashWidth = 4.0;
    const dashSpace = 4.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(math.min(x + dashWidth, size.width), 0),
        paint,
      );
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// At-a-glance Donut Chart showing spending proportions by category with total
/// in the center.
class CategoryDonutChart extends StatelessWidget {
  final List<CategorySpend> categories;
  final String centerAmountLabel;
  final String centerSubtitle;
  final double size;

  const CategoryDonutChart({
    super.key,
    required this.categories,
    required this.centerAmountLabel,
    this.centerSubtitle = 'Total',
    this.size = 152,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final segments = [
      for (final c in categories)
        _DonutSegment(color: c.category.color, fraction: c.shareFraction),
    ];

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _DonutPainter(
              segments: segments,
              trackColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  centerSubtitle,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    centerAmountLabel,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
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

class _DonutSegment {
  final Color color;
  final double fraction;

  const _DonutSegment({required this.color, required this.fraction});
}

class _DonutPainter extends CustomPainter {
  final List<_DonutSegment> segments;
  final Color trackColor;

  const _DonutPainter({required this.segments, required this.trackColor});

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.14;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.width - strokeWidth) / 2,
    );

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    if (segments.isEmpty) return;

    final gapRadians = segments.length > 1 ? 0.045 : 0.0;
    var startAngle = -math.pi / 2;

    for (final seg in segments) {
      final rawSweep = seg.fraction * math.pi * 2;
      if (rawSweep <= 0.001) continue;
      final sweep = math.max(0.02, rawSweep - gapRadians);
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, startAngle + gapRadians / 2, sweep, false, paint);
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.segments != segments || oldDelegate.trackColor != trackColor;
}

/// At-a-glance 6-Month Spending vs. Income grouped bar chart.
class MonthlyCashflowChart extends StatefulWidget {
  final List<MonthlyTrendPoint> points;
  final String currency;

  const MonthlyCashflowChart({
    super.key,
    required this.points,
    required this.currency,
  });

  @override
  State<MonthlyCashflowChart> createState() => _MonthlyCashflowChartState();
}

class _MonthlyCashflowChartState extends State<MonthlyCashflowChart> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.points.isEmpty) return const SizedBox.shrink();

    final maxVal = widget.points.fold<double>(0.0, (m, p) {
      final hi = math.max(p.spending, p.income);
      return hi > m ? hi : m;
    });

    final spendColor = theme.colorScheme.primary;
    final incomeColor = theme.brightness == Brightness.dark
        ? Colors.green.shade400
        : Colors.green.shade600;
    final emptyColor = theme.colorScheme.surfaceContainerHighest;

    final activeIdx =
        _selectedIndex ?? widget.points.indexWhere((p) => p.isSelected);
    final activePoint = (activeIdx >= 0 && activeIdx < widget.points.length)
        ? widget.points[activeIdx]
        : widget.points.last;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _LegendDot(color: spendColor, label: 'Spending'),
                  _LegendDot(color: incomeColor, label: 'Income'),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              DateFormat.yMMM().format(activePoint.month),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                'Spent ${formatMoney(activePoint.spending, widget.currency)}',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: spendColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              child: Text(
                'In ${formatMoney(activePoint.income, widget.currency)}',
                textAlign: TextAlign.end,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: incomeColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 122,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const bottomLabelHeight = 24.0;
              final maxBarHeight = math.max(
                28.0,
                constraints.maxHeight - bottomLabelHeight,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < widget.points.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _selectedIndex = i),
                        child: _MonthPairColumn(
                          point: widget.points[i],
                          maxVal: maxVal,
                          maxBarHeight: maxBarHeight,
                          isFocused: i == activeIdx,
                          spendColor: spendColor,
                          incomeColor: incomeColor,
                          emptyColor: emptyColor,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MonthPairColumn extends StatelessWidget {
  final MonthlyTrendPoint point;
  final double maxVal;
  final double maxBarHeight;
  final bool isFocused;
  final Color spendColor;
  final Color incomeColor;
  final Color emptyColor;

  const _MonthPairColumn({
    required this.point,
    required this.maxVal,
    required this.maxBarHeight,
    required this.isFocused,
    required this.spendColor,
    required this.incomeColor,
    required this.emptyColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spendH = (point.spending > 0.005 && maxVal > 0)
        ? math.max(6.0, (point.spending / maxVal) * maxBarHeight)
        : 4.0;
    final incomeH = (point.income > 0.005 && maxVal > 0)
        ? math.max(6.0, (point.income / maxVal) * maxBarHeight)
        : 4.0;

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 11,
              height: spendH,
              decoration: BoxDecoration(
                color: point.spending > 0.005
                    ? (isFocused
                          ? spendColor
                          : spendColor.withValues(alpha: 0.45))
                    : emptyColor,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            const SizedBox(width: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 11,
              height: incomeH,
              decoration: BoxDecoration(
                color: point.income > 0.005
                    ? (isFocused
                          ? incomeColor
                          : incomeColor.withValues(alpha: 0.45))
                    : emptyColor,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 16,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              DateFormat.MMM().format(point.month),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: isFocused ? FontWeight.w800 : FontWeight.w500,
                color: isFocused
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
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

/// At-a-glance stacked comparison chart showing **Bills & Debt Paid** vs.
/// discretionary **Daily Spending** for the selected month, plus an itemized
/// progress list of every bill / loan / installment paid so far.
class BillsVsDailyChart extends StatelessWidget {
  final BillsVsDailySummary summary;
  final String currency;

  const BillsVsDailyChart({
    super.key,
    required this.summary,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final billsColor = isDark
        ? const Color(0xFF818CF8)
        : const Color(0xFF4F46E5);
    final dailyColor = isDark
        ? const Color(0xFF34D399)
        : const Color(0xFF059669);

    final billsPct = (summary.billsShare * 100).round();
    final dailyPct = summary.hasAny ? (100 - billsPct) : 0;

    final billsFlex = math.max(1, (summary.billsShare * 1000).round());
    final dailyFlex = math.max(1, (summary.dailyShare * 1000).round());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Two-column headline split (Bills & Debt Paid vs Daily Spending)
        Row(
          children: [
            Expanded(
              child: _SplitStatTile(
                color: billsColor,
                label: 'Bills & Debt',
                amountText: formatMoney(summary.billsTotal, currency),
                shareText: '$billsPct% of month',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SplitStatTile(
                color: dailyColor,
                label: 'Daily Spend',
                amountText: formatMoney(summary.dailyTotal, currency),
                shareText: '$dailyPct% of month',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 2. Stacked proportional bar
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 12,
            child: !summary.hasAny
                ? Container(color: theme.colorScheme.surfaceContainerHighest)
                : Row(
                    children: [
                      if (summary.billsTotal > 0.005)
                        Expanded(
                          flex: billsFlex,
                          child: Container(color: billsColor),
                        ),
                      if (summary.billsTotal > 0.005 &&
                          summary.dailyTotal > 0.005)
                        Container(width: 2.5, color: theme.colorScheme.surface),
                      if (summary.dailyTotal > 0.005)
                        Expanded(
                          flex: dailyFlex,
                          child: Container(color: dailyColor),
                        ),
                    ],
                  ),
          ),
        ),

        // 3. Per-bill breakdown bars
        if (summary.items.isNotEmpty) ...[
          const SizedBox(height: 14),
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < math.min(summary.items.length, 6); i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _BillBreakdownRow(
              item: summary.items[i],
              currency: currency,
              barColor: summary.items[i].isInstallment
                  ? const Color(0xFFF59E0B)
                  : billsColor,
            ),
          ],
          if (summary.items.length > 6) ...[
            const SizedBox(height: 8),
            Text(
              '+ ${summary.items.length - 6} more bills paid this month',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ] else ...[
          const SizedBox(height: 10),
          Text(
            'No bills or debt payments logged yet this month.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _SplitStatTile extends StatelessWidget {
  final Color color;
  final String label;
  final String amountText;
  final String shareText;

  const _SplitStatTile({
    required this.color,
    required this.label,
    required this.amountText,
    required this.shareText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amountText,
              maxLines: 1,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            shareText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _BillBreakdownRow extends StatelessWidget {
  final BillSpendItem item;
  final String currency;
  final Color barColor;

  const _BillBreakdownRow({
    required this.item,
    required this.currency,
    required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = (item.shareOfBills * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (item.count > 1) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: barColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${item.count}x',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: barColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${formatMoney(item.amount, currency)} · $pct%',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: item.shareOfBills.clamp(0.0, 1.0),
            minHeight: 5,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            color: barColor,
          ),
        ),
      ],
    );
  }
}
