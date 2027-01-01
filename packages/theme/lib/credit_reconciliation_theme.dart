// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

import 'forecast_theme.dart';
import 'hyper_glass.dart';

/// Dedicated visual tokens for credit/BNPL due settlement selectors, existing
/// debt-payment link banners, and schedule-vs-ledger drift reconciliation UI.
///
/// Consumed exclusively by widgets in `credit_reconciliation_widgets.dart` so
/// `packages/ui/compact` and `packages/ui/wide` stay completely free of inline
/// styling.
class CreditReconciliationTheme {
  final Color settleAccent;
  final Color settleSurface;
  final Color settleBorder;
  final Color settleSelectedSurface;
  final Color settleSelectedBorder;
  final Color matchBadgeBackground;
  final Color matchBadgeForeground;

  final Color linkAccent;
  final Color linkSurface;
  final Color linkBorder;

  final Color driftAccent;
  final Color driftSurface;
  final Color driftBorder;
  final Color driftRowSurface;
  final Color driftRowBorder;
  final Color driftBadgeBackground;
  final Color driftBadgeForeground;

  final Color mutedText;
  final Color dividerColor;

  final double cardRadius;
  final double itemRadius;
  final double badgeRadius;
  final EdgeInsets cardPadding;
  final EdgeInsets itemPadding;
  final EdgeInsets badgePadding;
  final double sectionGap;
  final double itemGap;

  final TextStyle titleStyle;
  final TextStyle subtitleStyle;
  final TextStyle itemTitleStyle;
  final TextStyle itemMetaStyle;
  final TextStyle amountStyle;
  final TextStyle badgeStyle;
  final TextStyle actionLabelStyle;

  const CreditReconciliationTheme({
    required this.settleAccent,
    required this.settleSurface,
    required this.settleBorder,
    required this.settleSelectedSurface,
    required this.settleSelectedBorder,
    required this.matchBadgeBackground,
    required this.matchBadgeForeground,
    required this.linkAccent,
    required this.linkSurface,
    required this.linkBorder,
    required this.driftAccent,
    required this.driftSurface,
    required this.driftBorder,
    required this.driftRowSurface,
    required this.driftRowBorder,
    required this.driftBadgeBackground,
    required this.driftBadgeForeground,
    required this.mutedText,
    required this.dividerColor,
    required this.cardRadius,
    required this.itemRadius,
    required this.badgeRadius,
    required this.cardPadding,
    required this.itemPadding,
    required this.badgePadding,
    required this.sectionGap,
    required this.itemGap,
    required this.titleStyle,
    required this.subtitleStyle,
    required this.itemTitleStyle,
    required this.itemMetaStyle,
    required this.amountStyle,
    required this.badgeStyle,
    required this.actionLabelStyle,
  });

  /// Formats integer minor units with currency symbol and thousands separators.
  static String formatMoney(int minor, CurrencySpec spec) =>
      CashFlowForecastTheme.formatMoney(minor, spec);

  /// Confirmation dialog copy shown when cancelling (voiding) a transaction.
  static String voidTransactionDialogBody({int linkedDueCount = 0}) {
    const base =
        'This undoes the amounts so your balances stay accurate while keeping your history intact.';
    if (linkedDueCount <= 0) return base;
    if (linkedDueCount == 1) {
      return '$base The linked scheduled due will also be reopened as unpaid.';
    }
    return '$base The $linkedDueCount linked scheduled dues will also be reopened as unpaid.';
  }

  /// Resolves adaptive light/dark/OLED tokens from [context].
  factory CreditReconciliationTheme.of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final visual = HyperVisualTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isOled = visual.isOled;

    final settleAccent =
        isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final linkAccent =
        isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
    final driftAccent =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

    final baseSurface = isOled
        ? const Color(0xFF121214)
        : (isDark ? const Color(0xFF141A24) : scheme.surfaceContainerLowest);

    return CreditReconciliationTheme(
      settleAccent: settleAccent,
      settleSurface: settleAccent.withValues(alpha: isOled ? 0.08 : 0.09),
      settleBorder: settleAccent.withValues(alpha: isDark ? 0.30 : 0.24),
      settleSelectedSurface:
          settleAccent.withValues(alpha: isOled ? 0.18 : 0.16),
      settleSelectedBorder: settleAccent.withValues(alpha: isDark ? 0.65 : 0.55),
      matchBadgeBackground: linkAccent.withValues(alpha: 0.16),
      matchBadgeForeground: linkAccent,
      linkAccent: linkAccent,
      linkSurface: linkAccent.withValues(alpha: isOled ? 0.10 : 0.11),
      linkBorder: linkAccent.withValues(alpha: isDark ? 0.36 : 0.30),
      driftAccent: driftAccent,
      driftSurface: driftAccent.withValues(alpha: isOled ? 0.08 : 0.10),
      driftBorder: driftAccent.withValues(alpha: isDark ? 0.38 : 0.32),
      driftRowSurface: baseSurface,
      driftRowBorder: scheme.outlineVariant.withValues(alpha: isDark ? 0.6 : 0.8),
      driftBadgeBackground: driftAccent.withValues(alpha: 0.16),
      driftBadgeForeground: driftAccent,
      mutedText: scheme.onSurfaceVariant,
      dividerColor: scheme.outlineVariant.withValues(alpha: 0.55),
      cardRadius: 14,
      itemRadius: 12,
      badgeRadius: 99,
      cardPadding: const EdgeInsets.all(12),
      itemPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      badgePadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      sectionGap: 10,
      itemGap: 8,
      titleStyle: (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
      ),
      subtitleStyle: (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
        color: scheme.onSurfaceVariant,
      ),
      itemTitleStyle:
          (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      itemMetaStyle: (theme.textTheme.labelSmall ?? const TextStyle()).copyWith(
        color: scheme.onSurfaceVariant,
        fontWeight: FontWeight.w500,
      ),
      amountStyle: (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      badgeStyle: (theme.textTheme.labelSmall ?? const TextStyle()).copyWith(
        fontWeight: FontWeight.w800,
        fontSize: 10.5,
      ),
      actionLabelStyle:
          (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
        fontWeight: FontWeight.w800,
      ),
    );
  }
}
