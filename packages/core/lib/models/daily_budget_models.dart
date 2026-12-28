// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../utils/schedule_template.dart';
import 'ledger_models.dart';
import 'sync_meta.dart';

/// Canonical date-key and deterministic UUID helper shared across
/// `daily_budget_days`, `daily_projection_snapshots`, `daily_ledger_rollups`,
/// `DailyBudgetAdvisor`, and providers so 12:00 AM–4:59 AM activity never
/// splits budget and actuals across different dates.
abstract final class DailyBudgetDateKey {
  /// Returns the normalized calendar date (local midnight) for [date].
  static DateTime calendarDate(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Formats [date] as canonical ISO `YYYY-MM-DD`.
  static String calendarIso(DateTime date) => formatIsoDate(calendarDate(date));

  /// Returns the active budget-cycle calendar date for [now], respecting
  /// [resetHour] (`0..23`, default `5` = 5:00 AM).
  ///
  /// When local time is before [resetHour] (e.g. `00:00–04:59`), returns
  /// yesterday's calendar date so late-night spending stays attached to the
  /// active check-in cycle.
  static DateTime activeDate(DateTime now, {int resetHour = 5}) {
    final clampedHour = resetHour.clamp(0, 23);
    final base = calendarDate(now);
    if (now.hour < clampedHour) {
      return addCalendarDays(base, -1);
    }
    return base;
  }

  /// Formats [activeDate] as canonical ISO `YYYY-MM-DD`.
  static String activeIso(DateTime now, {int resetHour = 5}) =>
      formatIsoDate(activeDate(now, resetHour: resetHour));

  /// Returns the last completed past date strictly before the active date
  /// (`activeDate - 1 calendar day`). Used as the freeze/materialization
  /// boundary for both `daily_ledger_rollups` and `daily_projection_snapshots`.
  static DateTime completedThroughDate(DateTime now, {int resetHour = 5}) =>
      addCalendarDays(activeDate(now, resetHour: resetHour), -1);

  /// Formats [completedThroughDate] as canonical ISO `YYYY-MM-DD`.
  static String completedThroughIso(DateTime now, {int resetHour = 5}) =>
      formatIsoDate(completedThroughDate(now, resetHour: resetHour));

  /// Returns the inclusive [DateRange] covering all ledger spend belonging to
  /// the active budget cycle at [now]:
  /// - At/after [resetHour] (e.g. 5:00 AM–11:59 PM): `[today .. today]`.
  /// - Before [resetHour] (e.g. 12:00 AM–4:59 AM OT window):
  ///   `[activeCycleIso (yesterday) .. calendarIso (today)]` so entries posted
  ///   with today's real calendar date count immediately against the still-active
  ///   cycle's locked budget without corrupting posted `entries.date`.
  static DateRange activeSpendRange(DateTime now, {int resetHour = 5}) {
    final startIso = activeIso(now, resetHour: resetHour);
    final endIso = calendarIso(now);
    return startIso.compareTo(endIso) <= 0
        ? DateRange(startDate: startIso, endDate: endIso)
        : DateRange(startDate: endIso, endDate: startIso);
  }

  /// Normalizes a raw ISO date string (trims whitespace; extracts `YYYY-MM-DD`
  /// when possible).
  static String normalizeIso(String raw) {
    final trimmed = raw.trim();
    final parsed = parseIsoDate(trimmed);
    if (parsed != null) return formatIsoDate(parsed);
    return trimmed;
  }

  /// Deterministic primary key UUID for `daily_budget_days`:
  /// `'YYYY-MM-DD_CCY'` (e.g. `'2026-12-28_PHP'`).
  ///
  /// Ensures two devices modifying the same `(date, currencyCode)` converge on
  /// the exact same row UUID during LAN Sync LWW merge without UNIQUE conflicts.
  static String uuidFor(String isoDate, String currencyCode) =>
      '${normalizeIso(isoDate)}_${currencyCode.trim().toUpperCase()}';
}

/// Origin of a persisted `daily_budget_days` row.
enum DailyBudgetSource {
  /// Auto-seeded from the user's flat or Mon–Sun weekday template.
  template('template'),

  /// User tapped "Accept" on the projection-suggested daily limit check-in.
  acceptedSuggestion('accepted_suggestion'),

  /// User explicitly entered/adjusted a custom budget for this specific day.
  manualOverride('manual_override'),

  /// User explicitly tapped "Keep" during the daily check-in, locking their
  /// baseline User Limit for this day.
  keptUserLimit('kept_user_limit'),

  /// One-time migration from legacy `AppPreferences.approvedDailyLimitsByDate`
  /// or `dailyLimitHistory`.
  migrated('migrated');

  final String dbValue;
  const DailyBudgetSource(this.dbValue);

  static DailyBudgetSource fromDbValue(String? raw) {
    for (final v in DailyBudgetSource.values) {
      if (v.dbValue == raw) return v;
    }
    return DailyBudgetSource.template;
  }
}

/// Unified per-day budget, actual discretionary spend, and snapshotted
/// projection view for `(date, currencyCode)`.
///
/// Backed by two tables on mobile to guarantee sync safety:
/// - Synced `daily_budget_days`: holds `budgetMinor`, `userLimitMinor`,
///   `budgetSource`, `notes`, and `sync` (LWW-synced across devices).
/// - Local-only `daily_projection_snapshots`: holds `actualSpendMinor`,
///   `projectedSpendMinor`, `projectedEndingCashMinor`, and
///   `projectedAtEpochMs` so volatile actual/projection refreshes NEVER bump
///   `daily_budget_days.updated_at` or overwrite another device's manual
///   budget override during LAN Sync.
class DailyBudgetDay {
  final String uuid;
  final String date;
  final String currencyCode;

