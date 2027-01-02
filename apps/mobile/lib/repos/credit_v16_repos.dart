// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';

/// Drift-backed implementation of [CreditProfileRepository] (`credit_profiles`).
class DriftCreditProfileRepository implements CreditProfileRepository {
  final AppDatabase db;

  DriftCreditProfileRepository(this.db);

  CreditProfile _fromRow(CreditProfileRow r) => CreditProfile(
        accountUuid: r.accountUuid,
        creditLimitMinor: r.creditLimitMinor,
        statementDay: r.statementDay,
        dueDay: r.dueDay,
        interestRateBps: r.interestRateBps,
        repaymentMode: CreditRepaymentMode.fromDbValue(r.repaymentMode),
        sync: SyncMeta(
          ownerId: r.ownerId,
          syncSeq: r.syncSeq,
          updatedAt: r.updatedAt,
          deletedAt: r.deletedAt,
          syncScope: SyncScope.fromDbValue(r.syncScope),
        ),
      );

  @override
  Stream<List<CreditProfile>> watchAll() {
    final q = db.select(db.creditProfiles)
      ..where((t) => t.deletedAt.isNull());
    return q.watch().map((rows) => rows.map(_fromRow).toList(growable: false));
  }

  @override
  Future<CreditProfile?> getByAccountUuid(String accountUuid) async {
    final q = db.select(db.creditProfiles)
      ..where((t) => t.accountUuid.equals(accountUuid) & t.deletedAt.isNull());
    final row = await q.getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<void> upsert(CreditProfile profile) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.creditProfiles).insertOnConflictUpdate(
          CreditProfilesCompanion(
            uuid: Value(profile.accountUuid),
            ownerId: Value(profile.sync.ownerId),
            syncSeq: Value(profile.sync.syncSeq),
            updatedAt: Value(now),
            deletedAt: const Value(null),
            syncScope: Value(profile.sync.syncScope.dbValue),
            accountUuid: Value(profile.accountUuid),
            creditLimitMinor: Value(profile.creditLimitMinor),
            statementDay: Value(profile.statementDay),
            dueDay: Value(profile.dueDay),
            interestRateBps: Value(profile.interestRateBps),
            repaymentMode: Value(profile.repaymentMode.dbValue),
          ),
        );
  }

  @override
  Future<void> softDelete(String accountUuid) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (db.update(db.creditProfiles)
          ..where((t) => t.accountUuid.equals(accountUuid)))
        .write(
      CreditProfilesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }
}

/// Drift-backed implementation of [OccurrenceAllocationRepository]
/// (`occurrence_allocations`).
class DriftOccurrenceAllocationRepository
    implements OccurrenceAllocationRepository {
  final AppDatabase db;

  DriftOccurrenceAllocationRepository(this.db);

  OccurrenceAllocation _fromRow(OccurrenceAllocationRow r) =>
      OccurrenceAllocation(
        uuid: r.uuid,
        occurrenceUuid: r.occurrenceUuid,
        entryUuid: r.entryUuid,
        allocationKind: OccurrenceAllocationKind.fromDbValue(r.allocationKind),
        principalMinor: r.principalMinor,
        interestMinor: r.interestMinor,
        feeMinor: r.feeMinor,
        allocatedAt: r.allocatedAt,
        sync: SyncMeta(
          ownerId: r.ownerId,
          syncSeq: r.syncSeq,
          updatedAt: r.updatedAt,
          deletedAt: r.deletedAt,
          syncScope: SyncScope.fromDbValue(r.syncScope),
        ),
      );

  @override
  Stream<List<OccurrenceAllocation>> watchAll() {
    final q = db.select(db.occurrenceAllocations)
      ..where((t) => t.deletedAt.isNull());
    return q.watch().map((rows) => rows.map(_fromRow).toList(growable: false));
  }

  @override
  Future<List<OccurrenceAllocation>> getByOccurrenceUuid(
    String occurrenceUuid,
  ) async {
    final q = db.select(db.occurrenceAllocations)
      ..where(
        (t) =>
            t.occurrenceUuid.equals(occurrenceUuid) & t.deletedAt.isNull(),
      );
    final rows = await q.get();
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<List<OccurrenceAllocation>> getByEntryUuid(String entryUuid) async {
    final q = db.select(db.occurrenceAllocations)
      ..where((t) => t.entryUuid.equals(entryUuid) & t.deletedAt.isNull());
    final rows = await q.get();
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> upsert(OccurrenceAllocation allocation) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.occurrenceAllocations).insertOnConflictUpdate(
          OccurrenceAllocationsCompanion(
            uuid: Value(allocation.uuid),
            ownerId: Value(allocation.sync.ownerId),
            syncSeq: Value(allocation.sync.syncSeq),
            updatedAt: Value(now),
            deletedAt: const Value(null),
            syncScope: Value(allocation.sync.syncScope.dbValue),
            occurrenceUuid: Value(allocation.occurrenceUuid),
            entryUuid: Value(allocation.entryUuid),
            allocationKind: Value(allocation.allocationKind.dbValue),
            principalMinor: Value(allocation.principalMinor),
            interestMinor: Value(allocation.interestMinor),
            feeMinor: Value(allocation.feeMinor),
            allocatedAt: Value(allocation.allocatedAt),
          ),
        );
  }

  @override
  Future<void> softDeleteByEntryUuid(String entryUuid, {int? nowMs}) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await (db.update(db.occurrenceAllocations)
          ..where((t) => t.entryUuid.equals(entryUuid) & t.deletedAt.isNull()))
        .write(
      OccurrenceAllocationsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  @override
  Future<void> relinkEntryUuid({
    required String oldEntryUuid,
    required String newEntryUuid,
    int? nowMs,
  }) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await (db.update(db.occurrenceAllocations)
          ..where(
            (t) => t.entryUuid.equals(oldEntryUuid) & t.deletedAt.isNull(),
          ))
        .write(
      OccurrenceAllocationsCompanion(
        entryUuid: Value(newEntryUuid),
        updatedAt: Value(now),
      ),
    );
  }
}

