// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

/// Data point for [DailySpendingBarChart] using integer minor units.
class DailyBarPoint {
  final DateTime date;
  final int amountMinor;
  final bool isToday;

  const DailyBarPoint({
    required this.date,
    required this.amountMinor,
    this.isToday = false,
  });
}

/// Data point for [MonthlyCashflowChart] using integer minor units.
class MonthlyFlowPoint {
  final int year;
  final int month;
  final int spendingMinor;
  final int incomeMinor;
  final bool isSelected;

  const MonthlyFlowPoint({
    required this.year,
    required this.month,
    required this.spendingMinor,
    required this.incomeMinor,
    this.isSelected = false,
  });
}

/// Single bill/installment item for [BillsVsDailyChart].
class BillBreakdownItem {
  final String title;
  final int amountMinor;
  final int count;
  final bool isInstallment;
  final double shareOfBills;

  const BillBreakdownItem({
    required this.title,
    required this.amountMinor,
    this.count = 1,
    this.isInstallment = false,
    required this.shareOfBills,
  });
}

/// Summary data for [BillsVsDailyChart].
class BillsVsDailyData {
  final int billsMinor;
  final int dailyMinor;
  final List<BillBreakdownItem> items;

  const BillsVsDailyData({
    required this.billsMinor,
    required this.dailyMinor,
    this.items = const [],
  });

  int get totalMinor => billsMinor + dailyMinor;
  bool get hasAny => totalMinor > 0;
  double get billsShare => totalMinor > 0 ? billsMinor / totalMinor : 0.0;
  double get dailyShare => totalMinor > 0 ? dailyMinor / totalMinor : 0.0;
}

/// Category slice for [CategoryDonutChart].
class CategoryDonutItem {
  final String label;
  final Color color;
  final int amountMinor;
  final double shareFraction;

  const CategoryDonutItem({
    required this.label,
    required this.color,
    required this.amountMinor,
    required this.shareFraction,
  });
}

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

String _fmtMoney(int minor, CurrencySpec spec) =>
    Money(minor, spec.code).format(spec);

String _fmtCompact(int minor, CurrencySpec spec) {
  final divisor = spec.minorUnitFactor;
  final value = minor / divisor;
  if (value.abs() >= 1000000) {
    return '${spec.symbol}${(value / 1000000).toStringAsFixed(1)}M';
  }
  if (value.abs() >= 1000) {
    return '${spec.symbol}${(value / 1000).toStringAsFixed(1)}k';
  }
  return '${spec.symbol}${value.round()}';
}

/// Half-circle (180°) daily spending speedometer gauge with smooth gradient:
/// - `< 50%`: Green (on track)
/// - `50%–79%`: Yellow (mid-budget)
/// - `80%–100%`: Red (approaching / at limit)
/// - `> 100%`: Darker Red (over budget)
class DailySpendGaugeChart extends StatelessWidget {
  final int spentTodayMinor;
  final int dailyLimitMinor;
  final CurrencySpec currency;
  final bool onDarkHero;
  final VoidCallback? onEditLimit;

