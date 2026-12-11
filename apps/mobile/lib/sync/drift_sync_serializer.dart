// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';

/// Lossless 2-way row serializer & atomic LWW merger between Butterfly's local
/// Drift SQLite database and [LanSyncRow] deltas.
///
/// Strictly restricts reads and writes to [kSyncedTablesInInsertOrder] (never
/// touches `staged_events`, `ai_*`, or local secrets).
class DriftSyncSerializer {
  static final Set<String> _allowedTables =
      Set<String>.unmodifiable(kSyncedTablesInInsertOrder);

  final AppDatabase db;
  final Map<String, List<String>> _tableColumnsCache = {};

  DriftSyncSerializer(this.db);

  Future<List<String>> _columnsForTable(String table) async {
    final cached = _tableColumnsCache[table];
    if (cached != null) return cached;
    if (!_allowedTables.contains(table)) {
      throw ArgumentError('Table "$table" is not in the synced allowlist.');
    }
    final info = await db.customSelect('PRAGMA table_info($table)').get();
    final cols = info.map((r) => r.read<String>('name')).toList(growable: false);
    _tableColumnsCache[table] = cols;
    return cols;
  }

  /// Collects all local rows that have never been synced (`sync_seq = 0`) or
  /// were modified after [sinceUpdatedAtMs]. When [sinceUpdatedAtMs] is `0`,
  /// exports every row across all 23 synced tables.
  Future<List<LanSyncRow>> collectDirtyRows({
    required int sinceUpdatedAtMs,
  }) async {
    final result = <LanSyncRow>[];

    // Preload join tables once so postings & receipt_items attach inline lists.
    final postingTagsMap = <String, List<String>>{};
    final ptRows = await db
        .customSelect('SELECT posting_uuid, tag_uuid FROM posting_tags')
        .get();
    for (final r in ptRows) {
      final pId = r.read<String>('posting_uuid');
      final tId = r.read<String>('tag_uuid');
      postingTagsMap.putIfAbsent(pId, () => <String>[]).add(tId);
    }
    for (final list in postingTagsMap.values) {
      list.sort();
    }

    final receiptAssigneesMap = <String, List<String>>{};
    final raRows = await db
        .customSelect(
          'SELECT receipt_item_uuid, person_uuid FROM receipt_item_assignees',
        )
        .get();
    for (final r in raRows) {
      final itemId = r.read<String>('receipt_item_uuid');
      final personId = r.read<String>('person_uuid');
      receiptAssigneesMap.putIfAbsent(itemId, () => <String>[]).add(personId);
    }
    for (final list in receiptAssigneesMap.values) {
      list.sort();
    }

    for (final table in kSyncedTablesInInsertOrder) {
      final rows = sinceUpdatedAtMs <= 0
          ? await db.customSelect('SELECT * FROM $table').get()
          : await db.customSelect(
              'SELECT * FROM $table WHERE sync_seq = 0 OR updated_at > ?',
              variables: [Variable<int>(sinceUpdatedAtMs)],
            ).get();

      for (final row in rows) {
        final rawMap = Map<String, Object?>.of(row.data);
        final uuid = rawMap['uuid']?.toString() ?? '';
        if (uuid.isEmpty) continue;
        final updatedAt = (rawMap['updated_at'] as num?)?.toInt() ?? 0;
        final deletedAt = (rawMap['deleted_at'] as num?)?.toInt();
        final syncSeq = (rawMap['sync_seq'] as num?)?.toInt() ?? 0;

        if (table == 'postings') {
          rawMap[kSyncPostingTagUuidsKey] =
              postingTagsMap[uuid] ?? const <String>[];
        } else if (table == 'receipt_items') {
          rawMap[kSyncReceiptAssigneeUuidsKey] =
              receiptAssigneesMap[uuid] ?? const <String>[];
        }

        result.add(
          LanSyncRow(
            table: table,
            uuid: uuid,
            updatedAt: updatedAt,
            deletedAt: deletedAt,
            syncSeq: syncSeq,
            data: rawMap,
          ),
        );
      }
    }

    return result;
  }

  /// Secondary natural `UNIQUE` columns enforced by SQLite in addition to
  /// primary key `uuid`. Checked explicitly before `INSERT OR REPLACE` so a
  /// stale or soft-deleted row from another device/UUID can never silently
  /// delete a live local row on a `UNIQUE` conflict.
  static const Map<String, String> _secondaryUniqueColumn = {
    'currencies': 'code',
    'provider_packages': 'android_package',
  };

