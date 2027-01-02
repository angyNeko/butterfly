// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/app_db.dart';
import '../db/syncable.dart';
import '../db/tables.dart';
import 'base_crud.dart';

// ---------------------------------------------------------------------------
// 1. Currencies
// ---------------------------------------------------------------------------

class DriftCurrencyRepository
    extends DriftBaseCrudRepository<Currencies, CurrencyRow, CurrencyRecord>
    implements CurrencyRepository {
  const DriftCurrencyRepository(super.db);

  @override
  TableInfo<Currencies, CurrencyRow> get table => db.currencies;

  @override
  Expression<bool>? activeFilter(Currencies tbl) => tbl.active.equals(true);

  @override
  List<OrderingTerm Function(Currencies tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.desc(t.isDefault),
        (t) => OrderingTerm.asc(t.code),
      ];

  @override
  CurrencyRecord fromRow(CurrencyRow row) => CurrencyRecord(
        uuid: row.uuid,
        code: row.code,
        symbol: row.symbol,
        minorUnitFactor: row.minorUnitFactor,
        isDefault: row.isDefault,
        active: row.active,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<CurrencyRow> toCompanion(CurrencyRecord item, int updatedAtMs) =>
      CurrenciesCompanion(
        uuid: Value(item.uuid),
        code: Value(item.code.toUpperCase()),
        symbol: Value(item.symbol),
        minorUnitFactor: Value(item.minorUnitFactor),
        isDefault: Value(item.isDefault),
        active: Value(item.active),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Insertable<CurrencyRow> softDeleteCompanion(int nowMs) => CurrenciesCompanion(
        active: const Value(false),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );

  @override
  Future<void> assertCanSoftDelete(CurrencyRow row) async {
    if (row.isDefault) {
      throw SystemRecordProtectedException(
        'Cannot delete default currency ${row.code}.',
      );
    }
  }

  @override
  Stream<CurrencyRecord?> watchDefault() {
    return (db.select(db.currencies)
          ..where(
            (t) =>
                t.isDefault.equals(true) &
                t.active.equals(true) &
                t.deletedAt.isNull(),
          )
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row == null ? null : fromRow(row));
  }

  @override
  Future<void> upsert(CurrencyRecord item) async {
    final now = nowEpochMs();
    final upper = item.code.trim().toUpperCase();
    await db.transaction(() async {
      // Remove any soft-deleted or stale conflicting row occupying UNIQUE(code)
      // under a different UUID so re-adding a previously deleted currency never
      // throws a SQLite UNIQUE constraint error.
      await (db.delete(db.currencies)
            ..where(
              (t) =>
                  t.code.equals(upper) &
                  t.uuid.isNotValue(item.uuid) &
                  (t.deletedAt.isNotNull() | t.active.equals(false)),
            ))
          .go();
      await db.into(db.currencies).insertOnConflictUpdate(
            toCompanion(item.copyWith(code: upper), now),
          );
    });
  }

  @override
  Future<CurrencyRecord?> getByCode(String code) async {
    final row = await (db.select(db.currencies)
          ..where(
            (t) =>
                t.code.equals(code.toUpperCase()) & t.deletedAt.isNull(),
          ))
        .getSingleOrNull();
    return row == null ? null : fromRow(row);
  }

  @override
  Future<void> setDefault(String code) async {
    final upper = code.toUpperCase();
    final now = nowEpochMs();
    await db.transaction(() async {
      await (db.update(db.currencies)..where((t) => t.deletedAt.isNull()))
          .write(CurrenciesCompanion(
        isDefault: const Value(false),
        updatedAt: Value(now),
      ));
      await (db.update(db.currencies)
            ..where((t) => t.code.equals(upper) & t.deletedAt.isNull()))
          .write(CurrenciesCompanion(
        isDefault: const Value(true),
        active: const Value(true),
        updatedAt: Value(now),
      ));
    });
  }
}

// ---------------------------------------------------------------------------
// 2. Account Groups
// ---------------------------------------------------------------------------

class DriftAccountGroupRepository
    extends DriftBaseCrudRepository<AccountGroups, AccountGroupRow, AccountGroup>
    implements AccountGroupRepository {
  const DriftAccountGroupRepository(super.db);

  @override
  TableInfo<AccountGroups, AccountGroupRow> get table => db.accountGroups;

  @override
  List<OrderingTerm Function(AccountGroups tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.name),
      ];

  @override
  AccountGroup fromRow(AccountGroupRow row) => AccountGroup(
        uuid: row.uuid,
        name: row.name,
        nature: AccountNature.fromDbValue(row.nature),
        sortOrder: row.sortOrder,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<AccountGroupRow> toCompanion(AccountGroup item, int updatedAtMs) =>
      AccountGroupsCompanion(
        uuid: Value(item.uuid),
        name: Value(item.name),
        nature: Value(item.nature.dbValue),
        sortOrder: Value(item.sortOrder),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Insertable<AccountGroupRow> softDeleteCompanion(int nowMs) =>
      AccountGroupsCompanion(
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );
}

// ---------------------------------------------------------------------------
// 3. Accounts (Unified Chart of Accounts)
// ---------------------------------------------------------------------------

class DriftAccountRepository
    extends DriftBaseCrudRepository<Accounts, AccountRow, LedgerAccount>
    implements AccountRepository {
  const DriftAccountRepository(super.db);

  @override
  TableInfo<Accounts, AccountRow> get table => db.accounts;

  @override
  Expression<bool>? activeFilter(Accounts tbl) => tbl.archived.equals(false);

  @override
  List<OrderingTerm Function(Accounts tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.name),
      ];

  static List<String> _decodeKeywords(String? jsonStr) {
    if (jsonStr == null || jsonStr.isEmpty) return const [];
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList(growable: false);
      }
    } catch (_) {}
    return const [];
  }

  static String? _encodeKeywords(List<String> keywords) {
    if (keywords.isEmpty) return null;
    return jsonEncode(keywords);
  }

  @override
  LedgerAccount fromRow(AccountRow row) => LedgerAccount(
        uuid: row.uuid,
        parentUuid: row.parentUuid,
        providerUuid: row.providerUuid,
        accountGroupUuid: row.accountGroupUuid,
        currencyCode: row.currencyCode,
        code: row.code,
        name: row.name,
        nature: AccountNature.fromDbValue(row.nature),
        accountSubtype: AccountSubtype.tryFromDbValue(row.accountSubtype),
        taxTag: TaxTag.fromDbValue(row.taxTag),
        creditLimitMinor: row.creditLimitMinor,
        statementDay: row.statementDay,
        dueDay: row.dueDay,
        interestRateBps: row.interestRateBps,
        iconKey: row.iconKey,
        colorHex: row.colorHex,
        lastFourDigits: row.lastFourDigits,
        matchKeywords: _decodeKeywords(row.matchKeywordsJson),
        hasQrImage: row.hasQrImage,
        qrPayload: row.qrPayload,
        qrAccountName: row.qrAccountName,
        qrAccountNumber: row.qrAccountNumber,
        showOnHome: row.showOnHome,
        sortOrder: row.sortOrder,
        isSystem: row.isSystem,
        archived: row.archived,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<AccountRow> toCompanion(LedgerAccount item, int updatedAtMs) =>
      AccountsCompanion(
        uuid: Value(item.uuid),
        parentUuid: Value(item.parentUuid),
        providerUuid: Value(item.providerUuid),
        accountGroupUuid: Value(item.accountGroupUuid),
        currencyCode: Value(item.currencyCode),
        code: Value(item.code),
        name: Value(item.name),
        nature: Value(item.nature.dbValue),
        accountSubtype: Value(item.effectiveSubtype.dbValue),
        taxTag: Value(item.taxTag.dbValue),
        creditLimitMinor: Value(item.creditLimitMinor),
        statementDay: Value(item.statementDay),
        dueDay: Value(item.dueDay),
        interestRateBps: Value(item.interestRateBps),
        iconKey: Value(item.iconKey),
        colorHex: Value(item.colorHex),
        lastFourDigits: Value(item.lastFourDigits),
        matchKeywordsJson: Value(_encodeKeywords(item.matchKeywords)),
        hasQrImage: Value(item.hasQrImage),
        qrPayload: Value(item.qrPayload),
        qrAccountName: Value(item.qrAccountName),
        qrAccountNumber: Value(item.qrAccountNumber),
        showOnHome: Value(item.showOnHome),
        sortOrder: Value(item.sortOrder),
        isSystem: Value(item.isSystem),
        archived: Value(item.archived),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  /// Update-only companion used on conflict in [upsert] so routine account
  /// metadata saves (e.g. account editors holding a pre-sync snapshot) never
  /// clobber `has_qr_image` or `qr_payload`, which are managed exclusively by
  /// [setQrImage], [removeQrImage], and sync.
  AccountsCompanion _metadataUpdateCompanion(
    LedgerAccount item,
    int updatedAtMs,
  ) =>
      AccountsCompanion(
        parentUuid: Value(item.parentUuid),
        providerUuid: Value(item.providerUuid),
        accountGroupUuid: Value(item.accountGroupUuid),
        currencyCode: Value(item.currencyCode),
        code: Value(item.code),
        name: Value(item.name),
        nature: Value(item.nature.dbValue),
        accountSubtype: Value(item.effectiveSubtype.dbValue),
        taxTag: Value(item.taxTag.dbValue),
        creditLimitMinor: Value(item.creditLimitMinor),
        statementDay: Value(item.statementDay),
        dueDay: Value(item.dueDay),
        interestRateBps: Value(item.interestRateBps),
        iconKey: Value(item.iconKey),
        colorHex: Value(item.colorHex),
        lastFourDigits: Value(item.lastFourDigits),
        matchKeywordsJson: Value(_encodeKeywords(item.matchKeywords)),
        qrAccountName: Value(item.qrAccountName),
        qrAccountNumber: Value(item.qrAccountNumber),
        showOnHome: Value(item.showOnHome),
        sortOrder: Value(item.sortOrder),
        isSystem: Value(item.isSystem),
        archived: Value(item.archived),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Future<void> upsert(LedgerAccount item) async {
    final now = nowEpochMs();
    await db.into(db.accounts).insert(
          toCompanion(item, now),
          onConflict: DoUpdate(
            (_) => _metadataUpdateCompanion(item, now),
          ),
        );
  }

  @override
  Insertable<AccountRow> softDeleteCompanion(int nowMs) => AccountsCompanion(
        archived: const Value(true),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );

  @override
  Future<void> assertCanSoftDelete(AccountRow row) async {
    if (row.isSystem) {
      throw SystemRecordProtectedException(
        'System account "${row.name}" (${row.code}) cannot be deleted.',
      );
    }
  }

  @override
  Future<LedgerAccount?> getByCode(String code) async {
    final row = await (db.select(db.accounts)
          ..where((t) => t.code.equals(code) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : fromRow(row);
  }

  @override
  Stream<List<LedgerAccount>> watchByNature(
    AccountNature nature, {
    bool includeArchived = false,
  }) {
    final query = db.select(db.accounts)
      ..where((t) {
        Expression<bool> pred =
            t.nature.equals(nature.dbValue) & t.deletedAt.isNull();
        if (!includeArchived) {
          pred = pred & t.archived.equals(false);
        }
        return pred;
      })
      ..orderBy(defaultOrderBy);
    return query.watch().map((rows) => rows.map(fromRow).toList(growable: false));
  }

  @override
  Stream<List<LedgerAccount>> watchHomeAccounts() {
    final query = db.select(db.accounts)
      ..where(
        (t) =>
            t.deletedAt.isNull() &
            t.archived.equals(false) &
            t.isSystem.equals(false) &
            t.showOnHome.equals(true) &
            t.nature.isIn([
              AccountNature.asset.dbValue,
              AccountNature.liability.dbValue,
            ]),
      )
      ..orderBy(defaultOrderBy);
    return query.watch().map((rows) => rows.map(fromRow).toList(growable: false));
  }

  @override
  Future<void> reorder(List<String> orderedUuids) async {
    final now = nowEpochMs();
    await db.transaction(() async {
      for (var i = 0; i < orderedUuids.length; i++) {
        await (db.update(db.accounts)
              ..where((t) => t.uuid.equals(orderedUuids[i])))
            .write(AccountsCompanion(
          sortOrder: Value(i * 10),
          updatedAt: Value(now),
        ));
      }
    });
  }

  @override
  Stream<String?> watchQrImage(String accountUuid) {
    final query = db.selectOnly(db.accountQrImages)
      ..addColumns([db.accountQrImages.qrImageBase64])
      ..where(
        db.accountQrImages.accountUuid.equals(accountUuid) &
            db.accountQrImages.deletedAt.isNull(),
      )
      ..limit(1);
    return query.watchSingleOrNull().map(
          (row) => row?.read(db.accountQrImages.qrImageBase64),
        );
  }

  @override
  Future<String?> getQrImage(String accountUuid) async {
    final query = db.selectOnly(db.accountQrImages)
      ..addColumns([db.accountQrImages.qrImageBase64])
      ..where(
        db.accountQrImages.accountUuid.equals(accountUuid) &
            db.accountQrImages.deletedAt.isNull(),
      )
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row?.read(db.accountQrImages.qrImageBase64);
  }

  @override
  Future<void> setQrImage(
    String accountUuid, {
    required String qrImageBase64,
    String? qrPayload,
    bool clearQrPayload = false,
  }) async {
    final now = nowEpochMs();
    await db.transaction(() async {
      await db.into(db.accountQrImages).insertOnConflictUpdate(
            AccountQrImagesCompanion(
              uuid: Value(accountUuid),
              accountUuid: Value(accountUuid),
              qrImageBase64: Value(qrImageBase64),
              syncSeq: const Value(0),
              updatedAt: Value(now),
              deletedAt: const Value(null),
            ),
          );
      await (db.update(db.accounts)..where((t) => t.uuid.equals(accountUuid)))
          .write(
        AccountsCompanion(
          hasQrImage: const Value(true),
          qrPayload: clearQrPayload
              ? const Value(null)
              : (qrPayload != null ? Value(qrPayload) : const Value.absent()),
          syncSeq: const Value(0),
          updatedAt: Value(now),
        ),
      );
    });
  }

  @override
  Future<void> removeQrImage(String accountUuid) async {
    final now = nowEpochMs();
    await db.transaction(() async {
      await (db.update(db.accountQrImages)
            ..where((t) => t.accountUuid.equals(accountUuid)))
          .write(
        AccountQrImagesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          syncSeq: const Value(0),
        ),
      );
      await (db.update(db.accounts)..where((t) => t.uuid.equals(accountUuid)))
          .write(
        AccountsCompanion(
          hasQrImage: const Value(false),
          qrPayload: const Value(null),
          syncSeq: const Value(0),
          updatedAt: Value(now),
        ),
      );
    });
  }
}

// ---------------------------------------------------------------------------
// 4. Ledger Tags
// ---------------------------------------------------------------------------

class DriftLedgerTagRepository
    extends DriftBaseCrudRepository<LedgerTags, LedgerTagRow, LedgerTag>
    implements LedgerTagRepository {
  const DriftLedgerTagRepository(super.db);

  @override
  TableInfo<LedgerTags, LedgerTagRow> get table => db.ledgerTags;

  @override
  Expression<bool>? activeFilter(LedgerTags tbl) => tbl.active.equals(true);

  @override
  List<OrderingTerm Function(LedgerTags tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.asc(t.name),
      ];

  @override
  LedgerTag fromRow(LedgerTagRow row) => LedgerTag(
        uuid: row.uuid,
        name: row.name,
        scope: TagScope.fromDbValue(row.scope),
        colorHex: row.colorHex,
        excludeFromDailyGauge: row.excludeFromDailyGauge,
        isTaxDeductible: row.isTaxDeductible,
        active: row.active,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<LedgerTagRow> toCompanion(LedgerTag item, int updatedAtMs) =>
      LedgerTagsCompanion(
        uuid: Value(item.uuid),
        name: Value(item.name),
        scope: Value(item.scope.dbValue),
        colorHex: Value(item.colorHex),
        excludeFromDailyGauge: Value(item.excludeFromDailyGauge),
        isTaxDeductible: Value(item.isTaxDeductible),
        active: Value(item.active),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Insertable<LedgerTagRow> softDeleteCompanion(int nowMs) =>
      LedgerTagsCompanion(
        active: const Value(false),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );
}

// ---------------------------------------------------------------------------
// 5. Schedule Cadences
// ---------------------------------------------------------------------------

class DriftScheduleCadenceRepository extends DriftBaseCrudRepository<
    ScheduleCadences, ScheduleCadenceRow, ScheduleCadence>
    implements ScheduleCadenceRepository {
  const DriftScheduleCadenceRepository(super.db);

  @override
  TableInfo<ScheduleCadences, ScheduleCadenceRow> get table =>
      db.scheduleCadences;

  @override
  Expression<bool>? activeFilter(ScheduleCadences tbl) =>
      tbl.active.equals(true);

  @override
  List<OrderingTerm Function(ScheduleCadences tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.asc(t.name),
      ];

  @override
  ScheduleCadence fromRow(ScheduleCadenceRow row) => ScheduleCadence(
        uuid: row.uuid,
        name: row.name,
        intervalUnit: CadenceIntervalUnit.fromDbValue(row.intervalUnit),
        intervalCount: row.intervalCount,
        dayOfMonthSpec: row.dayOfMonthSpec,
        active: row.active,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<ScheduleCadenceRow> toCompanion(
    ScheduleCadence item,
    int updatedAtMs,
  ) =>
      ScheduleCadencesCompanion(
        uuid: Value(item.uuid),
        name: Value(item.name),
        intervalUnit: Value(item.intervalUnit.dbValue),
        intervalCount: Value(item.intervalCount),
        dayOfMonthSpec: Value(item.dayOfMonthSpec),
        active: Value(item.active),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Insertable<ScheduleCadenceRow> softDeleteCompanion(int nowMs) =>
      ScheduleCadencesCompanion(
        active: const Value(false),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );
}

// ---------------------------------------------------------------------------
// 6. People (+ Contacts & Channels)
// ---------------------------------------------------------------------------

class DriftPersonRepository
    extends DriftBaseCrudRepository<People, PersonRow, Person>
    implements PersonRepository {
  const DriftPersonRepository(super.db);

  @override
  TableInfo<People, PersonRow> get table => db.people;

  @override
  Expression<bool>? activeFilter(People tbl) => tbl.archived.equals(false);

  @override
  List<OrderingTerm Function(People tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.desc(t.isSelf),
        (t) => OrderingTerm.asc(t.name),
      ];

  @override
  Person fromRow(PersonRow row) => Person(
        uuid: row.uuid,
        name: row.name,
        isSelf: row.isSelf,
        avatarColor: row.avatarColor,
        defaultCollectionAccountUuid: row.defaultCollectionAccountUuid,
        archived: row.archived,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<PersonRow> toCompanion(Person item, int updatedAtMs) =>
      PeopleCompanion(
        uuid: Value(item.uuid),
        name: Value(item.name),
        isSelf: Value(item.isSelf),
        avatarColor: Value(item.avatarColor),
        defaultCollectionAccountUuid: Value(item.defaultCollectionAccountUuid),
        archived: Value(item.archived),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Insertable<PersonRow> softDeleteCompanion(int nowMs) => PeopleCompanion(
        archived: const Value(true),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );

  @override
  Future<void> assertCanSoftDelete(PersonRow row) async {
    if (row.isSelf) {
      throw const SystemRecordProtectedException(
        'The primary "Me" person record cannot be deleted.',
      );
    }
  }

  PersonContact _contactFromRow(PersonContactRow row) => PersonContact(
        uuid: row.uuid,
        personUuid: row.personUuid,
        label: row.label,
        phone: row.phone,
        email: row.email,
        isPrimary: row.isPrimary,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  PersonChannel _channelFromRow(PersonChannelRow row) => PersonChannel(
        uuid: row.uuid,
        personUuid: row.personUuid,
        providerUuid: row.providerUuid,
        accountNumber: row.accountNumber,
        accountName: row.accountName,
        senderAlias: row.senderAlias,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Future<Person> getSelf() async {
    final row = await (db.select(db.people)
          ..where((t) => t.isSelf.equals(true) & t.deletedAt.isNull())
          ..limit(1))
        .getSingle();
    return fromRow(row);
  }

  @override
  Stream<List<PersonWithDetails>> watchWithDetails({
    bool includeArchived = false,
  }) {
    // Watch all three underlying tables via a single Drift table-updates trigger
    // so adding a contact or channel immediately refreshes the combined list.
    final trigger = db.tableUpdates(
      TableUpdateQuery.onAllTables([
        db.people,
        db.personContacts,
        db.personChannels,
      ]),
    );

    Future<List<PersonWithDetails>> load() async {
      final peopleRows = await (db.select(db.people)
            ..where((t) {
              Expression<bool> pred = t.deletedAt.isNull();
              if (!includeArchived) {
                pred = pred & t.archived.equals(false);
              }
              return pred;
            })
            ..orderBy(defaultOrderBy))
          .get();

      final contacts = await (db.select(db.personContacts)
            ..where((t) => t.deletedAt.isNull()))
          .get();
      final channels = await (db.select(db.personChannels)
            ..where((t) => t.deletedAt.isNull()))
          .get();

      final contactsByPerson = <String, List<PersonContact>>{};
      for (final c in contacts) {
        contactsByPerson
            .putIfAbsent(c.personUuid, () => [])
            .add(_contactFromRow(c));
      }
      final channelsByPerson = <String, List<PersonChannel>>{};
      for (final ch in channels) {
        channelsByPerson
            .putIfAbsent(ch.personUuid, () => [])
            .add(_channelFromRow(ch));
      }

      return peopleRows
          .map(
            (p) => PersonWithDetails(
              person: fromRow(p),
              contacts: List.unmodifiable(contactsByPerson[p.uuid] ?? const []),
              channels: List.unmodifiable(channelsByPerson[p.uuid] ?? const []),
            ),
          )
          .toList(growable: false);
    }

    late final StreamController<List<PersonWithDetails>> controller;
    StreamSubscription<Set<TableUpdate>>? sub;
    controller = StreamController<List<PersonWithDetails>>(
      onListen: () async {
        controller.add(await load());
        sub = trigger.listen((_) async {
          if (!controller.isClosed) {
            controller.add(await load());
          }
        });
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<void> upsertContact(PersonContact contact) async {
    final now = nowEpochMs();
    await db.into(db.personContacts).insertOnConflictUpdate(
          PersonContactsCompanion(
            uuid: Value(contact.uuid),
            personUuid: Value(contact.personUuid),
            label: Value(contact.label),
            phone: Value(contact.phone),
            email: Value(contact.email),
            isPrimary: Value(contact.isPrimary),
            ownerId: Value(contact.sync.ownerId),
            syncSeq: Value(contact.sync.syncSeq),
            updatedAt: Value(now),
            deletedAt: Value(contact.sync.deletedAt),
            syncScope: Value(contact.sync.syncScope.dbValue),
          ),
        );
  }

  @override
  Future<void> softDeleteContact(String contactUuid) async {
    final now = nowEpochMs();
    await (db.update(db.personContacts)
          ..where((t) => t.uuid.equals(contactUuid)))
        .write(PersonContactsCompanion(
      deletedAt: Value(now),
      updatedAt: Value(now),
    ));
  }

  @override
  Future<void> upsertChannel(PersonChannel channel) async {
    final now = nowEpochMs();
    await db.into(db.personChannels).insertOnConflictUpdate(
          PersonChannelsCompanion(
            uuid: Value(channel.uuid),
            personUuid: Value(channel.personUuid),
            providerUuid: Value(channel.providerUuid),
            accountNumber: Value(channel.accountNumber),
            accountName: Value(channel.accountName),
            senderAlias: Value(channel.senderAlias),
            ownerId: Value(channel.sync.ownerId),
            syncSeq: Value(channel.sync.syncSeq),
            updatedAt: Value(now),
            deletedAt: Value(channel.sync.deletedAt),
            syncScope: Value(channel.sync.syncScope.dbValue),
          ),
        );
  }

  @override
  Future<void> softDeleteChannel(String channelUuid) async {
    final now = nowEpochMs();
    await (db.update(db.personChannels)
          ..where((t) => t.uuid.equals(channelUuid)))
        .write(PersonChannelsCompanion(
      deletedAt: Value(now),
      updatedAt: Value(now),
    ));
  }
}

// ---------------------------------------------------------------------------
// 7. Providers (+ Android Package Routing)
// ---------------------------------------------------------------------------

class DriftProviderRepository
    extends DriftBaseCrudRepository<Providers, ProviderRow, FinancialProvider>
    implements ProviderRepository {
  const DriftProviderRepository(super.db);

  @override
  TableInfo<Providers, ProviderRow> get table => db.providers;

  @override
  Expression<bool>? activeFilter(Providers tbl) => tbl.archived.equals(false);

  @override
  List<OrderingTerm Function(Providers tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.asc(t.name),
      ];

  @override
  FinancialProvider fromRow(ProviderRow row) => FinancialProvider(
        uuid: row.uuid,
        name: row.name,
        iconKey: row.iconKey,
        colorHex: row.colorHex,
        archived: row.archived,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<ProviderRow> toCompanion(
    FinancialProvider item,
    int updatedAtMs,
  ) =>
      ProvidersCompanion(
        uuid: Value(item.uuid),
        name: Value(item.name),
        iconKey: Value(item.iconKey),
        colorHex: Value(item.colorHex),
        archived: Value(item.archived),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Insertable<ProviderRow> softDeleteCompanion(int nowMs) => ProvidersCompanion(
        archived: const Value(true),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );

  ProviderPackage _packageFromRow(ProviderPackageRow row) => ProviderPackage(
        uuid: row.uuid,
        providerUuid: row.providerUuid,
        androidPackage: row.androidPackage,
        priority: row.priority,
        active: row.active,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Stream<List<ProviderPackage>> watchPackages({String? providerUuid}) {
    final query = db.select(db.providerPackages)
      ..where((t) {
        Expression<bool> pred = t.deletedAt.isNull() & t.active.equals(true);
        if (providerUuid != null) {
          pred = pred & t.providerUuid.equals(providerUuid);
        }
        return pred;
      })
      ..orderBy([
        (t) => OrderingTerm.desc(t.priority),
        (t) => OrderingTerm.asc(t.androidPackage),
      ]);
    return query
        .watch()
        .map((rows) => rows.map(_packageFromRow).toList(growable: false));
  }

  @override
  Future<void> upsertPackage(ProviderPackage package) async {
    final now = nowEpochMs();
    final cleanPkg = package.androidPackage.trim();
    await db.transaction(() async {
      // Clear any existing row occupying UNIQUE(android_package) under a
      // different UUID (e.g. previously soft-deleted or moved to another
      // provider) so re-adding a package never crashes on UNIQUE violation.
      await (db.delete(db.providerPackages)
            ..where(
              (t) =>
                  t.androidPackage.equals(cleanPkg) &
                  t.uuid.isNotValue(package.uuid),
            ))
          .go();
      await db.into(db.providerPackages).insertOnConflictUpdate(
            ProviderPackagesCompanion(
              uuid: Value(package.uuid),
              providerUuid: Value(package.providerUuid),
              androidPackage: Value(cleanPkg),
              priority: Value(package.priority),
              active: Value(package.active),
              ownerId: Value(package.sync.ownerId),
              syncSeq: const Value(0),
              updatedAt: Value(now),
              deletedAt: Value(package.sync.deletedAt),
              syncScope: Value(package.sync.syncScope.dbValue),
            ),
          );
    });
  }

  @override
  Future<void> softDeletePackage(String packageUuid) async {
    final now = nowEpochMs();
    await (db.update(db.providerPackages)
          ..where((t) => t.uuid.equals(packageUuid)))
        .write(ProviderPackagesCompanion(
      active: const Value(false),
      deletedAt: Value(now),
      updatedAt: Value(now),
    ));
  }

  @override
  Future<ProviderPackage?> resolveByAndroidPackage(
    String androidPackage,
  ) async {
    final row = await (db.select(db.providerPackages)
          ..where(
            (t) =>
                t.androidPackage.equals(androidPackage) &
                t.active.equals(true) &
                t.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _packageFromRow(row);
  }
}

// ---------------------------------------------------------------------------
// 8. Merchants (+ Aliases)
// ---------------------------------------------------------------------------

class DriftMerchantRepository
    extends DriftBaseCrudRepository<Merchants, MerchantRow, Merchant>
    implements MerchantRepository {
  const DriftMerchantRepository(super.db);

  @override
  TableInfo<Merchants, MerchantRow> get table => db.merchants;

  @override
  Expression<bool>? activeFilter(Merchants tbl) => tbl.archived.equals(false);

  @override
  List<OrderingTerm Function(Merchants tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.asc(t.name),
      ];

  @override
  Merchant fromRow(MerchantRow row) => Merchant(
        uuid: row.uuid,
        parentUuid: row.parentUuid,
        name: row.name,
        defaultExpenseAccountUuid: row.defaultExpenseAccountUuid,
        defaultTagUuid: row.defaultTagUuid,
        archived: row.archived,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<MerchantRow> toCompanion(Merchant item, int updatedAtMs) =>
      MerchantsCompanion(
        uuid: Value(item.uuid),
        parentUuid: Value(item.parentUuid),
        name: Value(item.name),
        defaultExpenseAccountUuid: Value(item.defaultExpenseAccountUuid),
        defaultTagUuid: Value(item.defaultTagUuid),
        archived: Value(item.archived),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Insertable<MerchantRow> softDeleteCompanion(int nowMs) => MerchantsCompanion(
        archived: const Value(true),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );

  MerchantAlias _aliasFromRow(MerchantAliasRow row) => MerchantAlias(
        uuid: row.uuid,
        merchantUuid: row.merchantUuid,
        rawPattern: row.rawPattern,
        defaultAccountUuid: row.defaultAccountUuid,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Stream<List<MerchantAlias>> watchAliases({String? merchantUuid}) {
    final query = db.select(db.merchantAliases)
      ..where((t) {
        Expression<bool> pred = t.deletedAt.isNull();
        if (merchantUuid != null) {
          pred = pred & t.merchantUuid.equals(merchantUuid);
        }
        return pred;
      })
      ..orderBy([(t) => OrderingTerm.asc(t.rawPattern)]);
    return query
        .watch()
        .map((rows) => rows.map(_aliasFromRow).toList(growable: false));
  }

  @override
  Future<void> upsertAlias(MerchantAlias alias) async {
    final now = nowEpochMs();
    final normalizedPattern = alias.rawPattern.trim().toLowerCase();
    // Deduplicate by active rawPattern so repeated confirmations update the
    // existing alias in place rather than inserting duplicate rows.
    final existing = await (db.select(db.merchantAliases)
          ..where(
            (t) =>
                t.rawPattern.equals(normalizedPattern) & t.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    final targetUuid = existing?.uuid ?? alias.uuid;
    await db.into(db.merchantAliases).insertOnConflictUpdate(
          MerchantAliasesCompanion(
            uuid: Value(targetUuid),
            merchantUuid: Value(alias.merchantUuid),
            rawPattern: Value(normalizedPattern),
            defaultAccountUuid: Value(alias.defaultAccountUuid),
            ownerId: Value(alias.sync.ownerId),
            syncSeq: Value(alias.sync.syncSeq),
            updatedAt: Value(now),
            deletedAt: Value(alias.sync.deletedAt),
            syncScope: Value(alias.sync.syncScope.dbValue),
          ),
        );
  }

  @override
  Future<void> softDeleteAlias(String aliasUuid) async {
    final now = nowEpochMs();
    await (db.update(db.merchantAliases)
          ..where((t) => t.uuid.equals(aliasUuid)))
        .write(MerchantAliasesCompanion(
      deletedAt: Value(now),
      updatedAt: Value(now),
    ));
  }

  @override
  Future<MerchantAlias?> resolveByRawPattern(String rawPattern) async {
    final normalized = rawPattern.trim().toLowerCase();
    final row = await (db.select(db.merchantAliases)
          ..where(
            (t) => t.rawPattern.equals(normalized) & t.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _aliasFromRow(row);
  }
}

// ---------------------------------------------------------------------------
// 9. Schedules
// ---------------------------------------------------------------------------

class DriftScheduleRepository
    extends DriftBaseCrudRepository<Schedules, ScheduleRow, LedgerSchedule>
    implements ScheduleRepository {
  const DriftScheduleRepository(super.db);

  @override
  TableInfo<Schedules, ScheduleRow> get table => db.schedules;

  @override
  Expression<bool>? activeFilter(Schedules tbl) => tbl.active.equals(true);

  @override
  List<OrderingTerm Function(Schedules tbl)> get defaultOrderBy => [
        (t) => OrderingTerm.asc(t.nextRunDate),
        (t) => OrderingTerm.asc(t.name),
      ];

  @override
  LedgerSchedule fromRow(ScheduleRow row) => LedgerSchedule(
        uuid: row.uuid,
        name: row.name,
        kind: ScheduleKind.fromDbValue(row.kind),
        timingMode: ScheduleTimingMode.fromDbValue(row.timingMode),
        cadenceUuid: row.cadenceUuid,
        providerUuid: row.providerUuid,
        merchantUuid: row.merchantUuid,
        accountUuid: row.accountUuid,
        nextRunDate: row.nextRunDate,
        remainingCycles: row.remainingCycles,
        templateJson: row.templateJson,
        active: row.active,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Insertable<ScheduleRow> toCompanion(LedgerSchedule item, int updatedAtMs) =>
      SchedulesCompanion(
        uuid: Value(item.uuid),
        name: Value(item.name),
        kind: Value(item.kind.dbValue),
        timingMode: Value(item.timingMode.dbValue),
        cadenceUuid: Value(item.cadenceUuid),
        providerUuid: Value(item.providerUuid),
        merchantUuid: Value(item.merchantUuid),
        accountUuid: Value(item.accountUuid),
        nextRunDate: Value(item.nextRunDate),
        remainingCycles: Value(item.remainingCycles),
        templateJson: Value(item.templateJson),
        active: Value(item.active),
        ownerId: Value(item.sync.ownerId),
        syncSeq: Value(item.sync.syncSeq),
        updatedAt: Value(updatedAtMs),
        deletedAt: Value(item.sync.deletedAt),
        syncScope: Value(item.sync.syncScope.dbValue),
      );

  @override
  Insertable<ScheduleRow> softDeleteCompanion(int nowMs) => SchedulesCompanion(
        active: const Value(false),
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      );

  ScheduleOccurrence _occurrenceFromRow(ScheduleOccurrenceRow row) =>
      ScheduleOccurrence(
        uuid: row.uuid,
        scheduleUuid: row.scheduleUuid,
        sequence: row.sequence,
        dueDate: row.dueDate,
        amountMinor: row.amountMinor,
        principalMinor: row.principalMinor,
        interestMinor: row.interestMinor,
        feeMinor: row.feeMinor,
        currencyCode: row.currencyCode,
        status: ScheduleOccurrenceStatus.fromDbValue(row.status),
        paidDate: row.paidDate,
        linkedEntryUuid: row.linkedEntryUuid,
        memo: row.memo,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Stream<List<ScheduleOccurrence>> watchOccurrences(String scheduleUuid) {
    return (db.select(db.scheduleOccurrences)
          ..where(
            (t) =>
                t.scheduleUuid.equals(scheduleUuid) & t.deletedAt.isNull(),
          )
          ..orderBy([
            (t) => OrderingTerm.asc(t.sequence),
            (t) => OrderingTerm.asc(t.dueDate),
          ]))
        .watch()
        .map((rows) => rows.map(_occurrenceFromRow).toList(growable: false));
  }

  @override
  Stream<List<ScheduleOccurrence>> watchAllOccurrences() {
    return (db.select(db.scheduleOccurrences)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueDate),
            (t) => OrderingTerm.asc(t.sequence),
          ]))
        .watch()
        .map((rows) => rows.map(_occurrenceFromRow).toList(growable: false));
  }

  @override
  Future<void> upsertWithOccurrences(
    LedgerSchedule schedule,
    List<ScheduleOccurrenceDraft> occurrences,
  ) async {
    await db.transaction(() async {
      final now = nowEpochMs();
      final sorted = [...occurrences]..sort((a, b) {
          final cmp = a.dueDate.compareTo(b.dueDate);
          return cmp != 0 ? cmp : a.sequence.compareTo(b.sequence);
        });

      var header = schedule;
      if (schedule.timingMode.usesExplicitOccurrences) {
        final unpaid = sorted
            .where((o) => o.status == ScheduleOccurrenceStatus.unpaid)
            .toList(growable: false);
        final derivedNextRun = unpaid.firstOrNull?.dueDate ??
            sorted.lastOrNull?.dueDate ??
            schedule.nextRunDate;
        final derivedActive =
            schedule.active && (sorted.isEmpty || unpaid.isNotEmpty);
        header = schedule.copyWith(
          clearCadenceUuid: true,
          nextRunDate: derivedNextRun,
          remainingCycles: unpaid.length,
          active: derivedActive,
        );
      }

      await db.into(db.schedules).insertOnConflictUpdate(
            toCompanion(header, now),
          );

      final existingRows = await (db.select(db.scheduleOccurrences)
            ..where(
              (t) =>
                  t.scheduleUuid.equals(header.uuid) & t.deletedAt.isNull(),
            ))
          .get();
      final keptIds = {
        for (final o in sorted)
          if (o.uuid != null) o.uuid!,
      };
      for (final row in existingRows) {
        if (!keptIds.contains(row.uuid)) {
          await (db.update(db.scheduleOccurrences)
                ..where((t) => t.uuid.equals(row.uuid)))
              .write(
            ScheduleOccurrencesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
        }
      }

      for (var i = 0; i < sorted.length; i++) {
        final occ = sorted[i];
        occ.validateSplit();
        await db.into(db.scheduleOccurrences).insertOnConflictUpdate(
              ScheduleOccurrencesCompanion(
                uuid: Value(occ.uuid ?? newUuidV7()),
                scheduleUuid: Value(header.uuid),
                sequence: Value(i + 1),
                dueDate: Value(occ.dueDate),
                amountMinor: Value(occ.amountMinor),
                principalMinor: Value(occ.principalMinor),
                interestMinor: Value(occ.interestMinor),
                feeMinor: Value(occ.feeMinor),
                currencyCode: Value(occ.currencyCode),
                status: Value(occ.status.dbValue),
                paidDate: Value(occ.paidDate),
                linkedEntryUuid: Value(occ.linkedEntryUuid),
                memo: Value(occ.memo),
                updatedAt: Value(now),
                deletedAt: const Value(null),
              ),
            );
      }
    });
  }

  Future<void> _syncManualHeaderFromOccurrences(
    String scheduleUuid,
    int now,
  ) async {
    final sched = await (db.select(db.schedules)
          ..where((t) => t.uuid.equals(scheduleUuid) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (sched == null) return;

    if (ScheduleTimingMode.fromDbValue(sched.timingMode)
        .usesExplicitOccurrences) {
      final unpaid = await (db.select(db.scheduleOccurrences)
            ..where(
              (t) =>
                  t.scheduleUuid.equals(scheduleUuid) &
                  t.deletedAt.isNull() &
                  t.status.equals(ScheduleOccurrenceStatus.unpaid.dbValue),
            )
            ..orderBy([
              (t) => OrderingTerm.asc(t.dueDate),
              (t) => OrderingTerm.asc(t.sequence),
            ]))
          .get();
      await (db.update(db.schedules)..where((t) => t.uuid.equals(scheduleUuid)))
          .write(
        SchedulesCompanion(
          nextRunDate: Value(unpaid.firstOrNull?.dueDate ?? sched.nextRunDate),
          remainingCycles: Value(unpaid.length),
          active: Value(unpaid.isNotEmpty),
          updatedAt: Value(now),
        ),
      );
    }
  }

  @override
  Future<void> markOccurrencePaid(
    String occurrenceUuid, {
    required String paidDate,
    String? linkedEntryUuid,
    int? paidAmountMinor,
  }) async {
    await db.transaction(() async {
      final row = await (db.select(db.scheduleOccurrences)
            ..where(
              (t) => t.uuid.equals(occurrenceUuid) & t.deletedAt.isNull(),
            ))
          .getSingleOrNull();
      if (row == null) return;
      final now = nowEpochMs();
      final effectiveAmount =
          paidAmountMinor != null && paidAmountMinor > 0
              ? paidAmountMinor
              : null;
      final adjustSplit =
          effectiveAmount != null &&
          effectiveAmount != row.amountMinor &&
          row.principalMinor != null;
      final adjustedPrincipal =
          adjustSplit ? math.min(row.principalMinor!, effectiveAmount) : null;
      final adjustedInterest =
          adjustSplit ? (effectiveAmount - adjustedPrincipal!) : null;
      await (db.update(db.scheduleOccurrences)
            ..where((t) => t.uuid.equals(occurrenceUuid)))
          .write(
        ScheduleOccurrencesCompanion(
          status: Value(ScheduleOccurrenceStatus.paid.dbValue),
          paidDate: Value(paidDate),
          linkedEntryUuid: Value(linkedEntryUuid),
          amountMinor: effectiveAmount != null
              ? Value(effectiveAmount)
              : const Value.absent(),
          principalMinor: adjustSplit
              ? Value(adjustedPrincipal)
              : const Value.absent(),
          interestMinor: adjustSplit
              ? Value(adjustedInterest)
              : const Value.absent(),
          feeMinor: adjustSplit ? const Value(0) : const Value.absent(),
          updatedAt: Value(now),
        ),
      );
      await _syncManualHeaderFromOccurrences(row.scheduleUuid, now);
    });
  }

  @override
  Future<String?> recordPartialOccurrencePayment(
    String occurrenceUuid, {
    required String paidDate,
    required String linkedEntryUuid,
    required int paidAmountMinor,
    required int remainingAmountMinor,
    String? remainingDueDate,
    String? remainingMemo,
  }) async {
    if (remainingAmountMinor <= 0) {
      await markOccurrencePaid(
        occurrenceUuid,
        paidDate: paidDate,
        linkedEntryUuid: linkedEntryUuid,
        paidAmountMinor: paidAmountMinor,
      );
      return null;
    }
    return db.transaction(() async {
      final row = await (db.select(db.scheduleOccurrences)
            ..where(
              (t) => t.uuid.equals(occurrenceUuid) & t.deletedAt.isNull(),
            ))
          .getSingleOrNull();
      if (row == null) return null;
      final now = nowEpochMs();
      final baseLabel = row.memo?.trim().isNotEmpty == true
          ? row.memo!.trim()
          : 'Payment #${row.sequence}';

      final split = ScheduleOccurrenceVoidReconciler.splitPartialOccurrence(
        totalAmountMinor: row.amountMinor,
        principalMinor: row.principalMinor,
        interestMinor: row.interestMinor,
        feeMinor: row.feeMinor,
        paidAmountMinor: paidAmountMinor,
        remainingAmountMinor: remainingAmountMinor,
      );

      await (db.update(db.scheduleOccurrences)
            ..where((t) => t.uuid.equals(occurrenceUuid)))
          .write(
        ScheduleOccurrencesCompanion(
          status: Value(ScheduleOccurrenceStatus.paid.dbValue),
          paidDate: Value(paidDate),
          linkedEntryUuid: Value(linkedEntryUuid),
          amountMinor: Value(paidAmountMinor),
          principalMinor: Value(split.paidPrincipalMinor),
          interestMinor: Value(split.paidInterestMinor),
          feeMinor: Value(split.paidFeeMinor),
          memo: Value(
            baseLabel.contains('(Partial)')
                ? baseLabel
                : '$baseLabel (Partial)',
          ),
          updatedAt: Value(now),
        ),
      );
      final newOccUuid = newUuidV7();
      await db.into(db.scheduleOccurrences).insert(
            ScheduleOccurrencesCompanion.insert(
              uuid: newOccUuid,
              scheduleUuid: row.scheduleUuid,
              sequence: Value(row.sequence),
              dueDate: remainingDueDate ?? row.dueDate,
              amountMinor: remainingAmountMinor,
              principalMinor: Value(split.remainingPrincipalMinor),
              interestMinor: Value(split.remainingInterestMinor),
              feeMinor: Value(split.remainingFeeMinor),
              currencyCode: row.currencyCode,
              status: Value(ScheduleOccurrenceStatus.unpaid.dbValue),
              memo: Value(
                remainingMemo ?? 'Remaining balance (#${row.sequence})',
              ),
              updatedAt: now,
            ),
          );
      await _syncManualHeaderFromOccurrences(row.scheduleUuid, now);
      return newOccUuid;
    });
  }

  @override
  Future<void> markStaticOccurrencePaid({
    required String scheduleUuid,
    required String dueDate,
    required int amountMinor,
    required String currencyCode,
    required String paidDate,
    required String linkedEntryUuid,
    String? nextRunDate,
    int? remainingCycles,
    String? memo,
  }) async {
    await db.transaction(() async {
      final now = nowEpochMs();
      await db.into(db.scheduleOccurrences).insert(
            ScheduleOccurrencesCompanion.insert(
              uuid: newUuidV7(),
              scheduleUuid: scheduleUuid,
              sequence: const Value(1),
              dueDate: dueDate,
              amountMinor: amountMinor,
              currencyCode: currencyCode,
              status: Value(ScheduleOccurrenceStatus.paid.dbValue),
              paidDate: Value(paidDate),
              linkedEntryUuid: Value(linkedEntryUuid),
              memo: Value(memo),
              updatedAt: now,
            ),
          );
      if (nextRunDate != null) {
        final stillActive = remainingCycles == null || remainingCycles > 0;
        await (db.update(db.schedules)
              ..where((t) => t.uuid.equals(scheduleUuid)))
            .write(
          SchedulesCompanion(
            nextRunDate: Value(nextRunDate),
            remainingCycles: Value(remainingCycles),
            active: Value(stillActive),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  @override
  Future<void> skipOccurrence(String occurrenceUuid) async {
    await db.transaction(() async {
      final row = await (db.select(db.scheduleOccurrences)
            ..where(
              (t) => t.uuid.equals(occurrenceUuid) & t.deletedAt.isNull(),
            ))
          .getSingleOrNull();
      if (row == null) return;
      final now = nowEpochMs();
      await (db.update(db.scheduleOccurrences)
            ..where((t) => t.uuid.equals(occurrenceUuid)))
          .write(
        ScheduleOccurrencesCompanion(
          status: Value(ScheduleOccurrenceStatus.skipped.dbValue),
          updatedAt: Value(now),
        ),
      );
      await _syncManualHeaderFromOccurrences(row.scheduleUuid, now);
    });
  }

  @override
  Future<void> skipStaticOccurrence({
    required String scheduleUuid,
    required String dueDate,
    required int amountMinor,
    required String currencyCode,
    String? nextRunDate,
    int? remainingCycles,
    String? memo,
  }) async {
    await db.transaction(() async {
      final now = nowEpochMs();
      await db.into(db.scheduleOccurrences).insert(
            ScheduleOccurrencesCompanion.insert(
              uuid: newUuidV7(),
              scheduleUuid: scheduleUuid,
              sequence: const Value(1),
              dueDate: dueDate,
              amountMinor: amountMinor,
              currencyCode: currencyCode,
              status: Value(ScheduleOccurrenceStatus.skipped.dbValue),
              memo: Value(memo),
              updatedAt: now,
            ),
          );
      if (nextRunDate != null) {
        final stillActive = remainingCycles == null || remainingCycles > 0;
        await (db.update(db.schedules)
              ..where((t) => t.uuid.equals(scheduleUuid)))
            .write(
          SchedulesCompanion(
            nextRunDate: Value(nextRunDate),
            remainingCycles: Value(remainingCycles),
            active: Value(stillActive),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  @override
  Future<void> advanceSchedule(
    String scheduleUuid, {
    required String nextRunDate,
    int? remainingCycles,
  }) async {
    final now = nowEpochMs();
    final stillActive = remainingCycles == null || remainingCycles > 0;
    await (db.update(db.schedules)..where((t) => t.uuid.equals(scheduleUuid)))
        .write(SchedulesCompanion(
      nextRunDate: Value(nextRunDate),
      remainingCycles: Value(remainingCycles),
      active: Value(stillActive),
      updatedAt: Value(now),
    ));
  }
}

// ---------------------------------------------------------------------------
// 10. Staged Events (Local-Only Notification Inbox)
// ---------------------------------------------------------------------------

class DriftStagedEventRepository implements StagedEventRepository {
  final AppDatabase db;

  const DriftStagedEventRepository(this.db);

  StagedEvent _fromRow(StagedEventRow row) => StagedEvent(
        uuid: row.uuid,
        receivedAt: row.receivedAt,
        androidPackage: row.androidPackage,
        rawTitle: row.rawTitle,
        rawBody: row.rawBody,
        parsedAmountMinor: row.parsedAmountMinor,
        parsedCurrency: row.parsedCurrency,
        resolvedProviderUuid: row.resolvedProviderUuid,
        resolvedMerchantUuid: row.resolvedMerchantUuid,
        dedupeHash: row.dedupeHash,
        notificationKey: row.notificationKey,
        status: StagedEventStatus.fromDbValue(row.status),
        linkedEntryUuid: row.linkedEntryUuid,
      );

  @override
  Stream<List<StagedEvent>> watchAll({StagedEventStatus? status}) {
    final query = db.select(db.stagedEvents);
    if (status != null) {
      query.where((t) => t.status.equals(status.dbValue));
    }
    query.orderBy([(t) => OrderingTerm.desc(t.receivedAt)]);
    return query.watch().map((rows) => rows.map(_fromRow).toList(growable: false));
  }

  @override
  Stream<List<StagedEvent>> watchByLinkedEntry(String entryUuid) {
    final query = db.select(db.stagedEvents)
      ..where((t) => t.linkedEntryUuid.equals(entryUuid))
      ..orderBy([(t) => OrderingTerm.desc(t.receivedAt)]);
    return query.watch().map((rows) => rows.map(_fromRow).toList(growable: false));
  }

  @override
  Stream<int> watchPendingCount() {
    final countExp = db.stagedEvents.uuid.count();
    final query = db.selectOnly(db.stagedEvents)
      ..addColumns([countExp])
      ..where(
        db.stagedEvents.status.equals(StagedEventStatus.pending.dbValue),
      );
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  @override
  Future<StagedEvent?> getByUuid(String uuid) async {
    final row = await (db.select(db.stagedEvents)
          ..where((t) => t.uuid.equals(uuid)))
        .getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<bool> existsByNotificationKey(String notificationKey) async {
    final row = await (db.select(db.stagedEvents)
          ..where((t) => t.notificationKey.equals(notificationKey))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  @override
  Future<bool> existsByDedupeHash(
    String dedupeHash, {
    required int sinceEpochMs,
  }) async {
    final row = await (db.select(db.stagedEvents)
          ..where(
            (t) =>
                t.dedupeHash.equals(dedupeHash) &
                t.receivedAt.isBiggerOrEqualValue(sinceEpochMs),
          )
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  @override
  Future<bool> insertIfNew(
    StagedEvent event, {
    int dedupeWindowMs = 120000,
  }) async {
    return db.transaction(() async {
      final since = event.receivedAt - dedupeWindowMs;
      if (event.notificationKey != null &&
          event.notificationKey!.isNotEmpty) {
        // Apps like Google Messages, Xiaomi/Samsung Messages, and Google Wallet
        // reuse the exact same notificationKey across distinct transactions.
        // Only treat a matching notificationKey as a duplicate if it has the
        // exact same receivedAt (repeat scan of the same status-bar alert) OR
        // the exact same rawBody within the dedupe window (in-place refresh).
        final sameInstance = await (db.select(db.stagedEvents)
              ..where(
                (t) =>
                    t.notificationKey.equals(event.notificationKey!) &
                    (t.receivedAt.equals(event.receivedAt) |
                        (t.rawBody.equals(event.rawBody) &
                            t.receivedAt.isBiggerOrEqualValue(since))),
              )
              ..limit(1))
            .getSingleOrNull();
        if (sameInstance != null) {
          return false;
        }
      }
      if (await existsByDedupeHash(event.dedupeHash, sinceEpochMs: since)) {
        return false;
      }
      await db.into(db.stagedEvents).insert(
            StagedEventsCompanion.insert(
              uuid: event.uuid,
              receivedAt: event.receivedAt,
              androidPackage: event.androidPackage,
              rawTitle: event.rawTitle,
              rawBody: event.rawBody,
              parsedAmountMinor: Value(event.parsedAmountMinor),
              parsedCurrency: Value(event.parsedCurrency),
              resolvedProviderUuid: Value(event.resolvedProviderUuid),
              resolvedMerchantUuid: Value(event.resolvedMerchantUuid),
              dedupeHash: event.dedupeHash,
              notificationKey: Value(event.notificationKey),
              status: Value(event.status.dbValue),
              linkedEntryUuid: Value(event.linkedEntryUuid),
            ),
          );
      return true;
    });
  }

  @override
  Future<void> updateStatus(
    String uuid,
    StagedEventStatus status, {
    String? linkedEntryUuid,
  }) async {
    await (db.update(db.stagedEvents)..where((t) => t.uuid.equals(uuid)))
        .write(StagedEventsCompanion(
      status: Value(status.dbValue),
      linkedEntryUuid: Value(linkedEntryUuid),
    ));
  }

  @override
  Future<void> relinkEntry(String fromEntryUuid, String toEntryUuid) async {
    await (db.update(db.stagedEvents)
          ..where((t) => t.linkedEntryUuid.equals(fromEntryUuid)))
        .write(StagedEventsCompanion(linkedEntryUuid: Value(toEntryUuid)));
  }
}

// ---------------------------------------------------------------------------
// 11. Attachments
// ---------------------------------------------------------------------------

class DriftAttachmentRepository implements AttachmentRepository {
  final AppDatabase db;

  const DriftAttachmentRepository(this.db);

  Attachment _fromRow(AttachmentRow row) => Attachment(
        uuid: row.uuid,
        entryUuid: row.entryUuid,
        mimeType: row.mimeType,
        relativePath: row.relativePath,
        sha256: row.sha256,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Stream<List<Attachment>> watchForEntry(String entryUuid) {
    return (db.select(db.attachments)
          ..where(
            (t) => t.entryUuid.equals(entryUuid) & t.deletedAt.isNull(),
          ))
        .watch()
        .map((rows) => rows.map(_fromRow).toList(growable: false));
  }

  @override
  Future<void> upsert(Attachment attachment) async {
    final now = nowEpochMs();
    await db.into(db.attachments).insertOnConflictUpdate(
          AttachmentsCompanion(
            uuid: Value(attachment.uuid),
            entryUuid: Value(attachment.entryUuid),
            mimeType: Value(attachment.mimeType),
            relativePath: Value(attachment.relativePath),
            sha256: Value(attachment.sha256),
            ownerId: Value(attachment.sync.ownerId),
            syncSeq: Value(attachment.sync.syncSeq),
            updatedAt: Value(now),
            deletedAt: Value(attachment.sync.deletedAt),
            syncScope: Value(attachment.sync.syncScope.dbValue),
          ),
        );
  }

  @override
  Future<void> softDelete(String uuid) async {
    final now = nowEpochMs();
    await (db.update(db.attachments)..where((t) => t.uuid.equals(uuid)))
        .write(AttachmentsCompanion(
      deletedAt: Value(now),
      updatedAt: Value(now),
    ));
  }
}

// ---------------------------------------------------------------------------
// 12. App Preferences (SharedPreferences — outside the 20 Drift tables)
// ---------------------------------------------------------------------------

class SharedPrefsAppPreferencesRepository implements AppPreferencesRepository {
  static const _kThemeMode = 'butterfly.pref.theme_mode';
  static const _kDailySpendLimitMinor = 'butterfly.pref.daily_spend_limit_minor';
  static const _kDailyLimitHistoryJson =
      'butterfly.pref.daily_limit_history_json';
  static const _kAppDisplayName = 'butterfly.pref.app_display_name';
  static const _kActiveCurrencyCode = 'butterfly.pref.active_currency_code';
  static const _kNotifCaptureEnabled = 'butterfly.pref.notif_capture_enabled';
  static const _kLastStatusBarScan = 'butterfly.pref.last_status_bar_scan_ms';
  static const _kFxRatesJson = 'butterfly.pref.fx_rates_json';
  static const _kFxRatesUpdatedMs = 'butterfly.pref.fx_rates_updated_ms';
  static const _kWeekStartDay = 'butterfly.pref.week_start_day';
  static const _kLastUsedPaymentAccountUuid =
      'butterfly.pref.last_used_payment_account_uuid';
  static const _kQuickExpenseTemplatesJson =
      'butterfly.pref.quick_expense_templates_json';
  static const _kDailySpendScope = 'butterfly.pref.daily_spend_scope';
  static const _kDefaultReportLens = 'butterfly.pref.default_report_lens';
  static const _kHasCompletedOnboarding =
      'butterfly.pref.has_completed_onboarding';
  static const _kWeekdayBudgetCapsJson =
      'butterfly.pref.weekday_budget_caps_json';
  static const _kDailyLimitResetHour = 'butterfly.pref.daily_limit_reset_hour';
  static const _kLastDailyLimitConfirmedCycleDate =
      'butterfly.pref.last_daily_limit_confirmed_cycle_date';
  static const _kApprovedDailyLimitsJson =
      'butterfly.pref.approved_daily_limits_json';

  final SharedPreferences _prefs;
  final StreamController<AppPreferences> _controller =
      StreamController<AppPreferences>.broadcast();

  SharedPrefsAppPreferencesRepository(this._prefs);

  int get currentDailyLimitResetHour =>
      (_prefs.getInt(_kDailyLimitResetHour) ?? 5).clamp(0, 23);

  DailySpendScope get currentDailySpendScope =>
      DailySpendScope.fromStorageValue(_prefs.getString(_kDailySpendScope));

  Map<String, double> _readFxRates() {
    final raw = _prefs.getString(_kFxRatesJson);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final result = <String, double>{};
      for (final entry in decoded.entries) {
        final key = entry.key?.toString() ?? '';
        final val = entry.value;
        if (key.isNotEmpty && val is num && val.isFinite && val > 0) {
          result[key] = val.toDouble();
        }
      }
      return Map<String, double>.unmodifiable(result);
    } catch (_) {
      return const {};
    }
  }

  Map<String, int> _readDailyLimitHistory() {
    final raw = _prefs.getString(_kDailyLimitHistoryJson);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final result = <String, int>{};
      for (final entry in decoded.entries) {
        final key = entry.key?.toString() ?? '';
        final val = entry.value;
        if (key.isNotEmpty && val is num && val >= 0) {
          result[key] = val.toInt();
        }
      }
      return Map<String, int>.unmodifiable(result);
    } catch (_) {
      return const {};
    }
  }

  Map<int, int> _readWeekdayBudgetCaps() {
    final raw = _prefs.getString(_kWeekdayBudgetCapsJson);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final result = <int, int>{};
      for (final entry in decoded.entries) {
        final wd = int.tryParse(entry.key?.toString() ?? '');
        final val = entry.value;
        if (wd != null &&
            wd >= DateTime.monday &&
            wd <= DateTime.sunday &&
            val is num &&
            val >= 0) {
          result[wd] = val.toInt();
        }
      }
      return Map<int, int>.unmodifiable(result);
    } catch (_) {
      return const {};
    }
  }

  Map<String, int> _readApprovedDailyLimits() {
    final raw = _prefs.getString(_kApprovedDailyLimitsJson);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final result = <String, int>{};
      for (final entry in decoded.entries) {
        final key = entry.key?.toString() ?? '';
        final val = entry.value;
        if (key.isNotEmpty && val is num && val >= 0) {
          result[key] = val.toInt();
        }
      }
      return Map<String, int>.unmodifiable(result);
    } catch (_) {
      return const {};
    }
  }

  AppPreferences _readCurrent() {
    return AppPreferences(
      themeMode: AppThemePreference.fromStorageValue(
        _prefs.getString(_kThemeMode),
      ),
      dailySpendLimitMinor: _prefs.getInt(_kDailySpendLimitMinor) ?? 50000,
      dailyLimitHistory: _readDailyLimitHistory(),
      appDisplayName: _prefs.getString(_kAppDisplayName) ?? 'Red Cracker',
      activeCurrencyCode: _prefs.getString(_kActiveCurrencyCode) ?? 'PHP',
      notificationCaptureEnabled: _prefs.getBool(_kNotifCaptureEnabled) ?? true,
      lastStatusBarScanEpochMs: _prefs.getInt(_kLastStatusBarScan),
      fxRates: _readFxRates(),
      fxRatesUpdatedEpochMs: _prefs.getInt(_kFxRatesUpdatedMs),
      weekStartDay: (_prefs.getInt(_kWeekStartDay) ?? DateTime.monday)
          .clamp(DateTime.monday, DateTime.sunday),
      lastUsedPaymentAccountUuid:
          _prefs.getString(_kLastUsedPaymentAccountUuid),
      quickExpenseTemplates: QuickExpenseTemplate.decodeList(
        _prefs.getString(_kQuickExpenseTemplatesJson),
      ),
      dailySpendScope: DailySpendScope.fromStorageValue(
        _prefs.getString(_kDailySpendScope),
      ),
      defaultReportLens: ReportLedgerLens.fromStorageValue(
        _prefs.getString(_kDefaultReportLens),
      ),
      hasCompletedOnboarding: _prefs.getBool(_kHasCompletedOnboarding) ?? false,
      weekdayBudgetCapsMinor: _readWeekdayBudgetCaps(),
      dailyLimitResetHour:
          (_prefs.getInt(_kDailyLimitResetHour) ?? 5).clamp(0, 23),
      lastDailyLimitConfirmedCycleDate:
          _prefs.getString(_kLastDailyLimitConfirmedCycleDate),
      approvedDailyLimitsByDate: _readApprovedDailyLimits(),
    );
  }

  @override
  Future<AppPreferences> load() async => _readCurrent();

  @override
  Stream<AppPreferences> watch() async* {
    yield _readCurrent();
    yield* _controller.stream;
  }

  @override
  Future<AppPreferences> update(
    AppPreferences Function(AppPreferences current) transform,
  ) async {
    final prev = _readCurrent();
    var next = transform(prev);
    if (next.dailySpendLimitMinor != prev.dailySpendLimitMinor &&
        next.dailyLimitHistory == prev.dailyLimitHistory) {
      next = prev.withDailySpendLimit(next.dailySpendLimitMinor).copyWith(
            themeMode: next.themeMode,
            appDisplayName: next.appDisplayName,
            activeCurrencyCode: next.activeCurrencyCode,
            notificationCaptureEnabled: next.notificationCaptureEnabled,
            lastStatusBarScanEpochMs: next.lastStatusBarScanEpochMs,
            clearLastStatusBarScanEpochMs:
                next.lastStatusBarScanEpochMs == null,
            fxRates: next.fxRates,
            fxRatesUpdatedEpochMs: next.fxRatesUpdatedEpochMs,
            clearFxRatesUpdatedEpochMs: next.fxRatesUpdatedEpochMs == null,
            weekStartDay: next.weekStartDay,
            lastUsedPaymentAccountUuid: next.lastUsedPaymentAccountUuid,
            clearLastUsedPaymentAccountUuid:
                next.lastUsedPaymentAccountUuid == null,
            quickExpenseTemplates: next.quickExpenseTemplates,
            dailySpendScope: next.dailySpendScope,
            defaultReportLens: next.defaultReportLens,
            hasCompletedOnboarding: next.hasCompletedOnboarding,
            weekdayBudgetCapsMinor: next.weekdayBudgetCapsMinor,
            dailyLimitResetHour: next.dailyLimitResetHour,
            lastDailyLimitConfirmedCycleDate:
                next.lastDailyLimitConfirmedCycleDate,
            clearLastDailyLimitConfirmedCycleDate:
                next.lastDailyLimitConfirmedCycleDate == null,
            approvedDailyLimitsByDate: next.approvedDailyLimitsByDate,
          );
    }
    await _prefs.setString(_kThemeMode, next.themeMode.storageValue);
    await _prefs.setInt(_kDailySpendLimitMinor, next.dailySpendLimitMinor);
    await _prefs.setString(
      _kDailySpendScope,
      next.dailySpendScope.storageValue,
    );
    await _prefs.setString(
      _kDefaultReportLens,
      next.defaultReportLens.storageValue,
    );
    await _prefs.setBool(
      _kHasCompletedOnboarding,
      next.hasCompletedOnboarding,
    );
    if (next.dailyLimitHistory.isEmpty) {
      await _prefs.remove(_kDailyLimitHistoryJson);
    } else {
      await _prefs.setString(
        _kDailyLimitHistoryJson,
        jsonEncode(next.dailyLimitHistory),
      );
    }
    await _prefs.setString(_kAppDisplayName, next.appDisplayName);
    await _prefs.setString(_kActiveCurrencyCode, next.activeCurrencyCode);
    await _prefs.setBool(_kNotifCaptureEnabled, next.notificationCaptureEnabled);
    if (next.lastStatusBarScanEpochMs == null) {
      await _prefs.remove(_kLastStatusBarScan);
    } else {
      await _prefs.setInt(_kLastStatusBarScan, next.lastStatusBarScanEpochMs!);
    }
    if (next.fxRates.isEmpty) {
      await _prefs.remove(_kFxRatesJson);
    } else {
      await _prefs.setString(_kFxRatesJson, jsonEncode(next.fxRates));
    }
    if (next.fxRatesUpdatedEpochMs == null) {
      await _prefs.remove(_kFxRatesUpdatedMs);
    } else {
      await _prefs.setInt(_kFxRatesUpdatedMs, next.fxRatesUpdatedEpochMs!);
    }
    await _prefs.setInt(
      _kWeekStartDay,
      next.weekStartDay.clamp(DateTime.monday, DateTime.sunday),
    );
    if (next.lastUsedPaymentAccountUuid == null ||
        next.lastUsedPaymentAccountUuid!.isEmpty) {
      await _prefs.remove(_kLastUsedPaymentAccountUuid);
    } else {
      await _prefs.setString(
        _kLastUsedPaymentAccountUuid,
        next.lastUsedPaymentAccountUuid!,
      );
    }
    if (next.quickExpenseTemplates.isEmpty) {
      await _prefs.remove(_kQuickExpenseTemplatesJson);
    } else {
      await _prefs.setString(
        _kQuickExpenseTemplatesJson,
        QuickExpenseTemplate.encodeList(next.quickExpenseTemplates),
      );
    }
    if (next.weekdayBudgetCapsMinor.isEmpty) {
      await _prefs.remove(_kWeekdayBudgetCapsJson);
    } else {
      final encoded = {
        for (final e in next.weekdayBudgetCapsMinor.entries)
          e.key.toString(): e.value,
      };
      await _prefs.setString(_kWeekdayBudgetCapsJson, jsonEncode(encoded));
    }
    await _prefs.setInt(
      _kDailyLimitResetHour,
      next.dailyLimitResetHour.clamp(0, 23),
    );
    if (next.lastDailyLimitConfirmedCycleDate == null ||
        next.lastDailyLimitConfirmedCycleDate!.isEmpty) {
      await _prefs.remove(_kLastDailyLimitConfirmedCycleDate);
    } else {
      await _prefs.setString(
        _kLastDailyLimitConfirmedCycleDate,
        next.lastDailyLimitConfirmedCycleDate!,
      );
    }
    if (next.approvedDailyLimitsByDate.isEmpty) {
      await _prefs.remove(_kApprovedDailyLimitsJson);
    } else {
      await _prefs.setString(
        _kApprovedDailyLimitsJson,
        jsonEncode(next.approvedDailyLimitsByDate),
      );
    }
    if (!_controller.isClosed) {
      _controller.add(next);
    }
    return next;
  }

  Future<void> dispose() => _controller.close();
}
