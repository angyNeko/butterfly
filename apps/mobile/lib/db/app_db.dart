// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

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
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openAppPrivateDatabase());

  /// Opens an isolated in-memory SQLite database for unit & accounting tests.
  factory AppDatabase.inMemory() => AppDatabase(NativeDatabase.memory());

  @override
  int get schemaVersion => 14;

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
          if (from < 2) {
            await customStatement('PRAGMA foreign_keys = OFF;');
            try {
              await m.alterTable(
                TableMigration(
                  schedules,
                  newColumns: [schedules.timingMode],
                  columnTransformer: {
                    schedules.timingMode: const Constant('static'),
                  },
                ),
              );
              await m.createTable(scheduleOccurrences);
            } finally {
              await customStatement('PRAGMA foreign_keys = ON;');
            }
          }
          if (from < 3) {
            await m.createTable(aiProviders);
            await m.createTable(aiModels);
            await m.createTable(aiPipelineSteps);
            await seedDefaultAiCatalog(this);
          }
          if (from < 4) {
            await m.createTable(dailyLedgerRollups);
            await m.createTable(dailyRollupMeta);
          }
          if (from < 5) {
            await m.addColumn(accounts, accounts.interestRateBps);
          }
          if (from < 6) {
            await m.createTable(payslips);
            await ensureCompiledStatutoryAccount(this);
          }
          if (from < 7) {
            await m.createTable(payrollProfiles);
            await m.createTable(salaryHistory);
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
        },
      );

  static QueryExecutor _openAppPrivateDatabase() {
    return driftDatabase(
      name: 'butterfly',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    );
  }
}
