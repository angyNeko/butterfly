// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';
import '../db/syncable.dart';

/// Odoo-style generic CRUD repository for non-ledger Drift tables inheriting
/// [SyncableTable] (masterdata and segregated entities ONLY).
///
/// **Never** use this class for `entries`, `postings`, or `reconciliations`,
/// which MUST be written exclusively through `DriftLedgerRepository`.
abstract class DriftBaseCrudRepository<TTable extends SyncableTable, TRow,
    TDomain> implements BaseCrudRepository<TDomain> {
  final AppDatabase db;

  const DriftBaseCrudRepository(this.db);

  TableInfo<TTable, TRow> get table;

  TDomain fromRow(TRow row);

  Insertable<TRow> toCompanion(TDomain item, int updatedAtMs);

  /// Optional ordering clauses for [watchAll].
  List<OrderingTerm Function(TTable tbl)> get defaultOrderBy => const [];

  /// Optional filter applied when `includeArchived == false` (e.g.
  /// `archived == false` or `active == true`).
  Expression<bool>? activeFilter(TTable tbl) => null;

  /// Optional hook invoked before soft-deleting a row (e.g. to protect
  /// `isSystem` accounts or `Me` from deletion).
  Future<void> assertCanSoftDelete(TRow row) async {}

  /// Builds a typed partial companion that sets `deleted_at` and `updated_at`.
  Insertable<TRow> softDeleteCompanion(int nowMs);

  @override
  Stream<List<TDomain>> watchAll({bool includeArchived = false}) {
    final query = db.select(table)
      ..where((tbl) {
        Expression<bool> predicate = tbl.deletedAt.isNull();
        if (!includeArchived) {
          final active = activeFilter(tbl);
          if (active != null) {
            predicate = predicate & active;
          }
        }
        return predicate;
      });
    if (defaultOrderBy.isNotEmpty) {
      query.orderBy(defaultOrderBy);
    }
    return query.watch().map((rows) => rows.map(fromRow).toList(growable: false));
  }

  @override
  Future<TDomain?> getByUuid(String uuid) async {
    final row = await (db.select(table)
          ..where((tbl) => tbl.uuid.equals(uuid) & tbl.deletedAt.isNull()))
        .getSingleOrNull();
    return row == null ? null : fromRow(row);
  }

  @override
  Future<void> upsert(TDomain item) async {
    final now = nowEpochMs();
    await db.into(table).insertOnConflictUpdate(toCompanion(item, now));
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = await (db.select(table)
          ..where((tbl) => tbl.uuid.equals(uuid) & tbl.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing == null) return;
    await assertCanSoftDelete(existing);
    final now = nowEpochMs();
    await (db.update(table)..where((tbl) => tbl.uuid.equals(uuid)))
        .write(softDeleteCompanion(now));
  }
}
