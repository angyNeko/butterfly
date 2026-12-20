// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

/// Dedicated visual tokens for the Cash Forecast page, keeping all semantic
/// chart colors, negative-zone fills, spacing, chip contrast, and typography
/// separated from widget and calculation logic.
class CashFlowForecastTheme {
  // Semantic series colors
  final Color startBalanceColor;
  final Color fixedBillsColor;
  final Color loansColor;
  final Color oneOffsColor;
  final Color variableSpendColor;
  final Color inflowsColor;
  final Color activePlanColor;
  final Color breakEvenColor;
  final Color fixedOnlyColor;

  // Surfaces, lines & selection highlights
  final Color negativeZoneFill;
  final Color negativeTextColor;
  final Color positiveTextColor;
  final Color gridLineColor;
  final Color zeroLineColor;
  final Color tooltipBackground;
  final Color tooltipBorder;
  final Color badgeSurface;
  final Color selectedColumnHighlight;
  final Color selectedColumnBorder;
  final Color summaryCardBackground;
  final Color summaryCardBorder;

  // Chip & past-item visual tokens
  final Color selectedChipBackground;
  final Color selectedChipForeground;
  final Color unselectedChipForeground;
  final Color pastBadgeBackground;
  final Color pastBadgeForeground;
  final double mutedRowOpacity;

  // Day-by-day weekday breakdown & low-sample notice tokens
  final Color weekdayTileBackground;
  final Color weekdayTileBorder;
  final Color weekdayTileCustomBorder;
  final Color lowSampleNoticeBackground;
  final Color lowSampleNoticeForeground;

  // Spacing & chart geometry tokens
  final double chartHeight;
  final double topPanelHeight;
  final double bottomPanelHeight;
  final double leftAxisReservedSize;
  final double rightAxisReservedSize;
  final double bottomAxisReservedSize;
  final double cardRadius;
  final double cardPadding;
  final double panelGap;
  final double sectionGap;

  // Typography tokens
  final TextStyle panelTitleStyle;
  final TextStyle panelSubtitleStyle;
  final TextStyle axisLabelStyle;
  final TextStyle axisBottomLabelStyle;
  final TextStyle legendLabelStyle;
  final TextStyle summaryMonthStyle;
  final TextStyle summaryMetricLabelStyle;
  final TextStyle summaryMetricValueStyle;
  final TextStyle selectedChipLabelStyle;
  final TextStyle unselectedChipLabelStyle;
  final TextStyle pastBadgeTextStyle;
  final TextStyle weekdayShortLabelStyle;
  final TextStyle weekdayMetaStyle;
  final TextStyle weekdayAmountStyle;
  final TextStyle lowSampleNoticeTextStyle;

  const CashFlowForecastTheme({
    required this.startBalanceColor,
    required this.fixedBillsColor,
    required this.loansColor,
    required this.oneOffsColor,
    required this.variableSpendColor,
    required this.inflowsColor,
    required this.activePlanColor,
    required this.breakEvenColor,
    required this.fixedOnlyColor,
    required this.negativeZoneFill,
    required this.negativeTextColor,
    required this.positiveTextColor,
    required this.gridLineColor,
    required this.zeroLineColor,
    required this.tooltipBackground,
    required this.tooltipBorder,
    required this.badgeSurface,
    required this.selectedColumnHighlight,
    required this.selectedColumnBorder,
    required this.summaryCardBackground,
    required this.summaryCardBorder,
    required this.selectedChipBackground,
    required this.selectedChipForeground,
    required this.unselectedChipForeground,
    required this.pastBadgeBackground,
    required this.pastBadgeForeground,
    required this.weekdayTileBackground,
    required this.weekdayTileBorder,
    required this.weekdayTileCustomBorder,
    required this.lowSampleNoticeBackground,
    required this.lowSampleNoticeForeground,
    required this.panelTitleStyle,
    required this.panelSubtitleStyle,
    required this.axisLabelStyle,
    required this.axisBottomLabelStyle,
    required this.legendLabelStyle,
    required this.summaryMonthStyle,
    required this.summaryMetricLabelStyle,
    required this.summaryMetricValueStyle,
    required this.selectedChipLabelStyle,
    required this.unselectedChipLabelStyle,
    required this.pastBadgeTextStyle,
    required this.weekdayShortLabelStyle,
    required this.weekdayMetaStyle,
    required this.weekdayAmountStyle,
    required this.lowSampleNoticeTextStyle,
    this.mutedRowOpacity = 0.56,
    this.chartHeight = 240,
    this.topPanelHeight = 190,
    this.bottomPanelHeight = 166,
    this.leftAxisReservedSize = 56,
    this.rightAxisReservedSize = 12,
    this.bottomAxisReservedSize = 28,
    this.cardRadius = 22,
    this.cardPadding = 18,
    this.panelGap = 12,
    this.sectionGap = 16,
  });

  factory CashFlowForecastTheme.of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final tt = theme.textTheme;

    final selectedChipBg = isDark ? Colors.white : cs.primary;
    final selectedChipFg = isDark ? const Color(0xFF0B0E14) : Colors.white;

