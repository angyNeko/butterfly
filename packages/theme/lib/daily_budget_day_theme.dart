// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

/// Dedicated visual tokens for per-day budget source pills (`Custom` / `Locked`
/// vs. `Template`), **Projected vs. Actual** variance badges, Weekly day-by-day
/// budget rows, and the per-day budget editor sheet.
///
/// Keeps all colors, typography, radii, and spacing strictly inside
/// `packages/theme` so `packages/ui/compact` and `packages/ui/wide` stay free
/// of inline styling.
class DailyBudgetDayTheme {
  // Source pill colors (Custom / Locked vs. Template)
  final Color customPillBackground;
  final Color customPillForeground;
  final Color customPillBorder;
  final Color templatePillBackground;
  final Color templatePillForeground;
  final Color templatePillBorder;

  // Projected vs. Actual variance colors
  final Color underProjectionBackground;
  final Color underProjectionForeground;
  final Color underProjectionBorder;
  final Color overProjectionBackground;
  final Color overProjectionForeground;
  final Color overProjectionBorder;
  final Color neutralProjectionBackground;
  final Color neutralProjectionForeground;
  final Color neutralProjectionBorder;

  // Interactive & surface colors
  final Color editActionBackground;
  final Color editActionForeground;
  final Color editActionBorder;
  final Color rowDividerColor;
  final Color activeRowBackground;
  final Color sheetHandleColor;
  final Color noteHintBackground;
  final Color noteHintForeground;

  // Spacing & geometry tokens
  final double pillRadius;
  final EdgeInsets pillPadding;
  final double inlineGap;
  final double rowGap;
  final double sectionGap;
  final EdgeInsets rowPadding;
  final EdgeInsets cardPadding;
  final double sheetRadius;
  final EdgeInsets sheetPadding;

  // Typography tokens
  final TextStyle pillTextStyle;
  final TextStyle varianceTextStyle;
  final TextStyle projectedMetaStyle;
  final TextStyle dayTitleStyle;
  final TextStyle daySubtitleStyle;
  final TextStyle amountValueStyle;
  final TextStyle editActionTextStyle;
  final TextStyle sheetTitleStyle;
  final TextStyle sheetSubtitleStyle;
  final TextStyle resetActionTextStyle;

  const DailyBudgetDayTheme({
    required this.customPillBackground,
    required this.customPillForeground,
    required this.customPillBorder,
    required this.templatePillBackground,
    required this.templatePillForeground,
    required this.templatePillBorder,
    required this.underProjectionBackground,
    required this.underProjectionForeground,
    required this.underProjectionBorder,
    required this.overProjectionBackground,
    required this.overProjectionForeground,
    required this.overProjectionBorder,
    required this.neutralProjectionBackground,
    required this.neutralProjectionForeground,
    required this.neutralProjectionBorder,
    required this.editActionBackground,
    required this.editActionForeground,
    required this.editActionBorder,
    required this.rowDividerColor,
    required this.activeRowBackground,
    required this.sheetHandleColor,
    required this.noteHintBackground,
    required this.noteHintForeground,
    this.pillRadius = 999.0,
    this.pillPadding = const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    this.inlineGap = 6.0,
    this.rowGap = 10.0,
    this.sectionGap = 12.0,
    this.rowPadding = const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
    this.cardPadding = const EdgeInsets.all(16),
    this.sheetRadius = 24.0,
    this.sheetPadding = const EdgeInsets.fromLTRB(20, 12, 20, 24),
    required this.pillTextStyle,
    required this.varianceTextStyle,
    required this.projectedMetaStyle,
    required this.dayTitleStyle,
    required this.daySubtitleStyle,
    required this.amountValueStyle,
    required this.editActionTextStyle,
    required this.sheetTitleStyle,
    required this.sheetSubtitleStyle,
    required this.resetActionTextStyle,
  });

  factory DailyBudgetDayTheme.of(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tt = theme.textTheme;

    const customAccent = Color(0xFF6366F1); // Indigo
    final customFg = isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA);
    final templateFg = cs.onSurfaceVariant;