/// Drift-backed implementation of [CreditLimitHistoryRepository]
/// (`credit_limit_history`).
class DriftCreditLimitHistoryRepository
    implements CreditLimitHistoryRepository {
  final AppDatabase db;

  DriftCreditLimitHistoryRepository(this.db);

  CreditLimitHistoryEntry _fromRow(CreditLimitHistoryRow r) =>
      CreditLimitHistoryEntry(
        uuid: r.uuid,
        accountUuid: r.accountUuid,
        effectiveDate: r.effectiveDate,
        previousLimitMinor: r.previousLimitMinor,
        newLimitMinor: r.newLimitMinor,
        kind: CreditLimitChangeKind.fromDbValue(r.kind),
        expiresOn: r.expiresOn,
        notes: r.notes,
        sync: SyncMeta(
          ownerId: r.ownerId,
          syncSeq: r.syncSeq,
          updatedAt: r.updatedAt,
          deletedAt: r.deletedAt,
          syncScope: SyncScope.fromDbValue(r.syncScope),
        ),
      );

  @override
  Stream<List<CreditLimitHistoryEntry>> watchForAccount(String accountUuid) {
    final q = db.select(db.creditLimitHistory)
      ..where(
        (t) => t.accountUuid.equals(accountUuid) & t.deletedAt.isNull(),
      )
      ..orderBy([
        (t) => OrderingTerm(
              expression: t.effectiveDate,
              mode: OrderingMode.desc,
            ),
        (t) => OrderingTerm(
              expression: t.updatedAt,
              mode: OrderingMode.desc,
            ),
      ]);
    return q.watch().map((rows) => rows.map(_fromRow).toList(growable: false));
  }

  @override
  Future<List<CreditLimitHistoryEntry>> getForAccount(
    String accountUuid,
  ) async {
    final q = db.select(db.creditLimitHistory)
      ..where(
        (t) => t.accountUuid.equals(accountUuid) & t.deletedAt.isNull(),
      )
      ..orderBy([
        (t) => OrderingTerm(
              expression: t.effectiveDate,
              mode: OrderingMode.desc,
            ),
        (t) => OrderingTerm(
              expression: t.updatedAt,
              mode: OrderingMode.desc,
            ),
      ]);
    final rows = await q.get();
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> insert(CreditLimitHistoryEntry entry) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.creditLimitHistory).insertOnConflictUpdate(
          CreditLimitHistoryCompanion(
            uuid: Value(entry.uuid),
            ownerId: Value(entry.sync.ownerId),
            syncSeq: Value(entry.sync.syncSeq),
            updatedAt: Value(now),
            deletedAt: const Value(null),
            syncScope: Value(entry.sync.syncScope.dbValue),
            accountUuid: Value(entry.accountUuid),
            effectiveDate: Value(entry.effectiveDate),
            previousLimitMinor: Value(entry.previousLimitMinor),
            newLimitMinor: Value(entry.newLimitMinor),
            kind: Value(entry.kind.dbValue),
            expiresOn: Value(entry.expiresOn),
            notes: Value(entry.notes),
          ),
        );
  }

  @override
  Future<void> applyLimitAdjustment({
    required LedgerAccount updatedAccount,
    required CreditProfile updatedProfile,
    required CreditLimitHistoryEntry historyEntry,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction(() async {
      await (db.update(db.accounts)
            ..where((t) => t.uuid.equals(updatedAccount.uuid)))
          .write(
        AccountsCompanion(
          creditLimitMinor: Value(updatedAccount.creditLimitMinor),
          updatedAt: Value(now),
        ),
      );
      await db.into(db.creditProfiles).insertOnConflictUpdate(
            CreditProfilesCompanion(
              uuid: Value(updatedProfile.accountUuid),
              ownerId: Value(updatedProfile.sync.ownerId),
              syncSeq: Value(updatedProfile.sync.syncSeq),
              updatedAt: Value(now),
              deletedAt: const Value(null),
              syncScope: Value(updatedProfile.sync.syncScope.dbValue),
              accountUuid: Value(updatedProfile.accountUuid),
              creditLimitMinor: Value(updatedProfile.creditLimitMinor),
              statementDay: Value(updatedProfile.statementDay),
              dueDay: Value(updatedProfile.dueDay),
              interestRateBps: Value(updatedProfile.interestRateBps),
              repaymentMode: Value(updatedProfile.repaymentMode.dbValue),
            ),
          );
      await db.into(db.creditLimitHistory).insertOnConflictUpdate(
            CreditLimitHistoryCompanion(
              uuid: Value(historyEntry.uuid),
              ownerId: Value(historyEntry.sync.ownerId),
              syncSeq: Value(historyEntry.sync.syncSeq),
              updatedAt: Value(now),
              deletedAt: const Value(null),
              syncScope: Value(historyEntry.sync.syncScope.dbValue),
              accountUuid: Value(historyEntry.accountUuid),
              effectiveDate: Value(historyEntry.effectiveDate),
              previousLimitMinor: Value(historyEntry.previousLimitMinor),
              newLimitMinor: Value(historyEntry.newLimitMinor),
              kind: Value(historyEntry.kind.dbValue),
              expiresOn: Value(historyEntry.expiresOn),
              notes: Value(historyEntry.notes),
            ),
          );
    });
  }
}
