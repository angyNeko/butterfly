// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'hyper_glass.dart';

/// HyperOS 4 ("Life Aesthetics" / "Soft Light Glass") theme configuration:
/// - Crisp electric azure primary with luminous squircle cards (24dp)
/// - Deep atmospheric obsidian dark mode & soft porcelain light mode
/// - Pill-shaped buttons, translucent glass inputs, generous sheet radii (28dp)
class AppTheme {
  static const Color _seedColor = Color(0xFF2563EB);

  static ThemeData get lightTheme => _buildTheme(Brightness.light);

  static ThemeData get darkTheme => _buildTheme(Brightness.dark);

  static ThemeData get oledTheme => _buildTheme(Brightness.dark, oled: true);

  static ThemeData _buildTheme(Brightness brightness, {bool oled = false}) {
    final isDark = brightness == Brightness.dark;
    final visual = oled
        ? HyperVisualTheme.oled
        : (isDark ? HyperVisualTheme.dark : HyperVisualTheme.light);

    final baseScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: brightness,
    );

    final scheme = oled
        ? baseScheme.copyWith(
            primary: const Color(0xFF7BC8FF),
            onPrimary: const Color(0xFF0A0D12),
            primaryContainer: const Color(0xFF1A2C3D),
            onPrimaryContainer: const Color(0xFFD6EFFF),
            secondary: const Color(0xFF34D399),
            onSecondary: const Color(0xFF052419),
            secondaryContainer: const Color(0xFF28282C),
            onSecondaryContainer: Colors.white,
            surface: Colors.black,
            surfaceContainerLowest: Colors.black,
            surfaceContainerLow: const Color(0xFF141416),
            surfaceContainer: const Color(0xFF1F1F22),
            surfaceContainerHigh: const Color(0xFF262629),
            surfaceContainerHighest: const Color(0xFF2E2E32),
            outlineVariant: const Color(0xFF2C2C30),
          )
        : (isDark
            ? baseScheme.copyWith(
                primary: const Color(0xFF4C9AFF),
                onPrimary: const Color(0xFF061529),
                primaryContainer: const Color(0xFF163256),
                onPrimaryContainer: const Color(0xFFD6E8FF),
                secondary: const Color(0xFF34D399),
                onSecondary: const Color(0xFF052419),
                secondaryContainer: const Color(0xFF123329),
                onSecondaryContainer: const Color(0xFFC5F9E4),
                surface: const Color(0xFF080A0E),
                surfaceContainerLowest: const Color(0xFF05070A),
                surfaceContainerLow: const Color(0xFF131820),
                surfaceContainer: const Color(0xFF171D27),
                surfaceContainerHigh: const Color(0xFF1D2430),
                surfaceContainerHighest: const Color(0xFF242C3A),
                outlineVariant: const Color(0xFF2D3646),
              )
            : baseScheme.copyWith(
                primary: const Color(0xFF2563EB),
                onPrimary: Colors.white,
                primaryContainer: const Color(0xFFE0ECFF),
                onPrimaryContainer: const Color(0xFF0F2B66),
                secondary: const Color(0xFF0D9488),
                onSecondary: Colors.white,
                secondaryContainer: const Color(0xFFD8F5F0),
                onSecondaryContainer: const Color(0xFF063A35),
                surface: const Color(0xFFF3F5F9),
                surfaceContainerLowest: Colors.white,
                surfaceContainerLow: Colors.white,
                surfaceContainer: const Color(0xFFECEFF5),
                surfaceContainerHigh: const Color(0xFFE5E9F1),
                surfaceContainerHighest: const Color(0xFFDCE2ED),
                outlineVariant: const Color(0xFFD4DCE8),
              ));

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: visual.canvasBase,
      extensions: [visual],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness: Brightness.light,
              )
            : SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness: Brightness.dark,
              ),
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 23,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: visual.cardFill,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HyperTokens.cardRadius),
          side: visual.cardBorder.a > 0
              ? BorderSide(color: visual.cardBorder)
              : BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          side: BorderSide(
            color: oled
                ? Colors.white.withValues(alpha: 0.14)
                : HyperTokens.glassBorder(
                    brightness,
                    opacity: isDark ? 0.18 : 0.14,
                  ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: visual.frostedFill,
        indicatorColor: scheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: oled
            ? const Color(0xFF262629)
            : (isDark
                ? Colors.white.withValues(alpha: 0.14)
                : scheme.primary.withValues(alpha: 0.12)),
        selectedIconTheme: IconThemeData(
          color: oled ? Colors.white : scheme.primary,
        ),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: TextStyle(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontWeight: FontWeight.w500,
          color: scheme.onSurfaceVariant,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: oled
            ? const Color(0xFF262629)
            : (isDark ? const Color(0xFF1F2633) : const Color(0xFF141923)),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: oled
            ? const Color(0xFF1B1B1E)
            : (isDark ? const Color(0xFF161B23) : Colors.white),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HyperTokens.sheetRadius),
          side: oled
              ? BorderSide.none
              : BorderSide(color: HyperTokens.glassBorder(brightness)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: oled
            ? const Color(0xFF141416)
            : (isDark ? const Color(0xFF131820) : const Color(0xFFF8F9FC)),
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(HyperTokens.sheetRadius),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: oled
            ? const Color(0xFF1F1F22)
            : (isDark
                ? Colors.white.withValues(alpha: 0.06)
                : const Color(0xFF0F172A).withValues(alpha: 0.045)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: oled
              ? BorderSide(color: Colors.white.withValues(alpha: 0.08))
              : BorderSide(color: HyperTokens.glassBorder(brightness)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: oled
              ? BorderSide(color: Colors.white.withValues(alpha: 0.08))
              : BorderSide(color: HyperTokens.glassBorder(brightness)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        helperMaxLines: 2,
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        backgroundColor: oled
            ? const Color(0xFF262629)
            : (isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.white.withValues(alpha: 0.85)),
        selectedColor: isDark ? Colors.white : scheme.primary,
        checkmarkColor: isDark ? const Color(0xFF0B0E14) : Colors.white,
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: WidgetStateColor.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return isDark ? const Color(0xFF0B0E14) : Colors.white;
            }
            return scheme.onSurface;
          }),
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: isDark ? const Color(0xFF0B0E14) : Colors.white,
        ),
        side: oled
            ? BorderSide.none
            : BorderSide(color: HyperTokens.glassBorder(brightness)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return oled ? const Color(0xFF0A0D12) : Colors.white;
          }
          return isDark ? Colors.white70 : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return isDark
              ? Colors.white.withValues(alpha: 0.16)
              : const Color(0xFF0F172A).withValues(alpha: 0.14);
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      dividerTheme: DividerThemeData(
        color: oled
            ? Colors.white.withValues(alpha: 0.07)
            : HyperTokens.glassBorder(
                brightness,
                opacity: isDark ? 0.09 : 0.07,
              ),
        space: 1,
      ),
    );
  }
}
