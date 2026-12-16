// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

/// Dedicated visual tokens for the Cash Flow Forecast page, keeping all
/// semantic chart colors, negative-zone fills, spacing, and typography
/// separated from widget and calculation logic.
class CashFlowForecastTheme {
  final Color fixedBillsColor;
  final Color loansColor;
  final Color oneOffsColor;
  final Color variableSpendColor;
  final Color inflowsColor;
  final Color activePlanColor;
  final Color breakEvenColor;
  final Color fixedOnlyColor;
  final Color negativeZoneFill;
  final Color negativeTextColor;
  final Color positiveTextColor;
  final Color gridLineColor;
  final Color zeroLineColor;
  final Color tooltipBackground;
  final Color tooltipBorder;
  final Color badgeSurface;
  final double chartHeight;
  final double cardRadius;

  const CashFlowForecastTheme({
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
    this.chartHeight = 240,
    this.cardRadius = 22,
  });

  factory CashFlowForecastTheme.of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;

    return CashFlowForecastTheme(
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
      return '$sign${spec.symbol}${(absVal / 1000).toStringAsFixed(1)}k';
    }
    return '$sign${spec.symbol}${absVal.round()}';
  }

  static String formatMoney(int minor, CurrencySpec spec, {bool showSign = false}) =>
      Money(minor, spec.code).format(spec, showSign: showSign);
}
