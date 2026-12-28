// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/daily_budget_models.dart';
import '../models/derived_models.dart';
import '../models/enums.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';
import '../utils/schedule_template.dart';

/// Shared use-case actions for updating [AppPreferences] from UI widgets
/// without reading [appPreferencesRepositoryProvider] directly.
class PreferencesActions {
  final AppPreferencesRepository preferences;
  final DailyBudgetRepository dailyBudget;

  const PreferencesActions({
    required this.preferences,
    this.dailyBudget = const NoopDailyBudgetRepository(),
  });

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
    DailyBudgetSource source = DailyBudgetSource.acceptedSuggestion,
    String? notes,
  }) async {
    final safeMinor = dailyLimitMinor < 0 ? 0 : dailyLimitMinor;
    final normalizedIso = DailyBudgetDateKey.normalizeIso(cycleIsoDate);
    final updated = await preferences.update((p) {
      final nextApproved = Map<String, int>.from(p.approvedDailyLimitsByDate);
      nextApproved[normalizedIso] = safeMinor;
      return p.copyWith(
        approvedDailyLimitsByDate: Map<String, int>.unmodifiable(nextApproved),
        lastDailyLimitConfirmedCycleDate: normalizedIso,
      );
    });
    final cycleDt = parseIsoDate(normalizedIso) ?? DateTime.now();
    await dailyBudget.upsertDayBudget(
      isoDate: normalizedIso,
      currencyCode: updated.activeCurrencyCode,
      budgetMinor: safeMinor,
      userLimitMinor: updated.userDailyLimitForDate(cycleDt),
      source: source,
      notes: notes,
    );
    return updated;
  }

  /// Dismisses the daily check-in for [cycleIsoDate] without approving the
  /// suggested limit, locking **Variable 1 (User Limit)** as today's budget in
  /// `daily_budget_days` (and legacy `approvedDailyLimitsByDate`) for the
  /// overspend report.
  Future<AppPreferences> keepCurrentDailyLimitForCycle(
    String cycleIsoDate, {
    int? userLimitMinor,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(cycleIsoDate);
    final updated = await preferences.update((p) {
      final nextApproved = Map<String, int>.from(p.approvedDailyLimitsByDate);
      if (userLimitMinor != null && userLimitMinor >= 0) {
        nextApproved[normalizedIso] = userLimitMinor;
      } else {
        nextApproved.remove(normalizedIso);
      }
      return p.copyWith(
        approvedDailyLimitsByDate: Map<String, int>.unmodifiable(nextApproved),
        lastDailyLimitConfirmedCycleDate: normalizedIso,
      );
    });
    final cycleDt = parseIsoDate(normalizedIso) ?? DateTime.now();
    final baseline = updated.userDailyLimitForDate(cycleDt);
    final effective =
        (userLimitMinor != null && userLimitMinor >= 0) ? userLimitMinor : baseline;
    await dailyBudget.upsertDayBudget(
      isoDate: normalizedIso,
      currencyCode: updated.activeCurrencyCode,
      budgetMinor: effective,
      userLimitMinor: baseline,
      source: DailyBudgetSource.keptUserLimit,
    );
    return updated;
  }

  /// Clears today's confirmation flag (and optionally removes [cycleIsoDate]'s
  /// explicit approved override from `daily_budget_days` so **Variable 3
  /// (Actual Limit)** falls back to **Variable 1 (User Limit)** until
  /// re-approved).
  Future<AppPreferences> clearDailyLimitConfirmation({
    String? cycleIsoDate,
  }) async {
    final normalizedIso =
        cycleIsoDate == null ? null : DailyBudgetDateKey.normalizeIso(cycleIsoDate);
    final updated = await preferences.update((p) {
      final nextApproved = Map<String, int>.from(p.approvedDailyLimitsByDate);
      if (normalizedIso != null) {
        nextApproved.remove(normalizedIso);
      }
      return p.copyWith(
        approvedDailyLimitsByDate: Map<String, int>.unmodifiable(nextApproved),
        clearLastDailyLimitConfirmedCycleDate: true,
      );
    });
    if (normalizedIso != null) {
      await dailyBudget.clearDayBudget(
        isoDate: normalizedIso,
        currencyCode: updated.activeCurrencyCode,
      );
    }
    return updated;
  }

  /// Adjusts a single day's locked budget in `daily_budget_days` without
  /// touching any other day or overwriting global/weekday templates.
  Future<void> setDailyBudgetForDate({
    required String isoDate,
    required int budgetMinor,
    String? currencyCode,
    String? notes,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);
    final safeMinor = budgetMinor < 0 ? 0 : budgetMinor;
    final prefs = await preferences.load();
    final ccy = (currencyCode ?? prefs.activeCurrencyCode).trim().toUpperCase();
    final dt = parseIsoDate(normalizedIso) ?? DateTime.now();
    await dailyBudget.upsertDayBudget(
      isoDate: normalizedIso,
      currencyCode: ccy,
      budgetMinor: safeMinor,
      userLimitMinor: prefs.userDailyLimitForDate(dt),
      source: DailyBudgetSource.manualOverride,
      notes: notes,
    );
  }

  /// Clears a single day's explicit override in `daily_budget_days` (and legacy
  /// `approvedDailyLimitsByDate`) so that day reverts to the active template
  /// without altering any other day or global/weekday templates.
  Future<void> clearDailyBudgetForDate({
    required String isoDate,
    String? currencyCode,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);
    final prefs = await preferences.load();
    final ccy = (currencyCode ?? prefs.activeCurrencyCode).trim().toUpperCase();
    if (prefs.approvedDailyLimitsByDate.containsKey(normalizedIso) ||
        prefs.lastDailyLimitConfirmedCycleDate == normalizedIso) {
      await preferences.update((p) {
        final nextApproved = Map<String, int>.from(p.approvedDailyLimitsByDate)
          ..remove(normalizedIso);
        return p.copyWith(
          approvedDailyLimitsByDate: Map<String, int>.unmodifiable(nextApproved),
          clearLastDailyLimitConfirmedCycleDate:
              p.lastDailyLimitConfirmedCycleDate == normalizedIso,
        );
      });
    }
    await dailyBudget.clearDayBudget(
      isoDate: normalizedIso,
      currencyCode: ccy,
    );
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
  Future<AppPreferences> setDailySpendScope(DailySpendScope scope) async {
    final updated = await preferences.update(
      (p) => p.copyWith(dailySpendScope: scope),
    );
    await dailyBudget.refreshAllCachedActuals(scope: scope);
    return updated;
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
  }) async {
    final updated = await preferences.update((p) {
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
    if (dailySpendScope != null) {
      await dailyBudget.refreshAllCachedActuals(scope: dailySpendScope);
    }
    return updated;
  }

  /// Re-opens the First-Time Setup wizard (e.g. from Settings).
  Future<AppPreferences> resetOnboarding() {
    return preferences.update((p) => p.copyWith(hasCompletedOnboarding: false));
  }
}

final preferencesActionsProvider = Provider<PreferencesActions>(
  (ref) => PreferencesActions(
    preferences: ref.watch(appPreferencesRepositoryProvider),
    dailyBudget: ref.watch(dailyBudgetRepositoryProvider),
  ),
);
