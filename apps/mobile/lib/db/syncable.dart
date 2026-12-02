// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

/// Shared synchronization and soft-delete columns inherited by every synced
/// Drift table so future cloud sync requires zero schema rewrites.
mixin SyncableTable on Table {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  TextColumn get uuid => text()();

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  TextColumn get ownerId => text().withDefault(const Constant('local'))();

  /// Monotonic server cursor watermark.
  IntColumn get syncSeq => integer().withDefault(const Constant(0))();

  /// Last modification timestamp in epoch milliseconds.
  IntColumn get updatedAt => integer()();

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  IntColumn get deletedAt => integer().nullable()();

  /// `'local_only'` | `'cloud_private'`.
  TextColumn get syncScope =>
      text().withDefault(const Constant('cloud_private'))();

  @override
  Set<Column> get primaryKey => {uuid};
}

/// Current epoch milliseconds for `updated_at` / `deleted_at` timestamps.
int nowEpochMs() => DateTime.now().millisecondsSinceEpoch;

/// Converts Drift sync columns into a pure-Dart [SyncMeta] value object.
SyncMeta syncMetaFromColumns({
  required String ownerId,
  required int syncSeq,
  required int updatedAt,
  required int? deletedAt,
  required String syncScope,
}) {
  return SyncMeta(
    ownerId: ownerId,
    syncSeq: syncSeq,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    syncScope: SyncScope.fromDbValue(syncScope),
  );
}
