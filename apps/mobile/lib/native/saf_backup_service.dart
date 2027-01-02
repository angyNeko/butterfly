// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/app_db.dart';
import '../db/seeder.dart';
import 'v3_backup_importer.dart';

/// Native Android Storage Access Framework (SAF) implementation of
/// [BackupBridge] supporting:
/// - Schema v3 JSON import (`V3BackupImporter`)
/// - Clean v4 SQLite backup export (`VACUUM INTO` minus local-only `staged_events`)
/// - Atomic v4 SQLite backup restore (preserving live Drift streams & local secrets)
/// - RFC-4180 Double-Entry Ledger CSV export for external analysis
/// - Single rolling pre-update OTA auto-backup with SHA-256 deduplication
class SafBackupService implements BackupBridge {
  static const MethodChannel _storageChannel = MethodChannel(
    'com.angyorg.butterfly/storage',
  );

  static const _kAutoBackupSha256Key = 'ota_auto_backup_sha256';
  static const _kAutoBackupFromVersionKey = 'ota_auto_backup_from_version';
  static const _kAutoBackupTargetVersionKey = 'ota_auto_backup_target_version';

  /// All synced tables exported & restored in dependency order (excludes
  /// local-only `staged_events` and hardware-backed `flutter_secure_storage`).
  static const List<String> _syncedTablesInInsertOrder = [
    'currencies',
    'daily_budget_days',
    'account_groups',
    'providers',
    'provider_packages',
    'accounts',
    'account_qr_images',
    'credit_profiles',
    'credit_limit_history',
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
    'occurrence_allocations',
  ];

  final AppDatabase db;
  final AppPreferencesRepository preferencesRepo;
  final SharedPreferences? prefs;
  final bool isDebugBuild;

  /// Optional local directory override for pure-Dart unit tests (bypasses
  /// Android `MethodChannel` storage and `path_provider`).
  final Directory? autoBackupDirectoryOverride;

  /// Optional callback invoked after restoring a backup or importing v3 data
  /// (used on Android to push restored `provider_packages` to the listener).
  final Future<void> Function()? onDatabaseRestored;

  Future<AutoBackupInfo?>? _inFlightAutoBackup;

  SafBackupService({
    required this.db,
    required this.preferencesRepo,
    this.prefs,
    this.isDebugBuild = kDebugMode,
    @visibleForTesting this.autoBackupDirectoryOverride,
    this.onDatabaseRestored,
  });

  /// Canonical single-file name for pre-update auto-backups. Kept constant
  /// (no timestamps) so updates overwrite in place and never accumulate copies.
  String get autoBackupFileName => isDebugBuild
      ? 'butterfly_dev_auto_backup.sqlite'
      : 'butterfly_auto_backup.sqlite';

  String get _prefsPrefix => isDebugBuild ? 'dev_' : '';
  String get _sha256Key => '$_prefsPrefix$_kAutoBackupSha256Key';
  String get _fromVersionKey => '$_prefsPrefix$_kAutoBackupFromVersionKey';
  String get _targetVersionKey => '$_prefsPrefix$_kAutoBackupTargetVersionKey';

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
      final report = await importer.importFile(
        tempFile,
        importHistoricalPreAnchor: importHistoricalPreAnchor,
      );
      await repairDefaultCurrencies(db);
      await repairCardAndLoanPayments(db);
      await repairDefaultProviderPackages(db, restoreInactiveOrOrphaned: false);
      await preferencesRepo.update(
        (p) => p.copyWith(hasCompletedOnboarding: true),
      );
      try {
        await onDatabaseRestored?.call();
      } catch (_) {}
      return report;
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

  @override
  Future<AutoBackupInfo?> createPreUpdateAutoBackup({
    String? currentVersion,
    String? targetVersion,
  }) {
    final active = _inFlightAutoBackup;
    if (active != null) return active;

    final future = _createPreUpdateAutoBackupImpl(
      currentVersion: currentVersion,
      targetVersion: targetVersion,
    );
    _inFlightAutoBackup = future;
    return future.whenComplete(() {
      if (identical(_inFlightAutoBackup, future)) {
        _inFlightAutoBackup = null;
      }
    });
  }

