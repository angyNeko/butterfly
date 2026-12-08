// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/app_db.dart';
import 'v3_backup_importer.dart';

/// Native Android Storage Access Framework (SAF) implementation of
/// [BackupBridge] supporting:
/// - Schema v3 JSON import (`V3BackupImporter`)
/// - Clean v4 SQLite backup export (`VACUUM INTO` minus local-only `staged_events`)
/// - Atomic v4 SQLite backup restore (preserving live Drift streams & local secrets)
/// - RFC-4180 Double-Entry Ledger CSV export for external analysis
class SafBackupService implements BackupBridge {
  static const MethodChannel _storageChannel = MethodChannel(
    'com.angyorg.butterfly/storage',
  );

  /// All synced tables exported & restored in dependency order (excludes
  /// local-only `staged_events` and hardware-backed `flutter_secure_storage`).
  static const List<String> _syncedTablesInInsertOrder = [
    'currencies',
    'account_groups',
    'providers',
    'provider_packages',
    'accounts',
    'ledger_tags',
    'schedule_cadences',
    'people',
    'person_contacts',
    'person_channels',
    'merchants',
    'merchant_aliases',
    'entries',
    'postings',
    'posting_tags',
    'reconciliations',
    'receipt_items',
    'receipt_item_assignees',
    'attachments',
    'payslips',
    'payroll_profiles',
    'salary_history',
    'schedules',
    'schedule_occurrences',
  ];

  final AppDatabase db;
  final AppPreferencesRepository preferencesRepo;

  const SafBackupService({
    required this.db,
    required this.preferencesRepo,
  });

  Future<({String path, String name})?> _pickFileViaSaf(
    List<String> mimeTypes,
  ) async {
    final result = await _storageChannel.invokeMapMethod<String, dynamic>(
      'pickFileToTemp',
      {'mimeTypes': mimeTypes},
    );
    if (result == null) return null;
    final path = result['path']?.toString();
    final name = result['name']?.toString() ?? 'file';
    if (path == null || path.isEmpty) return null;
    return (path: path, name: name);
  }

  Future<String?> _saveFileViaSaf({
    required String sourcePath,
    required String suggestedName,
    required String mimeType,
  }) async {
    return _storageChannel.invokeMethod<String>(
      'saveFileFromPath',
      {
        'sourcePath': sourcePath,
        'suggestedName': suggestedName,
        'mimeType': mimeType,
      },
    );
  }