  /// Atomically applies incoming remote rows into Drift via Last-Write-Wins
  /// (`updated_at`), stamps local pushed rows with [serverSeq], updates join
  /// tables (`posting_tags`, `receipt_item_assignees`), invalidates materialized
  /// daily rollups, and notifies live Drift streams.
  ///
  /// Returns the number of remote rows applied.
  Future<int> applyRemoteDelta({
    required List<LanSyncRow> remoteRows,
    required List<LanSyncRow> pushedRows,
    required int serverSeq,
  }) async {
    var appliedCount = 0;

    // Pre-cache table schemas before entering the transaction.
    for (final table in kSyncedTablesInInsertOrder) {
      await _columnsForTable(table);
    }

    await db.customStatement('PRAGMA foreign_keys = OFF;');
    try {
      await db.transaction(() async {
        // 1. Mark newly pushed local rows as synced so they won't re-push as
        //    sync_seq = 0 on the next cycle.
        if (serverSeq > 0) {
          for (final pushed in pushedRows) {
            if (!_allowedTables.contains(pushed.table) || pushed.uuid.isEmpty) {
              continue;
            }
            await db.customStatement(
              'UPDATE ${pushed.table} SET sync_seq = ? WHERE uuid = ? AND sync_seq = 0',
              [serverSeq, pushed.uuid],
            );
          }
        }

        // 2. Apply remote rows in strict FK insert order.
        final byTable = <String, List<LanSyncRow>>{};
        for (final row in remoteRows) {
          if (!_allowedTables.contains(row.table) || row.uuid.isEmpty) continue;
          byTable.putIfAbsent(row.table, () => <LanSyncRow>[]).add(row);
        }

        for (final table in kSyncedTablesInInsertOrder) {
          final rows = byTable[table];
          if (rows == null || rows.isEmpty) continue;
          final validColumns = await _columnsForTable(table);
          final validColSet = validColumns.toSet();
          final uniqueCol = _secondaryUniqueColumn[table];

          for (final row in rows) {
            // Check local row timestamp by primary key (Last-Write-Wins).
            final existing = await db.customSelect(
              'SELECT updated_at, sync_seq FROM $table WHERE uuid = ?',
              variables: [Variable<String>(row.uuid)],
            ).getSingleOrNull();

            if (existing != null) {
              final localUpdatedAt = existing.read<int>('updated_at');
              if (localUpdatedAt > row.updatedAt) {
                continue;
              }
            }

            final mergedData = <String, Object?>{
              for (final entry in row.data.entries)
                if (validColSet.contains(entry.key))
                  entry.key: _normalizeSqliteValue(entry.value),
              'uuid': row.uuid,
              'updated_at': row.updatedAt,
              'deleted_at': row.deletedAt,
              'sync_seq': row.syncSeq > 0 ? row.syncSeq : serverSeq,
            };

            // Guard dangling FK on live provider_packages (providers are synced
            // earlier in kSyncedTablesInInsertOrder).
            if (table == 'provider_packages' && !row.isDeleted) {
              final remoteProviderUuid =
                  mergedData['provider_uuid']?.toString() ?? '';
              if (remoteProviderUuid.isEmpty) continue;
              final providerExists = await db.customSelect(
                'SELECT uuid FROM providers WHERE uuid = ? LIMIT 1',
                variables: [Variable<String>(remoteProviderUuid)],
              ).getSingleOrNull();
              if (providerExists == null) continue;
            }

            // Guard dangling FK on live account_qr_images (accounts are synced
            // earlier in kSyncedTablesInInsertOrder).
            if (table == 'account_qr_images' && !row.isDeleted) {
              final remoteAccountUuid =
                  mergedData['account_uuid']?.toString() ?? '';
              if (remoteAccountUuid.isEmpty) continue;
              final accountExists = await db.customSelect(
                'SELECT uuid FROM accounts WHERE uuid = ? LIMIT 1',
                variables: [Variable<String>(remoteAccountUuid)],
              ).getSingleOrNull();
              if (accountExists == null) continue;
            }

            // Backward compatibility with v2.8.0 peers that still sent
            // `qr_image_base64` inline on `accounts`.
            final legacyAccountQr = table == 'accounts'
                ? row.data['qr_image_base64']?.toString().trim()
                : null;
            if (legacyAccountQr != null &&
                legacyAccountQr.isNotEmpty &&
                mergedData['has_qr_image'] == null) {
              mergedData['has_qr_image'] = 1;
            }

            // Guard secondary natural UNIQUE constraints (currencies.code,
            // provider_packages.android_package) so a foreign UUID row never
            // silently wipes out a live or newer local row via INSERT OR REPLACE.
            if (uniqueCol != null) {
              final uniqueVal = mergedData[uniqueCol]?.toString();
              if (uniqueVal != null && uniqueVal.isNotEmpty) {
                final conflict = await db.customSelect(
                  'SELECT uuid, updated_at, deleted_at FROM $table '
                  'WHERE "$uniqueCol" = ? AND uuid != ? LIMIT 1',
                  variables: [
                    Variable<String>(uniqueVal),
                    Variable<String>(row.uuid),
                  ],
                ).getSingleOrNull();

                if (conflict != null) {
                  final conflictUuid = conflict.read<String>('uuid');
                  final conflictUpdatedAt = conflict.read<int>('updated_at');
                  final conflictDeletedAt =
                      conflict.readNullable<int>('deleted_at');

                  // Never let a soft-delete tombstone for a different UUID wipe
                  // out a live local row with the same natural key.
                  if (row.isDeleted && conflictDeletedAt == null) {
                    continue;
                  }

                  // Enforce Last-Write-Wins across conflicting UUIDs.
                  if (conflictUpdatedAt > row.updatedAt) {
                    continue;
                  }

                  // For live provider_packages, do not let an incoming row
                  // pointing to a soft-deleted provider replace a live local
                  // package attached to an active provider.
                  if (table == 'provider_packages' &&
                      !row.isDeleted &&
                      conflictDeletedAt == null) {
                    final remoteProviderUuid =
                        mergedData['provider_uuid']?.toString() ?? '';
                    final activeProvider = await db.customSelect(
                      'SELECT uuid FROM providers '
                      'WHERE uuid = ? AND deleted_at IS NULL AND archived = 0 LIMIT 1',
                      variables: [Variable<String>(remoteProviderUuid)],
                    ).getSingleOrNull();
                    if (activeProvider == null) {
                      continue;
                    }
                  }

                  await db.customStatement(
                    'DELETE FROM $table WHERE uuid = ?',
                    [conflictUuid],
                  );
                }
              }
            }

            final cols = mergedData.keys.toList(growable: false);
            final colSql = cols.map((c) => '"$c"').join(', ');
            final placeholders = List.filled(cols.length, '?').join(', ');
            final values = [for (final c in cols) mergedData[c]];

            await db.customStatement(
              'INSERT OR REPLACE INTO $table ($colSql) VALUES ($placeholders)',
              values,
            );

            // Migrate legacy inline `accounts.qr_image_base64` from older
            // peers into `account_qr_images` via Last-Write-Wins.
            if (legacyAccountQr != null &&
                legacyAccountQr.isNotEmpty &&
                !row.isDeleted) {
              final existingQr = await db.customSelect(
                'SELECT updated_at FROM account_qr_images WHERE uuid = ?',
                variables: [Variable<String>(row.uuid)],
              ).getSingleOrNull();
              final existingQrUpdatedAt =
                  existingQr?.read<int>('updated_at') ?? -1;
              if (existingQrUpdatedAt <= row.updatedAt) {
                await db.customStatement(
                  'INSERT OR REPLACE INTO account_qr_images '
                  '(uuid, account_uuid, qr_image_base64, owner_id, sync_seq, updated_at, deleted_at, sync_scope) '
                  'VALUES (?, ?, ?, ?, ?, ?, NULL, ?)',
                  [
                    row.uuid,
                    row.uuid,
                    legacyAccountQr,
                    mergedData['owner_id'] ?? 'local',
                    row.syncSeq > 0 ? row.syncSeq : serverSeq,
                    row.updatedAt,
                    mergedData['sync_scope'] ?? 'cloud_private',
                  ],
                );
              }
            } else if (table == 'account_qr_images') {
              final targetAccountUuid =
                  mergedData['account_uuid']?.toString() ?? row.uuid;
              await db.customStatement(
                'UPDATE accounts SET has_qr_image = ? WHERE uuid = ?',
                [row.isDeleted ? 0 : 1, targetAccountUuid],
              );
            }

            // Sync inline join tables atomically with their parent row.
            if (table == 'postings' &&
                row.data.containsKey(kSyncPostingTagUuidsKey)) {
              await db.customStatement(
                'DELETE FROM posting_tags WHERE posting_uuid = ?',
                [row.uuid],
              );
              if (!row.isDeleted) {
                final rawTags = row.data[kSyncPostingTagUuidsKey];
                if (rawTags is List) {
                  for (final tagUuid in rawTags) {
                    final tid = tagUuid?.toString() ?? '';
                    if (tid.isEmpty) continue;
                    await db.customStatement(
                      'INSERT OR IGNORE INTO posting_tags (posting_uuid, tag_uuid) VALUES (?, ?)',
                      [row.uuid, tid],
                    );
                  }
                }
              }
            } else if (table == 'receipt_items' &&
                row.data.containsKey(kSyncReceiptAssigneeUuidsKey)) {
              await db.customStatement(
                'DELETE FROM receipt_item_assignees WHERE receipt_item_uuid = ?',
                [row.uuid],
              );
              if (!row.isDeleted) {
                final rawAssignees = row.data[kSyncReceiptAssigneeUuidsKey];
                if (rawAssignees is List) {
                  for (final personUuid in rawAssignees) {
                    final pid = personUuid?.toString() ?? '';
                    if (pid.isEmpty) continue;
                    await db.customStatement(
                      'INSERT OR IGNORE INTO receipt_item_assignees (receipt_item_uuid, person_uuid) VALUES (?, ?)',
                      [row.uuid, pid],
                    );
                  }
                }
              }
            }

            appliedCount++;
          }
        }

        if (appliedCount > 0) {
          // Invalidate materialized rollup cache so reports rebuild cleanly.
          await db.customStatement('DELETE FROM daily_ledger_rollups;');
          await db.customStatement('DELETE FROM daily_rollup_meta;');
        }
      });
    } finally {
      await db.customStatement('PRAGMA foreign_keys = ON;');
    }

    if (appliedCount > 0) {
      db.markTablesUpdated(db.allTables);
    }

    return appliedCount;
  }

  static Object? _normalizeSqliteValue(Object? v) {
    if (v is bool) return v ? 1 : 0;
    return v;
  }
}
