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
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openAppPrivateDatabase());

  /// Opens an isolated in-memory SQLite database for unit & accounting tests.
  factory AppDatabase.inMemory() => AppDatabase(NativeDatabase.memory());

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
          await customStatement('PRAGMA journal_mode = WAL;');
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
              if (!accCols.contains('qr_image_base64')) {
                await m.addColumn(accounts, accounts.qrImageBase64);
              }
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
