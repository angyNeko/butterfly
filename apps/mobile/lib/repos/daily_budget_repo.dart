// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';
import '../db/syncable.dart';

/// Drift SQLite implementation of [DailyBudgetRepository] backed by two tables:
/// - Synced `daily_budget_days` (`SyncableTable`): per-day budgets & overrides.
/// - Local-only `daily_projection_snapshots`: strictly discretionary daily
///   actual spend (honoring [DailySpendScope]) and snapshotted daily Cash Flow
///   Forecast projections (never synced over LAN Sync, so volatile refreshes
///   cannot bump `daily_budget_days.updated_at` or win LWW conflicts).
class DriftDailyBudgetRepository implements DailyBudgetRepository {
  final AppDatabase db;

  const DriftDailyBudgetRepository(this.db);

  Future<String> _resolveCurrencyCode(String? currencyCode) async {
    final trimmed = currencyCode?.trim().toUpperCase();
    if (trimmed != null && trimmed.isNotEmpty) {
      final exists = await (db.select(db.currencies)
            ..where((t) => t.code.equals(trimmed) & t.deletedAt.isNull())
            ..limit(1))
          .getSingleOrNull();
      if (exists != null) return exists.code.toUpperCase();
    }
    final def = await (db.select(db.currencies)
          ..where((t) => t.isDefault.equals(true) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    if (def != null) return def.code.toUpperCase();
    return (trimmed != null && trimmed.isNotEmpty) ? trimmed : 'PHP';
  }

  /// Queries strictly discretionary daily spend for [isoDate] and [currencyCode]
  /// honoring [scope] (excluding bills/loans/tax/statutory/excluded-from-daily-
  /// gauge/debt repayments — identical predicate to `LedgerQueries.watchDailySpend`).
  static Future<int> computeDiscretionaryActualForDate(
    AppDatabase db, {
    required String isoDate,
    required String currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);
    final upperCcy = currencyCode.trim().toUpperCase();

    final rows = await db.customSelect(
      '''
      SELECT (p.debit_minor - p.credit_minor) AS net_minor,
             CASE
               WHEN EXISTS (
                 SELECT 1
                 FROM postings p2
                 INNER JOIN accounts a2 ON a2.uuid = p2.account_uuid
                 WHERE p2.entry_uuid = e.uuid
                   AND p2.deleted_at IS NULL
                   AND a2.nature = 'liability'
                   AND a2.is_system = 0
                   AND (
                     (p.debit_minor > p.credit_minor AND p2.credit_minor > 0)
                     OR (p.credit_minor > p.debit_minor AND p2.debit_minor > 0)
                   )
               ) THEN 1
               ELSE 0
             END AS is_credit_spend
      FROM postings p
      INNER JOIN entries e
        ON e.uuid = p.entry_uuid
       AND e.status IN ('posted', 'void')
       AND e.deleted_at IS NULL
      INNER JOIN accounts a
        ON a.uuid = p.account_uuid
      WHERE p.deleted_at IS NULL
        AND p.currency_code = ?
        AND e.date = ?
        AND a.nature = 'expense'
        AND a.tax_tag = 'none'
        AND (a.code IS NULL OR a.code != ?)
        AND NOT EXISTS (
          SELECT 1
          FROM posting_tags pt
          INNER JOIN ledger_tags lt
            ON lt.uuid = pt.tag_uuid
          WHERE pt.posting_uuid = p.uuid
            AND lt.exclude_from_daily_gauge = 1
            AND lt.deleted_at IS NULL
        )
      ''',
      variables: [
        Variable.withString(upperCcy),
        Variable.withString(normalizedIso),
        Variable.withString(SystemAccountCodes.roundingVariance),
      ],
    ).get();

    var total = 0;
    for (final row in rows) {
      final net = row.read<int>('net_minor');
      if (net == 0) continue;
      final isCredit = row.read<int>('is_credit_spend') == 1;
      if (scope == DailySpendScope.liquidOnly && isCredit) continue;
      total += net;
    }
    return total < 0 ? 0 : total;
  }

  /// Refreshes `daily_projection_snapshots.actual_spend_minor` inside an active
  /// transaction for [isoDate] only. Diffs before writing so unchanged values
  /// never bump `updated_at`, and NEVER touches `daily_budget_days`.
  static Future<void> refreshActualForDateInTx(
    AppDatabase db, {
    required String isoDate,
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);
    if (normalizedIso.isEmpty) return;

    final currenciesToRefresh = <String>{};
    if (currencyCode != null && currencyCode.trim().isNotEmpty) {
      currenciesToRefresh.add(currencyCode.trim().toUpperCase());
    } else {
      final postingCcys = await db.customSelect(
        '''
        SELECT DISTINCT p.currency_code AS ccy
        FROM postings p
        INNER JOIN entries e ON e.uuid = p.entry_uuid
        WHERE e.date = ? AND p.deleted_at IS NULL
        ''',
        variables: [Variable.withString(normalizedIso)],
      ).get();
      for (final r in postingCcys) {
        final c = r.read<String>('ccy').trim().toUpperCase();
        if (c.isNotEmpty) currenciesToRefresh.add(c);
      }
      final existingSnaps = await (db.select(db.dailyProjectionSnapshots)
            ..where((t) => t.date.equals(normalizedIso)))
          .get();
      for (final s in existingSnaps) {
        currenciesToRefresh.add(s.currencyCode.trim().toUpperCase());
      }
    }

    if (currenciesToRefresh.isEmpty) return;
    final now = nowEpochMs();

    for (final ccy in currenciesToRefresh) {
      final actualMinor = await computeDiscretionaryActualForDate(
        db,
        isoDate: normalizedIso,
        currencyCode: ccy,
        scope: scope,
      );
      final existing = await (db.select(db.dailyProjectionSnapshots)
            ..where(
              (t) => t.date.equals(normalizedIso) & t.currencyCode.equals(ccy),
            )
            ..limit(1))
          .getSingleOrNull();

      if (existing != null) {
        if (existing.actualSpendMinor == actualMinor) continue;
        await (db.update(db.dailyProjectionSnapshots)
              ..where(
                (t) =>
                    t.date.equals(normalizedIso) & t.currencyCode.equals(ccy),
              ))
            .write(
          DailyProjectionSnapshotsCompanion(
            actualSpendMinor: Value(actualMinor),
            updatedAt: Value(now),
          ),
        );
      } else if (actualMinor > 0) {
        await db.into(db.dailyProjectionSnapshots).insertOnConflictUpdate(
              DailyProjectionSnapshotsCompanion.insert(
                date: normalizedIso,
                currencyCode: ccy,
                actualSpendMinor: Value(actualMinor),
                updatedAt: Value(now),
              ),
            );
      }
    }
  }

  static DailyBudgetDay _mergeRows({
    required String date,
    required String currencyCode,
    DailyBudgetDayRow? budget,
    DailyProjectionSnapshotRow? snap,
  }) {
    final upperCcy = currencyCode.trim().toUpperCase();
    return DailyBudgetDay(
      uuid: budget?.uuid ?? DailyBudgetDateKey.uuidFor(date, upperCcy),
      date: date,
      currencyCode: upperCcy,
      budgetMinor: budget?.budgetMinor,
      userLimitMinor: budget?.userLimitMinor,
      budgetSource:
          budget == null ? null : DailyBudgetSource.fromDbValue(budget.budgetSource),
      notes: budget?.notes,
      actualSpendMinor: snap?.actualSpendMinor ?? 0,
      projectedSpendMinor: snap?.projectedSpendMinor,
      projectedEndingCashMinor: snap?.projectedEndingCashMinor,
      projectedAtEpochMs: snap?.projectedAt,
      sync: budget == null
          ? const SyncMeta(ownerId: 'local')
          : SyncMeta(
              ownerId: budget.ownerId,
              syncSeq: budget.syncSeq,
              updatedAt: budget.updatedAt,
              deletedAt: budget.deletedAt,
              syncScope: SyncScope.fromDbValue(budget.syncScope),
            ),
    );
  }

  Future<List<DailyBudgetDay>> _loadRange(
    DateRange range, {
    String? currencyCode,
  }) async {
    final targetCcy = await _resolveCurrencyCode(currencyCode);
    final startIso = DailyBudgetDateKey.normalizeIso(range.startDate);
    final endIso = DailyBudgetDateKey.normalizeIso(range.endDate);

    final budgetRows = await (db.select(db.dailyBudgetDays)
          ..where(
            (t) =>
                t.deletedAt.isNull() &
                t.currencyCode.equals(targetCcy) &
                t.date.isBiggerOrEqualValue(startIso) &
                t.date.isSmallerOrEqualValue(endIso),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.date)]))
        .get();

    final snapRows = await (db.select(db.dailyProjectionSnapshots)
          ..where(
            (t) =>
                t.currencyCode.equals(targetCcy) &
                t.date.isBiggerOrEqualValue(startIso) &
                t.date.isSmallerOrEqualValue(endIso),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.date)]))
        .get();

    final budgetByDate = {for (final b in budgetRows) b.date: b};
    final snapByDate = {for (final s in snapRows) s.date: s};
    final allDates = <String>{...budgetByDate.keys, ...snapByDate.keys}.toList()
      ..sort();

    return List<DailyBudgetDay>.unmodifiable([
      for (final d in allDates)
        _mergeRows(
          date: d,
          currencyCode: targetCcy,
          budget: budgetByDate[d],
          snap: snapByDate[d],
        ),
    ]);
  }

  @override
  Stream<List<DailyBudgetDay>> watchRange(
    DateRange range, {
    String? currencyCode,
  }) async* {
    yield await _loadRange(range, currencyCode: currencyCode);
    await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables([
        db.dailyBudgetDays,
        db.dailyProjectionSnapshots,
      ]),
    )) {
      yield await _loadRange(range, currencyCode: currencyCode);
    }
  }

  @override
  Future<DailyBudgetDay?> getDay(
    String isoDate, {
    String? currencyCode,
  }) async {
    final targetCcy = await _resolveCurrencyCode(currencyCode);
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);

    final budget = await (db.select(db.dailyBudgetDays)
          ..where(
            (t) =>
                t.deletedAt.isNull() &
                t.currencyCode.equals(targetCcy) &
                t.date.equals(normalizedIso),
          )
          ..limit(1))
        .getSingleOrNull();

    final snap = await (db.select(db.dailyProjectionSnapshots)
          ..where(
            (t) =>
                t.currencyCode.equals(targetCcy) & t.date.equals(normalizedIso),
          )
          ..limit(1))
        .getSingleOrNull();

    if (budget == null && snap == null) return null;
    return _mergeRows(
      date: normalizedIso,
      currencyCode: targetCcy,
      budget: budget,
      snap: snap,
    );
  }

  @override
  Future<void> upsertDayBudget({
    required String isoDate,
    required String currencyCode,
    required int budgetMinor,
    required int userLimitMinor,
    required DailyBudgetSource source,
    String? notes,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);
    final upperCcy = await _resolveCurrencyCode(currencyCode);
    final uuid = DailyBudgetDateKey.uuidFor(normalizedIso, upperCcy);
    final safeBudget = budgetMinor < 0 ? 0 : budgetMinor;
    final safeUser = userLimitMinor < 0 ? 0 : userLimitMinor;
    final trimmedNotes =
        (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null;

    await db.transaction(() async {
      final existing = await (db.select(db.dailyBudgetDays)
            ..where(
              (t) =>
                  t.uuid.equals(uuid) |
                  (t.currencyCode.equals(upperCcy) &
                      t.date.equals(normalizedIso)),
            )
            ..limit(1))
          .getSingleOrNull();

      // Diff before writing so unchanged rows never bump `updated_at`.
      if (existing != null &&
          existing.deletedAt == null &&
          existing.budgetMinor == safeBudget &&
          existing.userLimitMinor == safeUser &&
          existing.budgetSource == source.dbValue &&
          existing.notes == trimmedNotes) {
        return;
      }

      final now = nowEpochMs();
      await db.into(db.dailyBudgetDays).insertOnConflictUpdate(
            DailyBudgetDaysCompanion.insert(
              uuid: existing?.uuid ?? uuid,
              date: normalizedIso,
              currencyCode: upperCcy,
              budgetMinor: safeBudget,
              userLimitMinor: Value(safeUser),
              budgetSource: Value(source.dbValue),
              notes: Value(trimmedNotes),
              syncSeq: const Value(0),
              updatedAt: now,
              deletedAt: const Value(null),
            ),
          );
    });
  }

  @override
  Future<void> clearDayBudget({
    required String isoDate,
    required String currencyCode,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);
    final upperCcy = await _resolveCurrencyCode(currencyCode);

    await db.transaction(() async {
      final existing = await (db.select(db.dailyBudgetDays)
            ..where(
              (t) =>
                  t.currencyCode.equals(upperCcy) &
                  t.date.equals(normalizedIso) &
                  t.deletedAt.isNull(),
            )
            ..limit(1))
          .getSingleOrNull();
      if (existing == null) return;

      final now = nowEpochMs();
      await (db.update(db.dailyBudgetDays)
            ..where((t) => t.uuid.equals(existing.uuid)))
          .write(
        DailyBudgetDaysCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          syncSeq: const Value(0),
        ),
      );
    });
  }

  @override
  Future<void> seedDayBudgetIfAbsent({
    required String isoDate,
    required String currencyCode,
    required int budgetMinor,
    required int userLimitMinor,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);
    final upperCcy = await _resolveCurrencyCode(currencyCode);
    final uuid = DailyBudgetDateKey.uuidFor(normalizedIso, upperCcy);
    final safeBudget = budgetMinor < 0 ? 0 : budgetMinor;
    final safeUser = userLimitMinor < 0 ? 0 : userLimitMinor;

    await db.transaction(() async {
      final existing = await (db.select(db.dailyBudgetDays)
            ..where(
              (t) =>
                  t.currencyCode.equals(upperCcy) &
                  t.date.equals(normalizedIso) &
                  t.deletedAt.isNull(),
            )
            ..limit(1))
          .getSingleOrNull();
      if (existing != null) return;

      final now = nowEpochMs();
      await db.into(db.dailyBudgetDays).insertOnConflictUpdate(
            DailyBudgetDaysCompanion.insert(
              uuid: uuid,
              date: normalizedIso,
              currencyCode: upperCcy,
              budgetMinor: safeBudget,
              userLimitMinor: Value(safeUser),
              budgetSource: Value(DailyBudgetSource.template.dbValue),
              syncSeq: const Value(0),
              updatedAt: now,
              deletedAt: const Value(null),
            ),
          );
    });
  }

  @override
  Future<void> upsertProjectionSnapshots(
    List<DailyBudgetProjectionSnapshot> snapshots, {
    required String activeTodayIso,
  }) async {
    if (snapshots.isEmpty) return;
    final normalizedActiveToday =
        DailyBudgetDateKey.normalizeIso(activeTodayIso);
    final now = nowEpochMs();

    await db.transaction(() async {
      final validCcys = <String>{};
      final ccyRows = await (db.select(db.currencies)
            ..where((t) => t.deletedAt.isNull()))
          .get();
      for (final c in ccyRows) {
        validCcys.add(c.code.trim().toUpperCase());
      }

      for (final snap in snapshots) {
        final iso = DailyBudgetDateKey.normalizeIso(snap.date);
        // Freeze past days strictly before activeTodayIso.
        if (iso.compareTo(normalizedActiveToday) < 0) continue;

        final ccy = snap.currencyCode.trim().toUpperCase();
        if (!validCcys.contains(ccy)) continue;
        final safeProjSpend =
            snap.projectedSpendMinor < 0 ? 0 : snap.projectedSpendMinor;

        final existing = await (db.select(db.dailyProjectionSnapshots)
              ..where((t) => t.date.equals(iso) & t.currencyCode.equals(ccy))
              ..limit(1))
            .getSingleOrNull();

        // Diff before writing so unchanged rows do not bump `updated_at`.
        if (existing != null &&
            existing.projectedSpendMinor == safeProjSpend &&
            existing.projectedEndingCashMinor ==
                snap.projectedEndingCashMinor) {
          continue;
        }

        await db.into(db.dailyProjectionSnapshots).insertOnConflictUpdate(
              DailyProjectionSnapshotsCompanion.insert(
                date: iso,
                currencyCode: ccy,
                actualSpendMinor: Value(existing?.actualSpendMinor ?? 0),
                projectedSpendMinor: Value(safeProjSpend),
                projectedEndingCashMinor: Value(snap.projectedEndingCashMinor),
                projectedAt: Value(now),
                updatedAt: Value(now),
              ),
            );
      }
    });
  }

  @override
  Future<void> refreshActualForDate(
    String isoDate, {
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  }) async {
    final resolvedCcy =
        currencyCode == null ? null : await _resolveCurrencyCode(currencyCode);
    await db.transaction(() async {
      await refreshActualForDateInTx(
        db,
        isoDate: isoDate,
        currencyCode: resolvedCcy,
        scope: scope,
      );
    });
  }

  @override
  Future<void> refreshAllCachedActuals({
    required DailySpendScope scope,
  }) async {
    await db.transaction(() async {
      final existingSnaps = await db.select(db.dailyProjectionSnapshots).get();
      if (existingSnaps.isEmpty) return;

      final now = nowEpochMs();
      for (final snap in existingSnaps) {
        final actualMinor = await computeDiscretionaryActualForDate(
          db,
          isoDate: snap.date,
          currencyCode: snap.currencyCode,
          scope: scope,
        );
        if (snap.actualSpendMinor == actualMinor) continue;
        await (db.update(db.dailyProjectionSnapshots)
              ..where(
                (t) =>
                    t.date.equals(snap.date) &
                    t.currencyCode.equals(snap.currencyCode),
              ))
            .write(
          DailyProjectionSnapshotsCompanion(
            actualSpendMinor: Value(actualMinor),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  @override
  Future<void> ensureMigratedFromPreferences(
    AppPreferences prefs, {
    DateTime? nowOverride,
  }) async {
    final now = nowOverride ?? DateTime.now();
    final activeCcy = await _resolveCurrencyCode(prefs.activeCurrencyCode);
    final completedThroughIso = DailyBudgetDateKey.completedThroughIso(
      now,
      resetHour: prefs.dailyLimitResetHour,
    );

    await db.transaction(() async {
      // Preload existing budget rows for this currency to avoid redundant writes.
      final existingBudgetRows = await (db.select(db.dailyBudgetDays)
            ..where(
              (t) => t.currencyCode.equals(activeCcy) & t.deletedAt.isNull(),
            ))
          .get();
      final existingBudgetDates = {for (final r in existingBudgetRows) r.date};

      final nowMs = nowEpochMs();

      // 1. Migrate ALL explicit legacy `approvedDailyLimitsByDate` entries
      //    (including dates with zero ledger spend!).
      for (final entry in prefs.approvedDailyLimitsByDate.entries) {
        final iso = DailyBudgetDateKey.normalizeIso(entry.key);
        if (iso.isEmpty || existingBudgetDates.contains(iso)) continue;
        final dt = parseIsoDate(iso);
        if (dt == null) continue;
        final safeBudget = entry.value < 0 ? 0 : entry.value;
        final userLimit = prefs.userDailyLimitForDate(dt);
        await db.into(db.dailyBudgetDays).insertOnConflictUpdate(
              DailyBudgetDaysCompanion.insert(
                uuid: DailyBudgetDateKey.uuidFor(iso, activeCcy),
                date: iso,
                currencyCode: activeCcy,
                budgetMinor: safeBudget,
                userLimitMinor: Value(userLimit < 0 ? 0 : userLimit),
                budgetSource: Value(DailyBudgetSource.migrated.dbValue),
                syncSeq: const Value(0),
                updatedAt: nowMs,
                deletedAt: const Value(null),
              ),
            );
        existingBudgetDates.add(iso);
      }

      // 2. Backfill completed past days that have posted/void entries in this
      //    currency so historical reports are permanently locked against future
      //    weekday-template edits.
      final pastEntryDates = await db.customSelect(
        '''
        SELECT DISTINCT e.date AS entry_date
        FROM entries e
        INNER JOIN postings p
          ON p.entry_uuid = e.uuid
         AND p.deleted_at IS NULL
        WHERE e.deleted_at IS NULL
          AND e.status IN ('posted', 'void')
          AND p.currency_code = ?
          AND e.date <= ?
        ORDER BY e.date ASC
        ''',
        variables: [
          Variable.withString(activeCcy),
          Variable.withString(completedThroughIso),
        ],
      ).get();

      for (final row in pastEntryDates) {
        final iso = DailyBudgetDateKey.normalizeIso(row.read<String>('entry_date'));
        if (iso.isEmpty) continue;
        if (!existingBudgetDates.contains(iso)) {
          final dt = parseIsoDate(iso);
          final resolvedLimit = prefs.dailyLimitForDate(iso);
          final userLimit = dt != null
              ? prefs.userDailyLimitForDate(dt)
              : prefs.dailySpendLimitMinor;
          await db.into(db.dailyBudgetDays).insertOnConflictUpdate(
                DailyBudgetDaysCompanion.insert(
                  uuid: DailyBudgetDateKey.uuidFor(iso, activeCcy),
                  date: iso,
                  currencyCode: activeCcy,
                  budgetMinor: resolvedLimit < 0 ? 0 : resolvedLimit,
                  userLimitMinor: Value(userLimit < 0 ? 0 : userLimit),
                  budgetSource: Value(DailyBudgetSource.migrated.dbValue),
                  syncSeq: const Value(0),
                  updatedAt: nowMs,
                  deletedAt: const Value(null),
                ),
              );
          existingBudgetDates.add(iso);
        }

        // Ensure local actual_spend_minor snapshot is populated for past days.
        await refreshActualForDateInTx(
          db,
          isoDate: iso,
          currencyCode: activeCcy,
          scope: prefs.dailySpendScope,
        );
      }

      // 3. Lock the most recently completed past day (`completedThroughIso`)
      //    even if it had ₱0 spend, so changing weekday templates today does
      //    not retroactively alter yesterday's no-spend day.
      if (!existingBudgetDates.contains(completedThroughIso)) {
        final dt = parseIsoDate(completedThroughIso);
        final resolvedLimit = prefs.dailyLimitForDate(completedThroughIso);
        final userLimit = dt != null
            ? prefs.userDailyLimitForDate(dt)
            : prefs.dailySpendLimitMinor;
        await db.into(db.dailyBudgetDays).insertOnConflictUpdate(
              DailyBudgetDaysCompanion.insert(
                uuid: DailyBudgetDateKey.uuidFor(completedThroughIso, activeCcy),
                date: completedThroughIso,
                currencyCode: activeCcy,
                budgetMinor: resolvedLimit < 0 ? 0 : resolvedLimit,
                userLimitMinor: Value(userLimit < 0 ? 0 : userLimit),
                budgetSource: Value(DailyBudgetSource.template.dbValue),
                syncSeq: const Value(0),
                updatedAt: nowMs,
                deletedAt: const Value(null),
              ),
            );
      }
    });
  }
}
