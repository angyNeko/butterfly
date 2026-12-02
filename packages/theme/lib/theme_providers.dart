// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

extension AppThemePreferenceX on AppThemePreference {
  ThemeMode toThemeMode() => switch (this) {
        AppThemePreference.system => ThemeMode.system,
        AppThemePreference.light => ThemeMode.light,
        AppThemePreference.dark => ThemeMode.dark,
      };
}

/// Reactive [ThemeMode] derived directly from [appPreferencesProvider].
final themeModeProvider = Provider<ThemeMode>((ref) {
  final prefs = ref.watch(appPreferencesProvider).asData?.value;
  return (prefs?.themeMode ?? AppThemePreference.system).toThemeMode();
});