    const underAccent = Color(0xFF10B981); // Emerald
    final underFg = isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    const overAccent = Color(0xFFEF4444); // Rose / Red
    final overFg = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
    const neutralAccent = Color(0xFF0EA5E9); // Sky
    final neutralFg =
        isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1);

    return DailyBudgetDayTheme(
      customPillBackground: customAccent.withValues(alpha: isDark ? 0.22 : 0.12),
      customPillForeground: customFg,
      customPillBorder: customAccent.withValues(alpha: isDark ? 0.45 : 0.28),
      templatePillBackground:
          cs.onSurface.withValues(alpha: isDark ? 0.08 : 0.06),
      templatePillForeground: templateFg,
      templatePillBorder: cs.onSurface.withValues(alpha: isDark ? 0.14 : 0.10),
      underProjectionBackground:
          underAccent.withValues(alpha: isDark ? 0.20 : 0.11),
      underProjectionForeground: underFg,
      underProjectionBorder:
          underAccent.withValues(alpha: isDark ? 0.42 : 0.28),
      overProjectionBackground:
          overAccent.withValues(alpha: isDark ? 0.20 : 0.11),
      overProjectionForeground: overFg,
      overProjectionBorder: overAccent.withValues(alpha: isDark ? 0.42 : 0.28),
      neutralProjectionBackground:
          neutralAccent.withValues(alpha: isDark ? 0.18 : 0.10),
      neutralProjectionForeground: neutralFg,
      neutralProjectionBorder:
          neutralAccent.withValues(alpha: isDark ? 0.36 : 0.24),
      editActionBackground: cs.primary.withValues(alpha: isDark ? 0.18 : 0.10),
      editActionForeground: cs.primary,
      editActionBorder: cs.primary.withValues(alpha: isDark ? 0.36 : 0.24),
      rowDividerColor: cs.onSurface.withValues(alpha: isDark ? 0.08 : 0.07),
      activeRowBackground: cs.primary.withValues(alpha: isDark ? 0.10 : 0.05),
      sheetHandleColor: cs.onSurfaceVariant.withValues(alpha: 0.32),
      noteHintBackground: cs.surfaceContainerHighest.withValues(alpha: 0.55),
      noteHintForeground: cs.onSurfaceVariant,
      pillTextStyle: (tt.labelSmall ?? const TextStyle(fontSize: 10)).copyWith(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.2,
      ),
      varianceTextStyle:
          (tt.labelSmall ?? const TextStyle(fontSize: 11)).copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      projectedMetaStyle:
          (tt.labelSmall ?? const TextStyle(fontSize: 11)).copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: cs.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      dayTitleStyle: (tt.bodyMedium ?? const TextStyle(fontSize: 14)).copyWith(
        fontWeight: FontWeight.w800,
        color: cs.onSurface,
      ),
      daySubtitleStyle:
          (tt.labelSmall ?? const TextStyle(fontSize: 11.5)).copyWith(
        fontWeight: FontWeight.w600,
        color: cs.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      amountValueStyle:
          (tt.bodyMedium ?? const TextStyle(fontSize: 14)).copyWith(
        fontWeight: FontWeight.w800,
        color: cs.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      editActionTextStyle:
          (tt.labelSmall ?? const TextStyle(fontSize: 11.5)).copyWith(
        fontWeight: FontWeight.w800,
        color: cs.primary,
      ),
      sheetTitleStyle:
          (tt.titleMedium ?? const TextStyle(fontSize: 18)).copyWith(
        fontWeight: FontWeight.w900,
        color: cs.onSurface,
      ),
      sheetSubtitleStyle:
          (tt.bodySmall ?? const TextStyle(fontSize: 12.5)).copyWith(
        fontWeight: FontWeight.w600,
        color: cs.onSurfaceVariant,
      ),
      resetActionTextStyle:
          (tt.labelLarge ?? const TextStyle(fontSize: 13)).copyWith(
        fontWeight: FontWeight.w700,
        color: cs.error,
      ),
    );
  }

  /// Formats a minor-unit amount with currency symbol using [Money.format].
  static String formatMinor(int minor, CurrencySpec spec) =>
      Money(minor, spec.code).format(spec);

  /// Formats a compact amount for tight badges (`₱1.2k`, `₱450`).
  static String formatCompact(int minor, CurrencySpec spec) {
    final neg = minor < 0;
    final major = minor.abs() / spec.minorUnitFactor;
    final sign = neg ? '-' : '';
    if (major >= 1000000) {
      return '$sign${spec.symbol}${(major / 1000000).toStringAsFixed(1)}M';
    }
    if (major >= 1000) {
      final k = major / 1000;
      return '$sign${spec.symbol}${k.toStringAsFixed(k >= 10 ? 0 : 1)}k';
    }
    final decimals = spec.decimalDigits;
    if (decimals == 0 || major == major.roundToDouble()) {
      return '$sign${spec.symbol}${major.round()}';
    }
    return '$sign${spec.symbol}${major.toStringAsFixed(decimals)}';
  }
}