  Future<AutoBackupInfo?> _createPreUpdateAutoBackupImpl({
    String? currentVersion,
    String? targetVersion,
  }) async {
    final workDir = autoBackupDirectoryOverride ?? await getTemporaryDirectory();
    if (!await workDir.exists()) {
      await workDir.create(recursive: true);
    }
    final tempFile = File(
      p.join(
        workDir.path,
        '.butterfly_auto_backup_staging_${DateTime.now().microsecondsSinceEpoch}.sqlite',
      ),
    );

    try {
      await exportCleanSqliteSnapshotToFile(tempFile);
      final snapshotSha256 = await computeSqliteContentHash(tempFile);

      // Deduplication check: if the existing single rolling auto-backup is
      // still present on disk AND its clean content hash matches, reuse it
      // without rewriting or creating another copy.
      final existing = await _getStoredAutoBackupMeta();
      final lastSha256 = prefs?.getString(_sha256Key);
      if (existing != null &&
          lastSha256 != null &&
          lastSha256 == snapshotSha256) {
        if (currentVersion != null && currentVersion.isNotEmpty) {
          await prefs?.setString(_fromVersionKey, currentVersion);
        }
        if (targetVersion != null && targetVersion.isNotEmpty) {
          await prefs?.setString(_targetVersionKey, targetVersion);
        }
        return AutoBackupInfo(
          fileName: existing.fileName,
          locationLabel: existing.locationLabel,
          sizeBytes: existing.sizeBytes,
          updatedAtEpochMs: existing.updatedAtEpochMs,
          fromVersion: currentVersion ?? prefs?.getString(_fromVersionKey),
          targetVersion: targetVersion ?? prefs?.getString(_targetVersionKey),
          skippedAsUnchanged: true,
        );
      }

      // Overwrite the single rolling auto-backup file in-place.
      final saved = await _saveAutoBackupToStorage(tempFile);
      await prefs?.setString(_sha256Key, snapshotSha256);
      if (currentVersion != null && currentVersion.isNotEmpty) {
        await prefs?.setString(_fromVersionKey, currentVersion);
      }
      if (targetVersion != null && targetVersion.isNotEmpty) {
        await prefs?.setString(_targetVersionKey, targetVersion);
      }

      return AutoBackupInfo(
        fileName: saved.fileName,
        locationLabel: saved.locationLabel,
        sizeBytes: saved.sizeBytes,
        updatedAtEpochMs: saved.updatedAtEpochMs,
        fromVersion: currentVersion ?? prefs?.getString(_fromVersionKey),
        targetVersion: targetVersion ?? prefs?.getString(_targetVersionKey),
        skippedAsUnchanged: false,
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
  Future<AutoBackupInfo?> getLatestAutoBackupInfo() async {
    final stored = await _getStoredAutoBackupMeta();
    if (stored == null) return null;
    return AutoBackupInfo(
      fileName: stored.fileName,
      locationLabel: stored.locationLabel,
      sizeBytes: stored.sizeBytes,
      updatedAtEpochMs: stored.updatedAtEpochMs,
      fromVersion: prefs?.getString(_fromVersionKey),
      targetVersion: prefs?.getString(_targetVersionKey),
    );
  }

  @override
  Future<bool> restoreLatestAutoBackup() async {
    final overrideDir = autoBackupDirectoryOverride;
    if (overrideDir != null) {
      final target = File(p.join(overrideDir.path, autoBackupFileName));
      if (!await target.exists() || await target.length() <= 0) return false;
      await restoreFromSqliteFile(target);
      return true;
    }

    final tempPath = await _storageChannel.invokeMethod<String>(
      'copyAutoBackupToTemp',
      {'fileName': autoBackupFileName},
    );
    if (tempPath == null || tempPath.isEmpty) return false;

    final tempFile = File(tempPath);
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

  Future<({String fileName, String locationLabel, int sizeBytes, int updatedAtEpochMs})?>
      _getStoredAutoBackupMeta() async {
    final overrideDir = autoBackupDirectoryOverride;
    if (overrideDir != null) {
      final target = File(p.join(overrideDir.path, autoBackupFileName));
      if (!await target.exists()) return null;
      final stat = await target.stat();
      if (stat.size <= 0) return null;
      return (
        fileName: autoBackupFileName,
        locationLabel: target.path,
        sizeBytes: stat.size,
        updatedAtEpochMs: stat.modified.millisecondsSinceEpoch,
      );
    }

    try {
      final map = await _storageChannel.invokeMapMethod<String, dynamic>(
        'getAutoBackupInfo',
        {'fileName': autoBackupFileName},
      );
      if (map == null) return null;
      final sizeBytes = (map['sizeBytes'] as num?)?.toInt() ?? 0;
      if (sizeBytes <= 0) return null;
      return (
        fileName: map['fileName']?.toString() ?? autoBackupFileName,
        locationLabel: map['locationLabel']?.toString() ??
            'App Storage/auto_backups/$autoBackupFileName',
        sizeBytes: sizeBytes,
        updatedAtEpochMs: (map['updatedAtEpochMs'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    } on MissingPluginException {
      return null;
    }
  }

  Future<({String fileName, String locationLabel, int sizeBytes, int updatedAtEpochMs})>
      _saveAutoBackupToStorage(File sourceFile) async {
    final overrideDir = autoBackupDirectoryOverride;
    if (overrideDir != null) {
      if (!await overrideDir.exists()) {
        await overrideDir.create(recursive: true);
      }
      final target = File(p.join(overrideDir.path, autoBackupFileName));
      final staging = File(p.join(overrideDir.path, '$autoBackupFileName.tmp'));
      try {
        await sourceFile.copy(staging.path);
        if (await target.exists()) {
          await target.delete();
        }
        await staging.rename(target.path);
      } finally {
        if (await staging.exists()) {
          try {
            await staging.delete();
          } catch (_) {}
        }
      }
      final stat = await target.stat();
      return (
        fileName: autoBackupFileName,
        locationLabel: target.path,
        sizeBytes: stat.size,
        updatedAtEpochMs: stat.modified.millisecondsSinceEpoch,
      );
    }

    final map = await _storageChannel.invokeMapMethod<String, dynamic>(
      'saveAutoBackupFromPath',
      {
        'sourcePath': sourceFile.path,
        'fileName': autoBackupFileName,
      },
    );
    if (map == null) {
      throw StateError('Failed to save pre-update auto-backup.');
    }
    return (
      fileName: map['fileName']?.toString() ?? autoBackupFileName,
      locationLabel: map['locationLabel']?.toString() ??
          'App Storage/auto_backups/$autoBackupFileName',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? await sourceFile.length(),
      updatedAtEpochMs: (map['updatedAtEpochMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Computes a deterministic SHA-256 content hash for a clean SQLite backup
  /// file, zeroing SQLite's volatile header change-counter bytes (24..27 and
  /// 92..95) so identical ledger data yields the same hash across retries.
  @visibleForTesting
  static Future<String> computeSqliteContentHash(File sqliteFile) async {
    final bytes = await sqliteFile.readAsBytes();
    if (bytes.length >= 100) {
      final normalized = Uint8List.fromList(bytes);
      for (var i = 24; i < 28; i++) {
        normalized[i] = 0;
      }
      for (var i = 92; i < 96; i++) {
        normalized[i] = 0;
      }
      return sha256.convert(normalized).toString();
    }
    return sha256.convert(bytes).toString();
  }

  /// Creates a consistent SQLite snapshot at [targetFile] via `VACUUM INTO`
  /// and purges local-only transient/endpoint tables from the copy.
  Future<void> exportCleanSqliteSnapshotToFile(File targetFile) async {
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    final escapedPath = targetFile.path.replaceAll("'", "''");
    await db.customStatement("VACUUM INTO '$escapedPath';");

    // Strip local-only transient notifications, AI provider configs, and
    // rebuildable rollup caches from the exported backup snapshot.
    final copyDb = AppDatabase(NativeDatabase(targetFile));
    try {
      await copyDb.customStatement('DELETE FROM staged_events;');
      await copyDb.customStatement('DELETE FROM ai_pipeline_steps;');
      await copyDb.customStatement('DELETE FROM ai_models;');
      await copyDb.customStatement('DELETE FROM ai_providers;');
      await copyDb.customStatement('DELETE FROM daily_ledger_rollups;');
      await copyDb.customStatement('DELETE FROM daily_rollup_meta;');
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
        SELECT p.entry_uuid
        FROM postings p
        INNER JOIN entries e ON e.uuid = p.entry_uuid
        WHERE p.deleted_at IS NULL
          AND e.deleted_at IS NULL
          AND e.status != 'draft'
        GROUP BY p.entry_uuid, p.currency_code
        HAVING SUM(p.debit_minor) != SUM(p.credit_minor)
        ''',
      ).get();
      if (unbalanced.isNotEmpty) {
        throw FormatException(
          'Backup contains ${unbalanced.length} unbalanced posted entry(ies); restore cancelled.',
        );
      }
    } finally {
      await srcDb.close();
    }

    // Atomically copy all synced tables (plus user forecast scenarios if
    // present in the backup) via ATTACH DATABASE so live Drift queries stay
    // open and fire updates immediately on commit.
    const optionalForecastTables = <String>[
      'projection_scenarios',
      'projection_adjustments',
      'daily_projection_snapshots',
    ];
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
            final srcColsResult = await db
                .customSelect('PRAGMA restore_src.table_info($table)')
                .get();
            if (srcColsResult.isEmpty) continue;
            final dstColsResult = await db
                .customSelect('PRAGMA main.table_info($table)')
                .get();
            final dstColNames =
                dstColsResult.map((r) => r.read<String>('name')).toSet();
            final commonCols = srcColsResult
                .map((r) => r.read<String>('name'))
                .where(dstColNames.contains)
                .toList(growable: false);
            if (commonCols.isEmpty) continue;
            final cols = commonCols.map((c) => '"$c"').join(', ');
            await db.customStatement(
              'INSERT INTO main.$table ($cols) SELECT $cols FROM restore_src.$table;',
            );
          }

          final srcForecastTables = (await db.customSelect(
            "SELECT name FROM restore_src.sqlite_master "
            "WHERE type = 'table' AND name IN ('projection_scenarios', 'projection_adjustments')",
          ).get())
              .map((r) => r.read<String>('name'))
              .toSet();
          if (srcForecastTables.contains('projection_scenarios')) {
            final srcScenarioCountRow = await db.customSelect(
              'SELECT COUNT(*) AS cnt FROM restore_src.projection_scenarios',
            ).getSingle();
            if (srcScenarioCountRow.read<int>('cnt') > 0) {
              for (final table in optionalForecastTables.reversed) {
                await db.customStatement('DELETE FROM main.$table;');
              }
              for (final table in optionalForecastTables) {
                if (!srcForecastTables.contains(table)) continue;
                final srcColsResult = await db
                    .customSelect('PRAGMA restore_src.table_info($table)')
                    .get();
                if (srcColsResult.isEmpty) continue;
                final dstColsResult = await db
                    .customSelect('PRAGMA main.table_info($table)')
                    .get();
                final dstColNames =
                    dstColsResult.map((r) => r.read<String>('name')).toSet();
                final commonCols = srcColsResult
                    .map((r) => r.read<String>('name'))
                    .where(dstColNames.contains)
                    .toList(growable: false);
                if (commonCols.isEmpty) continue;
                final cols = commonCols.map((c) => '"$c"').join(', ');
                await db.customStatement(
                  'INSERT INTO main.$table ($cols) SELECT $cols FROM restore_src.$table;',
                );
              }
            }
          }

          // Migrate legacy v8/v9 backup QR images stored inline in
          // `restore_src.accounts.qr_image_base64` into `main.account_qr_images`.
          final srcHasQrTable = (await db.customSelect(
            "SELECT name FROM restore_src.sqlite_master WHERE type = 'table' AND name = 'account_qr_images'",
          ).get())
              .isNotEmpty;
          if (!srcHasQrTable) {
            final srcAccCols = (await db
                    .customSelect('PRAGMA restore_src.table_info(accounts)')
                    .get())
                .map((r) => r.read<String>('name'))
                .toSet();
            if (srcAccCols.contains('qr_image_base64')) {
              await db.customStatement('''
                INSERT OR REPLACE INTO main.account_qr_images (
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
                  sync_seq,
                  updated_at,
                  deleted_at,
                  sync_scope
                FROM restore_src.accounts
                WHERE qr_image_base64 IS NOT NULL
                  AND TRIM(qr_image_base64) != ''
              ''');
              await db.customStatement('''
                UPDATE main.accounts
                SET has_qr_image = 1
                WHERE uuid IN (
                  SELECT account_uuid
                  FROM main.account_qr_images
                  WHERE deleted_at IS NULL
                )
              ''');
            }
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

    // Heal essential masterdata if the restored snapshot predated the UNIQUE
    // sync fix, then notify all active Drift table streams to refresh.
    await repairDefaultCurrencies(db);
    await repairCardAndLoanPayments(db);
    await repairDefaultProviderPackages(db, restoreInactiveOrOrphaned: false);
    await preferencesRepo.update(
      (p) => p.copyWith(hasCompletedOnboarding: true),
    );
    db.markTablesUpdated(db.allTables);
    try {
      await onDatabaseRestored?.call();
    } catch (_) {}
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

  @override
  Future<String?> saveBinaryFile({
    required Uint8List bytes,
    required String suggestedName,
    required String mimeType,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final safeTempName = p.basename(suggestedName);
    final tempFile = File(p.join(tempDir.path, safeTempName));
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      return await _saveFileViaSaf(
        sourcePath: tempFile.path,
        suggestedName: suggestedName,
        mimeType: mimeType,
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
