import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/core/services/ota_update_service.dart';
import 'package:butterfly/core/theme/theme_provider.dart';
import 'package:butterfly/features/people/models/person_model.dart';
import 'package:butterfly/features/receipts/models/item_model.dart';
import 'package:butterfly/features/receipts/services/ai_receipt_parser.dart';
import 'package:butterfly/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  group('Item model', () {
    test('sharePerPerson accounts for itemQty and split count', () {
      final single = Item(
        itemId: 'i1',
        receiptId: 'r1',
        itemName: 'Latte',
        itemPrice: 120.0,
        itemQty: 1,
        splitType: 'equal',
        assignedPersonIds: ['p1', 'p2'],
      );
      expect(single.sharePerPerson, 60.0);

      final multiQty = Item(
        itemId: 'i2',
        receiptId: 'r1',
        itemName: 'Beer',
        itemPrice: 100.0,
        itemQty: 3,
        splitType: 'equal',
        assignedPersonIds: ['p1', 'p2'],
      );
      expect(multiQty.sharePerPerson, 150.0);

      final untagged = Item(
        itemId: 'i3',
        receiptId: 'r1',
        itemName: 'Water',
        itemPrice: 30.0,
        itemQty: 1,
        splitType: 'equal',
      );
      expect(untagged.sharePerPerson, 0.0);
    });

    test('isOutstandingFor respects assigned and settled lists', () {
      final item = Item(
        itemId: 'i1',
        receiptId: 'r1',
        itemName: 'Pizza',
        itemPrice: 400.0,
        itemQty: 1,
        splitType: 'equal',
        assignedPersonIds: [Person.selfId, 'alice', 'bob'],
        settledPersonIds: ['alice'],
      );
      expect(item.isOutstandingFor('alice'), isFalse);
      expect(item.isOutstandingFor('bob'), isTrue);
      expect(item.isOutstandingFor(Person.selfId), isTrue);
      expect(item.isOutstandingFor('charlie'), isFalse);
    });
  });

  group('SembastService', () {
    late Database db;
    late SembastService service;
    var dbCounter = 0;

    setUp(() async {
      dbCounter++;
      db = await databaseFactoryMemory.openDatabase('test_$dbCounter.db');
      service = await SembastService.createForTesting(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('creates built-in Me person and protects it from delete/archive', () async {
      final active = await service.getActivePeople();
      expect(active.length, 1);
      expect(active.first.personId, Person.selfId);
      expect(active.first.isSelf, isTrue);

      await service.deletePerson(Person.selfId);
      await service.archivePerson(active.first);

      final stillThere = await service.getActivePeople();
      expect(stillThere.length, 1);
      expect(await service.getOtherActivePeople(), isEmpty);
    });

    test('balances, collectionPoolTotal, and settlePerson keep Me share intact', () async {
      final alice = Person(personId: 'alice', name: 'Alice');
      await service.savePerson(alice);

      final shared = Item(
        itemId: 'item-1',
        receiptId: 'rec-1',
        itemName: 'Shared Pizza',
        itemPrice: 300.0,
        itemQty: 1,
        splitType: 'equal',
        assignedPersonIds: [Person.selfId, 'alice'],
      );
      await service.saveItem(shared);

      final before = await service.getPersonBalances();
      expect(before[Person.selfId], 150.0);
      expect(before['alice'], 150.0);
      expect(SembastService.collectionPoolTotal(before), 150.0);

      final settlement = await service.settlePerson('alice');
      expect(settlement, isNotNull);
      expect(settlement!.amount, 150.0);
      expect(settlement.itemIds, ['item-1']);

      final after = await service.getPersonBalances();
      expect(after[Person.selfId], 150.0);
      expect(after['alice'], isNull);
      expect(SembastService.collectionPoolTotal(after), 0.0);

      final history = await service.getSettlementsForPerson('alice');
      expect(history.length, 1);
      expect(history.first.amount, 150.0);
    });

    test('deletePerson removes personId from assigned and settled item lists', () async {
      final alice = Person(personId: 'alice', name: 'Alice');
      final bob = Person(personId: 'bob', name: 'Bob');
      await service.savePerson(alice);
      await service.savePerson(bob);

      final item = Item(
        itemId: 'item-1',
        receiptId: 'rec-1',
        itemName: 'Pasta',
        itemPrice: 200.0,
        itemQty: 1,
        splitType: 'equal',
        assignedPersonIds: ['alice', 'bob'],
        settledPersonIds: ['alice'],
      );
      await service.saveItem(item);

      await service.deletePerson('alice');

      final updatedItems = await service.getAllItems();
      expect(updatedItems.single.assignedPersonIds, ['bob']);
      expect(updatedItems.single.settledPersonIds, isEmpty);
      expect((await service.getAllPeople()).any((p) => p.personId == 'alice'), isFalse);
    });

    test('ThemeNotifier persists and reloads ThemeMode', () async {
      final container1 = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container1.dispose);

      expect(container1.read(themeModeProvider), ThemeMode.system);
      await container1.read(themeModeProvider.notifier).setTheme(ThemeMode.dark);
      expect(container1.read(themeModeProvider), ThemeMode.dark);

      // Fresh container simulating app restart
      final container2 = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container2.dispose);
      await container2.read(themeModeProvider.notifier).loadTheme();
      expect(container2.read(themeModeProvider), ThemeMode.dark);
    });
  });

  group('AiReceiptParser', () {
    test('parseReceiptDate parses MM/DD/YYYY and YYYY-MM-DD and rejects invalid dates', () {
      expect(AiReceiptParser.parseReceiptDate('11/27/2026'), DateTime(2026, 11, 27));
      expect(AiReceiptParser.parseReceiptDate('2026-11-27'), DateTime(2026, 11, 27));
      expect(AiReceiptParser.parseReceiptDate('02/30/2026'), isNull);
      expect(AiReceiptParser.parseReceiptDate('not-a-date'), isNull);
      expect(AiReceiptParser.parseReceiptDate(''), isNull);
    });

    test('parseJsonResponse extracts store, date, currency, components, discounts, and expands qty', () {
      const sample = '''
      {
        "storeName": "Jollibee",
        "receiptDate": "11/25/2026",
        "currency": "PHP",
        "totalDue": 449.00,
        "items": [
          {"itemName": "Chickenjoy Meal", "itemPrice": 299.00, "itemQty": 1, "components": ["1 MC PLAIN RICE", "2x GRAVY"]},
          {"itemName": "Iced Tea", "itemPrice": 200.00, "itemQty": 2, "components": []},
          {"itemName": "Free Sauce", "itemPrice": 0, "itemQty": 1, "components": []},
          {"itemName": "Promo Discount", "itemPrice": -50.00, "itemQty": 1, "components": []}
        ]
      }
      ''';

      final parsed = AiReceiptParser.parseJsonResponse(sample);
      expect(parsed.storeName, 'Jollibee');
      expect(parsed.receiptDate, DateTime(2026, 11, 25));
      expect(parsed.currency, '₱');
      // 1 Chickenjoy + 2 expanded Iced Teas + 1 discount (0-price skipped)
      expect(parsed.items.length, 4);
      expect(parsed.items[0].components, ['MC PLAIN RICE', '2× GRAVY']);
      expect(parsed.items[1].itemPrice, 100.0);
      expect(parsed.items[2].itemPrice, 100.0);
      expect(parsed.items[3].itemPrice, -50.0);
    });
  });

  group('OtaUpdateService', () {
    test('isNewerVersion compares semver correctly', () {
      expect(OtaUpdateService.isNewerVersion('v1.0.1', '1.0.0'), isTrue);
      expect(OtaUpdateService.isNewerVersion('1.10.0', '1.2.9'), isTrue);
      expect(OtaUpdateService.isNewerVersion('2.0.0', '1.9.9'), isTrue);
      expect(OtaUpdateService.isNewerVersion('v1.0.0', '1.0.0'), isFalse);
      expect(OtaUpdateService.isNewerVersion('0.9.9', '1.0.0'), isFalse);
      expect(OtaUpdateService.isNewerVersion('v1.0.2+5', '1.0.1+10'), isTrue);
      expect(OtaUpdateService.isNewerVersion('invalid', '1.0.0'), isFalse);
    });

    test('parseLatestRelease prefers release APK and ignores non-APK assets', () {
      const sampleJson = '''
      {
        "tag_name": "v1.1.0",
        "body": "Added OTA updates",
        "published_at": "2026-11-27T12:00:00Z",
        "html_url": "https://github.com/angyNeko/butterfly/releases/tag/v1.1.0",
        "assets": [
          {
            "name": "SHA256SUMS.txt",
            "size": 120,
            "browser_download_url": "https://example.com/SHA256SUMS.txt"
          },
          {
            "name": "app-debug.apk",
            "size": 30000000,
            "browser_download_url": "https://example.com/app-debug.apk"
          },
          {
            "name": "red-cracker-v1.1.0-release.apk",
            "size": 21000000,
            "browser_download_url": "https://example.com/red-cracker-v1.1.0-release.apk"
          }
        ]
      }
      ''';

      final release = OtaUpdateService.parseLatestRelease(sampleJson);
      expect(release, isNotNull);
      expect(release!.tagName, 'v1.1.0');
      expect(release.version, '1.1.0');
      expect(release.apkName, 'red-cracker-v1.1.0-release.apk');
      expect(release.apkUrl, 'https://example.com/red-cracker-v1.1.0-release.apk');
      expect(release.apkSizeBytes, 21000000);
      expect(release.releaseNotes, 'Added OTA updates');
    });

    test('parseLatestRelease returns null when no APK asset is attached', () {
      const noApkJson = '''
      {
        "tag_name": "v1.1.0",
        "body": "Source only",
        "assets": []
      }
      ''';
      expect(OtaUpdateService.parseLatestRelease(noApkJson), isNull);
    });
  });
}
