// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

class _InMemoryMerchantRepo implements MerchantRepository {
  final Map<String, Merchant> merchants = {};
  final Map<String, MerchantAlias> aliases = {};

  @override
  Stream<List<Merchant>> watchAll({bool includeArchived = false}) =>
      Stream.value(
        merchants.values
            .where((m) => includeArchived || !m.archived)
            .toList(growable: false),
      );

  @override
  Future<Merchant?> getByUuid(String uuid) async => merchants[uuid];

  @override
  Future<void> upsert(Merchant item) async {
    merchants[item.uuid] = item;
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = merchants[uuid];
    if (existing != null) {
      merchants[uuid] = existing.copyWith(archived: true);
    }
  }

  @override
  Stream<List<MerchantAlias>> watchAliases({String? merchantUuid}) =>
      Stream.value(
        aliases.values
            .where((a) => merchantUuid == null || a.merchantUuid == merchantUuid)
            .toList(growable: false),
      );

  @override
  Future<void> upsertAlias(MerchantAlias alias) async {
    aliases[alias.uuid] = MerchantAlias(
      uuid: alias.uuid,
      merchantUuid: alias.merchantUuid,
      rawPattern: alias.rawPattern.trim().toLowerCase(),
      defaultAccountUuid: alias.defaultAccountUuid,
      sync: alias.sync,
    );
  }

  @override
  Future<void> softDeleteAlias(String aliasUuid) async {
    aliases.remove(aliasUuid);
  }

  @override
  Future<MerchantAlias?> resolveByRawPattern(String rawPattern) async {
    final norm = rawPattern.trim().toLowerCase();
    for (final a in aliases.values) {
      if (a.rawPattern == norm) return a;
    }
    return null;
  }
}

