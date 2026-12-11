// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/db/seeder.dart';
import 'package:butterfly_mobile/repos/ai_config_repo.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  group('AppDatabase schema & constraints', () {
    test('enables PRAGMA foreign_keys = ON and enforces FK violations', () async {
      final fkRow = await db.customSelect('PRAGMA foreign_keys;').getSingle();
      expect(fkRow.read<int>('foreign_keys'), 1);

      // Attempting to insert an account pointing to a non-existent group UUID
      // must fail with a SQLite FOREIGN KEY constraint error.
      await expectLater(
        () => db.into(db.accounts).insert(
              AccountsCompanion.insert(
                uuid: newUuidV7(),
                accountGroupUuid: 'missing-group-uuid',
                currencyCode: 'PHP',
                name: 'Invalid Account',
                nature: AccountNature.asset.dbValue,
                updatedAt: 1,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('enforces Postings CHECK constraints (non-negative & single-sided)', () async {
      final cash = await (db.select(db.accounts)
            ..where((t) => t.name.equals('Cash on Hand')))
          .getSingle();

      final entryUuid = newUuidV7();
      await db.into(db.entries).insert(
            EntriesCompanion.insert(
              uuid: entryUuid,
              date: '2026-04-15',
              kind: EntryKind.expense.dbValue,
              status: const Value('draft'),
              updatedAt: 1,
            ),
          );

      // Both debit > 0 and credit > 0 must be rejected.
      await expectLater(
        () => db.into(db.postings).insert(
              PostingsCompanion.insert(
                uuid: newUuidV7(),
                entryUuid: entryUuid,
                accountUuid: cash.uuid,
                currencyCode: 'PHP',
                debitMinor: const Value(100),
                creditMinor: const Value(100),
                updatedAt: 1,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Negative debit must be rejected.
      await expectLater(
        () => db.into(db.postings).insert(
              PostingsCompanion.insert(
                uuid: newUuidV7(),
                entryUuid: entryUuid,
                accountUuid: cash.uuid,
                currencyCode: 'PHP',
                debitMinor: const Value(-50),
                creditMinor: const Value(0),
                updatedAt: 1,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });
  });

  group('PH Masterdata Seeder (onCreate)', () {
    test('seeds currencies, self person, groups, system & PH tax accounts', () async {
      final currencyRepo = DriftCurrencyRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final personRepo = DriftPersonRepository(db);

      final currencies = await currencyRepo.watchAll().first;
      expect(currencies.map((c) => c.code), containsAll(['PHP', 'USD']));
      final defaultCurrency = await currencyRepo.watchDefault().first;
      expect(defaultCurrency?.code, 'PHP');
      expect(defaultCurrency?.symbol, '₱');

      final self = await personRepo.getSelf();
      expect(self.name, 'Me');
      expect(self.isSelf, isTrue);

      final groups = await groupRepo.watchAll().first;
      expect(groups.length, 14);

      for (final code in [
        SystemAccountCodes.accountsReceivable,
        SystemAccountCodes.accountsPayable,
        SystemAccountCodes.openingBalanceEquity,
        SystemAccountCodes.roundingVariance,
      ]) {
        final sys = await accountRepo.getByCode(code);
        expect(sys, isNotNull, reason: 'Missing system account $code');
        expect(sys!.isSystem, isTrue);
      }

      final homeAccounts = await accountRepo.watchHomeAccounts().first;
      expect(homeAccounts.map((a) => a.name), contains('Cash on Hand'));

      final allAccounts = await accountRepo.watchAll().first;
      final byName = {for (final a in allAccounts) a.name: a};
      expect(byName['BIR Withholding Tax']?.taxTag, TaxTag.withholdingTax);
      expect(byName['SSS Contribution']?.taxTag, TaxTag.statutory);
      expect(byName['PhilHealth Contribution']?.taxTag, TaxTag.statutory);
      expect(byName['Pag-IBIG Contribution']?.taxTag, TaxTag.statutory);
      expect(byName['Gross Salary']?.taxTag, TaxTag.taxableIncome);
      expect(byName['De Minimis & Allowances']?.taxTag, TaxTag.nonTaxableIncome);
    });

    test('seeds ledger tags, schedule cadences, and PH provider packages', () async {
      final tagRepo = DriftLedgerTagRepository(db);
      final cadenceRepo = DriftScheduleCadenceRepository(db);
      final providerRepo = DriftProviderRepository(db);

      final tags = await tagRepo.watchAll().first;
      expect(
        tags.map((t) => t.name),
        containsAll(['Fixed Bill', 'Installment', 'Statutory', 'Reimbursable']),
      );
      expect(
        tags.firstWhere((t) => t.name == 'Statutory').isTaxDeductible,
        isTrue,
      );

      final cadences = await cadenceRepo.watchAll().first;
      expect(cadences.length, 5);
      final quince = cadences.firstWhere((c) => c.name == '15th & 30th');
      expect(quince.dayOfMonthSpec, '15,30');

      final providers = await providerRepo.watchAll().first;
      expect(providers.length, 17);

      final mayaPkg = await providerRepo.resolveByAndroidPackage('com.paymaya');
      final gwalletPkg = await providerRepo
          .resolveByAndroidPackage('com.google.android.apps.walletnfcrel');
      final sbPkg =
          await providerRepo.resolveByAndroidPackage('com.securitybank.bbx');
      final billeasePkg =
          await providerRepo.resolveByAndroidPackage('ph.billeasev2.mobile');
      final homeCreditPkg =
          await providerRepo.resolveByAndroidPackage('ph.homecredit.capp');
      final bdoPayPkg =
          await providerRepo.resolveByAndroidPackage('ph.com.bdo.pay');
      final lazadaPkg =
          await providerRepo.resolveByAndroidPackage('com.lazada.android');
      final shopeePkg =
          await providerRepo.resolveByAndroidPackage('com.shopee.ph');
      final grabPkg =
          await providerRepo.resolveByAndroidPackage('com.grabtaxi.passenger');
      final paypalPkg = await providerRepo
          .resolveByAndroidPackage('com.paypal.android.p2pmobile');
      final unionBankPkg =
          await providerRepo.resolveByAndroidPackage('com.unionbankph.online');

      expect(mayaPkg, isNotNull);
      expect(gwalletPkg, isNotNull);
      expect(sbPkg, isNotNull);
      expect(billeasePkg, isNotNull);
      expect(homeCreditPkg, isNotNull);
      expect(bdoPayPkg, isNotNull);
      expect(lazadaPkg, isNotNull);
      expect(shopeePkg, isNotNull);
      expect(grabPkg, isNotNull);
      expect(paypalPkg, isNotNull);
      expect(unionBankPkg, isNotNull);
      expect(mayaPkg!.priority, greaterThan(gwalletPkg!.priority));
    });

    test('repairDefaultProviderPackages fixes legacy package IDs and adds missing providers idempotently', () async {
      final providerRepo = DriftProviderRepository(db);

      // Simulate a legacy v2.1/v2.2.0 database with wrong seeded package IDs
      // and missing UnionBank / Lazada / Shopee / Grab / PayPal / BDO Pay.
      await (db.update(db.providerPackages)
            ..where((t) => t.androidPackage.equals('com.securitybank.bbx')))
          .write(const ProviderPackagesCompanion(
        androidPackage: Value('com.securitybank.sbol'),
      ));
      await (db.update(db.providerPackages)
            ..where((t) => t.androidPackage.equals('ph.billeasev2.mobile')))
          .write(const ProviderPackagesCompanion(
        androidPackage: Value('com.billease.app'),
      ));
      await (db.update(db.providerPackages)
            ..where((t) => t.androidPackage.equals('ph.homecredit.capp')))
          .write(const ProviderPackagesCompanion(
        androidPackage: Value('ph.homecredit.myhomecredit'),
      ));
      for (final pkg in [
        'ph.com.bdo.pay',
        'com.bdo.retail',
        'com.unionbankph.online',
        'com.lazada.android',
        'com.shopee.ph',
        'com.grabtaxi.passenger',
        'com.paypal.android.p2pmobile',
      ]) {
        await (db.delete(db.providerPackages)
              ..where((t) => t.androidPackage.equals(pkg)))
            .go();
      }
      for (final name in [
        'UnionBank',
        'Lazada / LazPayLater',
        'Shopee / SPayLater',
        'Grab / GrabPay',
        'PayPal',
      ]) {
        await (db.delete(db.providers)..where((t) => t.name.equals(name))).go();
      }

      await repairDefaultProviderPackages(db);
      // Running twice must remain idempotent.
      await repairDefaultProviderPackages(db);

      for (final expectedPkg in [
        'com.securitybank.bbx',
        'ph.billeasev2.mobile',
        'ph.homecredit.capp',
        'ph.com.bdo.pay',
        'com.bdo.retail',
        'com.unionbankph.online',
        'com.lazada.android',
        'com.shopee.ph',
        'com.grabtaxi.passenger',
        'com.paypal.android.p2pmobile',
      ]) {
        expect(
          await providerRepo.resolveByAndroidPackage(expectedPkg),
          isNotNull,
          reason: 'Expected repaired package $expectedPkg',
        );
      }
      expect(
        await providerRepo.resolveByAndroidPackage('com.securitybank.sbol'),
        isNull,
      );
      expect(
        await providerRepo.resolveByAndroidPackage('com.billease.app'),
        isNull,
      );
      expect(
        await providerRepo.resolveByAndroidPackage('ph.homecredit.myhomecredit'),
        isNull,
      );
    });

    test(
      'repairDefaultProviderPackages heals soft-deleted/orphaned core packages (Google Wallet, Maya, GCash) and reuses alias providers without duplicating',
      () async {
        final providerRepo = DriftProviderRepository(db);
        final now = DateTime.now().millisecondsSinceEpoch;

        // Soft-delete Google Wallet & Maya packages (simulating sync tombstone corruption).
        for (final pkg in [
          'com.google.android.apps.walletnfcrel',
          'com.paymaya',
        ]) {
          await (db.update(db.providerPackages)
                ..where((t) => t.androidPackage.equals(pkg)))
              .write(
            ProviderPackagesCompanion(
              active: const Value(false),
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
        }

        // Rename "GoTyme Bank" -> "GoTyme" and delete its package to verify
        // alias matching attaches ph.com.gotyme without creating a duplicate.
        await (db.update(db.providers)
              ..where((t) => t.name.equals('GoTyme Bank')))
            .write(const ProvidersCompanion(name: Value('GoTyme')));
        await (db.delete(db.providerPackages)
              ..where((t) => t.androidPackage.equals('ph.com.gotyme')))
            .go();

        // Hard-delete GCash package.
        await (db.delete(db.providerPackages)
              ..where((t) => t.androidPackage.equals('com.globe.gcash.android')))
            .go();

        await repairDefaultProviderPackages(db);

        expect(
          await providerRepo.resolveByAndroidPackage(
            'com.google.android.apps.walletnfcrel',
          ),
          isNotNull,
        );
        expect(
          await providerRepo.resolveByAndroidPackage('com.paymaya'),
          isNotNull,
        );
        expect(
          await providerRepo.resolveByAndroidPackage('com.globe.gcash.android'),
          isNotNull,
        );
        final gotymePkg = await providerRepo.resolveByAndroidPackage(
          'ph.com.gotyme',
        );
        expect(gotymePkg, isNotNull);

        // Must NOT have duplicated GoTyme into a second provider.
        final allProviders = await providerRepo.watchAll().first;
        final gotymeMatches = allProviders
            .where((p) => p.name.toLowerCase().contains('gotyme'))
            .toList();
        expect(gotymeMatches, hasLength(1));
        expect(gotymePkg!.providerUuid, gotymeMatches.first.uuid);
      },
    );

    test(
      'repairDefaultCurrencies restores PHP & USD when all currencies were soft-deleted',
      () async {
        final currencyRepo = DriftCurrencyRepository(db);
        final now = DateTime.now().millisecondsSinceEpoch;

        // Soft-delete all currencies (simulating sync UNIQUE(code) wipe).
        await db.update(db.currencies).write(
              CurrenciesCompanion(
                active: const Value(false),
                deletedAt: Value(now),
                updatedAt: Value(now),
              ),
            );
        expect(await currencyRepo.watchAll().first, isEmpty);

        await repairDefaultCurrencies(db);
        // Idempotent second call.
        await repairDefaultCurrencies(db);

        final active = await currencyRepo.watchAll().first;
        expect(active.map((c) => c.code), containsAll(['PHP', 'USD']));
        final php = await currencyRepo.getByCode('PHP');
        expect(php?.isDefault, isTrue);
      },
    );

    test(
      'DriftProviderRepository.upsertPackage cleanly replaces a previously soft-deleted package with a new UUID',
      () async {
        final providerRepo = DriftProviderRepository(db);
        final existing = await providerRepo.resolveByAndroidPackage(
          'com.google.android.apps.walletnfcrel',
        );
        expect(existing, isNotNull);

        await providerRepo.softDeletePackage(existing!.uuid);
        expect(
          await providerRepo.resolveByAndroidPackage(
            'com.google.android.apps.walletnfcrel',
          ),
          isNull,
        );

        final replacementUuid = newUuidV7();
        await providerRepo.upsertPackage(
          ProviderPackage(
            uuid: replacementUuid,
            providerUuid: existing.providerUuid,
            androidPackage: 'com.google.android.apps.walletnfcrel',
            priority: 10,
            active: true,
          ),
        );

        final restored = await providerRepo.resolveByAndroidPackage(
          'com.google.android.apps.walletnfcrel',
        );
        expect(restored?.uuid, replacementUuid);
      },
    );
  });

  group('Base CRUD & Entity Repositories', () {
    test('Providers: upsert, watchAll, getByUuid, and softDelete tombstone', () async {
      final repo = DriftProviderRepository(db);
      final id = newUuidV7();

      await repo.upsert(
        FinancialProvider(
          uuid: id,
          name: 'CIMB Bank PH',
          colorHex: '#EC1D23',
        ),
      );

      final fetched = await repo.getByUuid(id);
      expect(fetched?.name, 'CIMB Bank PH');

      await repo.upsert(fetched!.copyWith(name: 'CIMB Bank Philippines'));
      expect((await repo.getByUuid(id))?.name, 'CIMB Bank Philippines');

      await repo.softDelete(id);
      expect(await repo.getByUuid(id), isNull);
      final visible = await repo.watchAll().first;
      expect(visible.any((p) => p.uuid == id), isFalse);

      // Row still exists in SQLite with deleted_at set (sync tombstone).
      final raw = await (db.select(db.providers)
            ..where((t) => t.uuid.equals(id)))
          .getSingle();
      expect(raw.deletedAt, isNotNull);
      expect(raw.archived, isTrue);
    });

    test('Accounts: matchKeywords round-trip, reorder, and system protection', () async {
      final groupRepo = DriftAccountGroupRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final providerRepo = DriftProviderRepository(db);

      final ccGroup = (await groupRepo.watchAll().first)
          .firstWhere((g) => g.name == 'Credit Card');
      final maya = (await providerRepo.watchAll().first)
          .firstWhere((p) => p.name == 'Maya');

      final cardId = newUuidV7();
      await accountRepo.upsert(
        LedgerAccount(
          uuid: cardId,
          providerUuid: maya.uuid,
          accountGroupUuid: ccGroup.uuid,
          currencyCode: 'PHP',
          name: 'Maya Landers CC',
          nature: AccountNature.liability,
          creditLimitMinor: 5000000,
          statementDay: 15,
          dueDay: 5,
          lastFourDigits: '4321',
          matchKeywords: const ['Landers', 'Maya Black'],
          showOnHome: true,
        ),
      );

      final saved = await accountRepo.getByUuid(cardId);
      expect(saved, isNotNull);
      expect(saved!.isCreditCard, isTrue);
      expect(saved.matchKeywords, ['Landers', 'Maya Black']);
      expect(saved.lastFourDigits, '4321');

      final homeBefore = await accountRepo.watchHomeAccounts().first;
      expect(homeBefore.map((a) => a.uuid), contains(cardId));

      final cash = homeBefore.firstWhere((a) => a.name == 'Cash on Hand');
      await accountRepo.reorder([cardId, cash.uuid]);
      final homeAfter = await accountRepo.watchHomeAccounts().first;
      expect(homeAfter.first.uuid, cardId);

      // System account deletion must be blocked.
      final sysAr = await accountRepo.getByCode(
        SystemAccountCodes.accountsReceivable,
      );
      await expectLater(
        () => accountRepo.softDelete(sysAr!.uuid),
        throwsA(isA<SystemRecordProtectedException>()),
      );

      // User account softDelete succeeds.
      await accountRepo.softDelete(cardId);
      expect(await accountRepo.getByUuid(cardId), isNull);
    });

    test('People: contacts, channels, watchWithDetails, and Me protection', () async {
      final personRepo = DriftPersonRepository(db);
      final providerRepo = DriftProviderRepository(db);
      final gcash = (await providerRepo.watchAll().first)
          .firstWhere((p) => p.name == 'GCash');

      final self = await personRepo.getSelf();
      await expectLater(
        () => personRepo.softDelete(self.uuid),
        throwsA(isA<SystemRecordProtectedException>()),
      );

      final aliceId = newUuidV7();
      await personRepo.upsert(
        Person(uuid: aliceId, name: 'Alice Santos', avatarColor: '#EC4899'),
      );
      await personRepo.upsertContact(
        PersonContact(
          uuid: newUuidV7(),
          personUuid: aliceId,
          label: 'Mobile',
          phone: '+639171234567',
          isPrimary: true,
        ),
      );
      await personRepo.upsertChannel(
        PersonChannel(
          uuid: newUuidV7(),
          personUuid: aliceId,
          providerUuid: gcash.uuid,
          accountNumber: '09171234567',
          senderAlias: 'ALICE S.',
        ),
      );

      final detailed = await personRepo.watchWithDetails().first;
      final alice = detailed.firstWhere((d) => d.person.uuid == aliceId);
      expect(alice.contacts.single.phone, '+639171234567');
      expect(alice.channels.single.senderAlias, 'ALICE S.');

      await personRepo.softDelete(aliceId);
      expect(await personRepo.getByUuid(aliceId), isNull);
    });

    test('Merchants: upsert, case-insensitive alias lookup, softDelete', () async {
      final merchantRepo = DriftMerchantRepository(db);
      final merchantId = newUuidV7();

      await merchantRepo.upsert(
        Merchant(uuid: merchantId, name: '7-Eleven'),
      );
      await merchantRepo.upsertAlias(
        MerchantAlias(
          uuid: newUuidV7(),
          merchantUuid: merchantId,
          rawPattern: 'SEVEN ELEVEN BGC',
        ),
      );

      final resolved = await merchantRepo.resolveByRawPattern(
        '  seven eleven bgc ',
      );
      expect(resolved, isNotNull);
      expect(resolved!.merchantUuid, merchantId);

      await merchantRepo.softDelete(merchantId);
      expect(await merchantRepo.getByUuid(merchantId), isNull);
    });

    test('Schedules: advanceSchedule decrements cycles and deactivates at 0', () async {
      final cadenceRepo = DriftScheduleCadenceRepository(db);
      final scheduleRepo = DriftScheduleRepository(db);
      final monthly = (await cadenceRepo.watchAll().first)
          .firstWhere((c) => c.name == 'Monthly');

      final schedId = newUuidV7();
      await scheduleRepo.upsert(
        LedgerSchedule(
          uuid: schedId,
          name: 'Phone Installment',
          kind: ScheduleKind.installment,
          cadenceUuid: monthly.uuid,
          nextRunDate: '2026-05-05',
          remainingCycles: 1,
          templateJson: '{"amountMinor":150000}',
        ),
      );

      await scheduleRepo.advanceSchedule(
        schedId,
        nextRunDate: '2026-06-05',
        remainingCycles: 0,
      );

      final updated = await scheduleRepo.getByUuid(schedId);
      expect(updated?.nextRunDate, '2026-06-05');
      expect(updated?.remainingCycles, 0);
      expect(updated?.active, isFalse);
    });

    test('StagedEvents: dedupes by notificationKey and dedupeHash window', () async {
      final repo = DriftStagedEventRepository(db);
      const baseTime = 1776000000000;

      final firstInserted = await repo.insertIfNew(
        StagedEvent(
          uuid: newUuidV7(),
          receivedAt: baseTime,
          androidPackage: 'com.paymaya',
          rawTitle: 'Maya Payment',
          rawBody: 'You paid PHP 149.00 at 7-Eleven',
          parsedAmountMinor: 14900,
          parsedCurrency: 'PHP',
          dedupeHash: 'hash-149-7eleven',
          notificationKey: '0|com.paymaya|101|null|1000',
        ),
      );
      expect(firstInserted, isTrue);

      // Same notificationKey -> skipped even with different hash.
      final dupKey = await repo.insertIfNew(
        StagedEvent(
          uuid: newUuidV7(),
          receivedAt: baseTime + 5000,
          androidPackage: 'com.paymaya',
          rawTitle: 'Maya Payment',
          rawBody: 'You paid PHP 149.00 at 7-Eleven',
          dedupeHash: 'different-hash',
          notificationKey: '0|com.paymaya|101|null|1000',
        ),
      );
      expect(dupKey, isFalse);

      // Different notificationKey (e.g. Google Wallet mirror) with same hash
      // inside dedupe window -> skipped.
      final dupHash = await repo.insertIfNew(
        StagedEvent(
          uuid: newUuidV7(),
          receivedAt: baseTime + 30000,
          androidPackage: 'com.google.android.apps.walletnfcrel',
          rawTitle: '7-Eleven',
          rawBody: '₱149.00',
          dedupeHash: 'hash-149-7eleven',
          notificationKey: '0|com.google.android.apps.walletnfcrel|202|null|1000',
        ),
      );
      expect(dupHash, isFalse);

      expect(await repo.watchPendingCount().first, 1);
    });

    test('SharedPrefsAppPreferencesRepository persists and emits updates', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = SharedPrefsAppPreferencesRepository(prefs);
      addTearDown(repo.dispose);

      final initial = await repo.load();
      expect(initial.activeCurrencyCode, 'PHP');
      expect(initial.dailySpendLimitMinor, 50000);

      final updated = await repo.update(
        (cur) => cur.copyWith(
          themeMode: AppThemePreference.dark,
          dailySpendLimitMinor: 75000,
        ),
      );
      expect(updated.themeMode, AppThemePreference.dark);
      expect(updated.dailySpendLimitMinor, 75000);
      expect((await repo.load()).dailySpendLimitMinor, 75000);
    });

    test('Schema migration v1 -> v2 preserves existing schedules and creates schedule_occurrences', () async {
      final v1Db = AppDatabase(
        NativeDatabase.memory(
          setup: (rawDb) {
            final uv = rawDb.select('PRAGMA user_version;').first.values.first as int;
            if (uv == 0) {
              rawDb.execute('''
                CREATE TABLE currencies (
                  uuid TEXT NOT NULL PRIMARY KEY,
                  code TEXT NOT NULL UNIQUE,
                  symbol TEXT NOT NULL,
                  minor_unit_factor INTEGER NOT NULL DEFAULT 100,
                  is_default INTEGER NOT NULL DEFAULT 0,
                  active INTEGER NOT NULL DEFAULT 1,
                  owner_id TEXT NOT NULL DEFAULT 'local',
                  sync_seq INTEGER NOT NULL DEFAULT 0,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  sync_scope TEXT NOT NULL DEFAULT 'global'
                );
                CREATE TABLE schedule_cadences (
                  uuid TEXT NOT NULL PRIMARY KEY,
                  name TEXT NOT NULL,
                  interval_unit TEXT NOT NULL,
                  interval_count INTEGER NOT NULL DEFAULT 1,
                  day_of_month_spec TEXT,
                  active INTEGER NOT NULL DEFAULT 1,
                  owner_id TEXT NOT NULL DEFAULT 'local',
                  sync_seq INTEGER NOT NULL DEFAULT 0,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  sync_scope TEXT NOT NULL DEFAULT 'global'
                );
                CREATE TABLE providers (
                  uuid TEXT NOT NULL PRIMARY KEY,
                  name TEXT NOT NULL,
                  color_hex TEXT,
                  icon_key TEXT,
                  archived INTEGER NOT NULL DEFAULT 0,
                  owner_id TEXT NOT NULL DEFAULT 'local',
                  sync_seq INTEGER NOT NULL DEFAULT 0,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  sync_scope TEXT NOT NULL DEFAULT 'global'
                );
                CREATE TABLE merchants (
                  uuid TEXT NOT NULL PRIMARY KEY,
                  name TEXT NOT NULL,
                  default_expense_account_uuid TEXT,
                  default_tag_uuid TEXT,
                  archived INTEGER NOT NULL DEFAULT 0,
                  owner_id TEXT NOT NULL DEFAULT 'local',
                  sync_seq INTEGER NOT NULL DEFAULT 0,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  sync_scope TEXT NOT NULL DEFAULT 'global'
                );
                CREATE TABLE accounts (
                  uuid TEXT NOT NULL PRIMARY KEY,
                  parent_uuid TEXT,
                  provider_uuid TEXT,
                  account_group_uuid TEXT NOT NULL,
                  currency_code TEXT NOT NULL,
                  code TEXT,
                  name TEXT NOT NULL,
                  nature TEXT NOT NULL,
                  tax_tag TEXT NOT NULL DEFAULT 'none',
                  credit_limit_minor INTEGER,
                  statement_day INTEGER,
                  due_day INTEGER,
                  icon_key TEXT,
                  color_hex TEXT,
                  last_four_digits TEXT,
                  match_keywords_json TEXT NOT NULL DEFAULT '[]',
                  show_on_home INTEGER NOT NULL DEFAULT 1,
                  sort_order INTEGER NOT NULL DEFAULT 0,
                  is_system INTEGER NOT NULL DEFAULT 0,
                  archived INTEGER NOT NULL DEFAULT 0,
                  owner_id TEXT NOT NULL DEFAULT 'local',
                  sync_seq INTEGER NOT NULL DEFAULT 0,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  sync_scope TEXT NOT NULL DEFAULT 'global'
                );
                CREATE TABLE people (
                  uuid TEXT NOT NULL PRIMARY KEY,
                  name TEXT NOT NULL,
                  is_self INTEGER NOT NULL DEFAULT 0,
                  avatar_color TEXT,
                  archived INTEGER NOT NULL DEFAULT 0,
                  owner_id TEXT NOT NULL DEFAULT 'local',
                  sync_seq INTEGER NOT NULL DEFAULT 0,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  sync_scope TEXT NOT NULL DEFAULT 'global'
                );
                CREATE TABLE entries (
                  uuid TEXT NOT NULL PRIMARY KEY,
                  date TEXT NOT NULL,
                  kind TEXT NOT NULL,
                  status TEXT NOT NULL DEFAULT 'posted',
                  merchant_uuid TEXT,
                  memo TEXT,
                  external_ref TEXT,
                  reversed_entry_uuid TEXT,
                  owner_id TEXT NOT NULL DEFAULT 'local',
                  sync_seq INTEGER NOT NULL DEFAULT 0,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  sync_scope TEXT NOT NULL DEFAULT 'global'
                );
                CREATE TABLE schedules (
                  uuid TEXT NOT NULL PRIMARY KEY,
                  name TEXT NOT NULL,
                  kind TEXT NOT NULL,
                  cadence_uuid TEXT NOT NULL REFERENCES schedule_cadences(uuid) ON DELETE RESTRICT,
                  provider_uuid TEXT REFERENCES providers(uuid) ON DELETE RESTRICT,
                  merchant_uuid TEXT REFERENCES merchants(uuid) ON DELETE SET NULL,
                  account_uuid TEXT REFERENCES accounts(uuid) ON DELETE SET NULL,
                  next_run_date TEXT NOT NULL,
                  remaining_cycles INTEGER,
                  template_json TEXT NOT NULL,
                  active INTEGER NOT NULL DEFAULT 1,
                  owner_id TEXT NOT NULL DEFAULT 'local',
                  sync_seq INTEGER NOT NULL DEFAULT 0,
                  updated_at INTEGER NOT NULL,
                  deleted_at INTEGER,
                  sync_scope TEXT NOT NULL DEFAULT 'global'
                );
                INSERT INTO currencies (uuid, code, symbol, is_default, updated_at)
                VALUES ('c-php', 'PHP', '₱', 1, 1000);
                INSERT INTO schedule_cadences (uuid, name, interval_unit, updated_at)
                VALUES ('cad-mon', 'Monthly', 'month', 1000);
                INSERT INTO schedules (uuid, name, kind, cadence_uuid, next_run_date, template_json, updated_at)
                VALUES ('sched-v1', 'Legacy Internet', 'bill', 'cad-mon', '2026-06-05', '{"amountMinor":150000}', 1000);
                PRAGMA user_version = 1;
              ''');
            }
          },
        ),
      );
      addTearDown(v1Db.close);

      final schedRepo = DriftScheduleRepository(v1Db);
      final migrated = await schedRepo.getByUuid('sched-v1');
      expect(migrated, isNotNull);
      expect(migrated!.timingMode, ScheduleTimingMode.staticTiming);
      expect(migrated.cadenceUuid, 'cad-mon');

      // Verify manual schedule with NULL cadence_uuid and child occurrences works post-upgrade.
      final manualId = newUuidV7();
      await schedRepo.upsertWithOccurrences(
        LedgerSchedule(
          uuid: manualId,
          name: 'BillEase v2',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          cadenceUuid: null,
          nextRunDate: '2026-06-15',
          templateJson: '{"amountMinor":99900,"currencyCode":"PHP"}',
        ),
        const [
          ScheduleOccurrenceDraft(
            sequence: 1,
            dueDate: '2026-06-15',
            amountMinor: 99900,
            currencyCode: 'PHP',
          ),
        ],
      );
      final occs = await schedRepo.watchOccurrences(manualId).first;
      expect(occs.length, 1);
      expect(occs.first.amountMinor, 99900);

      // Verify v3 migration also created and seeded AI providers, models & pipeline.
      final aiRepo = DriftAiConfigRepository(v1Db);
      final aiProviders = await aiRepo.getProviders();
      expect(
        aiProviders.map((p) => p.uuid),
        containsAll([AiProviderIds.aicore, AiProviderIds.geminiStudio]),
      );
      final aiPipeline = await aiRepo.getPipeline();
      expect(aiPipeline.map((s) => s.model.modelId), [
        'aicore:stable:full',
        'gemini-3.5-flash-lite',
        'gemini-4-hydrogen',
      ]);
    });
  });
}
