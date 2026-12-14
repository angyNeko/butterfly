// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/derived_models.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';

/// Shared use-case actions for updating [AppPreferences] from UI widgets
/// without reading [appPreferencesRepositoryProvider] directly.
class PreferencesActions {
  final AppPreferencesRepository preferences;

  const PreferencesActions({required this.preferences});

  /// Updates the configured first day of the week (ISO weekday 1 = Mon .. 7 = Sun).
  Future<AppPreferences> setWeekStartDay(int weekday) {
    final clamped = weekday.clamp(DateTime.monday, DateTime.sunday);
    return preferences.update((p) => p.copyWith(weekStartDay: clamped));
  }

  /// Updates the configured daily discretionary spend limit in minor units.
  Future<AppPreferences> setDailySpendLimit(int dailyLimitMinor) {
    final safeMinor = dailyLimitMinor < 0 ? 0 : dailyLimitMinor;
    return preferences.update(
      (p) => p.copyWith(dailySpendLimitMinor: safeMinor),
    );
  }
}

final preferencesActionsProvider = Provider<PreferencesActions>(
  (ref) => PreferencesActions(
    preferences: ref.watch(appPreferencesRepositoryProvider),
  ),
);
