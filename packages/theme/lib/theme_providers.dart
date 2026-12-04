// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_theme.dart';

extension AppThemePreferenceX on AppThemePreference {
  ThemeMode toThemeMode() => switch (this) {
        AppThemePreference.system => ThemeMode.system,
        AppThemePreference.light => ThemeMode.light,
        AppThemePreference.dark => ThemeMode.dark,
        AppThemePreference.oled => ThemeMode.dark,
      };
}

/// Reactive [ThemeMode] derived directly from [appPreferencesProvider].
final themeModeProvider = Provider<ThemeMode>((ref) {
  final prefs = ref.watch(appPreferencesProvider).asData?.value;
  return (prefs?.themeMode ?? AppThemePreference.system).toThemeMode();
});

/// Reactive dark [ThemeData] switching between standard Dark and True OLED.
final darkThemeProvider = Provider<ThemeData>((ref) {
  final prefs = ref.watch(appPreferencesProvider).asData?.value;
  return prefs?.themeMode == AppThemePreference.oled
      ? AppTheme.oledTheme
      : AppTheme.darkTheme;
});
