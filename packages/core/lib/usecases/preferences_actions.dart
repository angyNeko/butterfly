// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/derived_models.dart';
import '../models/enums.dart';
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

  /// Updates the configured daily discretionary spend limit in minor units
  /// and records an effective-dated entry in [AppPreferences.dailyLimitHistory].
  Future<AppPreferences> setDailySpendLimit(
    int dailyLimitMinor, {
    DateTime? effectiveDate,
  }) {
    final safeMinor = dailyLimitMinor < 0 ? 0 : dailyLimitMinor;
    return preferences.update(
      (p) => p.withDailySpendLimit(safeMinor, effectiveDate: effectiveDate),
    );
  }

  /// Updates whether the daily spend limit counts Cash + Credit swipes (`all`)
  /// or Cash & E-Wallet only (`liquidOnly`).
  Future<AppPreferences> setDailySpendScope(DailySpendScope scope) {
    return preferences.update((p) => p.copyWith(dailySpendScope: scope));
  }

  /// Updates the default lens opened by Daily, Weekly, and Monthly reports.
  Future<AppPreferences> setDefaultReportLens(ReportLedgerLens lens) {
    return preferences.update((p) => p.copyWith(defaultReportLens: lens));
  }

  /// Persists the most recently used payment wallet/card UUID for quick logging.
  Future<AppPreferences> setLastUsedPaymentAccountUuid(String accountUuid) {
    return preferences.update(
      (p) => p.copyWith(lastUsedPaymentAccountUuid: accountUuid),
    );
  }

  /// Appends a saved 1-tap quick expense preset.
  Future<AppPreferences> addQuickExpenseTemplate(
    QuickExpenseTemplate template,
  ) {
    return preferences.update(
      (p) => p.copyWith(
        quickExpenseTemplates: [...p.quickExpenseTemplates, template],
      ),
    );
  }

  /// Removes a saved 1-tap quick expense preset by [templateId].
  Future<AppPreferences> removeQuickExpenseTemplate(String templateId) {
    return preferences.update(
      (p) => p.copyWith(
        quickExpenseTemplates: p.quickExpenseTemplates
            .where((x) => x.id != templateId)
            .toList(),
      ),
    );
  }

  /// Atomically applies First-Time Setup preferences and marks onboarding
  /// complete.
  Future<AppPreferences> completeOnboarding({
    String? appDisplayName,
    AppThemePreference? themeMode,
    String? activeCurrencyCode,
    int? dailySpendLimitMinor,
    DailySpendScope? dailySpendScope,
    bool? notificationCaptureEnabled,
    DateTime? effectiveDate,
  }) {
    return preferences.update((p) {
      var next = p;
      if (dailySpendLimitMinor != null && dailySpendLimitMinor >= 0) {
        next = next.withDailySpendLimit(
          dailySpendLimitMinor,
          effectiveDate: effectiveDate,
        );
      }
      final trimmedName = appDisplayName?.trim();
      return next.copyWith(
        appDisplayName: (trimmedName != null && trimmedName.isNotEmpty)
            ? trimmedName
            : next.appDisplayName,
        themeMode: themeMode ?? next.themeMode,
        activeCurrencyCode: activeCurrencyCode ?? next.activeCurrencyCode,
        dailySpendScope: dailySpendScope ?? next.dailySpendScope,
        notificationCaptureEnabled:
            notificationCaptureEnabled ?? next.notificationCaptureEnabled,
        hasCompletedOnboarding: true,
      );
    });
  }

  /// Re-opens the First-Time Setup wizard (e.g. from Settings).
  Future<AppPreferences> resetOnboarding() {
    return preferences.update((p) => p.copyWith(hasCompletedOnboarding: false));
  }
}

final preferencesActionsProvider = Provider<PreferencesActions>(
  (ref) => PreferencesActions(
    preferences: ref.watch(appPreferencesRepositoryProvider),
  ),
);
