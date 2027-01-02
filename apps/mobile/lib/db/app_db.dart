// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'data_migration_auto_fixer.dart';
import 'seeder.dart';
import 'tables.dart';

part 'app_db.g.dart';

/// Local-first Drift SQLite database storing Butterfly's 20-table (+ shared
/// receipt-item assignees) double-entry ledger inside app-private storage.
@DriftDatabase(
  tables: [
    Currencies,
    AccountGroups,
    Accounts,
    AccountQrImages,
    CreditProfiles,
    CreditLimitHistory,
    LedgerTags,
    PostingTags,
    ScheduleCadences,
    People,
    PersonContacts,
    PersonChannels,
    Providers,
    ProviderPackages,
    Merchants,
    MerchantAliases,
    Entries,
    Postings,
    Reconciliations,
    ReceiptItems,
    ReceiptItemAssignees,
    Attachments,
    Schedules,
    ScheduleOccurrences,
    OccurrenceAllocations,
    StagedEvents,
    AiProviders,
    AiModels,
    AiPipelineSteps,
    DailyLedgerRollups,
    DailyRollupMeta,
    Payslips,
    PayrollProfiles,
    SalaryHistory,
    ProjectionScenarios,
    ProjectionAdjustments,
    DailyBudgetDays,
    DailyProjectionSnapshots,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openAppPrivateDatabase());

  /// Opens an isolated in-memory SQLite database for unit & accounting tests.
  factory AppDatabase.inMemory() => AppDatabase(NativeDatabase.memory());

  @override
  int get schemaVersion => 16;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
          await customStatement('PRAGMA journal_mode = WAL;');
          if (!details.wasCreated) {
            await ensureBankFeesAccount(this);
          }
        },
        onCreate: (m) async {
          await m.createAll();
          await seedInitialMasterdata(this);
        },
        onUpgrade: (m, from, to) async {
          await _createPreMigrationSnapshotIfOnDisk(from: from, to: to);

          Future<Set<String>> readExistingTables() async {
            final rows = await customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table'",
            ).get();
            return rows.map((r) => r.read<String>('name')).toSet();
          }

          Future<Set<String>> readTableColumns(String table) async {
            final rows =
                await customSelect('PRAGMA table_info($table)').get();
            return rows.map((r) => r.read<String>('name')).toSet();
          }

          if (from < 2) {
            final tables = await readExistingTables();
            await customStatement('PRAGMA foreign_keys = OFF;');
            try {
              if (tables.contains('schedules')) {
                final schedCols = await readTableColumns('schedules');
                if (!schedCols.contains('timing_mode')) {
                  await m.alterTable(
                    TableMigration(
                      schedules,
                      newColumns: [schedules.timingMode],
                      columnTransformer: {
                        schedules.timingMode: const Constant('static'),
                      },
                    ),
                  );
                }
              }
              if (!tables.contains('schedule_occurrences')) {
                await m.createTable(scheduleOccurrences);
              }
            } finally {
              await customStatement('PRAGMA foreign_keys = ON;');
            }
          }
          if (from < 3) {
            final tables = await readExistingTables();
            if (!tables.contains('ai_providers')) {
              await m.createTable(aiProviders);
            }
            if (!tables.contains('ai_models')) {
              await m.createTable(aiModels);
            }
            if (!tables.contains('ai_pipeline_steps')) {
              await m.createTable(aiPipelineSteps);
            }
            await seedDefaultAiCatalog(this);
          }
          if (from < 4) {
            final tables = await readExistingTables();
            if (!tables.contains('daily_ledger_rollups')) {
              await m.createTable(dailyLedgerRollups);
            }
            if (!tables.contains('daily_rollup_meta')) {
              await m.createTable(dailyRollupMeta);
            }
          }
          if (from < 5) {
            final tables = await readExistingTables();
            if (tables.contains('accounts')) {
              final accCols = await readTableColumns('accounts');
              if (!accCols.contains('interest_rate_bps')) {
                await m.addColumn(accounts, accounts.interestRateBps);
              }
            }
          }
          if (from < 6) {
            final tables = await readExistingTables();
            if (!tables.contains('payslips')) {
              await m.createTable(payslips);
            }
            await ensureCompiledStatutoryAccount(this);
          }
          if (from < 7) {
            final tables = await readExistingTables();
            if (!tables.contains('payroll_profiles')) {
              await m.createTable(payrollProfiles);
            }
            if (!tables.contains('salary_history')) {
              await m.createTable(salaryHistory);
            }
          }
          if (from < 8) {
            final existingTables = (await customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table'",
            ).get())
                .map((r) => r.read<String>('name'))
                .toSet();
            if (existingTables.contains('accounts')) {
              final accCols = (await customSelect(
                'PRAGMA table_info(accounts)',
              ).get())
                  .map((r) => r.read<String>('name'))
                  .toSet();
              if (!accCols.contains('qr_account_name')) {
                await m.addColumn(accounts, accounts.qrAccountName);
              }
              if (!accCols.contains('qr_account_number')) {
                await m.addColumn(accounts, accounts.qrAccountNumber);
              }
            }
            if (existingTables.contains('people')) {
              final pplCols = (await customSelect(
                'PRAGMA table_info(people)',
              ).get())
                  .map((r) => r.read<String>('name'))
                  .toSet();
              if (!pplCols.contains('default_collection_account_uuid')) {
                await m.addColumn(people, people.defaultCollectionAccountUuid);
              }
            }
          }
          if (from < 9) {
            final existingTables = (await customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table'",
            ).get())
                .map((r) => r.read<String>('name'))
                .toSet();
            if (existingTables.contains('accounts')) {
              final accCols = (await customSelect(
                'PRAGMA table_info(accounts)',
              ).get())
                  .map((r) => r.read<String>('name'))
                  .toSet();
              if (!accCols.contains('qr_payload')) {
                await m.addColumn(accounts, accounts.qrPayload);
              }
            }
          }
          if (from < 10) {
            final existingTables = (await customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table'",
            ).get())
                .map((r) => r.read<String>('name'))
                .toSet();
            if (!existingTables.contains('account_qr_images')) {
              await m.createTable(accountQrImages);
            }
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_account_qr_images_account '
              'ON account_qr_images (account_uuid);',
            );
            if (existingTables.contains('accounts')) {
              final accCols = (await customSelect(
                'PRAGMA table_info(accounts)',
              ).get())
                  .map((r) => r.read<String>('name'))
                  .toSet();
              if (!accCols.contains('has_qr_image')) {
                await m.addColumn(accounts, accounts.hasQrImage);
              }
              if (accCols.contains('qr_image_base64')) {
                await customStatement('''
                  INSERT OR REPLACE INTO account_qr_images (
                    uuid,
                    account_uuid,
                    qr_image_base64,
                    owner_id,
                    sync_seq,
                    updated_at,
                    deleted_at,
                    sync_scope
                  )
                  SELECT
                    uuid,
                    uuid,
                    qr_image_base64,
                    owner_id,
                    0,
                    updated_at,
                    deleted_at,
                    sync_scope
                  FROM accounts
                  WHERE qr_image_base64 IS NOT NULL
                    AND TRIM(qr_image_base64) != ''
                ''');
                await customStatement('''
                  UPDATE accounts
                  SET has_qr_image = 1,
                      qr_image_base64 = NULL
                  WHERE qr_image_base64 IS NOT NULL
                    AND TRIM(qr_image_base64) != ''
                ''');
                try {
                  await customStatement(
                    'ALTER TABLE accounts DROP COLUMN qr_image_base64;',
                  );
                } catch (_) {
                  // Older SQLite builds without DROP COLUMN keep the column
                  // cleared to NULL so no image bytes remain in accounts.
                }
              }
            }
          }
          if (from < 11) {
            final existingTables = (await customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table'",
            ).get())
                .map((r) => r.read<String>('name'))
                .toSet();
            if (!existingTables.contains('projection_scenarios')) {
              await m.createTable(projectionScenarios);
            }
            if (!existingTables.contains('projection_adjustments')) {
              await m.createTable(projectionAdjustments);
            }
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_projection_adj_scenario_date '
              'ON projection_adjustments (scenario_uuid, target_date);',
            );
          }
          if (from < 12) {
            final occCols = (await customSelect(
              'PRAGMA table_info(schedule_occurrences)',
            ).get())
                .map((r) => r.read<String>('name'))
                .toSet();
            if (!occCols.contains('principal_minor')) {
              await m.addColumn(
                scheduleOccurrences,
                scheduleOccurrences.principalMinor,
              );
            }
            if (!occCols.contains('interest_minor')) {
              await m.addColumn(
                scheduleOccurrences,
                scheduleOccurrences.interestMinor,
              );
            }
            if (!occCols.contains('fee_minor')) {
              await m.addColumn(
                scheduleOccurrences,
                scheduleOccurrences.feeMinor,
              );
            }
          }
          if (from < 13) {
            final existingTables = (await customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table'",
            ).get())
                .map((r) => r.read<String>('name'))
                .toSet();
            if (existingTables.contains('projection_scenarios')) {
              final scenCols = (await customSelect(
                'PRAGMA table_info(projection_scenarios)',
              ).get())
                  .map((r) => r.read<String>('name'))
                  .toSet();
              if (!scenCols.contains('weekday_caps_minor_json')) {
                await m.addColumn(
                  projectionScenarios,
                  projectionScenarios.weekdayCapsMinorJson,
                );
              }
            }
          }
          if (from < 14) {
            final existingTables = (await customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table'",
            ).get())
                .map((r) => r.read<String>('name'))
                .toSet();
            if (existingTables.contains('daily_ledger_rollups')) {
              final rollupCols = (await customSelect(
                'PRAGMA table_info(daily_ledger_rollups)',
              ).get())
                  .map((r) => r.read<String>('name'))
                  .toSet();
              if (!rollupCols.contains('debt_payment_minor')) {
                await m.addColumn(
                  dailyLedgerRollups,
                  dailyLedgerRollups.debtPaymentMinor,
                );
              }
            }
            if (existingTables.contains('daily_rollup_meta')) {
              await customStatement(
                'UPDATE daily_rollup_meta '
                'SET needs_full_rebuild = 1, materialized_through_date = NULL '
                'WHERE id = 1;',
              );
            }
          }
          if (from < 15) {
            final existingTables = await readExistingTables();
            if (!existingTables.contains('daily_budget_days')) {
              await m.createTable(dailyBudgetDays);
            }
            if (!existingTables.contains('daily_projection_snapshots')) {
              await m.createTable(dailyProjectionSnapshots);
            }
            await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_daily_budget_days_ccy_date '
              'ON daily_budget_days (currency_code, date);',
            );
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_daily_budget_days_date '
              'ON daily_budget_days (date);',
            );
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_daily_proj_snap_ccy_date '
              'ON daily_projection_snapshots (currency_code, date);',
            );
          }
          if (from < 16) {
            await transaction(() async {
              final existingTables = await readExistingTables();
              if (existingTables.contains('accounts')) {
                final accCols = await readTableColumns('accounts');
                if (!accCols.contains('account_subtype')) {
                  await m.addColumn(accounts, accounts.accountSubtype);
                }
              }
              if (!existingTables.contains('credit_profiles')) {
                await m.createTable(creditProfiles);
              }
              if (!existingTables.contains('credit_limit_history')) {
                await m.createTable(creditLimitHistory);
              }
              if (!existingTables.contains('occurrence_allocations')) {
                await m.createTable(occurrenceAllocations);
              }
              await customStatement(
                'CREATE UNIQUE INDEX IF NOT EXISTS idx_credit_profiles_account '
                'ON credit_profiles (account_uuid);',
              );
              await customStatement(
                'CREATE INDEX IF NOT EXISTS idx_credit_limit_history_account_date '
                'ON credit_limit_history (account_uuid, effective_date);',
              );
              if (existingTables.contains('schedule_occurrences')) {
                await customStatement(
                  'CREATE INDEX IF NOT EXISTS idx_schedule_occurrences_sched_status_due '
                  'ON schedule_occurrences (schedule_uuid, status, due_date);',
                );
              }
              await customStatement(
                'CREATE INDEX IF NOT EXISTS idx_occ_alloc_occurrence '
                'ON occurrence_allocations (occurrence_uuid);',
              );
              await customStatement(
                'CREATE INDEX IF NOT EXISTS idx_occ_alloc_entry '
                'ON occurrence_allocations (entry_uuid);',
              );
              if (existingTables.contains('accounts') &&
                  existingTables.contains('postings') &&
                  existingTables.contains('entries') &&
                  existingTables.contains('schedules') &&
                  existingTables.contains('schedule_occurrences')) {
                await DataMigrationAutoFixer.run(this);
              }
            });
          }
        },
      );

  Future<void> _createPreMigrationSnapshotIfOnDisk({
    required int from,
    required int to,
  }) async {
    try {
      final dbList = await customSelect(
        "SELECT file FROM pragma_database_list WHERE name = 'main'",
      ).get();
      if (dbList.isEmpty) return;
      final dbPath = dbList.first.data['file']?.toString().trim() ?? '';
      if (dbPath.isEmpty || dbPath == ':memory:') return;
      final dbFile = File(dbPath);
      if (!await dbFile.exists() || await dbFile.length() <= 0) return;
      final bakFile = File('$dbPath.bak');
      if (await bakFile.exists()) {
        await bakFile.delete();
      }
      final escapedBak = bakFile.path.replaceAll("'", "''");
      await customStatement("VACUUM INTO '$escapedBak';");

      final ts = DateTime.now().millisecondsSinceEpoch;
      final versionedBak =
          File('${dbFile.parent.path}/butterfly_pre_v${to}_$ts.sqlite');
      if (!await versionedBak.exists()) {
        await bakFile.copy(versionedBak.path);
      }
    } catch (_) {
      // Never block app startup if disk space or filesystem permissions
      // prevent writing the optional pre-migration recovery snapshot.
    }
  }

  static QueryExecutor _openAppPrivateDatabase() {
    return driftDatabase(
      name: 'butterfly',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    );
  }
}