  @override
  Future<V3ImportReport?> pickAndImportV3Backup({
    bool importHistoricalPreAnchor = false,
  }) async {
    final picked = await _pickFileViaSaf(const [
      'application/json',
      'text/plain',
      'application/octet-stream',
      '*/*',
    ]);
    if (picked == null) return null;

    final tempFile = File(picked.path);
    try {
      final importer = V3BackupImporter(db, preferencesRepo: preferencesRepo);
      return await importer.importFile(
        tempFile,
        importHistoricalPreAnchor: importHistoricalPreAnchor,
      );
    } finally {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  @override
  Future<String?> exportV4Backup() async {
    final tempDir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final tempPath = p.join(tempDir.path, 'butterfly_export_$stamp.sqlite');
    final tempFile = File(tempPath);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    try {
      await exportCleanSqliteSnapshotToFile(tempFile);
      return await _saveFileViaSaf(
        sourcePath: tempFile.path,
        suggestedName: 'butterfly_v4_backup_$stamp.sqlite',
        mimeType: 'application/octet-stream',
      );
    } finally {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Creates a consistent SQLite snapshot at [targetFile] via `VACUUM INTO`
  /// and purges local-only `staged_events` from the copy.
  Future<void> exportCleanSqliteSnapshotToFile(File targetFile) async {
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    final escapedPath = targetFile.path.replaceAll("'", "''");
    await db.customStatement("VACUUM INTO '$escapedPath';");

    // Strip local-only `staged_events` from the exported backup snapshot.
    final copyDb = AppDatabase(NativeDatabase(targetFile));
    try {
      await copyDb.customStatement('DELETE FROM staged_events;');
      await copyDb.customStatement('VACUUM;');
    } finally {
      await copyDb.close();
    }
  }

  @override
  Future<bool> restoreV4Backup() async {
    final picked = await _pickFileViaSaf(const [
      'application/octet-stream',
      'application/x-sqlite3',
      'application/vnd.sqlite3',
      '*/*',
    ]);
    if (picked == null) return false;

    final tempFile = File(picked.path);
    try {
      await restoreFromSqliteFile(tempFile);
      return true;
    } finally {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Validates [backupFile] as a Butterfly v4 SQLite database and atomically
  /// copies all synced tables into the live [db] so every reactive Drift stream
  /// updates immediately without closing the DB connection or touching secrets.
  Future<void> restoreFromSqliteFile(File backupFile) async {
    if (!await backupFile.exists()) {
      throw const FormatException('Selected backup file does not exist.');
    }
    final bytes = await backupFile.openRead(0, 16).fold<List<int>>(
      <int>[],
      (acc, chunk) => acc..addAll(chunk),
    );
    const magic = 'SQLite format 3\u0000';
    if (bytes.length < 16 || String.fromCharCodes(bytes.take(16)) != magic) {
      throw const FormatException(
        'Selected file is not a valid SQLite backup (.sqlite).',
      );
    }

    // Validate required tables and double-entry integrity inside the backup file
    // before touching the live database.
    final srcDb = AppDatabase(NativeDatabase(backupFile));
    try {
      final tableRows = await srcDb
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .get();
      final tableNames = {for (final r in tableRows) r.read<String>('name')};
      for (final requiredTable in const ['accounts', 'entries', 'postings']) {
        if (!tableNames.contains(requiredTable)) {
          throw FormatException(
            'Backup is missing required table "$requiredTable".',
          );
        }
      }
      final unbalanced = await srcDb.customSelect(
        '''
        SELECT entry_uuid
        FROM postings
        WHERE deleted_at IS NULL
        GROUP BY entry_uuid, currency_code
        HAVING SUM(debit_minor) != SUM(credit_minor)
        ''',
      ).get();
      if (unbalanced.isNotEmpty) {
        throw FormatException(
          'Backup contains ${unbalanced.length} unbalanced entry(ies); restore cancelled.',
        );
      }
    } finally {
      await srcDb.close();
    }

    // Atomically copy all synced tables via ATTACH DATABASE so live Drift
    // queries stay open and fire updates immediately on commit.
    final escapedPath = backupFile.path.replaceAll("'", "''");
    await db.customStatement('PRAGMA foreign_keys = OFF;');
    try {
      await db.customStatement("ATTACH DATABASE '$escapedPath' AS restore_src;");
      try {
        await db.transaction(() async {
          for (final table in _syncedTablesInInsertOrder.reversed) {
            await db.customStatement('DELETE FROM main.$table;');
          }
          for (final table in _syncedTablesInInsertOrder) {
            final colsResult = await db
                .customSelect('PRAGMA restore_src.table_info($table)')
                .get();
            if (colsResult.isEmpty) continue;
            final cols = colsResult
                .map((r) => '"${r.read<String>('name')}"')
                .join(', ');
            await db.customStatement(
              'INSERT INTO main.$table ($cols) SELECT $cols FROM restore_src.$table;',
            );
          }
          // Invalidate local materialized daily rollup cache so reports rebuild
          // cleanly from the restored ledger.
          await db.customStatement('DELETE FROM main.daily_ledger_rollups;');
          await db.customStatement('DELETE FROM main.daily_rollup_meta;');
        });
      } finally {
        await db.customStatement('DETACH DATABASE restore_src;');
      }
    } finally {
      await db.customStatement('PRAGMA foreign_keys = ON;');
    }

    // Notify all active Drift table streams to refresh immediately.
    db.markTablesUpdated(db.allTables);
  }

  @override
  Future<String?> exportLedgerCsv() async {
    final csv = await buildDoubleEntryLedgerCsv();
    final tempDir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final tempFile = File(p.join(tempDir.path, 'butterfly_ledger_$stamp.csv'));
    try {
      await tempFile.writeAsString(csv);
      return await _saveFileViaSaf(
        sourcePath: tempFile.path,
        suggestedName: 'butterfly_ledger_$stamp.csv',
        mimeType: 'text/csv',
      );
    } finally {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Builds an RFC-4180 CSV of all posted double-entry ledger lines joined with
  /// accounts, groups, merchants, people, and tags.
  Future<String> buildDoubleEntryLedgerCsv() async {
    final rows = await db.customSelect(
      '''
      SELECT e.date AS entry_date,
             e.uuid AS entry_uuid,
             e.kind AS entry_kind,
             e.status AS entry_status,
             COALESCE(m.name, '') AS merchant_name,
             COALESCE(e.memo, '') AS memo,
             a.name AS account_name,
             a.nature AS account_nature,
             COALESCE(ag.name, '') AS account_group,
             COALESCE(per.name, '') AS person_name,
             p.currency_code AS currency_code,
             p.debit_minor AS debit_minor,
             p.credit_minor AS credit_minor,
             COALESCE(p.due_date, '') AS due_date,
             COALESCE(
               (SELECT GROUP_CONCAT(t.name, '; ')
                  FROM posting_tags pt
                  INNER JOIN ledger_tags t ON t.uuid = pt.tag_uuid
                 WHERE pt.posting_uuid = p.uuid),
               ''
             ) AS tags
      FROM postings p
      INNER JOIN entries e ON e.uuid = p.entry_uuid
      INNER JOIN accounts a ON a.uuid = p.account_uuid
      LEFT JOIN account_groups ag ON ag.uuid = a.account_group_uuid
      LEFT JOIN merchants m ON m.uuid = e.merchant_uuid
      LEFT JOIN people per ON per.uuid = p.person_uuid
      WHERE e.deleted_at IS NULL
        AND p.deleted_at IS NULL
      ORDER BY e.date ASC, e.updated_at ASC, p.uuid ASC
      ''',
    ).get();

    final buf = StringBuffer()
      ..writeln(
        'date,entry_uuid,kind,status,merchant,memo,account,account_nature,account_group,person,currency,debit,credit,debit_minor,credit_minor,due_date,tags',
      );

    for (final r in rows) {
      final debitMinor = r.read<int>('debit_minor');
      final creditMinor = r.read<int>('credit_minor');
      final fields = [
        r.read<String>('entry_date'),
        r.read<String>('entry_uuid'),
        r.read<String>('entry_kind'),
        r.read<String>('entry_status'),
        r.read<String>('merchant_name'),
        r.read<String>('memo'),
        r.read<String>('account_name'),
        r.read<String>('account_nature'),
        r.read<String>('account_group'),
        r.read<String>('person_name'),
        r.read<String>('currency_code'),
        (debitMinor / 100.0).toStringAsFixed(2),
        (creditMinor / 100.0).toStringAsFixed(2),
        debitMinor.toString(),
        creditMinor.toString(),
        r.read<String>('due_date'),
        r.read<String>('tags'),
      ];
      buf.writeln(fields.map(_csvEscape).join(','));
    }
    return buf.toString();
  }

  static String _csvEscape(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
