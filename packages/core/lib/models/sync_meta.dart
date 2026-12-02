// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../sync/sync_driver.dart';

/// Shared synchronization metadata mirrored by every Drift `SyncableTable`.
class SyncMeta {
  final String ownerId;
  final int syncSeq;
  final int updatedAt;
  final int? deletedAt;
  final SyncScope syncScope;

  const SyncMeta({
    this.ownerId = 'local',
    this.syncSeq = 0,
    this.updatedAt = 0,
    this.deletedAt,
    this.syncScope = SyncScope.cloudPrivate,
  });

  bool get isDeleted => deletedAt != null;

  SyncMeta copyWith({
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    int? deletedAt,
    bool clearDeletedAt = false,
    SyncScope? syncScope,
  }) {
    return SyncMeta(
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      syncScope: syncScope ?? this.syncScope,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncMeta &&
          ownerId == other.ownerId &&
          syncSeq == other.syncSeq &&
          updatedAt == other.updatedAt &&
          deletedAt == other.deletedAt &&
          syncScope == other.syncScope;

  @override
  int get hashCode =>
      Object.hash(ownerId, syncSeq, updatedAt, deletedAt, syncScope);
}