  const DailySpendGaugeChart({
    super.key,
    required this.spentTodayMinor,
    required this.dailyLimitMinor,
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
    final safeLimit = dailyLimitMinor > 0 ? dailyLimitMinor : 50000;
    final ratio = spentTodayMinor <= 0 ? 0.0 : spentTodayMinor / safeLimit;
    final sweepFraction = ratio.clamp(0.0, 1.0);
    final isOver = spentTodayMinor > safeLimit;
    final deltaMinor = (safeLimit - spentTodayMinor).abs();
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
        ? 'Over by ${_fmtMoney(deltaMinor, currency)}'
        : ratio >= 0.70
            ? 'Close · ${_fmtMoney(deltaMinor, currency)} left'
            : '${_fmtMoney(deltaMinor, currency)} left today';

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
                        _fmtMoney(spentTodayMinor, currency),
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
                                'of ${_fmtMoney(safeLimit, currency)} · $pctLabel',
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

/// Compact 7-day daily discretionary spending bar chart with Today highlight,
/// subtle average dashed line, and tap-to-inspect daily amounts.
class DailySpendingBarChart extends StatefulWidget {
  final List<DailyBarPoint> points;
  final CurrencySpec currency;
  final int averageMinor;
  final bool onDarkHero;
  final double height;

  const DailySpendingBarChart({
    super.key,
    required this.points,
    required this.currency,
    this.averageMinor = 0,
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

    final maxVal = widget.points.fold<int>(
      0,
      (m, p) => p.amountMinor > m ? p.amountMinor : m,
    );
    final effectiveMax = math.max(maxVal, widget.averageMinor);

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
    final highlightLabelColor =
        widget.onDarkHero ? Colors.white : theme.colorScheme.primary;

    final selectedPoint = (_selectedIndex != null &&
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
                      ? 'Today · ${_shortMonths[selectedPoint.date.month - 1]} ${selectedPoint.date.day}'
                      : '${_shortWeekdays[selectedPoint.date.weekday - 1]}, ${_shortMonths[selectedPoint.date.month - 1]} ${selectedPoint.date.day}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: labelColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _fmtMoney(selectedPoint.amountMinor, widget.currency),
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
                  ? (widget.averageMinor / effectiveMax).clamp(0.0, 1.0)
                  : 0.0;

              return Stack(
                children: [
                  if (widget.averageMinor > 0 && effectiveMax > 0)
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
                            onTap: () => setState(() {
                              _selectedIndex = _selectedIndex == i ? null : i;
                            }),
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
  final DailyBarPoint point;
  final CurrencySpec currency;
  final int maxAmount;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasSpend = point.amountMinor > 0;
    final barH = (hasSpend && maxAmount > 0)
        ? math.max(6.0, (point.amountMinor / maxAmount) * chartHeight)
        : 4.0;
    final isHighlighted = point.isToday || isSelected;
    final barColor = !hasSpend
        ? emptyColor
        : (isHighlighted ? activeColor : mutedColor);

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          height: 16,
          child: hasSpend
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _fmtCompact(point.amountMinor, currency),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight:
                          isHighlighted ? FontWeight.w800 : FontWeight.w500,
                      color: isHighlighted ? highlightLabelColor : labelColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 18,
          height: barH,
          decoration: BoxDecoration(
            color: barColor,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 16,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _shortWeekdays[point.date.weekday - 1],
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                fontWeight: isHighlighted ? FontWeight.w800 : FontWeight.w500,
                color: isHighlighted ? highlightLabelColor : labelColor,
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
      ..strokeWidth = 1.0;
    const dash = 4.0;
    const gap = 3.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(math.min(x + dash, size.width), 0),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Donut chart for expense category share breakdown.
class CategoryDonutChart extends StatelessWidget {
  final List<CategoryDonutItem> categories;
  final String centerAmountLabel;
  final String centerSubtitle;
  final double size;
  final bool onDarkHero;

  const CategoryDonutChart({
    super.key,
    required this.categories,
    required this.centerAmountLabel,
    this.centerSubtitle = 'Total',
    this.size = 148,
    this.onDarkHero = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trackColor = onDarkHero
        ? Colors.white.withValues(alpha: 0.14)
        : theme.colorScheme.surfaceContainerHighest;
    final subtitleColor = onDarkHero
        ? Colors.white.withValues(alpha: 0.72)
        : theme.colorScheme.onSurfaceVariant;
    final amountColor = onDarkHero ? Colors.white : theme.colorScheme.onSurface;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _DonutPainter(
              segments: categories,
              trackColor: trackColor,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  centerSubtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: subtitleColor,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    centerAmountLabel,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: amountColor,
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

class _DonutPainter extends CustomPainter {
  final List<CategoryDonutItem> segments;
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
      final rawSweep = seg.shareFraction * math.pi * 2;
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

/// 6-Month Spending vs. Income grouped bar chart.
class MonthlyCashflowChart extends StatefulWidget {
  final List<MonthlyFlowPoint> points;
  final CurrencySpec currency;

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

    final maxVal = widget.points.fold<int>(0, (m, p) {
      final hi = math.max(p.spendingMinor, p.incomeMinor);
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
              '${_shortMonths[activePoint.month - 1]} ${activePoint.year}',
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
                'Spent ${_fmtMoney(activePoint.spendingMinor, widget.currency)}',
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
                'In ${_fmtMoney(activePoint.incomeMinor, widget.currency)}',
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
  final MonthlyFlowPoint point;
  final int maxVal;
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
    final spendH = (point.spendingMinor > 0 && maxVal > 0)
        ? math.max(6.0, (point.spendingMinor / maxVal) * maxBarHeight)
        : 4.0;
    final incomeH = (point.incomeMinor > 0 && maxVal > 0)
        ? math.max(6.0, (point.incomeMinor / maxVal) * maxBarHeight)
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
                color: point.spendingMinor > 0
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
                color: point.incomeMinor > 0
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
              _shortMonths[point.month - 1],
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

/// Stacked comparison bar showing **Bills & Fixed** vs **Daily Spend** for a
/// period, plus itemized breakdown bars (expandable when > 6 items).
class BillsVsDailyChart extends StatefulWidget {
  final BillsVsDailyData data;
  final CurrencySpec currency;
  final String periodLabel;

  const BillsVsDailyChart({
    super.key,
    required this.data,
    required this.currency,
    this.periodLabel = 'month',
  });

  @override
  State<BillsVsDailyChart> createState() => _BillsVsDailyChartState();
}

class _BillsVsDailyChartState extends State<BillsVsDailyChart> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final currency = widget.currency;
    final periodLabel = widget.periodLabel;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final billsColor =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);
    final dailyColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF059669);

    final billsPct = (data.billsShare * 100).round();
    final dailyPct = data.hasAny ? (100 - billsPct) : 0;

    final billsFlex = math.max(1, (data.billsShare * 1000).round());
    final dailyFlex = math.max(1, (data.dailyShare * 1000).round());
    final visibleCount =
        _expanded ? data.items.length : math.min(data.items.length, 6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _SplitStatTile(
                color: billsColor,
                label: 'Bills & Fixed',
                amountText: _fmtMoney(data.billsMinor, currency),
                shareText: '$billsPct% of $periodLabel',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SplitStatTile(
                color: dailyColor,
                label: 'Daily Spend',
                amountText: _fmtMoney(data.dailyMinor, currency),
                shareText: '$dailyPct% of $periodLabel',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 12,
            child: !data.hasAny
                ? Container(color: theme.colorScheme.surfaceContainerHighest)
                : Row(
                    children: [
                      if (data.billsMinor > 0)
                        Expanded(
                          flex: billsFlex,
                          child: Container(color: billsColor),
                        ),
                      if (data.billsMinor > 0 && data.dailyMinor > 0)
                        Container(width: 2.5, color: theme.colorScheme.surface),
                      if (data.dailyMinor > 0)
                        Expanded(
                          flex: dailyFlex,
                          child: Container(color: dailyColor),
                        ),
                    ],
                  ),
          ),
        ),
        if (data.items.isNotEmpty) ...[
          const SizedBox(height: 14),
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < visibleCount; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _BillBreakdownRow(
              item: data.items[i],
              currency: currency,
              barColor: data.items[i].isInstallment
                  ? const Color(0xFFF59E0B)
                  : billsColor,
            ),
          ],
          if (data.items.length > 6) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(
                  _expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                ),
                label: Text(
                  _expanded
                      ? 'Show fewer'
                      : 'Show all ${data.items.length} bills & fixed items',
                ),
              ),
            ),
          ],
        ] else ...[
          const SizedBox(height: 10),
          Text(
            'No fixed bills or installments recorded in $periodLabel.',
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
  final BillBreakdownItem item;
  final CurrencySpec currency;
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
              '${_fmtMoney(item.amountMinor, currency)} · $pct%',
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

/// Interactive horizontal category breakdown chart for a single day's spending:
/// - Top segmented proportional composition bar (tap a segment to highlight).
/// - Ranked horizontal category bars showing share %, exact amount, and
///   relative bar length scaled to the top category for easy visual comparison.
class DailyCategoryBarChart extends StatefulWidget {
  final List<CategoryDonutItem> categories;
  final CurrencySpec currency;
  final String? emptyLabel;
  final ValueChanged<int>? onCategoryTap;

  const DailyCategoryBarChart({
    super.key,
    required this.categories,
    required this.currency,
    this.emptyLabel,
    this.onCategoryTap,
  });

  @override
  State<DailyCategoryBarChart> createState() => _DailyCategoryBarChartState();
}

class _DailyCategoryBarChartState extends State<DailyCategoryBarChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant DailyCategoryBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null &&
        _selectedIndex! >= widget.categories.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = widget.categories;

    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bar_chart_rounded,
              size: 32,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 6),
            Text(
              widget.emptyLabel ?? 'No spending recorded for this day',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Expenses you log on this day will appear here by category.',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final maxAmount = items.fold<int>(
      1,
      (m, item) => item.amountMinor > m ? item.amountMinor : m,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Segmented horizontal composition bar
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 14,
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2.5),
                  Expanded(
                    flex: (items[i].amountMinor).clamp(1, 1 << 30),
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedIndex = _selectedIndex == i ? null : i;
                        });
                      },
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: (_selectedIndex == null ||
                                _selectedIndex == i)
                            ? 1.0
                            : 0.32,
                        child: Container(
                          decoration: BoxDecoration(
                            color: items[i].color,
                            borderRadius: BorderRadius.horizontal(
                              left: i == 0
                                  ? const Radius.circular(99)
                                  : Radius.zero,
                              right: i == items.length - 1
                                  ? const Radius.circular(99)
                                  : Radius.zero,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Ranked proportional category bar rows
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final item = items[i];
              final isDimmed =
                  _selectedIndex != null && _selectedIndex != i;
              final pct = (item.shareFraction * 100).round();
              final relWidth =
                  (item.amountMinor / maxAmount).clamp(0.04, 1.0);

              return AnimatedOpacity(
                duration: const Duration(milliseconds: 160),
                opacity: isDimmed ? 0.42 : 1.0,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    if (widget.onCategoryTap != null) {
                      widget.onCategoryTap!(i);
                    } else {
                      setState(() {
                        _selectedIndex = _selectedIndex == i ? null : i;
                      });
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 2,
                      horizontal: 2,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: item.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: item.color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                '$pct%',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: item.color,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 10.5,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _fmtMoney(item.amountMinor, widget.currency),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            return Stack(
                              children: [
                                Container(
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: theme
                                        .colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  height: 7,
                                  width: constraints.maxWidth * relWidth,
                                  decoration: BoxDecoration(
                                    color: item.color,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
