import 'package:butterfly/core/database/database_provider.dart';
import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/core/services/data_transfer_service.dart';
import 'package:butterfly/core/services/ota_update_service.dart';
import 'package:butterfly/core/theme/theme_controller.dart';
import 'package:butterfly/core/utils/currency_totals.dart';
import 'package:butterfly/core/utils/money_format.dart';
import 'package:butterfly/features/accounts/controllers/accounts_controller.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/categories/controllers/categories_controller.dart';
import 'package:butterfly/features/categories/models/category_model.dart';
import 'package:butterfly/features/dashboard/controllers/dashboard_controller.dart';
import 'package:butterfly/features/finance/controllers/finance_controller.dart';
import 'package:butterfly/features/finance/models/finance_summary.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/people/controllers/people_controller.dart';
import 'package:butterfly/features/people/models/person_model.dart';
import 'package:butterfly/features/receipts/controllers/receipt_detail_controller.dart';
import 'package:butterfly/features/receipts/controllers/receipts_controller.dart';
import 'package:butterfly/features/receipts/controllers/untagged_items_controller.dart';
import 'package:butterfly/features/receipts/models/item_model.dart';
import 'package:butterfly/features/receipts/models/receipt_model.dart';
import 'package:butterfly/features/receipts/services/ai_receipt_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  group('formatMoney & CurrencyTotals', () {
    test('formats thousands, zero, and negative values cleanly', () {
      expect(formatMoney(0, '₱'), '₱0.00');
      expect(formatMoney(-0.001, '₱'), '₱0.00');
      expect(formatMoney(1425.6, '₱'), '₱1,425.60');
      expect(formatMoney(-50.0, '₱'), '-₱50.00');
      expect(formatMoney(1000000, '\$'), '\$1,000,000.00');
    });

    test('CurrencyTotals keeps currencies separate and orders default currency first', () {
      const empty = CurrencyTotals.empty();
      expect(empty.isEmpty, isTrue);
      expect(empty.hasPositiveBalance, isFalse);
      expect(empty.format('₱'), '₱0.00');

      final multi = CurrencyTotals.fromMap({'\$': 25.0, '₱': 1425.6, '€': 0.001});
      expect(multi.isMultiCurrency, isTrue);
      expect(multi.hasPositiveBalance, isTrue);
      expect(multi.amountFor('€'), 0.0);
      expect(multi.format('₱'), '₱1,425.60 + \$25.00');
      expect(multi.format('\$'), '\$25.00 + ₱1,425.60');
    });
  });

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

  group('SembastService & MVC Controllers', () {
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

      final settlements = await service.settlePerson('alice');
      expect(settlements.length, 1);
      expect(settlements.first.amount, 150.0);
      expect(settlements.first.currency, '₱');
      expect(settlements.first.itemIds, ['item-1']);

      final after = await service.getPersonBalances();
      expect(after[Person.selfId], 150.0);
      expect(after['alice'], isNull);
      expect(SembastService.collectionPoolTotal(after), 0.0);

      final history = await service.getSettlementsForPerson('alice');
      expect(history.length, 1);
      expect(history.first.amount, 150.0);
      expect(history.first.currency, '₱');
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

    test('deleteReceipt atomically removes the receipt and only its items', () async {
      final r1 = Receipt(
        receiptId: 'r1',
        name: 'Cafe',
        store: 'Cafe',
        date: DateTime(2026, 11, 20),
      );
      final r2 = Receipt(
        receiptId: 'r2',
        name: 'Bakery',
        store: 'Bakery',
        date: DateTime(2026, 11, 21),
      );
      await service.saveReceipt(r1);
      await service.saveReceipt(r2);

      await service.saveItem(
        Item(
          itemId: 'i1',
          receiptId: 'r1',
          itemName: 'Latte',
          itemPrice: 120,
          itemQty: 1,
          splitType: 'equal',
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i2',
          receiptId: 'r2',
          itemName: 'Bread',
          itemPrice: 80,
          itemQty: 1,
          splitType: 'equal',
        ),
      );

      await service.deleteReceipt('r1');

      expect(await service.getReceiptById('r1'), isNull);
      expect(await service.getReceiptById('r2'), isNotNull);
      final remainingItems = await service.getAllItems();
      expect(remainingItems.map((i) => i.itemId).toList(), ['i2']);
    });

    test('ThemeController persists and reloads ThemeMode', () async {
      final container1 = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container1.dispose);

      expect(container1.read(themeControllerProvider), ThemeMode.system);
      await container1.read(themeControllerProvider.notifier).setTheme(ThemeMode.dark);
      expect(container1.read(themeControllerProvider), ThemeMode.dark);

      final container2 = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container2.dispose);
      await container2.read(themeControllerProvider.notifier).loadTheme();
      expect(container2.read(themeControllerProvider), ThemeMode.dark);
    });

    test('controllers stay in sync across People, ReceiptDetail, and Dashboard via dataRevisionProvider', () async {
      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      container.listen(dashboardControllerProvider, (_, _) {});
      container.listen(peopleControllerProvider, (_, _) {});

      final receipt = Receipt(
        receiptId: 'rec-1',
        name: 'Cafe',
        store: 'Cafe',
        date: DateTime(2026, 11, 27),
      );
      await service.saveReceipt(receipt);

      final alice = await container.read(peopleControllerProvider.notifier).addPerson('Alice');
      final detailSub = container.listen(
        receiptDetailControllerProvider('rec-1'),
        (_, _) {},
      );
      addTearDown(detailSub.close);

      await container
          .read(receiptDetailControllerProvider('rec-1').notifier)
          .addItems(name: 'Coffee', price: 200.0, qty: 1);

      var detail = await container.read(receiptDetailControllerProvider('rec-1').future);
      expect(detail!.items.length, 1);
      expect(detail.untaggedCount, 1);

      await container.read(itemTaggingControllerProvider).saveTags(
            detail.items.first,
            assignedPersonIds: [Person.selfId, alice.personId],
            splitEqually: true,
          );

      final dashboard = await container.read(dashboardControllerProvider.future);
      expect(dashboard.untaggedCount, 0);
      expect(dashboard.grandTotal.amountFor('₱'), 100.0);
      expect(dashboard.myShare.amountFor('₱'), 100.0);
      expect(dashboard.unpaidItemCountFor(alice.personId), 1);

      await container.read(peopleControllerProvider.notifier).settlePerson(alice.personId);
      final afterSettle = await container.read(dashboardControllerProvider.future);
      expect(afterSettle.grandTotal.isEmpty, isTrue);
      expect(afterSettle.myShare.amountFor('₱'), 100.0);
      expect(afterSettle.unpaidItemCountFor(alice.personId), 0);
    });

    test('multi-currency receipts keep balances, untagged totals, summaries, and settlements separated by currency', () async {
      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      container.listen(dashboardControllerProvider, (_, _) {});
      container.listen(peopleControllerProvider, (_, _) {});
      container.listen(untaggedItemsControllerProvider, (_, _) {});

      final alice = await container.read(peopleControllerProvider.notifier).addPerson('Alice');

      final phpReceipt = Receipt(
        receiptId: 'r-php',
        name: 'Jollibee',
        store: 'Jollibee',
        date: DateTime(2026, 11, 26),
        currency: '₱',
      );
      final usdReceipt = Receipt(
        receiptId: 'r-usd',
        name: 'Apple Store',
        store: 'Apple Store',
        date: DateTime(2026, 11, 27),
        currency: '\$',
      );
      await service.saveReceipt(phpReceipt);
      await service.saveReceipt(usdReceipt);

      await service.saveItem(
        Item(
          itemId: 'i-php',
          receiptId: 'r-php',
          itemName: 'Meal',
          itemPrice: 200.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [alice.personId],
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-usd',
          receiptId: 'r-usd',
          itemName: 'Cable',
          itemPrice: 20.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [alice.personId, Person.selfId],
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-usd-untagged',
          receiptId: 'r-usd',
          itemName: 'Adapter',
          itemPrice: 15.0,
          itemQty: 1,
          splitType: 'equal',
        ),
      );
      container.read(dataRevisionProvider.notifier).bump();

      final dashboard = await container.read(dashboardControllerProvider.future);
      expect(dashboard.grandTotal.isMultiCurrency, isTrue);
      expect(dashboard.grandTotal.amountFor('₱'), 200.0);
      expect(dashboard.grandTotal.amountFor('\$'), 10.0);
      expect(dashboard.grandTotal.format('₱'), '₱200.00 + \$10.00');
      expect(dashboard.myShare.format('₱'), '\$10.00');

      final untagged = await container.read(untaggedItemsControllerProvider.future);
      expect(untagged.totalAmount.format('₱'), '\$15.00');

      final overview = await container.read(peopleControllerProvider.future);
      expect(overview.balanceFor(alice.personId).format('₱'), '₱200.00 + \$10.00');
      final shareText = overview.buildShareSummary(alice, '₱');
      expect(shareText, contains('Total Owed: ₱200.00 + \$10.00'));
      expect(shareText, contains('• Cable (÷2): \$10.00'));
      expect(shareText, contains('• Meal: ₱200.00'));

      // Settling creates one Settlement record per currency atomically
      final settlements = await container
          .read(peopleControllerProvider.notifier)
          .settlePerson(alice.personId);
      expect(settlements.length, 2);
      final settledByCur = {for (final s in settlements) s.currency: s.amount};
      expect(settledByCur, {'₱': 200.0, '\$': 10.0});

      final after = await container.read(dashboardControllerProvider.future);
      expect(after.grandTotal.isEmpty, isTrue);
      expect(after.myShare.amountFor('\$'), 10.0);
    });

    test('ReceiptsController creates manual receipts, summarizes tagging, and UntaggedItemsController groups by receipt', () async {
      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      container.listen(receiptsControllerProvider, (_, _) {});
      container.listen(untaggedItemsControllerProvider, (_, _) {});

      final receiptsCtrl = container.read(receiptsControllerProvider.notifier);
      final older = await receiptsCtrl.createManualReceipt(
        store: 'Bakery',
        date: DateTime(2026, 11, 20),
      );
      final newer = await receiptsCtrl.createManualReceipt(
        store: 'Ramen House',
        date: DateTime(2026, 11, 27),
      );

      final alice = await container.read(peopleControllerProvider.notifier).addPerson('Alice');

      final olderDetailSub = container.listen(
        receiptDetailControllerProvider(older.receiptId),
        (_, _) {},
      );
      final newerDetailSub = container.listen(
        receiptDetailControllerProvider(newer.receiptId),
        (_, _) {},
      );
      addTearDown(() {
        olderDetailSub.close();
        newerDetailSub.close();
      });

      await container
          .read(receiptDetailControllerProvider(older.receiptId).notifier)
          .addItems(name: 'Croissant', price: 120.0, qty: 1);
      await container
          .read(receiptDetailControllerProvider(newer.receiptId).notifier)
          .addItems(name: 'Tonkotsu', price: 350.0, qty: 2);

      // Receipts list is newest-first with accurate totals & untagged counts
      final summaries = await container.read(receiptsControllerProvider.future);
      expect(summaries.length, 2);
      expect(summaries.first.receipt.store, 'Ramen House');
      expect(summaries.first.total, 700.0);
      expect(summaries.first.itemCount, 2);
      expect(summaries.first.untaggedCount, 2);
      expect(summaries.first.isFullyTagged, isFalse);

      // Untagged items grouped newest receipt first
      final untagged = await container.read(untaggedItemsControllerProvider.future);
      expect(untagged.totalCount, 3);
      expect(untagged.totalAmount.amountFor('₱'), 820.0);
      expect(untagged.groups.length, 2);
      expect(untagged.groups.first.receipt?.store, 'Ramen House');
      expect(untagged.groups.first.items.length, 2);

      // Bulk-tag only untagged items on Ramen House & update its date
      final newerDetail = await container.read(
        receiptDetailControllerProvider(newer.receiptId).future,
      );
      await container
          .read(receiptDetailControllerProvider(newer.receiptId).notifier)
          .tagAllUntagged(
            newerDetail!.items,
            assignedPersonIds: [alice.personId],
            splitEqually: true,
          );
      await container
          .read(receiptDetailControllerProvider(newer.receiptId).notifier)
          .updateDate(newerDetail.receipt, DateTime(2026, 11, 28));

      final afterBulk = await container.read(receiptsControllerProvider.future);
      expect(afterBulk.first.isFullyTagged, isTrue);
      expect(afterBulk.first.receipt.date, DateTime(2026, 11, 28));

      final untaggedAfter = await container.read(untaggedItemsControllerProvider.future);
      expect(untaggedAfter.totalCount, 1);
      expect(untaggedAfter.groups.single.receipt?.store, 'Bakery');
    });

    test('PeopleOverview sorts debtors first and builds shareable bill summary', () async {
      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      container.listen(peopleControllerProvider, (_, _) {});

      final peopleCtrl = container.read(peopleControllerProvider.notifier);
      final zoe = await peopleCtrl.addPerson('Zoe');
      final alice = await peopleCtrl.addPerson('Alice');
      final bob = await peopleCtrl.addPerson('Bob');

      final receipt = Receipt(
        receiptId: 'rec-dinner',
        name: 'Jollibee',
        store: 'Jollibee',
        date: DateTime(2026, 11, 25),
      );
      await service.saveReceipt(receipt);

      await service.saveItem(
        Item(
          itemId: 'i1',
          receiptId: receipt.receiptId,
          itemName: 'Chickenjoy',
          itemPrice: 200.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [zoe.personId],
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i2',
          receiptId: receipt.receiptId,
          itemName: 'Shared Fries',
          itemPrice: 100.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [zoe.personId, bob.personId],
        ),
      );
      await peopleCtrl.refresh();

      final overview = await container.read(peopleControllerProvider.future);
      // Zoe (250) > Bob (50) > Alice (0)
      expect(overview.people.map((p) => p.name).toList(), ['Zoe', 'Bob', 'Alice']);
      expect(overview.owingCount, 2);
      expect(overview.settledCount, 1);

      final summaryText = overview.buildShareSummary(zoe, '₱');
      expect(summaryText, contains('Bill Summary for Zoe'));
      expect(summaryText, contains('Total Owed: ₱250.00'));
      expect(summaryText, contains('Jollibee (Nov 25, 2026)'));
      expect(summaryText, contains('• Chickenjoy: ₱200.00'));
      expect(summaryText, contains('• Shared Fries (÷2): ₱50.00'));

      final settledText = overview.buildShareSummary(alice, '₱');
      expect(settledText, contains('all settled'));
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

  group('DataTransferService', () {
    late Database db1;
    late Database db2;
    late SembastService srcService;
    late SembastService dstService;
    var counter = 0;

    setUp(() async {
      counter++;
      db1 = await databaseFactoryMemory.openDatabase('backup_src_$counter.db');
      db2 = await databaseFactoryMemory.openDatabase('backup_dst_$counter.db');
      srcService = await SembastService.createForTesting(db1);
      dstService = await SembastService.createForTesting(db2);
    });

    tearDown(() async {
      await db1.close();
      await db2.close();
    });

    test('exports JSON backup without gemini_api_key and restores atomically preserving device API key', () async {
      await srcService.saveSetting('gemini_api_key', 'SECRET_SRC_KEY');
      await srcService.saveSetting('default_currency', '\$');
      await srcService.saveSetting('theme_mode', 'dark');

      final alice = Person(personId: 'alice', name: 'Alice');
      await srcService.savePerson(alice);

      final receipt = Receipt(
        receiptId: 'r1',
        name: 'Cafe, "Downtown"',
        store: 'Cafe, "Downtown"',
        date: DateTime(2026, 11, 25),
        currency: '₱',
      );
      await srcService.saveReceipt(receipt);

      await srcService.saveItem(
        Item(
          itemId: 'i1',
          receiptId: 'r1',
          itemName: 'Latte',
          itemPrice: 150.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: ['alice', Person.selfId],
        ),
      );
      await srcService.settlePerson('alice', defaultCurrency: '₱');

      final backupJson = await DataTransferService.exportBackupJson(srcService);
      expect(backupJson, isNot(contains('SECRET_SRC_KEY')));

      final summary = DataTransferService.inspectBackupJson(backupJson);
      expect(summary.schemaVersion, DataTransferService.currentSchemaVersion);
      expect(summary.peopleCount, 1);
      expect(summary.receiptsCount, 1);
      expect(summary.itemsCount, 1);
      expect(summary.settlementsCount, 1);

      // Destination device has its own API key and stale data
      await dstService.saveSetting('gemini_api_key', 'DEVICE_OWN_KEY');
      await dstService.savePerson(Person(personId: 'stale', name: 'Stale'));

      final restored = await DataTransferService.restoreFromBackupJson(
        dstService,
        backupJson,
      );
      expect(restored.receiptsCount, 1);
      expect(await dstService.getSetting('gemini_api_key'), 'DEVICE_OWN_KEY');
      expect(await dstService.getSetting('default_currency'), '\$');
      expect(await dstService.getSetting('theme_mode'), 'dark');
      expect((await dstService.getOtherActivePeople()).map((p) => p.name).toList(), ['Alice']);
      expect((await dstService.getAllReceipts()).single.store, 'Cafe, "Downtown"');
      expect((await dstService.getAllItems()).single.settledPersonIds, ['alice']);
      expect((await dstService.getAllSettlements()).length, 1);
    });

    test('restore auto-recreates Me if absent and rejects corrupt or future-schema backups', () async {
      const noSelfBackup = '''
      {
        "schemaVersion": 1,
        "people": [],
        "receipts": [],
        "items": [],
        "settlements": [],
        "settings": {}
      }
      ''';
      await DataTransferService.restoreFromBackupJson(dstService, noSelfBackup);
      final active = await dstService.getActivePeople();
      expect(active.single.personId, Person.selfId);

      expect(
        () => DataTransferService.inspectBackupJson('not json'),
        throwsFormatException,
      );
      expect(
        () => DataTransferService.inspectBackupJson('{"schemaVersion": 99}'),
        throwsFormatException,
      );
    });

    test('buildItemsCsv properly escapes commas/quotes and includes currency & status', () async {
      final alice = Person(personId: 'alice', name: 'Alice');
      await srcService.savePerson(alice);

      await srcService.saveReceipt(
        Receipt(
          receiptId: 'r1',
          name: 'Joe\'s Diner, "Main"',
          store: 'Joe\'s Diner, "Main"',
          date: DateTime(2026, 11, 25),
          currency: '\$',
        ),
      );
      await srcService.saveItem(
        Item(
          itemId: 'i1',
          receiptId: 'r1',
          itemName: 'Burger, Combo',
          itemPrice: 12.5,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: ['alice'],
          components: ['Fries', 'Cola'],
        ),
      );
      await srcService.saveItem(
        Item(
          itemId: 'i2',
          receiptId: 'r1',
          itemName: 'Water',
          itemPrice: 2.0,
          itemQty: 1,
          splitType: 'equal',
        ),
      );

      final csv = await DataTransferService.buildItemsCsv(
        srcService,
        defaultCurrency: '₱',
      );
      final lines = csv.trim().split('\n');
      expect(lines.length, 3);
      expect(
        lines[0].trim(),
        'Date,Store,Currency,Item,Components,Qty,Unit Price,Line Total,Assigned To,Settled By,Status',
      );
      expect(
        lines[1].trim(),
        '2026-11-25,"Joe\'s Diner, ""Main""",\$,"Burger, Combo",Fries · Cola,1,12.50,12.50,Alice,,Unsettled',
      );
      expect(
        lines[2].trim(),
        '2026-11-25,"Joe\'s Diner, ""Main""",\$,Water,,1,2.00,2.00,,,Untagged',
      );
    });
  });

  group('Categories (Iteration 1.2)', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    setUp(() async {
      counter++;
      db = await databaseFactoryMemory.openDatabase('categories_test_$counter.db');
      service = await SembastService.createForTesting(db);
      container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('seeds default categories on init and supports CRUD + archiving', () async {
      final seeded = await container.read(categoriesControllerProvider.future);
      expect(seeded.length, FinanceCategory.builtInDefaults().length);
      expect(seeded.any((c) => c.categoryId == FinanceCategory.foodDiningId), isTrue);
      expect(seeded.last.categoryId, FinanceCategory.otherId);

      final ctrl = container.read(categoriesControllerProvider.notifier);
      final pets = await ctrl.addCategory(
        name: 'Pets',
        iconKey: 'pets',
        colorValue: 0xFF00796B,
      );

      final afterAdd = await container.read(categoriesControllerProvider.future);
      expect(afterAdd.any((c) => c.categoryId == pets.categoryId && c.name == 'Pets'), isTrue);

      await ctrl.archiveCategory(pets);
      final afterArchive = await container.read(categoriesControllerProvider.future);
      expect(afterArchive.any((c) => c.categoryId == pets.categoryId), isFalse);

      // Archived category remains resolvable via categoriesMapProvider for historical items
      final allMap = await container.read(categoriesMapProvider.future);
      expect(allMap[pets.categoryId]?.archived, isTrue);

      // Built-in "Other" cannot be archived
      final other = allMap[FinanceCategory.otherId]!;
      await ctrl.archiveCategory(other);
      final activeAfterOther = await container.read(categoriesControllerProvider.future);
      expect(activeAfterOther.any((c) => c.categoryId == FinanceCategory.otherId), isTrue);
    });

    test('normalizeCategorySlug and AiReceiptParser extract categoryId accurately', () {
      expect(FinanceCategory.normalizeCategorySlug('food_dining'), FinanceCategory.foodDiningId);
      expect(FinanceCategory.normalizeCategorySlug('Supermarket'), FinanceCategory.groceriesId);
      expect(FinanceCategory.normalizeCategorySlug('Coffee Shop'), FinanceCategory.coffeeSnacksId);
      expect(FinanceCategory.normalizeCategorySlug('Unknown Stuff'), FinanceCategory.otherId);
      expect(FinanceCategory.normalizeCategorySlug(''), isNull);

      const sample = '''
      {
        "storeName": "Starbucks",
        "receiptDate": "11/26/2026",
        "currency": "PHP",
        "category": "coffee_snacks",
        "totalDue": 180.00,
        "items": [
          {"itemName": "Caramel Macchiato", "itemPrice": 180.00, "itemQty": 1, "components": []}
        ]
      }
      ''';
      final parsed = AiReceiptParser.parseJsonResponse(sample);
      expect(parsed.categoryId, FinanceCategory.coffeeSnacksId);
    });

    test('ReceiptDetailController sets and clears receipt categoryId', () async {
      final receipt = Receipt(
        receiptId: 'r-cat',
        name: 'Puregold',
        store: 'Puregold',
        date: DateTime(2026, 11, 26),
      );
      await service.saveReceipt(receipt);

      final sub = container.listen(
        receiptDetailControllerProvider('r-cat'),
        (_, _) {},
      );
      addTearDown(sub.close);

      final ctrl = container.read(receiptDetailControllerProvider('r-cat').notifier);
      await ctrl.setCategory(receipt, FinanceCategory.groceriesId);

      var reloaded = await service.getReceiptById('r-cat');
      expect(reloaded?.categoryId, FinanceCategory.groceriesId);

      await ctrl.setCategory(reloaded!, null);
      reloaded = await service.getReceiptById('r-cat');
      expect(reloaded?.categoryId, isNull);
    });
  });

  group('Wallets / Accounts (Iteration 1.3)', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    setUp(() async {
      counter++;
      db = await databaseFactoryMemory.openDatabase('accounts_test_$counter.db');
      service = await SembastService.createForTesting(db);
      container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('seeds default Cash wallet and supports CRUD + archiving', () async {
      final seeded = await container.read(accountsControllerProvider.future);
      expect(seeded.length, 1);
      expect(seeded.single.account.accountId, Account.defaultCashId);
      expect(seeded.single.account.name, 'Cash');
      expect(seeded.single.currentBalance, 0.0);

      final ctrl = container.read(accountsControllerProvider.notifier);
      final gcash = await ctrl.addAccount(
        name: 'GCash',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 2500.0,
        lastFourDigits: '1234',
        matchKeywords: ['GCash', 'G-Xchange'],
      );

      final afterAdd = await container.read(accountsControllerProvider.future);
      expect(afterAdd.length, 2);
      final gcashBal = afterAdd.firstWhere((b) => b.account.accountId == gcash.accountId);
      expect(gcashBal.currentBalance, 2500.0);
      expect(gcashBal.account.subtitle, 'E-Wallet •••• 1234');

      // Archiving hides from active list, keeps in lookup map
      await ctrl.archiveAccount(gcash);
      final afterArchive = await container.read(accountsControllerProvider.future);
      expect(afterArchive.any((b) => b.account.accountId == gcash.accountId), isFalse);
      final allMap = await container.read(accountsMapProvider.future);
      expect(allMap[gcash.accountId]?.archived, isTrue);

      // Built-in default Cash cannot be archived
      await ctrl.archiveAccount(seeded.single.account);
      final stillHasCash = await container.read(accountsControllerProvider.future);
      expect(stillHasCash.single.account.accountId, Account.defaultCashId);
    });

    test('computes live wallet balance across receipts paid and settlements received', () async {
      final ctrl = container.read(accountsControllerProvider.notifier);
      final bdo = await ctrl.addAccount(
        name: 'BDO Debit',
        type: AccountType.bank,
        currency: '₱',
        openingBalance: 1000.0,
      );

      final alice = Person(personId: 'alice', name: 'Alice');
      await service.savePerson(alice);

      final receipt = Receipt(
        receiptId: 'r-wallet',
        name: 'Dinner',
        store: 'Dinner',
        date: DateTime(2026, 11, 26),
        accountId: bdo.accountId,
      );
      await service.saveReceipt(receipt);
      await service.saveItem(
        Item(
          itemId: 'i-w1',
          receiptId: 'r-wallet',
          itemName: 'Shared Meal',
          itemPrice: 400.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: ['alice', Person.selfId],
        ),
      );
      container.read(dataRevisionProvider.notifier).bump();

      // Paid full ₱400 receipt from BDO -> 1000 - 400 = 600
      var balances = await container.read(accountsControllerProvider.future);
      var bdoBal = balances.firstWhere((b) => b.account.accountId == bdo.accountId);
      expect(bdoBal.currentBalance, closeTo(600.0, 0.001));

      // Alice pays back her ₱200 share into BDO -> 600 + 200 = 800
      await service.settlePerson('alice', defaultCurrency: '₱', accountId: bdo.accountId);
      container.read(dataRevisionProvider.notifier).bump();

      balances = await container.read(accountsControllerProvider.future);
      bdoBal = balances.firstWhere((b) => b.account.accountId == bdo.accountId);
      expect(bdoBal.currentBalance, closeTo(800.0, 0.001));

      // ReceiptDetailController can also set and clear accountId
      final sub = container.listen(
        receiptDetailControllerProvider('r-wallet'),
        (_, _) {},
      );
      addTearDown(sub.close);

      final detailCtrl = container.read(receiptDetailControllerProvider('r-wallet').notifier);
      await detailCtrl.setAccount(receipt, Account.defaultCashId);
      expect((await service.getReceiptById('r-wallet'))?.accountId, Account.defaultCashId);
      await detailCtrl.setAccount(receipt, null);
      expect((await service.getReceiptById('r-wallet'))?.accountId, isNull);
    });
  });

  group('Transactions & FinanceController (Iteration 1.4)', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    setUp(() async {
      counter++;
      db = await databaseFactoryMemory.openDatabase('finance_test_$counter.db');
      service = await SembastService.createForTesting(db);
      container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('combines Me receipt shares and manual expenses with zero double-counting', () async {
      final nov = DateTime(2026, 11, 15);
      final oct = DateTime(2026, 10, 10);
      container.read(selectedMonthProvider.notifier).setMonth(nov);

      final alice = Person(personId: 'alice', name: 'Alice');
      await service.savePerson(alice);

      // Receipt in Nov (₱500 total, Me + Alice -> Me's share is ₱250)
      final novReceipt = Receipt(
        receiptId: 'r-nov',
        name: 'Jollibee',
        store: 'Jollibee',
        date: nov,
        categoryId: FinanceCategory.foodDiningId,
        accountId: Account.defaultCashId,
      );
      await service.saveReceipt(novReceipt);
      await service.saveItem(
        Item(
          itemId: 'i-nov-1',
          receiptId: 'r-nov',
          itemName: 'Bucket Meal',
          itemPrice: 500.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: ['alice', Person.selfId],
        ),
      );

      // Receipt in Oct (must NOT appear in Nov summary)
      await service.saveReceipt(
        Receipt(
          receiptId: 'r-oct',
          name: 'Old Store',
          store: 'Old Store',
          date: oct,
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-oct-1',
          receiptId: 'r-oct',
          itemName: 'Old Item',
          itemPrice: 999.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId],
        ),
      );

      final financeCtrl = container.read(financeControllerProvider.notifier);

      // Manual expense in Nov (₱150 coffee)
      await financeCtrl.addTransaction(
        type: TransactionType.expense,
        amount: 150.0,
        currency: '₱',
        title: 'Starbucks',
        categoryId: FinanceCategory.coffeeSnacksId,
        accountId: Account.defaultCashId,
        date: nov,
      );

      // Receipt-linked expense (e.g. from notification linked to r-nov): MUST NOT double-count!
      await financeCtrl.addTransaction(
        type: TransactionType.expense,
        amount: 500.0,
        currency: '₱',
        title: 'Jollibee Card Swipe',
        categoryId: FinanceCategory.foodDiningId,
        accountId: Account.defaultCashId,
        linkedReceiptId: 'r-nov',
        date: nov,
      );

      // Income in Nov (₱2000)
      await financeCtrl.addTransaction(
        type: TransactionType.income,
        amount: 2000.0,
        currency: '₱',
        title: 'Freelance Gig',
        categoryId: FinanceCategory.freelanceId,
        accountId: Account.defaultCashId,
        date: nov,
      );

      final summary = await container.read(financeControllerProvider.future);
      // Spending = 250 (Me's receipt share) + 150 (Starbucks) = 400
      expect(summary.spendingTotals.amountFor('₱'), closeTo(400.0, 0.001));
      expect(summary.incomeTotals.amountFor('₱'), closeTo(2000.0, 0.001));
      expect(summary.netTotals.amountFor('₱'), closeTo(1600.0, 0.001));

      // Category breakdown: Food & Dining (250) first, Coffee & Snacks (150) second
      expect(summary.categoryBreakdown.length, 2);
      expect(summary.categoryBreakdown[0].category.categoryId, FinanceCategory.foodDiningId);
      expect(summary.categoryBreakdown[0].totals.amountFor('₱'), closeTo(250.0, 0.001));
      expect(summary.categoryBreakdown[0].shareFraction, closeTo(250.0 / 400.0, 0.001));
      expect(summary.categoryBreakdown[1].category.categoryId, FinanceCategory.coffeeSnacksId);

      // Feed includes income + Starbucks + Jollibee receipt, but NOT the linked duplicate tx
      expect(summary.feedItems.length, 3);
      expect(summary.feedItems.any((f) => f.title == 'Jollibee Card Swipe'), isFalse);
      expect(summary.feedItems.any((f) => f.kind == FinanceFeedKind.receipt), isTrue);

      // Cash wallet balance: 0 opening - 500 receipt - 150 Starbucks + 2000 income = 1350
      // (linked receipt tx is NOT subtracted twice!)
      final wallets = await container.read(accountsControllerProvider.future);
      final cash = wallets.firstWhere((w) => w.account.accountId == Account.defaultCashId);
      expect(cash.currentBalance, closeTo(1350.0, 0.001));
    });

    test('wallet transfer moves balance between wallets without inflating spending or income', () async {
      final now = DateTime.now();
      container.read(selectedMonthProvider.notifier).setMonth(now);

      final accountsCtrl = container.read(accountsControllerProvider.notifier);
      final gcash = await accountsCtrl.addAccount(
        name: 'GCash',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 100.0,
      );

      // Deposit ₱1000 into Cash, then transfer ₱400 Cash -> GCash
      final financeCtrl = container.read(financeControllerProvider.notifier);
      await financeCtrl.addTransaction(
        type: TransactionType.income,
        amount: 1000.0,
        currency: '₱',
        title: 'Allowance',
        categoryId: FinanceCategory.salaryId,
        accountId: Account.defaultCashId,
        date: now,
      );
      final transferTx = await financeCtrl.addTransaction(
        type: TransactionType.transfer,
        amount: 400.0,
        currency: '₱',
        title: 'Cash-in GCash',
        accountId: Account.defaultCashId,
        toAccountId: gcash.accountId,
        date: now,
      );

      final wallets = await container.read(accountsControllerProvider.future);
      final cashBal = wallets.firstWhere((w) => w.account.accountId == Account.defaultCashId);
      final gcashBal = wallets.firstWhere((w) => w.account.accountId == gcash.accountId);
      expect(cashBal.currentBalance, closeTo(600.0, 0.001));
      expect(gcashBal.currentBalance, closeTo(500.0, 0.001));

      final summary = await container.read(financeControllerProvider.future);
      expect(summary.spendingTotals.isEmpty, isTrue);
      expect(summary.incomeTotals.amountFor('₱'), closeTo(1000.0, 0.001));
      expect(summary.feedItems.any((f) => f.kind == FinanceFeedKind.transfer), isTrue);

      // Delete transfer restores balances
      await financeCtrl.deleteTransaction(transferTx.txId);
      final walletsAfterDelete = await container.read(accountsControllerProvider.future);
      expect(
        walletsAfterDelete.firstWhere((w) => w.account.accountId == gcash.accountId).currentBalance,
        closeTo(100.0, 0.001),
      );
    });

    test('DashboardController.thisMonthSpending matches current month manual + receipt spending', () async {
      final now = DateTime.now();
      await service.saveReceipt(
        Receipt(
          receiptId: 'r-now',
          name: 'Lunch',
          store: 'Lunch',
          date: now,
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-now',
          receiptId: 'r-now',
          itemName: 'Ramen',
          itemPrice: 320.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId],
        ),
      );
      await container.read(financeControllerProvider.notifier).addTransaction(
            type: TransactionType.expense,
            amount: 80.0,
            currency: '₱',
            title: 'Jeepney',
            categoryId: FinanceCategory.transportId,
            date: now,
          );

      final dash = await container.read(dashboardControllerProvider.future);
      expect(dash.thisMonthSpending.amountFor('₱'), closeTo(400.0, 0.001));
    });
  });
}
