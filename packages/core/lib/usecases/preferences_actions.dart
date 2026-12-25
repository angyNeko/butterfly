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

  /// Approves/sets **Variable 3 (Actual Limit for the Day)** for
  /// [cycleIsoDate] without overwriting **Variable 1 (User Limit)**
  /// (`dailySpendLimitMinor` / `weekdayBudgetCapsMinor`), and marks
  /// [cycleIsoDate] as confirmed so the check-in prompt will not reappear
  /// until the next reset hour.
  ///
  /// The approved per-day actual limit is stored in
  /// [AppPreferences.approvedDailyLimitsByDate] and is used for the Home
  /// gauge, widgets, HyperIsland, and Daily Limit & Overspend History report.
  Future<AppPreferences> confirmDailyLimitForCycle({
    required int dailyLimitMinor,
    required String cycleIsoDate,
    DateTime? effectiveDate,
  }) {
    final safeMinor = dailyLimitMinor < 0 ? 0 : dailyLimitMinor;
    return preferences.update((p) {
      final nextApproved = Map<String, int>.from(p.approvedDailyLimitsByDate);
      nextApproved[cycleIsoDate] = safeMinor;
      return p.copyWith(
        approvedDailyLimitsByDate: Map<String, int>.unmodifiable(nextApproved),
        lastDailyLimitConfirmedCycleDate: cycleIsoDate,
      );
    });
  }

  /// Dismisses the daily check-in for [cycleIsoDate] without approving the
  /// suggested limit, logging **Variable 1 (User Limit)** as today's actual
  /// limit in [AppPreferences.approvedDailyLimitsByDate] for the overspend
  /// report (or falling back cleanly to Variable 1 if omitted).
  Future<AppPreferences> keepCurrentDailyLimitForCycle(
    String cycleIsoDate, {
    int? userLimitMinor,
  }) {
    return preferences.update((p) {
      final nextApproved = Map<String, int>.from(p.approvedDailyLimitsByDate);
      if (userLimitMinor != null && userLimitMinor >= 0) {
        nextApproved[cycleIsoDate] = userLimitMinor;
      } else {
        nextApproved.remove(cycleIsoDate);
      }
      return p.copyWith(
        approvedDailyLimitsByDate: Map<String, int>.unmodifiable(nextApproved),
        lastDailyLimitConfirmedCycleDate: cycleIsoDate,
      );
    });
  }

  /// Clears today's confirmation flag (and optionally removes [cycleIsoDate]'s
  /// explicit approved override so **Variable 3 (Actual Limit)** falls back to
  /// **Variable 1 (User Limit)** until re-approved).
  Future<AppPreferences> clearDailyLimitConfirmation({String? cycleIsoDate}) {
    return preferences.update((p) {
      final nextApproved = Map<String, int>.from(p.approvedDailyLimitsByDate);
      if (cycleIsoDate != null) {
        nextApproved.remove(cycleIsoDate);
      }
      return p.copyWith(
        approvedDailyLimitsByDate: Map<String, int>.unmodifiable(nextApproved),
        clearLastDailyLimitConfirmedCycleDate: true,
      );
    });
  }

  /// Saves per-ISO-weekday (`1 = Mon .. 7 = Sun`) daily budget targets in
  /// minor units (`0` marks a silent day).
  Future<AppPreferences> setWeekdayBudgetCaps(Map<int, int> capsMinor) {
    final normalized = <int, int>{
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++)
        wd: (capsMinor[wd] ?? 0) < 0 ? 0 : (capsMinor[wd] ?? 0),
    };
    return preferences.update(
      (p) => p.copyWith(
        weekdayBudgetCapsMinor: Map<int, int>.unmodifiable(normalized),
      ),
    );
  }

  /// Updates the local hour (`0..23`, default `5` = 5:00 AM) at which the
  /// daily projection-based budget suggestion resets.
  Future<AppPreferences> setDailyLimitResetHour(int hour) {
    final clamped = hour.clamp(0, 23);
    return preferences.update(
      (p) => p.copyWith(dailyLimitResetHour: clamped),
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
