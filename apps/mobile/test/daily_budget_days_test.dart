// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/native/widgets/home_widget_bridge.dart';
import 'package:butterfly_mobile/repos/daily_budget_repo.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('DailyBudgetDays schema v15, migration, sync safety & actuals', () {
    test(
      'migrates v14 -> v15 idempotently with UNIQUE(currency_code, date) index and local snapshot table',
      () async {
        final db = AppDatabase(
          NativeDatabase.memory(
            setup: (rawDb) {
              final uv = rawDb
                  .select('PRAGMA user_version;')
                  .first
                  .values
                  .first as int;
              if (uv == 0) {
                rawDb.execute('''
                  CREATE TABLE currencies (
                    uuid TEXT NOT NULL PRIMARY KEY,
                    code TEXT NOT NULL UNIQUE,
                    symbol TEXT NOT NULL,
                    minor_unit_factor INTEGER NOT NULL DEFAULT 100,
                    is_default INTEGER NOT NULL DEFAULT 0,
                    active INTEGER NOT NULL DEFAULT 1,
                    owner_id TEXT NOT NULL DEFAULT 'local',
                    sync_seq INTEGER NOT NULL DEFAULT 0,
                    updated_at INTEGER NOT NULL,
                    deleted_at INTEGER,
                    sync_scope TEXT NOT NULL DEFAULT 'global'
                  );
                  CREATE TABLE account_groups (
                    uuid TEXT NOT NULL PRIMARY KEY,
                    name TEXT NOT NULL,
                    nature TEXT NOT NULL,
                    sort_order INTEGER NOT NULL DEFAULT 0,
                    active INTEGER NOT NULL DEFAULT 1,
                    owner_id TEXT NOT NULL DEFAULT 'local',
                    sync_seq INTEGER NOT NULL DEFAULT 0,
                    updated_at INTEGER NOT NULL,
                    deleted_at INTEGER,
                    sync_scope TEXT NOT NULL DEFAULT 'global'
                  );
                  CREATE TABLE accounts (
                    uuid TEXT NOT NULL PRIMARY KEY,
                    parent_uuid TEXT,
                    provider_uuid TEXT,
                    account_group_uuid TEXT NOT NULL,
                    code TEXT,
                    name TEXT NOT NULL,
                    nature TEXT NOT NULL,
                    currency_code TEXT NOT NULL DEFAULT 'PHP',
                    tax_tag TEXT NOT NULL DEFAULT 'none',
                    opening_balance_minor INTEGER NOT NULL DEFAULT 0,
                    credit_limit_minor INTEGER,
                    statement_day INTEGER,
                    due_day INTEGER,
                    interest_rate_bps INTEGER,
                    qr_account_name TEXT,
                    qr_account_number TEXT,
                    qr_payload TEXT,
                    has_qr_image INTEGER NOT NULL DEFAULT 0,
                    archived INTEGER NOT NULL DEFAULT 0,
                    owner_id TEXT NOT NULL DEFAULT 'local',
                    sync_seq INTEGER NOT NULL DEFAULT 0,
                    updated_at INTEGER NOT NULL,
                    deleted_at INTEGER,
                    sync_scope TEXT NOT NULL DEFAULT 'global'
                  );
                  INSERT INTO currencies (uuid, code, symbol, is_default, updated_at)
                  VALUES ('c-php', 'PHP', '₱', 1, 1700000000000);
                ''');
                rawDb.execute('PRAGMA user_version = 14;');
              }
            },
          ),
        );
        addTearDown(db.close);

        final indexes = await db.customSelect(
          "SELECT name, sql FROM sqlite_master WHERE type = 'index' AND tbl_name = 'daily_budget_days'",
        ).get();
        final uniqueIdx = indexes
            .where((r) => r.read<String>('name') == 'idx_daily_budget_days_ccy_date')
            .firstOrNull;
        expect(uniqueIdx, isNotNull);
        expect(
          uniqueIdx!.readNullable<String>('sql')?.toUpperCase(),
          contains('UNIQUE'),
        );

        final snapTable = await db.customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'daily_projection_snapshots'",
        ).get();
        expect(snapTable, hasLength(1));

        // Enforces UNIQUE(currency_code, date) even with a different UUID.
        await db.customStatement(
          "INSERT INTO daily_budget_days (uuid, date, currency_code, budget_minor, user_limit_minor, budget_source, updated_at) "
          "VALUES ('u1', '2026-12-28', 'PHP', 50000, 50000, 'manual_override', 1000);",
        );
        await expectLater(
          () => db.customStatement(
            "INSERT INTO daily_budget_days (uuid, date, currency_code, budget_minor, user_limit_minor, budget_source, updated_at) "
            "VALUES ('u2', '2026-12-28', 'PHP', 60000, 50000, 'manual_override', 2000);",
          ),
          throwsA(anything),
        );
      },
    );

    test(
      '(a) migrates approvedDailyLimitsByDate entries with zero ledger spend and locks yesterday idempotently',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final repo = DriftDailyBudgetRepository(db);

        final prefs = AppPreferences(
          activeCurrencyCode: 'PHP',
          dailySpendLimitMinor: 50000,
          dailyLimitResetHour: 5,
          weekdayBudgetCapsMinor: const {
            1: 0,
            2: 60000,
            3: 60000,
            4: 60000,
            5: 75000,
            6: 0,
            7: 40000,
          },
          approvedDailyLimitsByDate: const {
            '2026-12-20': 32000, // Zero ledger spend on this date!
            '2026-12-22': 0, // Explicitly approved ₱0 silent day with zero spend!
          },
        );

        final now = DateTime(2026, 12, 28, 10, 0);
        await repo.ensureMigratedFromPreferences(prefs, nowOverride: now);

        final zeroSpendDay = await repo.getDay('2026-12-20', currencyCode: 'PHP');
        expect(zeroSpendDay, isNotNull);
        expect(zeroSpendDay!.budgetMinor, 32000);
        expect(zeroSpendDay.actualSpendMinor, 0);
        expect(zeroSpendDay.budgetSource, DailyBudgetSource.migrated);

        final silentDay = await repo.getDay('2026-12-22', currencyCode: 'PHP');
        expect(silentDay, isNotNull);
        expect(silentDay!.budgetMinor, 0);
        expect(silentDay.actualSpendMinor, 0);
        expect(silentDay.budgetSource, DailyBudgetSource.migrated);

        // Yesterday (2026-12-27, Sunday) was also locked even with zero spend.
        final yesterday = await repo.getDay('2026-12-27', currencyCode: 'PHP');
        expect(yesterday, isNotNull);
        expect(yesterday!.budgetMinor, 40000);
        expect(yesterday.budgetSource, DailyBudgetSource.template);

        // Future days are NOT seeded (keeps scenario sliders dynamic).
        final tomorrow = await repo.getDay('2026-12-29', currencyCode: 'PHP');
        expect(tomorrow, isNull);

        // Re-running migration after changing weekday caps does NOT overwrite
        // already-locked past days.
        final updatedPrefs = prefs.copyWith(
          weekdayBudgetCapsMinor: const {
            1: 99900,
            2: 99900,
            3: 99900,
            4: 99900,
            5: 99900,
            6: 99900,
            7: 99900,
          },
        );
        await repo.ensureMigratedFromPreferences(updatedPrefs, nowOverride: now);
        final yesterdayAfter =
            await repo.getDay('2026-12-27', currencyCode: 'PHP');
        expect(yesterdayAfter!.budgetMinor, 40000);
      },
    );

    test(
      'posting/voiding an entry updates actual_spend_minor only for that date and never bumps daily_budget_days.updated_at',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final budgetRepo = DriftDailyBudgetRepository(db);
        final ledgerRepo = DriftLedgerRepository(
          db,
          readBudgetResetHour: () => 5,
          readDailySpendScope: () => DailySpendScope.all,
        );

        // Create a manual budget override for 2026-12-28.
        await budgetRepo.upsertDayBudget(
          isoDate: '2026-12-28',
          currencyCode: 'PHP',
          budgetMinor: 45000,
          userLimitMinor: 50000,
          source: DailyBudgetSource.manualOverride,
          notes: 'Tight day',
        );
        final beforeRow = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();
        final originalBudgetUpdatedAt = beforeRow.updatedAt;

        // Diff-before-write: re-upserting identical budget does NOT bump updated_at.
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await budgetRepo.upsertDayBudget(
          isoDate: '2026-12-28',
          currencyCode: 'PHP',
          budgetMinor: 45000,
          userLimitMinor: 50000,
          source: DailyBudgetSource.manualOverride,
          notes: 'Tight day',
        );
        final afterNoopRow = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();
        expect(afterNoopRow.updatedAt, originalBudgetUpdatedAt);

        // Fetch seeded Cash wallet and Food expense category.
        final accounts = await (db.select(db.accounts)
              ..where((t) => t.deletedAt.isNull()))
            .get();
        final cash = accounts.firstWhere(
          (a) => a.nature == AccountNature.asset.dbValue && !a.isSystem,
        );
        final food = accounts.firstWhere(
          (a) =>
              a.nature == AccountNature.expense.dbValue &&
              !a.isSystem &&
              a.taxTag == 'none',
        );

        // Post a ₱120.00 discretionary expense on 2026-12-28.
        final entryUuid = await ledgerRepo.postEntry(
          EntryDraft(
            date: '2026-12-28',
            kind: EntryKind.expense,
            memo: 'Lunch',
            postings: [
              PostingDraft.debit(
                accountUuid: food.uuid,
                amountMinor: 12000,
                currencyCode: 'PHP',
              ),
              PostingDraft.credit(
                accountUuid: cash.uuid,
                amountMinor: 12000,
                currencyCode: 'PHP',
              ),
            ],
          ),
        );

        final dayAfterPost =
            await budgetRepo.getDay('2026-12-28', currencyCode: 'PHP');
        expect(dayAfterPost, isNotNull);
        expect(dayAfterPost!.actualSpendMinor, 12000);
        expect(dayAfterPost.budgetMinor, 45000);

        // `daily_budget_days.updated_at` MUST remain untouched!
        final budgetRowAfterPost = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();
        expect(budgetRowAfterPost.updatedAt, originalBudgetUpdatedAt);

        // Voiding the entry resets actual_spend_minor back to 0 for that day only.
        await ledgerRepo.voidAndRepost(entryUuid);
        final dayAfterVoid =
            await budgetRepo.getDay('2026-12-28', currencyCode: 'PHP');
        expect(dayAfterVoid!.actualSpendMinor, 0);
        expect(dayAfterVoid.budgetMinor, 45000);

        final budgetRowAfterVoid = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();
        expect(budgetRowAfterVoid.updatedAt, originalBudgetUpdatedAt);
      },
    );

    test(
      'upsertProjectionSnapshots freezes past days (< activeTodayIso), diffs before write, and never touches daily_budget_days',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final repo = DriftDailyBudgetRepository(db);

        // Initial snapshot on 2026-12-27 covering Dec 27 and Dec 28.
        await repo.upsertProjectionSnapshots(
          const [
            DailyBudgetProjectionSnapshot(
              date: '2026-12-27',
              currencyCode: 'PHP',
              projectedSpendMinor: 50000,
              projectedEndingCashMinor: 1000000,
            ),
            DailyBudgetProjectionSnapshot(
              date: '2026-12-28',
              currencyCode: 'PHP',
              projectedSpendMinor: 60000,
              projectedEndingCashMinor: 940000,
            ),
          ],
          activeTodayIso: '2026-12-27',
        );

        final snapDec28Initial = await (db.select(db.dailyProjectionSnapshots)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();
        final initialUpdatedAt = snapDec28Initial.updatedAt;

        // Re-running with identical values on Dec 28 must NOT bump updated_at.
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await repo.upsertProjectionSnapshots(
          const [
            DailyBudgetProjectionSnapshot(
              date: '2026-12-28',
              currencyCode: 'PHP',
              projectedSpendMinor: 60000,
              projectedEndingCashMinor: 940000,
            ),
          ],
          activeTodayIso: '2026-12-28',
        );
        final snapDec28Noop = await (db.select(db.dailyProjectionSnapshots)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();
        expect(snapDec28Noop.updatedAt, initialUpdatedAt);

        // On Dec 28, attempting to overwrite Dec 27 (now in the past) MUST be
        // ignored so Dec 27's original forecast remains frozen!
        await repo.upsertProjectionSnapshots(
          const [
            DailyBudgetProjectionSnapshot(
              date: '2026-12-27',
              currencyCode: 'PHP',
              projectedSpendMinor: 99999,
              projectedEndingCashMinor: 111111,
            ),
            DailyBudgetProjectionSnapshot(
              date: '2026-12-28',
              currencyCode: 'PHP',
              projectedSpendMinor: 55000,
              projectedEndingCashMinor: 945000,
            ),
          ],
          activeTodayIso: '2026-12-28',
        );

        final dec27 = await repo.getDay('2026-12-27', currencyCode: 'PHP');
        final dec28 = await repo.getDay('2026-12-28', currencyCode: 'PHP');
        expect(dec27!.projectedSpendMinor, 50000);
        expect(dec27.projectedEndingCashMinor, 1000000);
        expect(dec28!.projectedSpendMinor, 55000);
        expect(dec28.projectedEndingCashMinor, 945000);

        // Local snapshots must never create rows in synced `daily_budget_days`.
        final syncedRows = await db.select(db.dailyBudgetDays).get();
        expect(syncedRows, isEmpty);
      },
    );

    test(
      'canonical DailyBudgetDateKey keeps 12:00 AM–4:59 AM on the previous active cycle date',
      () {
        final lateNight = DateTime(2026, 12, 28, 2, 30);
        expect(
          DailyBudgetDateKey.activeIso(lateNight, resetHour: 5),
          '2026-12-27',
        );
        expect(
          DailyBudgetDateKey.completedThroughIso(lateNight, resetHour: 5),
          '2026-12-26',
        );

        final morning = DateTime(2026, 12, 28, 5, 0);
        expect(
          DailyBudgetDateKey.activeIso(morning, resetHour: 5),
          '2026-12-28',
        );
        expect(
          DailyBudgetDateKey.completedThroughIso(morning, resetHour: 5),
          '2026-12-27',
        );
      },
    );

    test(
      '(a) toggling DailySpendScope refreshes daily_projection_snapshots.actual_spend_minor without bumping daily_budget_days.updated_at',
      () async {
        SharedPreferences.setMockInitialValues({});
        final sp = await SharedPreferences.getInstance();
        final prefsRepo = SharedPrefsAppPreferencesRepository(sp);
        final db = AppDatabase.inMemory();
        addTearDown(db.close);

        final budgetRepo = DriftDailyBudgetRepository(db);
        final ledgerRepo = DriftLedgerRepository(
          db,
          readBudgetResetHour: () => prefsRepo.currentDailyLimitResetHour,
          readDailySpendScope: () => prefsRepo.currentDailySpendScope,
        );
        final prefsActions = PreferencesActions(
          preferences: prefsRepo,
          dailyBudget: budgetRepo,
        );

        await budgetRepo.upsertDayBudget(
          isoDate: '2026-12-28',
          currencyCode: 'PHP',
          budgetMinor: 50000,
          userLimitMinor: 50000,
          source: DailyBudgetSource.manualOverride,
        );
        final beforeBudget = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();

        final accounts = await (db.select(db.accounts)
              ..where((t) => t.deletedAt.isNull()))
            .get();
        final cash = accounts.firstWhere(
          (a) => a.nature == AccountNature.asset.dbValue && !a.isSystem,
        );
        final food = accounts.firstWhere(
          (a) =>
              a.nature == AccountNature.expense.dbValue &&
              !a.isSystem &&
              a.taxTag == 'none',
        );
        // Create a Credit Card liability account.
        final liabGroup = await (db.select(db.accountGroups)
              ..where(
                (t) =>
                    t.nature.equals(AccountNature.liability.dbValue) &
                    t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingle();
        final cardUuid = newUuidV7();
        await db.into(db.accounts).insert(
              AccountsCompanion.insert(
                uuid: cardUuid,
                accountGroupUuid: liabGroup.uuid,
                name: 'Test Credit Card',
                nature: AccountNature.liability.dbValue,
                currencyCode: 'PHP',
                updatedAt: DateTime.now().millisecondsSinceEpoch,
              ),
            );

        // Post ₱100 cash expense + ₱250 credit card expense on 2026-12-28.
        await ledgerRepo.postExpense(
          date: '2026-12-28',
          expenseAccountUuid: food.uuid,
          paymentAccountUuid: cash.uuid,
          amountMinor: 10000,
          currencyCode: 'PHP',
        );
        await ledgerRepo.postExpense(
          date: '2026-12-28',
          expenseAccountUuid: food.uuid,
          paymentAccountUuid: cardUuid,
          amountMinor: 25000,
          currencyCode: 'PHP',
        );

        final underAll =
            await budgetRepo.getDay('2026-12-28', currencyCode: 'PHP');
        expect(underAll!.actualSpendMinor, 35000);

        await Future<void>.delayed(const Duration(milliseconds: 5));
        await prefsActions.setDailySpendScope(DailySpendScope.liquidOnly);

        final underLiquidOnly =
            await budgetRepo.getDay('2026-12-28', currencyCode: 'PHP');
        expect(underLiquidOnly!.actualSpendMinor, 10000);

        // Synced daily_budget_days.updated_at MUST remain completely untouched!
        final afterLiquidBudget = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();
        expect(afterLiquidBudget.updatedAt, beforeBudget.updatedAt);

        // Switching back to DailySpendScope.all restores ₱350.00.
        await prefsActions.setDailySpendScope(DailySpendScope.all);
        final backToAll =
            await budgetRepo.getDay('2026-12-28', currencyCode: 'PHP');
        expect(backToAll!.actualSpendMinor, 35000);
        final afterAllBudget = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2026-12-28')))
            .getSingle();
        expect(afterAllBudget.updatedAt, beforeBudget.updatedAt);
      },
    );

    test(
      '(b) HyperIsland & Home Widget snapshot reads today limit from daily_budget_days over legacy SharedPreferences',
      () {
        final now = DateTime(2026, 12, 28, 14, 0);
        const prefs = AppPreferences(
          activeCurrencyCode: 'PHP',
          dailySpendLimitMinor: 90000, // Legacy ₱900 baseline
          dailyLimitResetHour: 5,
        );
        final lockedDay = DailyBudgetDay(
          uuid: '2026-12-28_PHP',
          date: '2026-12-28',
          currencyCode: 'PHP',
          budgetMinor: 32000, // Locked ₱320 in daily_budget_days
          userLimitMinor: 90000,
          budgetSource: DailyBudgetSource.manualOverride,
        );

        final jsonStr = MobileHomeWidgetBridge.buildSnapshotJson(
          accountBalances: const [],
          last7DaysSummary: const DailySpendSummary(
            startDate: '2026-12-22',
            endDate: '2026-12-28',
            currencyCode: 'PHP',
            totalMinor: 35000,
            byDateMinor: {'2026-12-28': 35000},
          ),
          monthSummary: const DailySpendSummary(
            startDate: '2026-12-01',
            endDate: '2026-12-31',
            currencyCode: 'PHP',
            totalMinor: 35000,
          ),
          peopleBalances: const [],
          monthlyDues: const [],
          prefs: prefs,
          currencySpec: CurrencySpec.php,
          activeCycleBudget: lockedDay,
          now: now,
        );

        final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
        expect(decoded['dailyLimit'], 320.0);
        expect(decoded['budgetCycleDate'], '2026-12-28');
        expect(decoded['snapshotDate'], '2026-12-28');
        expect(decoded['todayAmount'], 350.0);
        expect(decoded['isOverLimit'], isTrue);
      },
    );

    test(
      '(c) 12:00 AM–4:59 AM boundary aligns locked cycle budget with late-night posted expenses without altering ledger entry dates',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final budgetRepo = DriftDailyBudgetRepository(db);
        final ledgerRepo = DriftLedgerRepository(
          db,
          readBudgetResetHour: () => 5,
          readDailySpendScope: () => DailySpendScope.all,
        );

        final lateNight = DateTime(2026, 12, 28, 2, 15);
        final activeIso = DailyBudgetDateKey.activeIso(lateNight, resetHour: 5);
        final spendRange =
            DailyBudgetDateKey.activeSpendRange(lateNight, resetHour: 5);
        expect(activeIso, '2026-12-27');
        expect(spendRange.startDate, '2026-12-27');
        expect(spendRange.endDate, '2026-12-28');

        // Lock Dec 27's budget at ₱400.
        await budgetRepo.upsertDayBudget(
          isoDate: activeIso,
          currencyCode: 'PHP',
          budgetMinor: 40000,
          userLimitMinor: 50000,
          source: DailyBudgetSource.manualOverride,
        );

        final accounts = await (db.select(db.accounts)
              ..where((t) => t.deletedAt.isNull()))
            .get();
        final cash = accounts.firstWhere(
          (a) => a.nature == AccountNature.asset.dbValue && !a.isSystem,
        );
        final food = accounts.firstWhere(
          (a) =>
              a.nature == AccountNature.expense.dbValue &&
              !a.isSystem &&
              a.taxTag == 'none',
        );

        // Post ₱150 on Dec 27 and ₱200 at 2:15 AM on calendar Dec 28.
        final dec27Entry = await ledgerRepo.postExpense(
          date: '2026-12-27',
          expenseAccountUuid: food.uuid,
          paymentAccountUuid: cash.uuid,
          amountMinor: 15000,
          currencyCode: 'PHP',
        );
        final dec28LateEntry = await ledgerRepo.postExpense(
          date: '2026-12-28',
          expenseAccountUuid: food.uuid,
          paymentAccountUuid: cash.uuid,
          amountMinor: 20000,
          currencyCode: 'PHP',
        );

        // Posted ledger dates remain strictly untouched on their true calendar dates!
        final rows = await (db.select(db.entries)
              ..where((t) => t.uuid.isIn([dec27Entry, dec28LateEntry])))
            .get();
        final byUuid = {for (final r in rows) r.uuid: r.date};
        expect(byUuid[dec27Entry], '2026-12-27');
        expect(byUuid[dec28LateEntry], '2026-12-28');

        // Active cycle spend range sums BOTH Dec 27 + late-night Dec 28 = ₱350.
        final cycleSpend =
            await ledgerRepo.watchDailySpend(spendRange, currencyCode: 'PHP').first;
        expect(cycleSpend.totalMinor, 35000);

        // Widget / HyperIsland snapshot at 2:15 AM also shows ₱350 / ₱400 with
        // snapshotDate = '2026-12-28' (not stale) and budgetCycleDate = '2026-12-27'.
        final lockedDec27 =
            await budgetRepo.getDay(activeIso, currencyCode: 'PHP');
        final snapJson = MobileHomeWidgetBridge.buildSnapshotJson(
          accountBalances: const [],
          last7DaysSummary: cycleSpend,
          monthSummary: cycleSpend,
          peopleBalances: const [],
          monthlyDues: const [],
          prefs: const AppPreferences(dailyLimitResetHour: 5),
          currencySpec: CurrencySpec.php,
          activeCycleBudget: lockedDec27,
          now: lateNight,
        );
        final decoded = jsonDecode(snapJson) as Map<String, dynamic>;
        expect(decoded['snapshotDate'], '2026-12-28');
        expect(decoded['budgetCycleDate'], '2026-12-27');
        expect(decoded['todayAmount'], 350.0);
        expect(decoded['dailyLimit'], 400.0);
        expect(decoded['isOverLimit'], isFalse);

        // Once 5:00 AM arrives, activeSpendRange flips to Dec 28 only (₱200).
        final afterReset = DateTime(2026, 12, 28, 5, 0);
        final postResetRange =
            DailyBudgetDateKey.activeSpendRange(afterReset, resetHour: 5);
        expect(postResetRange.startDate, '2026-12-28');
        expect(postResetRange.endDate, '2026-12-28');
        final postResetSpend = await ledgerRepo
            .watchDailySpend(postResetRange, currencyCode: 'PHP')
            .first;
        expect(postResetSpend.totalMinor, 20000);
      },
    );

    test(
      '(d) per-day edit and reset-to-template isolate the target day without altering other days or templates',
      () async {
        SharedPreferences.setMockInitialValues({});
        final sp = await SharedPreferences.getInstance();
        final prefsRepo = SharedPrefsAppPreferencesRepository(sp);
        final db = AppDatabase.inMemory();
        addTearDown(db.close);

        final budgetRepo = DriftDailyBudgetRepository(db);
        final actions = PreferencesActions(
          preferences: prefsRepo,
          dailyBudget: budgetRepo,
        );

        await actions.setWeekdayBudgetCaps(const {
          1: 50000,
          2: 60000,
          3: 60000,
          4: 60000,
          5: 75000,
          6: 0,
          7: 40000,
        });

        // Edit two separate days.
        await actions.setDailyBudgetForDate(
          isoDate: '2026-12-29',
          budgetMinor: 95000,
          notes: 'Birthday dinner',
        );
        await actions.setDailyBudgetForDate(
          isoDate: '2026-12-30',
          budgetMinor: 25000,
        );

        final dec29 = await budgetRepo.getDay('2026-12-29', currencyCode: 'PHP');
        final dec30 = await budgetRepo.getDay('2026-12-30', currencyCode: 'PHP');
        expect(dec29!.budgetMinor, 95000);
        expect(dec29.isExplicitOverride, isTrue);
        expect(dec29.notes, 'Birthday dinner');
        expect(dec30!.budgetMinor, 25000);

        // Reset ONLY Dec 29 back to template.
        await actions.clearDailyBudgetForDate(isoDate: '2026-12-29');

        expect(
          await budgetRepo.getDay('2026-12-29', currencyCode: 'PHP'),
          isNull,
        );
        // Dec 30 override and weekday templates remain completely untouched!
        final dec30After =
            await budgetRepo.getDay('2026-12-30', currencyCode: 'PHP');
        expect(dec30After!.budgetMinor, 25000);
        expect(dec30After.isExplicitOverride, isTrue);

        final prefsAfter = await prefsRepo.load();
        expect(prefsAfter.weekdayBudgetCapsMinor[2], 60000);
        expect(prefsAfter.weekdayBudgetCapsMinor[5], 75000);
      },
    );

    test(
      'soft-delete tombstone re-editing (edit -> reset -> re-edit) resurrects row in place with deleted_at == null and no UNIQUE error',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);
        final repo = DriftDailyBudgetRepository(db);

        // 1. Initial manual override on 2027-01-21.
        await repo.upsertDayBudget(
          isoDate: '2027-01-21',
          currencyCode: 'PHP',
          budgetMinor: 125000,
          userLimitMinor: 70000,
          source: DailyBudgetSource.manualOverride,
          notes: 'First override',
        );
        final afterFirst = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2027-01-21')))
            .getSingle();
        expect(afterFirst.deletedAt, isNull);
        expect(afterFirst.budgetMinor, 125000);

        // 2. Reset to template -> soft-deletes with tombstone (`deleted_at != null`).
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await repo.clearDayBudget(isoDate: '2027-01-21', currencyCode: 'PHP');
        final afterReset = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2027-01-21')))
            .getSingle();
        expect(afterReset.deletedAt, isNotNull);
        expect(afterReset.updatedAt, greaterThan(afterFirst.updatedAt));
        expect(await repo.getDay('2027-01-21', currencyCode: 'PHP'), isNull);

        // 3. Re-edit the exact same (currency_code, date) -> resurrects in place!
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await repo.upsertDayBudget(
          isoDate: '2027-01-21',
          currencyCode: 'PHP',
          budgetMinor: 95000,
          userLimitMinor: 70000,
          source: DailyBudgetSource.manualOverride,
          notes: 'Resurrected override',
        );

        final allRows = await (db.select(db.dailyBudgetDays)
              ..where((t) => t.date.equals('2027-01-21')))
            .get();
        expect(allRows, hasLength(1));
        final resurrected = allRows.single;
        expect(resurrected.uuid, '2027-01-21_PHP');
        expect(resurrected.deletedAt, isNull);
        expect(resurrected.budgetMinor, 95000);
        expect(resurrected.budgetSource, DailyBudgetSource.manualOverride.dbValue);
        expect(resurrected.notes, 'Resurrected override');
        expect(resurrected.updatedAt, greaterThan(afterReset.updatedAt));

        final viaGetDay = await repo.getDay('2027-01-21', currencyCode: 'PHP');
        expect(viaGetDay, isNotNull);
        expect(viaGetDay!.budgetMinor, 95000);
        expect(viaGetDay.isExplicitOverride, isTrue);
      },
    );
  });
}
