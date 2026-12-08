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
  /// exports every row across all 22 synced tables.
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

          for (final row in rows) {
            // Check local row timestamp (Last-Write-Wins).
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

            final cols = mergedData.keys.toList(growable: false);
            final colSql = cols.map((c) => '"$c"').join(', ');
            final placeholders = List.filled(cols.length, '?').join(', ');
            final values = [for (final c in cols) mergedData[c]];

            await db.customStatement(
              'INSERT OR REPLACE INTO $table ($colSql) VALUES ($placeholders)',
              values,
            );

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