    return CashFlowForecastTheme(
      startBalanceColor:
          isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
      fixedBillsColor: const Color(0xFF3B82F6),
      loansColor: const Color(0xFFF97316),
      oneOffsColor: const Color(0xFF8B5CF6),
      variableSpendColor: const Color(0xFFF43F5E),
      inflowsColor: const Color(0xFF10B981),
      activePlanColor: cs.primary,
      breakEvenColor: const Color(0xFFF59E0B),
      fixedOnlyColor: const Color(0xFF22C55E),
      negativeZoneFill: const Color(0xFFEF4444).withValues(
        alpha: isDark ? 0.20 : 0.14,
      ),
      negativeTextColor:
          isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
      positiveTextColor:
          isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
      gridLineColor: cs.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.55),
      zeroLineColor: const Color(0xFFEF4444).withValues(alpha: 0.72),
      tooltipBackground: isDark
          ? const Color(0xFF131820).withValues(alpha: 0.96)
          : Colors.white.withValues(alpha: 0.97),
      tooltipBorder: cs.outlineVariant,
      badgeSurface: cs.surfaceContainerHighest.withValues(alpha: 0.65),
      selectedColumnHighlight:
          cs.primary.withValues(alpha: isDark ? 0.14 : 0.08),
      selectedColumnBorder: cs.primary.withValues(alpha: isDark ? 0.45 : 0.32),
      summaryCardBackground: isDark
          ? cs.surfaceContainerHigh.withValues(alpha: 0.78)
          : cs.surfaceContainerLowest.withValues(alpha: 0.94),
      summaryCardBorder:
          cs.outlineVariant.withValues(alpha: isDark ? 0.55 : 0.78),
      selectedChipBackground: selectedChipBg,
      selectedChipForeground: selectedChipFg,
      unselectedChipForeground: cs.onSurface,
      pastBadgeBackground:
          cs.outlineVariant.withValues(alpha: isDark ? 0.36 : 0.50),
      pastBadgeForeground: cs.onSurfaceVariant,
      weekdayTileBackground: isDark
          ? cs.surfaceContainerHigh.withValues(alpha: 0.62)
          : cs.surfaceContainerLowest.withValues(alpha: 0.90),
      weekdayTileBorder:
          cs.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.70),
      weekdayTileCustomBorder:
          cs.primary.withValues(alpha: isDark ? 0.65 : 0.55),
      lowSampleNoticeBackground: const Color(0xFFF59E0B).withValues(
        alpha: isDark ? 0.16 : 0.12,
      ),
      lowSampleNoticeForeground:
          isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
      panelTitleStyle: (tt.titleSmall ?? const TextStyle(fontSize: 14))
          .copyWith(fontWeight: FontWeight.w800, color: cs.onSurface),
      panelSubtitleStyle: (tt.bodySmall ?? const TextStyle(fontSize: 12))
          .copyWith(color: cs.onSurfaceVariant),
      axisLabelStyle: (tt.labelSmall ?? const TextStyle(fontSize: 10)).copyWith(
        color: cs.onSurfaceVariant,
        fontSize: 10,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      axisBottomLabelStyle:
          (tt.labelSmall ?? const TextStyle(fontSize: 11)).copyWith(
        color: cs.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
      legendLabelStyle:
          (tt.labelSmall ?? const TextStyle(fontSize: 11)).copyWith(
        fontWeight: FontWeight.w600,
        color: cs.onSurface,
      ),
      summaryMonthStyle: (tt.labelLarge ?? const TextStyle(fontSize: 13))
          .copyWith(fontWeight: FontWeight.w800, color: cs.onSurface),
      summaryMetricLabelStyle: (tt.labelSmall ?? const TextStyle(fontSize: 10))
          .copyWith(
        color: cs.onSurfaceVariant,
        fontWeight: FontWeight.w600,
        fontSize: 10,
      ),
      summaryMetricValueStyle: (tt.labelMedium ?? const TextStyle(fontSize: 12))
          .copyWith(
        fontWeight: FontWeight.w800,
        color: cs.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      selectedChipLabelStyle: (tt.labelMedium ?? const TextStyle(fontSize: 12))
          .copyWith(fontWeight: FontWeight.w700, color: selectedChipFg),
      unselectedChipLabelStyle:
          (tt.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(
        fontWeight: FontWeight.w700,
        color: cs.onSurface,
      ),
      pastBadgeTextStyle: (tt.labelSmall ?? const TextStyle(fontSize: 10))
          .copyWith(
        color: cs.onSurfaceVariant,
        fontWeight: FontWeight.w700,
        fontSize: 10,
      ),
      weekdayShortLabelStyle: (tt.labelLarge ?? const TextStyle(fontSize: 13))
          .copyWith(fontWeight: FontWeight.w800, color: cs.onSurface),
      weekdayMetaStyle: (tt.labelSmall ?? const TextStyle(fontSize: 11))
          .copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w500),
      weekdayAmountStyle: (tt.labelLarge ?? const TextStyle(fontSize: 13))
          .copyWith(
        fontWeight: FontWeight.w800,
        color: cs.primary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      lowSampleNoticeTextStyle: (tt.bodySmall ?? const TextStyle(fontSize: 12))
          .copyWith(
        color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
        fontWeight: FontWeight.w600,
      ),
    );
  }

  /// Compact currency formatter for axis labels and callout badges.
  static String formatCompact(int minor, CurrencySpec spec) {
    final value = minor / spec.minorUnitFactor;
    final absVal = value.abs();
    final sign = value < 0 ? '-' : '';
    if (absVal >= 1000000) {
      return '$sign${spec.symbol}${(absVal / 1000000).toStringAsFixed(1)}M';
    }
    if (absVal >= 1000) {
      final k = absVal / 1000;
      final isWhole = (k - k.round()).abs() < 0.05;
      return '$sign${spec.symbol}${isWhole ? k.round().toString() : k.toStringAsFixed(1)}k';
    }
    return '$sign${spec.symbol}${absVal.round()}';
  }

  static String formatMoney(
    int minor,
    CurrencySpec spec, {
    bool showSign = false,
  }) =>
      Money(minor, spec.code).format(spec, showSign: showSign);
}
