// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/repos/forecast_repo.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Forecast v12 -> v13 migration & Day-by-Day persistence', () {
    test(
      'migrates v12 projection_scenarios to v13 adding weekday_caps_minor_json and preserving existing rows',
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
                  CREATE TABLE projection_scenarios (
                    uuid TEXT NOT NULL PRIMARY KEY,
                    name TEXT NOT NULL DEFAULT 'Primary Plan',
                    horizon_months INTEGER NOT NULL DEFAULT 6,
                    variable_mode TEXT NOT NULL DEFAULT 'weekday_split',
                    opening_cash_override_minor INTEGER,
                    net_pay_per_cutoff_override_minor INTEGER,
                    base_salary_monthly_minor INTEGER,
                    first_payday_day INTEGER,
                    second_payday_day INTEGER,
                    lookback_days INTEGER NOT NULL DEFAULT 30,
                    flat_daily_cap_minor INTEGER NOT NULL DEFAULT 50000,
                    flat_monthly_cap_minor INTEGER NOT NULL DEFAULT 1500000,
                    high_day_cap_minor INTEGER NOT NULL DEFAULT 70000,
                    low_day_cap_minor INTEGER NOT NULL DEFAULT 20000,
                    high_spend_weekdays_json TEXT NOT NULL DEFAULT '[2,3,4,5]',
                    show_fixed_only_curve INTEGER NOT NULL DEFAULT 0,
                    updated_at INTEGER NOT NULL DEFAULT 0
                  );
                ''');
                rawDb.execute('''
                  INSERT INTO projection_scenarios (
                    uuid, name, horizon_months, variable_mode,
                    high_day_cap_minor, low_day_cap_minor, high_spend_weekdays_json, updated_at
                  ) VALUES (
                    'default_scenario', 'Existing Plan', 12, 'weekday_split',
                    80000, 15000, '[1,3,5]', 1700000000000
                  );
                ''');
                rawDb.execute('PRAGMA user_version = 12;');
              }
            },
          ),
        );
        addTearDown(db.close);

        // Trigger schema open & v12 -> v13 migration.
        final cols = (await db
                .customSelect('PRAGMA table_info(projection_scenarios)')
                .get())
            .map((r) => r.read<String>('name'))
            .toSet();
        expect(cols, contains('weekday_caps_minor_json'));

        final repo = DriftForecastRepository(db);
        final loaded = await repo.watchScenario().first;
        expect(loaded.name, 'Existing Plan');
        expect(loaded.horizonMonths, 12);
        expect(loaded.variableMode, VariableSpendMode.weekdaySplit);
        expect(loaded.weekdayCapsMinor, isNull);

        // Save Day-by-Day with custom per-weekday amounts and verify round-trip.
        const customCaps = <int, int>{
          DateTime.monday: 20000,
          DateTime.tuesday: 25000,
          DateTime.wednesday: 30000,
          DateTime.thursday: 35000,
          DateTime.friday: 60000,
          DateTime.saturday: 75000,
          DateTime.sunday: 40000,
        };
        await repo.saveScenario(
          loaded.copyWith(
            variableMode: VariableSpendMode.dayByDay,
            weekdayCapsMinor: customCaps,
          ),
        );

        final savedDayByDay = await repo.watchScenario().first;
        expect(savedDayByDay.variableMode, VariableSpendMode.dayByDay);
        expect(savedDayByDay.weekdayCapsMinor, customCaps);

        // Reset back to live historical actuals (null JSON).
        await repo.saveScenario(
          savedDayByDay.copyWith(clearWeekdayCapsMinor: true),
        );
        final reset = await repo.watchScenario().first;
        expect(reset.variableMode, VariableSpendMode.dayByDay);
        expect(reset.weekdayCapsMinor, isNull);
      },
    );

    test(
      'DriftLedgerRepository.watchVariableSpendRunRate computes per-weekday averages, clamps negative days, and excludes non-discretionary items',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);

        // Seed masterdata by reading accounts & groups so onCreate runs.
        final accounts = await db.select(db.accounts).get();
        final groups = await db.select(db.accountGroups).get();
        final groupNamesByUuid = {
          for (final g in groups) g.uuid: g.name.toLowerCase(),
        };
        final cashAcc = accounts.firstWhere(
          (a) => a.nature == 'asset',
        );
        final foodExpenseAcc = accounts.firstWhere(
          (a) {
            final gName = groupNamesByUuid[a.accountGroupUuid];
            return a.nature == 'expense' &&
                a.taxTag == 'none' &&
                a.code != SystemAccountCodes.roundingVariance &&
                a.name.toLowerCase() != 'bills & utilities' &&
                a.name.toLowerCase() != 'rounding & truth variance' &&
                gName != 'bills & subscriptions' &&
                gName != 'bills & utilities';
          },
        );
        final billsAcc = accounts.firstWhere(
          (a) =>
              a.name.toLowerCase() == 'bills & utilities' ||
              groupNamesByUuid[a.accountGroupUuid] == 'bills & subscriptions' ||
              groupNamesByUuid[a.accountGroupUuid] == 'bills & utilities',
        );

        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final d0 = today;
        final d1 = today.subtract(const Duration(days: 1));
        final d7 = today.subtract(const Duration(days: 7));

        Future<void> insertExpense({
          required String uuid,
          required DateTime date,
          required String expenseAccountUuid,
          required int debitMinor,
          int creditMinor = 0,
        }) async {
          final ts = DateTime.now().millisecondsSinceEpoch;
          await db.into(db.entries).insert(
                EntriesCompanion.insert(
                  uuid: uuid,
                  date: formatIsoDate(date),
                  kind: 'expense',
                  status: const Value('posted'),
                  memo: Value('Test $uuid'),
                  updatedAt: ts,
                ),
              );
          await db.into(db.postings).insert(
                PostingsCompanion.insert(
                  uuid: '${uuid}_exp',
                  entryUuid: uuid,
                  accountUuid: expenseAccountUuid,
                  currencyCode: 'PHP',
                  debitMinor: Value(debitMinor),
                  creditMinor: Value(creditMinor),
                  updatedAt: ts,
                ),
              );
          await db.into(db.postings).insert(
                PostingsCompanion.insert(
                  uuid: '${uuid}_cash',
                  entryUuid: uuid,
                  accountUuid: cashAcc.uuid,
                  currencyCode: 'PHP',
                  debitMinor: Value(creditMinor),
                  creditMinor: Value(debitMinor),
                  updatedAt: ts,
                ),
              );
        }

        // Two expenses on today's weekday (today and 7 days ago -> 2 occurrences of today.weekday).
        await insertExpense(
          uuid: 'e_d7',
          date: d7,
          expenseAccountUuid: foodExpenseAcc.uuid,
          debitMinor: 60000, // ₱600
        );
        await insertExpense(
          uuid: 'e_d0',
          date: d0,
          expenseAccountUuid: foodExpenseAcc.uuid,
          debitMinor: 40000, // ₱400 -> avg for today.weekday = (60000 + 40000) / 2 = 50000
        );

        // Refund yesterday (net -30000 on d1.weekday -> must clamp to 0!).
        await insertExpense(
          uuid: 'e_d1_refund',
          date: d1,
          expenseAccountUuid: foodExpenseAcc.uuid,
          debitMinor: 0,
          creditMinor: 30000,
        );

        // Bills & Utilities expense today -> MUST be excluded!
        await insertExpense(
          uuid: 'e_bill_excluded',
          date: d0,
          expenseAccountUuid: billsAcc.uuid,
          debitMinor: 250000,
        );

        final ledgerRepo = DriftLedgerRepository(db);
        final runRate = await ledgerRepo
            .watchVariableSpendRunRate(lookbackDays: 30)
            .first;

        expect(runRate.elapsedDays, 8);
        expect(runRate.sampleCountsByWeekday[today.weekday], 2);
        expect(runRate.sampleCountsByWeekday[d1.weekday], 1);
        expect(runRate.hasLowSampleWeekday, isTrue);

        // Today's weekday: (60000 + 40000) / 2 = 50000 (bill excluded).
        expect(runRate.weekdayAverageMinor[today.weekday], 50000);
        // Yesterday's weekday had net -30000 -> clamped to 0.
        expect(runRate.weekdayAverageMinor[d1.weekday], 0);
      },
    );
  });
}
