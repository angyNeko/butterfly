// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Visibility boundary for rows supporting future cloud synchronization.
enum SyncScope {
  localOnly('local_only'),
  cloudPrivate('cloud_private');

  final String dbValue;
  const SyncScope(this.dbValue);

  static SyncScope fromDbValue(String value) {
    return SyncScope.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => SyncScope.cloudPrivate,
    );
  }
}

enum SyncState {
  disabled,
  idle,
  syncing,
  error,
}

class SyncSnapshot {
  final SyncState state;
  final int lastCursor;
  final int? lastSyncedAtEpochMs;
  final String? errorMessage;

  const SyncSnapshot({
    this.state = SyncState.disabled,
    this.lastCursor = 0,
    this.lastSyncedAtEpochMs,
    this.errorMessage,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncSnapshot &&
          state == other.state &&
          lastCursor == other.lastCursor &&
          lastSyncedAtEpochMs == other.lastSyncedAtEpochMs &&
          errorMessage == other.errorMessage;

  @override
  int get hashCode =>
      Object.hash(state, lastCursor, lastSyncedAtEpochMs, errorMessage);
}

/// Server synchronization headroom contract.
///
/// Local-first builds inject [NoopSyncDriver]. A future sync backend can
/// provide an HTTP/WebSocket implementation without touching UI or schema.
abstract class SyncDriver {
  Stream<SyncSnapshot> watchStatus();
  Future<void> pushPending();
  Future<void> pullChanges();
  Future<void> resetCursor();
}

/// Default offline-first no-op driver for single-device local SQLite usage.
class NoopSyncDriver implements SyncDriver {
  const NoopSyncDriver();

  static const SyncSnapshot _disabledSnapshot = SyncSnapshot(
    state: SyncState.disabled,
  );

  @override
  Stream<SyncSnapshot> watchStatus() => Stream<SyncSnapshot>.value(
        _disabledSnapshot,
      );

  @override
  Future<void> pushPending() async {}

  @override
  Future<void> pullChanges() async {}

  @override
  Future<void> resetCursor() async {}
}
