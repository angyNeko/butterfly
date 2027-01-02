// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:butterfly_core/core.dart';

/// In-memory Drift-free [CreditProfileRepository] for Flutter Web.
class MockCreditProfileRepository implements CreditProfileRepository {
  final Map<String, CreditProfile> _items = {};
  final StreamController<List<CreditProfile>> _ctrl =
      StreamController<List<CreditProfile>>.broadcast();

  void _emit() {
    if (!_ctrl.isClosed) {
      _ctrl.add(
        _items.values
            .where((p) => p.sync.deletedAt == null)
            .toList(growable: false),
      );
    }
  }

  @override
  Stream<List<CreditProfile>> watchAll() async* {
    yield _items.values
        .where((p) => p.sync.deletedAt == null)
        .toList(growable: false);
    yield* _ctrl.stream;
  }

  @override
  Future<CreditProfile?> getByAccountUuid(String accountUuid) async {
    final p = _items[accountUuid];
    return (p == null || p.sync.deletedAt != null) ? null : p;
  }

  @override
  Future<void> upsert(CreditProfile profile) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _items[profile.accountUuid] = profile.copyWith(
      sync: profile.sync.copyWith(updatedAt: now, deletedAt: null),
    );
    _emit();
  }

  @override
  Future<void> softDelete(String accountUuid) async {
    final existing = _items[accountUuid];
    if (existing == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _items[accountUuid] = existing.copyWith(
      sync: existing.sync.copyWith(updatedAt: now, deletedAt: now),
    );
    _emit();
  }
}

/// In-memory Drift-free [OccurrenceAllocationRepository] for Flutter Web.
class MockOccurrenceAllocationRepository
    implements OccurrenceAllocationRepository {
  final Map<String, OccurrenceAllocation> _items = {};
  final StreamController<List<OccurrenceAllocation>> _ctrl =
      StreamController<List<OccurrenceAllocation>>.broadcast();

  List<OccurrenceAllocation> _active() => _items.values
      .where((a) => a.sync.deletedAt == null)
      .toList(growable: false);

  void _emit() {
    if (!_ctrl.isClosed) _ctrl.add(_active());
  }

  @override
  Stream<List<OccurrenceAllocation>> watchAll() async* {
    yield _active();
    yield* _ctrl.stream;
  }

  @override
  Future<List<OccurrenceAllocation>> getByOccurrenceUuid(
    String occurrenceUuid,
  ) async =>
      _active()
          .where((a) => a.occurrenceUuid == occurrenceUuid)
          .toList(growable: false);

  @override
  Future<List<OccurrenceAllocation>> getByEntryUuid(String entryUuid) async =>
      _active()
          .where((a) => a.entryUuid == entryUuid)
          .toList(growable: false);

  @override
  Future<void> upsert(OccurrenceAllocation allocation) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _items[allocation.uuid] = allocation.copyWith(
      sync: allocation.sync.copyWith(updatedAt: now, deletedAt: null),
    );
    _emit();
  }

  @override
  Future<void> softDeleteByEntryUuid(String entryUuid, {int? nowMs}) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    for (final e in _items.entries.toList()) {
      if (e.value.entryUuid == entryUuid && e.value.sync.deletedAt == null) {
        _items[e.key] = e.value.copyWith(
          sync: e.value.sync.copyWith(updatedAt: now, deletedAt: now),
        );
      }
    }
    _emit();
  }

  @override
  Future<void> relinkEntryUuid({
    required String oldEntryUuid,
    required String newEntryUuid,
    int? nowMs,
  }) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    for (final e in _items.entries.toList()) {
      if (e.value.entryUuid == oldEntryUuid && e.value.sync.deletedAt == null) {
        _items[e.key] = e.value.copyWith(
          entryUuid: newEntryUuid,
          sync: e.value.sync.copyWith(updatedAt: now),
        );
      }
    }
    _emit();
  }
}

/// In-memory Drift-free [CreditLimitHistoryRepository] for Flutter Web.
class MockCreditLimitHistoryRepository implements CreditLimitHistoryRepository {
  final AccountRepository? accountRepo;
  final CreditProfileRepository? profileRepo;
  final Map<String, CreditLimitHistoryEntry> _items = {};
  final StreamController<void> _ctrl = StreamController<void>.broadcast();

  MockCreditLimitHistoryRepository({this.accountRepo, this.profileRepo});

  List<CreditLimitHistoryEntry> _forAccount(String accountUuid) {
    final list = _items.values
        .where(
          (e) => e.accountUuid == accountUuid && e.sync.deletedAt == null,
        )
        .toList();
    list.sort((a, b) {
      final dateCmp = b.effectiveDate.compareTo(a.effectiveDate);
      if (dateCmp != 0) return dateCmp;
      return b.sync.updatedAt.compareTo(a.sync.updatedAt);
    });
    return List.unmodifiable(list);
  }

  void _emit() {
    if (!_ctrl.isClosed) _ctrl.add(null);
  }

  @override
  Stream<List<CreditLimitHistoryEntry>> watchForAccount(
    String accountUuid,
  ) async* {
    yield _forAccount(accountUuid);
    await for (final _ in _ctrl.stream) {
      yield _forAccount(accountUuid);
    }
  }

  @override
  Future<List<CreditLimitHistoryEntry>> getForAccount(
    String accountUuid,
  ) async =>
      _forAccount(accountUuid);

  @override
  Future<void> insert(CreditLimitHistoryEntry entry) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _items[entry.uuid] = entry.copyWith(
      sync: entry.sync.copyWith(updatedAt: now, deletedAt: null),
    );
    _emit();
  }

  @override
  Future<void> applyLimitAdjustment({
    required LedgerAccount updatedAccount,
    required CreditProfile updatedProfile,
    required CreditLimitHistoryEntry historyEntry,
  }) async {
    await accountRepo?.upsert(updatedAccount);
    await profileRepo?.upsert(updatedProfile);
    await insert(historyEntry);
  }
}