  /// Persisted daily budget in minor units from `daily_budget_days`, or `null`
  /// when only a local projection/actual snapshot exists without a budget row.
  final int? budgetMinor;

  /// Snapshot of the baseline User Limit when the budget row was saved.
  final int? userLimitMinor;

  /// Origin of the persisted `daily_budget_days` row, or `null` if no budget
  /// row exists yet.
  final DailyBudgetSource? budgetSource;

  /// Optional user note attached to this day's budget override.
  final String? notes;

  /// Strictly discretionary daily spend honoring `DailySpendScope` (excluding
  /// bills, loans, tax/statutory, and debt payments) cached in
  /// `daily_projection_snapshots`.
  final int actualSpendMinor;

  /// Snapshotted projected daily discretionary spend for this day from the
  /// Cash Flow Forecast (frozen once `date < today`).
  final int? projectedSpendMinor;

  /// Snapshotted projected ending liquid cash for this day from the Cash Flow
  /// Forecast (frozen once `date < today`).
  final int? projectedEndingCashMinor;

  /// Epoch milliseconds when [projectedSpendMinor] / [projectedEndingCashMinor]
  /// were last written.
  final int? projectedAtEpochMs;

  final SyncMeta sync;

  const DailyBudgetDay({
    required this.uuid,
    required this.date,
    required this.currencyCode,
    this.budgetMinor,
    this.userLimitMinor,
    this.budgetSource,
    this.notes,
    this.actualSpendMinor = 0,
    this.projectedSpendMinor,
    this.projectedEndingCashMinor,
    this.projectedAtEpochMs,
    this.sync = const SyncMeta(ownerId: 'local'),
  });

  /// True when a synced `daily_budget_days` row exists for this day.
  bool get hasBudgetRow => budgetMinor != null;

  /// True when the user explicitly locked or adjusted this specific day
  /// (drives forecast future overrides; excludes `template`-seeded rows).
  bool get isExplicitOverride =>
      budgetMinor != null &&
      (budgetSource == DailyBudgetSource.manualOverride ||
          budgetSource == DailyBudgetSource.acceptedSuggestion ||
          budgetSource == DailyBudgetSource.keptUserLimit);

  /// Variance: actual discretionary spend minus snapshotted projection
  /// (`null` if no projection was stored for this day).
  int? get actualVsProjectedMinor => projectedSpendMinor == null
      ? null
      : actualSpendMinor - projectedSpendMinor!;

  /// Variance: actual discretionary spend minus locked daily budget
  /// (`null` if no budget row exists for this day).
  int? get actualVsBudgetMinor =>
      budgetMinor == null ? null : actualSpendMinor - budgetMinor!;

  DailyBudgetDay copyWith({
    String? uuid,
    String? date,
    String? currencyCode,
    int? budgetMinor,
    bool clearBudget = false,
    int? userLimitMinor,
    DailyBudgetSource? budgetSource,
    String? notes,
    bool clearNotes = false,
    int? actualSpendMinor,
    int? projectedSpendMinor,
    int? projectedEndingCashMinor,
    int? projectedAtEpochMs,
    SyncMeta? sync,
  }) {
    return DailyBudgetDay(
      uuid: uuid ?? this.uuid,
      date: date ?? this.date,
      currencyCode: currencyCode ?? this.currencyCode,
      budgetMinor: clearBudget ? null : (budgetMinor ?? this.budgetMinor),
      userLimitMinor:
          clearBudget ? null : (userLimitMinor ?? this.userLimitMinor),
      budgetSource: clearBudget ? null : (budgetSource ?? this.budgetSource),
      notes: clearNotes ? null : (notes ?? this.notes),
      actualSpendMinor: actualSpendMinor ?? this.actualSpendMinor,
      projectedSpendMinor: projectedSpendMinor ?? this.projectedSpendMinor,
      projectedEndingCashMinor:
          projectedEndingCashMinor ?? this.projectedEndingCashMinor,
      projectedAtEpochMs: projectedAtEpochMs ?? this.projectedAtEpochMs,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyBudgetDay &&
          uuid == other.uuid &&
          date == other.date &&
          currencyCode == other.currencyCode &&
          budgetMinor == other.budgetMinor &&
          userLimitMinor == other.userLimitMinor &&
          budgetSource == other.budgetSource &&
          notes == other.notes &&
          actualSpendMinor == other.actualSpendMinor &&
          projectedSpendMinor == other.projectedSpendMinor &&
          projectedEndingCashMinor == other.projectedEndingCashMinor &&
          projectedAtEpochMs == other.projectedAtEpochMs &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        date,
        currencyCode,
        budgetMinor,
        userLimitMinor,
        budgetSource,
        notes,
        actualSpendMinor,
        projectedSpendMinor,
        projectedEndingCashMinor,
        projectedAtEpochMs,
        sync,
      );
}

/// Lightweight DTO written to local-only `daily_projection_snapshots` when the
/// Cash Flow Forecast snapshots `today + next 90 days` on initial load, 5:00 AM
/// reset, or explicit scenario save.
class DailyBudgetProjectionSnapshot {
  final String date;
  final String currencyCode;
  final int projectedSpendMinor;
  final int projectedEndingCashMinor;

  const DailyBudgetProjectionSnapshot({
    required this.date,
    required this.currencyCode,
    required this.projectedSpendMinor,
    required this.projectedEndingCashMinor,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyBudgetProjectionSnapshot &&
          date == other.date &&
          currencyCode == other.currencyCode &&
          projectedSpendMinor == other.projectedSpendMinor &&
          projectedEndingCashMinor == other.projectedEndingCashMinor;

  @override
  int get hashCode => Object.hash(
        date,
        currencyCode,
        projectedSpendMinor,
        projectedEndingCashMinor,
      );
}