void main() {
  group('normalizeMerchantPattern', () {
    test('lowercases, strips punctuation, and collapses spaces', () {
      expect(normalizeMerchantPattern('  Barbs. Donut-Cafe!  '), 'barbs donut cafe');
      expect(normalizeMerchantPattern('7-Eleven #123'), '7 eleven 123');
    });
  });

  group('findMatchingMerchant', () {
    final active = [
      const Merchant(uuid: 'm-1', name: '7-Eleven'),
      const Merchant(uuid: 'm-2', name: 'Cafe Luna'),
      const Merchant(uuid: 'm-archived', name: 'Old Bakery', archived: true),
    ];
    final aliases = [
      const MerchantAlias(
        uuid: 'a-1',
        merchantUuid: 'm-2',
        rawPattern: 'cafe luna bgc',
      ),
    ];

    test('matches exact case-insensitive and normalized names', () {
      expect(
        findMatchingMerchant(rawName: 'cafe luna', merchants: active)?.uuid,
        'm-2',
      );
      expect(
        findMatchingMerchant(rawName: '7 Eleven', merchants: active)?.uuid,
        'm-1',
      );
    });

    test('matches learned alias pattern and skips archived merchants', () {
      expect(
        findMatchingMerchant(
          rawName: 'CAFE LUNA - BGC',
          merchants: active,
          aliases: aliases,
        )?.uuid,
        'm-2',
      );
      expect(
        findMatchingMerchant(rawName: 'Old Bakery', merchants: active),
        isNull,
      );
    });
  });

  group('dominantReceiptExpenseAccountUuid', () {
    test('returns expense account with highest total spend', () {
      final uuid = dominantReceiptExpenseAccountUuid(const [
        ReceiptItemDraft(
          name: 'Paper Bag',
          qty: 1,
          unitPriceMinor: 500,
          lineTotalMinor: 500,
          expenseAccountUuid: 'exp-misc',
          assigneePersonUuids: ['p-self'],
        ),
        ReceiptItemDraft(
          name: 'Latte',
          qty: 2,
          unitPriceMinor: 18000,
          lineTotalMinor: 36000,
          expenseAccountUuid: 'exp-food',
          assigneePersonUuids: ['p-self'],
        ),
        ReceiptItemDraft(
          name: 'Cake',
          qty: 1,
          unitPriceMinor: 15000,
          lineTotalMinor: 15000,
          expenseAccountUuid: 'exp-food',
          assigneePersonUuids: ['p-self'],
        ),
      ]);
      expect(uuid, 'exp-food');
    });
  });

  group('resolveOrCreateReceiptMerchant', () {
    test('auto-creates a new merchant and alias on save', () async {
      final repo = _InMemoryMerchantRepo();

      final createdUuid = await resolveOrCreateReceiptMerchant(
        merchantRepo: repo,
        selectedMerchantUuid: kAutoCreateMerchantSentinel,
        newMerchantName: 'Cafe Luna',
        rawSourceName: 'CAFE LUNA - BGC',
        defaultExpenseAccountUuid: 'exp-food',
        defaultPaymentAccountUuid: 'acc-gcash',
      );

      expect(createdUuid, isNotNull);
      expect(repo.merchants.length, 1);
      final m = repo.merchants[createdUuid]!;
      expect(m.name, 'Cafe Luna');
      expect(m.defaultExpenseAccountUuid, 'exp-food');

      // Both raw OCR pattern and clean merchant pattern are resolvable.
      final rawAlias = await repo.resolveByRawPattern('cafe luna bgc');
      expect(rawAlias?.merchantUuid, createdUuid);
      expect(rawAlias?.defaultAccountUuid, 'acc-gcash');

      final cleanAlias = await repo.resolveByRawPattern('cafe luna');
      expect(cleanAlias?.merchantUuid, createdUuid);
    });

    test('reuses existing merchant instead of duplicating when name matches', () async {
      final repo = _InMemoryMerchantRepo();
      await repo.upsert(const Merchant(uuid: 'm-existing', name: 'Cafe Luna'));

      final resolvedUuid = await resolveOrCreateReceiptMerchant(
        merchantRepo: repo,
        selectedMerchantUuid: kAutoCreateMerchantSentinel,
        newMerchantName: 'cafe luna',
        rawSourceName: 'CAFFE LUNA',
        defaultExpenseAccountUuid: 'exp-food',
      );

      expect(resolvedUuid, 'm-existing');
      expect(repo.merchants.length, 1);
      final learned = await repo.resolveByRawPattern('caffe luna');
      expect(learned?.merchantUuid, 'm-existing');
    });

    test('learns OCR alias when user selects an existing merchant', () async {
      final repo = _InMemoryMerchantRepo();
      await repo.upsert(const Merchant(uuid: 'm-jb', name: 'Jollibee'));

      final resolvedUuid = await resolveOrCreateReceiptMerchant(
        merchantRepo: repo,
        selectedMerchantUuid: 'm-jb',
        rawSourceName: 'JOLLIBEE FOODS CORP #42',
        defaultPaymentAccountUuid: 'acc-maya',
      );

      expect(resolvedUuid, 'm-jb');
      expect(repo.merchants.length, 1);
      final alias = await repo.resolveByRawPattern('jollibee foods corp 42');
      expect(alias?.merchantUuid, 'm-jb');
      expect(alias?.defaultAccountUuid, 'acc-maya');

      // Saving again updates in place without duplicating aliases.
      await resolveOrCreateReceiptMerchant(
        merchantRepo: repo,
        selectedMerchantUuid: 'm-jb',
        rawSourceName: 'JOLLIBEE FOODS CORP #42',
        defaultPaymentAccountUuid: 'acc-maya',
      );
      expect(repo.aliases.length, 1);
    });

    test('returns null and writes nothing when None is selected', () async {
      final repo = _InMemoryMerchantRepo();

      final resolvedUuid = await resolveOrCreateReceiptMerchant(
        merchantRepo: repo,
        selectedMerchantUuid: null,
        rawSourceName: 'Some Store',
      );

      expect(resolvedUuid, isNull);
      expect(repo.merchants, isEmpty);
      expect(repo.aliases, isEmpty);
    });
  });
}
