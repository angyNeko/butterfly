// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly/core/database/database_provider.dart';
import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/core/services/data_transfer_service.dart';
import 'package:butterfly/core/services/home_widget_service.dart';
import 'package:butterfly/core/services/ota_update_service.dart';
import 'package:butterfly/core/services/share_intent_service.dart';
import 'package:butterfly/core/theme/app_theme.dart';
import 'package:butterfly/core/theme/theme_controller.dart';
import 'package:butterfly/core/views/main_view.dart';
import 'package:butterfly/core/utils/currency_totals.dart';
import 'package:butterfly/core/utils/money_format.dart';
import 'package:butterfly/features/accounts/controllers/accounts_controller.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/accounts/views/manage_accounts_view.dart';
import 'package:butterfly/features/accounts/views/widgets/account_ledger_sheet.dart';
import 'package:butterfly/features/accounts/views/widgets/add_edit_account_dialog.dart';
import 'package:butterfly/features/budgets/controllers/budgets_controller.dart';
import 'package:butterfly/features/budgets/models/budget_model.dart';
import 'package:butterfly/features/budgets/views/widgets/add_edit_budget_sheet.dart';
import 'package:butterfly/features/budgets/views/widgets/budgets_section_card.dart';
import 'package:butterfly/features/categories/controllers/categories_controller.dart';
import 'package:butterfly/features/categories/models/category_model.dart';
import 'package:butterfly/features/dashboard/controllers/dashboard_controller.dart';
import 'package:butterfly/features/dashboard/models/dashboard_summary.dart';
import 'package:butterfly/features/dashboard/views/dashboard_view.dart';
import 'package:butterfly/features/finance/controllers/finance_controller.dart';
import 'package:butterfly/features/finance/models/finance_summary.dart';
import 'package:butterfly/features/finance/models/monthly_dues.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/finance/views/activity_view.dart';
import 'package:butterfly/features/finance/views/dues_view.dart';
import 'package:butterfly/features/finance/views/finance_view.dart';
import 'package:butterfly/features/finance/views/widgets/activity_feed_tile.dart';
import 'package:butterfly/features/finance/views/widgets/add_edit_transaction_sheet.dart';
import 'package:butterfly/features/finance/views/widgets/spending_charts.dart';
import 'package:butterfly/features/installments/controllers/installments_controller.dart';
import 'package:butterfly/features/installments/models/installment_plan_model.dart';
import 'package:butterfly/features/installments/services/ai_installment_parser.dart';
import 'package:butterfly/features/installments/services/installment_matcher.dart';
import 'package:butterfly/features/installments/views/widgets/add_edit_installment_dialog.dart';
import 'package:butterfly/features/notifications/controllers/notification_inbox_controller.dart';
import 'package:butterfly/features/notifications/controllers/notification_settings_controller.dart';
import 'package:butterfly/features/notifications/models/captured_notification.dart';
import 'package:butterfly/features/notifications/models/merchant_rule_model.dart';
import 'package:butterfly/features/notifications/services/account_matcher.dart';
import 'package:butterfly/features/notifications/services/merchant_resolver.dart';
import 'package:butterfly/features/notifications/services/notification_parser.dart';
import 'package:butterfly/features/notifications/services/notification_platform_service.dart';
import 'package:butterfly/features/notifications/views/notification_inbox_view.dart';
import 'package:butterfly/features/people/controllers/people_controller.dart';
import 'package:butterfly/features/people/models/person_model.dart';
import 'package:butterfly/features/people/views/people_view.dart';
import 'package:butterfly/features/people/views/widgets/settle_balance_dialog.dart';
import 'package:butterfly/features/receipts/controllers/receipt_detail_controller.dart';
import 'package:butterfly/features/receipts/controllers/receipts_controller.dart';
import 'package:butterfly/features/receipts/controllers/untagged_items_controller.dart';
import 'package:butterfly/features/receipts/models/item_model.dart';
import 'package:butterfly/features/receipts/models/receipt_detail_state.dart';
import 'package:butterfly/features/receipts/models/receipt_model.dart';
import 'package:butterfly/features/receipts/models/receipt_summary.dart';
import 'package:butterfly/features/receipts/services/ai_receipt_parser.dart';
import 'package:butterfly/features/receipts/services/receipt_dedupe.dart';
import 'package:butterfly/features/receipts/views/receipt_detail_view.dart';
import 'package:butterfly/features/receipts/views/receipts_view.dart';
import 'package:butterfly/features/recurring/controllers/recurring_controller.dart';
import 'package:butterfly/features/recurring/models/recurring_rule_model.dart';
import 'package:butterfly/features/recurring/views/widgets/add_edit_recurring_sheet.dart';
import 'package:butterfly/features/recurring/views/widgets/recurring_section_card.dart';
import 'package:butterfly/features/settings/views/settings_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sembast/sembast_memory.dart';

class MockLicenseAssetBundle extends CachingAssetBundle {
  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (key == 'LICENSE') {
      return 'GNU AFFERO GENERAL PUBLIC LICENSE\r\nVersion 3, 19 November 2007\r\n\r\nCopyright (C) 2007 Free Software Foundation, Inc.';
    }
    throw FlutterError('Unknown asset: $key');
  }

  @override
  Future<ByteData> load(String key) async {
    final str = await loadString(key);
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(str)));
  }
}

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

      final multi = CurrencyTotals.fromMap({
        '\$': 25.0,
        '₱': 1425.6,
        '€': 0.001,
      });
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

    test(
      'creates built-in Me person and protects it from delete/archive',
      () async {
        final active = await service.getActivePeople();
        expect(active.length, 1);
        expect(active.first.personId, Person.selfId);
        expect(active.first.isSelf, isTrue);

        await service.deletePerson(Person.selfId);
        await service.archivePerson(active.first);

        final stillThere = await service.getActivePeople();
        expect(stillThere.length, 1);
        expect(await service.getOtherActivePeople(), isEmpty);
      },
    );

    test(
      'balances, collectionPoolTotal, and settlePerson keep Me share intact',
      () async {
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
      },
    );

    test(
      'deletePerson removes personId from assigned and settled item lists',
      () async {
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
        expect(
          (await service.getAllPeople()).any((p) => p.personId == 'alice'),
          isFalse,
        );
      },
    );

    test(
      'deleteReceipt atomically removes the receipt and only its items',
      () async {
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
      },
    );

    test('ThemeController persists and reloads ThemeMode', () async {
      final container1 = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container1.dispose);

      expect(container1.read(themeControllerProvider), ThemeMode.system);
      await container1
          .read(themeControllerProvider.notifier)
          .setTheme(ThemeMode.dark);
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

      final alice = await container
          .read(peopleControllerProvider.notifier)
          .addPerson('Alice');
      final detailSub = container.listen(
        receiptDetailControllerProvider('rec-1'),
        (_, _) {},
      );
      addTearDown(detailSub.close);

      await container
          .read(receiptDetailControllerProvider('rec-1').notifier)
          .addItems(name: 'Coffee', price: 200.0, qty: 1);

      var detail = await container.read(
        receiptDetailControllerProvider('rec-1').future,
      );
      expect(detail!.items.length, 1);
      expect(detail.untaggedCount, 1);

      await container
          .read(itemTaggingControllerProvider)
          .saveTags(
            detail.items.first,
            assignedPersonIds: [Person.selfId, alice.personId],
            splitEqually: true,
          );

      final dashboard = await container.read(
        dashboardControllerProvider.future,
      );
      expect(dashboard.untaggedCount, 0);
      expect(dashboard.grandTotal.amountFor('₱'), 100.0);
      expect(dashboard.myShare.amountFor('₱'), 100.0);
      expect(dashboard.unpaidItemCountFor(alice.personId), 1);

      await container
          .read(peopleControllerProvider.notifier)
          .settlePerson(alice.personId);
      final afterSettle = await container.read(
        dashboardControllerProvider.future,
      );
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

      final alice = await container
          .read(peopleControllerProvider.notifier)
          .addPerson('Alice');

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

      final dashboard = await container.read(
        dashboardControllerProvider.future,
      );
      expect(dashboard.grandTotal.isMultiCurrency, isTrue);
      expect(dashboard.grandTotal.amountFor('₱'), 200.0);
      expect(dashboard.grandTotal.amountFor('\$'), 10.0);
      expect(dashboard.grandTotal.format('₱'), '₱200.00 + \$10.00');
      expect(dashboard.myShare.format('₱'), '\$10.00');

      final untagged = await container.read(
        untaggedItemsControllerProvider.future,
      );
      expect(untagged.totalAmount.format('₱'), '\$15.00');

      final overview = await container.read(peopleControllerProvider.future);
      expect(
        overview.balanceFor(alice.personId).format('₱'),
        '₱200.00 + \$10.00',
      );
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

      final alice = await container
          .read(peopleControllerProvider.notifier)
          .addPerson('Alice');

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
      final untagged = await container.read(
        untaggedItemsControllerProvider.future,
      );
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

      final untaggedAfter = await container.read(
        untaggedItemsControllerProvider.future,
      );
      expect(untaggedAfter.totalCount, 1);
      expect(untaggedAfter.groups.single.receipt?.store, 'Bakery');
    });

    test(
      'PeopleOverview sorts debtors first and builds shareable bill summary',
      () async {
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
        expect(overview.people.map((p) => p.name).toList(), [
          'Zoe',
          'Bob',
          'Alice',
        ]);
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
      },
    );
  });

  group('AiReceiptParser', () {
    test('parseReceiptDate parses MM/DD/YYYY and YYYY-MM-DD and rejects invalid dates', () {
      expect(
        AiReceiptParser.parseReceiptDate('11/27/2026'),
        DateTime(2026, 11, 27),
      );
      expect(
        AiReceiptParser.parseReceiptDate('2026-11-27'),
        DateTime(2026, 11, 27),
      );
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

    test(
      'parseLatestRelease prefers release APK and ignores non-APK assets',
      () {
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
        expect(
          release.apkUrl,
          'https://example.com/red-cracker-v1.1.0-release.apk',
        );
        expect(release.apkSizeBytes, 21000000);
        expect(release.releaseNotes, 'Added OTA updates');
      },
    );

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
      expect(
        (await dstService.getOtherActivePeople()).map((p) => p.name).toList(),
        ['Alice'],
      );
      expect(
        (await dstService.getAllReceipts()).single.store,
        'Cafe, "Downtown"',
      );
      expect((await dstService.getAllItems()).single.settledPersonIds, [
        'alice',
      ]);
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
        'Date,Store,Currency,Item,Components,Qty,Unit Price,Line Total,Assigned To,Settled By,Status,Date Settled',
      );
      expect(
        lines[1].trim(),
        '2026-11-25,"Joe\'s Diner, ""Main""",\$,"Burger, Combo",Fries · Cola,1,12.50,12.50,Alice,,Unsettled,',
      );
      expect(
        lines[2].trim(),
        '2026-11-25,"Joe\'s Diner, ""Main""",\$,Water,,1,2.00,2.00,,,Untagged,',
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
      db = await databaseFactoryMemory.openDatabase(
        'categories_test_$counter.db',
      );
      service = await SembastService.createForTesting(db);
      container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test(
      'seeds default categories on init and supports CRUD + archiving',
      () async {
        final seeded = await container.read(
          categoriesControllerProvider.future,
        );
        expect(seeded.length, FinanceCategory.builtInDefaults().length);
        expect(
          seeded.any((c) => c.categoryId == FinanceCategory.foodDiningId),
          isTrue,
        );
        expect(seeded.last.categoryId, FinanceCategory.otherId);

        final ctrl = container.read(categoriesControllerProvider.notifier);
        final pets = await ctrl.addCategory(
          name: 'Pets',
          iconKey: 'pets',
          colorValue: 0xFF00796B,
        );

        final afterAdd = await container.read(
          categoriesControllerProvider.future,
        );
        expect(
          afterAdd.any(
            (c) => c.categoryId == pets.categoryId && c.name == 'Pets',
          ),
          isTrue,
        );

        await ctrl.archiveCategory(pets);
        final afterArchive = await container.read(
          categoriesControllerProvider.future,
        );
        expect(
          afterArchive.any((c) => c.categoryId == pets.categoryId),
          isFalse,
        );

        // Archived category remains resolvable via categoriesMapProvider for historical items
        final allMap = await container.read(categoriesMapProvider.future);
        expect(allMap[pets.categoryId]?.archived, isTrue);

        // Built-in "Other" cannot be archived
        final other = allMap[FinanceCategory.otherId]!;
        await ctrl.archiveCategory(other);
        final activeAfterOther = await container.read(
          categoriesControllerProvider.future,
        );
        expect(
          activeAfterOther.any((c) => c.categoryId == FinanceCategory.otherId),
          isTrue,
        );
      },
    );

    test(
      'normalizeCategorySlug and AiReceiptParser extract categoryId accurately',
      () {
        expect(
          FinanceCategory.normalizeCategorySlug('food_dining'),
          FinanceCategory.foodDiningId,
        );
        expect(
          FinanceCategory.normalizeCategorySlug('Supermarket'),
          FinanceCategory.groceriesId,
        );
        expect(
          FinanceCategory.normalizeCategorySlug('Coffee Shop'),
          FinanceCategory.coffeeSnacksId,
        );
        expect(
          FinanceCategory.normalizeCategorySlug('Unknown Stuff'),
          FinanceCategory.otherId,
        );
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
      },
    );

    test(
      'ReceiptDetailController sets and clears receipt categoryId',
      () async {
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

        final ctrl = container.read(
          receiptDetailControllerProvider('r-cat').notifier,
        );
        await ctrl.setCategory(receipt, FinanceCategory.groceriesId);

        var reloaded = await service.getReceiptById('r-cat');
        expect(reloaded?.categoryId, FinanceCategory.groceriesId);

        await ctrl.setCategory(reloaded!, null);
        reloaded = await service.getReceiptById('r-cat');
        expect(reloaded?.categoryId, isNull);
      },
    );
  });

  group('Wallets / Accounts (Iteration 1.3)', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    setUp(() async {
      counter++;
      db = await databaseFactoryMemory.openDatabase(
        'accounts_test_$counter.db',
      );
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
      final gcashBal = afterAdd.firstWhere(
        (b) => b.account.accountId == gcash.accountId,
      );
      expect(gcashBal.currentBalance, 2500.0);
      expect(gcashBal.account.subtitle, 'E-Wallet •••• 1234');

      // Archiving hides from active list, keeps in lookup map
      await ctrl.archiveAccount(gcash);
      final afterArchive = await container.read(
        accountsControllerProvider.future,
      );
      expect(
        afterArchive.any((b) => b.account.accountId == gcash.accountId),
        isFalse,
      );
      final allMap = await container.read(accountsMapProvider.future);
      expect(allMap[gcash.accountId]?.archived, isTrue);

      // Built-in default Cash cannot be archived
      await ctrl.archiveAccount(seeded.single.account);
      final stillHasCash = await container.read(
        accountsControllerProvider.future,
      );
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
      var bdoBal = balances.firstWhere(
        (b) => b.account.accountId == bdo.accountId,
      );
      expect(bdoBal.currentBalance, closeTo(600.0, 0.001));

      // Alice pays back her ₱200 share into BDO -> 600 + 200 = 800
      await service.settlePerson(
        'alice',
        defaultCurrency: '₱',
        accountId: bdo.accountId,
      );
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

      final detailCtrl = container.read(
        receiptDetailControllerProvider('r-wallet').notifier,
      );
      await detailCtrl.setAccount(receipt, Account.defaultCashId);
      expect(
        (await service.getReceiptById('r-wallet'))?.accountId,
        Account.defaultCashId,
      );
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
      expect(
        summary.categoryBreakdown[0].category.categoryId,
        FinanceCategory.foodDiningId,
      );
      expect(
        summary.categoryBreakdown[0].totals.amountFor('₱'),
        closeTo(250.0, 0.001),
      );
      expect(
        summary.categoryBreakdown[0].shareFraction,
        closeTo(250.0 / 400.0, 0.001),
      );
      expect(
        summary.categoryBreakdown[1].category.categoryId,
        FinanceCategory.coffeeSnacksId,
      );

      // Feed includes income + Starbucks + Jollibee receipt, but NOT the linked duplicate tx
      expect(summary.feedItems.length, 3);
      expect(
        summary.feedItems.any((f) => f.title == 'Jollibee Card Swipe'),
        isFalse,
      );
      expect(
        summary.feedItems.any((f) => f.kind == FinanceFeedKind.receipt),
        isTrue,
      );

      // Cash wallet balance: 0 opening - 500 receipt - 150 Starbucks + 2000 income = 1350
      // (linked receipt tx is NOT subtracted twice!)
      final wallets = await container.read(accountsControllerProvider.future);
      final cash = wallets.firstWhere(
        (w) => w.account.accountId == Account.defaultCashId,
      );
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
      final cashBal = wallets.firstWhere(
        (w) => w.account.accountId == Account.defaultCashId,
      );
      final gcashBal = wallets.firstWhere(
        (w) => w.account.accountId == gcash.accountId,
      );
      expect(cashBal.currentBalance, closeTo(600.0, 0.001));
      expect(gcashBal.currentBalance, closeTo(500.0, 0.001));

      final summary = await container.read(financeControllerProvider.future);
      expect(summary.spendingTotals.isEmpty, isTrue);
      expect(summary.incomeTotals.amountFor('₱'), closeTo(1000.0, 0.001));
      expect(
        summary.feedItems.any((f) => f.kind == FinanceFeedKind.transfer),
        isTrue,
      );

      // Delete transfer restores balances
      await financeCtrl.deleteTransaction(transferTx.txId);
      final walletsAfterDelete = await container.read(
        accountsControllerProvider.future,
      );
      expect(
        walletsAfterDelete
            .firstWhere((w) => w.account.accountId == gcash.accountId)
            .currentBalance,
        closeTo(100.0, 0.001),
      );
    });

    test('DashboardController.thisMonthSpending matches current month manual + receipt spending', () async {
      final now = DateTime.now();
      await service.saveReceipt(
        Receipt(receiptId: 'r-now', name: 'Lunch', store: 'Lunch', date: now),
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
      await container
          .read(financeControllerProvider.notifier)
          .addTransaction(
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

  group('Phase 2.1 — Two-Way Split Ledger & Who Paid', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    setUp(() async {
      counter++;
      db = await databaseFactoryMemory.openDatabase('phase21_test_$counter.db');
      service = await SembastService.createForTesting(db);
      container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('computes two-way balances, keeps Me spending intact, and ignores wallet when other person paid', () async {
      final now = DateTime.now();
      final alice = Person(personId: 'alice', name: 'Alice');
      final bob = Person(personId: 'bob', name: 'Bob');
      await service.savePerson(alice);
      await service.savePerson(bob);

      final accountsCtrl = container.read(accountsControllerProvider.notifier);
      final gcash = await accountsCtrl.addAccount(
        name: 'GCash',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 1000.0,
      );

      // Receipt 1: Alice paid ₱400 dinner split Me + Alice -> You owe Alice ₱200
      final rAlice = Receipt(
        receiptId: 'r-alice',
        name: 'Dinner',
        store: 'Dinner',
        date: now,
        paidByPersonId: alice.personId,
        accountId: gcash.accountId, // Should NOT deduct from your wallet!
      );
      await service.saveReceipt(rAlice);
      await service.saveItem(
        Item(
          itemId: 'i-a1',
          receiptId: 'r-alice',
          itemName: 'Steak',
          itemPrice: 400.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, alice.personId],
        ),
      );

      // Receipt 2: You paid ₱300 coffee from GCash split Me + Bob -> Bob owes you ₱150
      final rSelf = Receipt(
        receiptId: 'r-self',
        name: 'Cafe',
        store: 'Cafe',
        date: now,
        paidByPersonId: Person.selfId,
        accountId: gcash.accountId,
      );
      await service.saveReceipt(rSelf);
      await service.saveItem(
        Item(
          itemId: 'i-s1',
          receiptId: 'r-self',
          itemName: 'Latte Pair',
          itemPrice: 300.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, bob.personId],
        ),
      );
      container.read(dataRevisionProvider.notifier).bump();

      final people = await container.read(peopleControllerProvider.future);
      expect(
        people.balanceFor(alice.personId).amountFor('₱'),
        closeTo(-200.0, 0.001),
      );
      expect(people.balanceFor(alice.personId).isNetYouOwe, isTrue);
      expect(
        people.balanceFor(bob.personId).amountFor('₱'),
        closeTo(150.0, 0.001),
      );
      expect(people.grandTotal.amountFor('₱'), closeTo(150.0, 0.001));
      expect(people.youOweTotal.amountFor('₱'), closeTo(200.0, 0.001));
      expect(people.owingCount, 1);
      expect(people.youOweCount, 1);
      expect(people.unpaidItemsFor(alice.personId).length, 1);

      // Share summary for Alice reflects "You Owe"
      final aliceSummary = people.buildShareSummary(alice, '₱');
      expect(aliceSummary, contains('You Owe Alice: ₱200.00'));
      expect(aliceSummary, contains('[Paid by Alice]'));

      // Dashboard exposes grandTotal, youOweTotal, and Me's full spending (200 + 150 = 350)
      final dash = await container.read(dashboardControllerProvider.future);
      expect(dash.grandTotal.amountFor('₱'), closeTo(150.0, 0.001));
      expect(dash.youOweTotal.amountFor('₱'), closeTo(200.0, 0.001));
      expect(dash.myShare.amountFor('₱'), closeTo(350.0, 0.001));
      expect(dash.thisMonthSpending.amountFor('₱'), closeTo(350.0, 0.001));

      // GCash only deducted ₱300 (your receipt), NOT Alice's ₱400 -> 1000 - 300 = 700
      var wallets = await container.read(accountsControllerProvider.future);
      expect(
        wallets
            .firstWhere((w) => w.account.accountId == gcash.accountId)
            .currentBalance,
        closeTo(700.0, 0.001),
      );

      // Settle with Alice from GCash: you pay Alice ₱200 -> GCash becomes 700 - 200 = 500
      final settlements = await container
          .read(peopleControllerProvider.notifier)
          .settlePerson(alice.personId, accountId: gcash.accountId);
      expect(settlements.single.amount, closeTo(-200.0, 0.001));
      expect(settlements.single.isYouPaidThem, isTrue);
      expect(settlements.single.selfSettledItemIds, ['i-a1']);

      wallets = await container.read(accountsControllerProvider.future);
      expect(
        wallets
            .firstWhere((w) => w.account.accountId == gcash.accountId)
            .currentBalance,
        closeTo(500.0, 0.001),
      );

      // Alice is now settled, while Me's personal spending remains ₱350!
      final afterPeople = await container.read(peopleControllerProvider.future);
      expect(afterPeople.balanceFor(alice.personId).hasNonZeroBalance, isFalse);
      final afterDash = await container.read(
        dashboardControllerProvider.future,
      );
      expect(afterDash.myShare.amountFor('₱'), closeTo(350.0, 0.001));
      expect(afterDash.thisMonthSpending.amountFor('₱'), closeTo(350.0, 0.001));
    });

    test('nets mutual debts with same person and ReceiptDetailController.setPaidBy clears wallet when not self', () async {
      final alice = Person(personId: 'alice', name: 'Alice');
      await service.savePerson(alice);

      final r1 = Receipt(
        receiptId: 'r1',
        name: 'Lunch',
        store: 'Lunch',
        date: DateTime(2026, 11, 20),
        paidByPersonId: Person.selfId,
        accountId: Account.defaultCashId,
      );
      await service.saveReceipt(r1);
      await service.saveItem(
        Item(
          itemId: 'i1',
          receiptId: 'r1',
          itemName: 'Meal',
          itemPrice: 600.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, alice.personId], // Alice owes +300
        ),
      );

      final r2 = Receipt(
        receiptId: 'r2',
        name: 'Grab',
        store: 'Grab',
        date: DateTime(2026, 11, 21),
        paidByPersonId: alice.personId,
      );
      await service.saveReceipt(r2);
      await service.saveItem(
        Item(
          itemId: 'i2',
          receiptId: 'r2',
          itemName: 'Ride',
          itemPrice: 200.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, alice.personId], // You owe -100
        ),
      );
      container.read(dataRevisionProvider.notifier).bump();

      // Net with Alice: +300 - 100 = +200 (Alice owes you ₱200)
      final people = await container.read(peopleControllerProvider.future);
      expect(
        people.balanceFor(alice.personId).amountFor('₱'),
        closeTo(200.0, 0.001),
      );
      expect(people.unpaidItemsFor(alice.personId).length, 2);

      // Switching r1 payer to Alice clears its accountId
      final sub = container.listen(
        receiptDetailControllerProvider('r1'),
        (_, _) {},
      );
      addTearDown(sub.close);
      await container
          .read(receiptDetailControllerProvider('r1').notifier)
          .setPaidBy(r1, alice.personId);
      final updatedR1 = await service.getReceiptById('r1');
      expect(updatedR1?.paidByPersonId, alice.personId);
      expect(updatedR1?.accountId, isNull);
    });
  });

  group('Phase 2.2 — Partial Settlements, Wallet Selection & Undo', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    setUp(() async {
      counter++;
      db = await databaseFactoryMemory.openDatabase('phase22_test_$counter.db');
      service = await SembastService.createForTesting(db);
      container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test(
      'settles a subset of items into chosen wallet and undoes cleanly',
      () async {
        final alice = Person(personId: 'alice', name: 'Alice');
        await service.savePerson(alice);

        final maya = await container
            .read(accountsControllerProvider.notifier)
            .addAccount(
              name: 'Maya',
              type: AccountType.ewallet,
              currency: '₱',
              openingBalance: 500.0,
            );

        // Receipt 1 (you paid): Alice owes ₱120 on i1, ₱80 on i2
        await service.saveReceipt(
          Receipt(
            receiptId: 'r1',
            name: 'Cafe',
            store: 'Cafe',
            date: DateTime(2026, 11, 20),
          ),
        );
        await service.saveItem(
          Item(
            itemId: 'i1',
            receiptId: 'r1',
            itemName: 'Latte',
            itemPrice: 120.0,
            itemQty: 1,
            splitType: 'equal',
            assignedPersonIds: [alice.personId],
          ),
        );
        await service.saveItem(
          Item(
            itemId: 'i2',
            receiptId: 'r1',
            itemName: 'Cake',
            itemPrice: 80.0,
            itemQty: 1,
            splitType: 'equal',
            assignedPersonIds: [alice.personId],
          ),
        );

        // Receipt 2 (Alice paid): You owe Alice ₱50 on i3
        await service.saveReceipt(
          Receipt(
            receiptId: 'r2',
            name: 'Snacks',
            store: 'Snacks',
            date: DateTime(2026, 11, 21),
            paidByPersonId: alice.personId,
          ),
        );
        await service.saveItem(
          Item(
            itemId: 'i3',
            receiptId: 'r2',
            itemName: 'Chips',
            itemPrice: 100.0,
            itemQty: 1,
            splitType: 'equal',
            assignedPersonIds: [Person.selfId, alice.personId],
          ),
        );
        container.read(dataRevisionProvider.notifier).bump();

        // Partial settle: only i1 (+120) and i3 (-50) -> net +70 into Maya
        final peopleCtrl = container.read(peopleControllerProvider.notifier);
        final settlements = await peopleCtrl.settlePerson(
          alice.personId,
          accountId: maya.accountId,
          onlyItemIds: {'i1', 'i3'},
        );

        expect(settlements.length, 1);
        final s = settlements.single;
        expect(s.amount, closeTo(70.0, 0.001));
        expect(s.accountId, maya.accountId);
        expect(s.itemIds.toSet(), {'i1', 'i3'});
        expect(s.selfSettledItemIds, ['i3']);

        // Remaining balance with Alice is just i2 (+80)
        var people = await container.read(peopleControllerProvider.future);
        expect(
          people.balanceFor(alice.personId).amountFor('₱'),
          closeTo(80.0, 0.001),
        );
        expect(
          people.unpaidItemsFor(alice.personId).map((i) => i.itemId).toList(),
          ['i2'],
        );

        // Maya balance increased by +70 -> 570
        var wallets = await container.read(accountsControllerProvider.future);
        expect(
          wallets
              .firstWhere((w) => w.account.accountId == maya.accountId)
              .currentBalance,
          closeTo(570.0, 0.001),
        );

        // Undo settlement -> restores i1 & i3, reverses Maya back to 500, removes history record
        await peopleCtrl.undoSettlement(s);

        people = await container.read(peopleControllerProvider.future);
        // Net back to +120 + 80 - 50 = +150
        expect(
          people.balanceFor(alice.personId).amountFor('₱'),
          closeTo(150.0, 0.001),
        );
        expect(people.unpaidItemsFor(alice.personId).length, 3);

        wallets = await container.read(accountsControllerProvider.future);
        expect(
          wallets
              .firstWhere((w) => w.account.accountId == maya.accountId)
              .currentBalance,
          closeTo(500.0, 0.001),
        );
        expect(await service.getSettlementsForPerson(alice.personId), isEmpty);
      },
    );
  });

  group('Phase 2.3 — Per-Receipt Split Summary', () {
    test('computes per-person splits, untagged total, settled flag, and shareable text', () {
      final me = Person(personId: Person.selfId, name: 'Me', isSelf: true);
      final alice = Person(personId: 'alice', name: 'Alice');
      final bob = Person(personId: 'bob', name: 'Bob');

      final receipt = Receipt(
        receiptId: 'r-split',
        name: 'Samgyup',
        store: 'Samgyup',
        date: DateTime(2026, 11, 28),
        paidByPersonId: alice.personId,
      );

      final items = [
        Item(
          itemId: 'i1',
          receiptId: 'r-split',
          itemName: 'Grill Set',
          itemPrice: 600.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, alice.personId, bob.personId],
          settledPersonIds: [Person.selfId], // Me already settled
        ),
        Item(
          itemId: 'i2',
          receiptId: 'r-split',
          itemName: 'Extra Cheese',
          itemPrice: 100.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [bob.personId],
        ),
        Item(
          itemId: 'i3',
          receiptId: 'r-split',
          itemName: 'Drinks',
          itemPrice: 150.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: const [],
        ),
      ];

      final state = ReceiptDetailState(
        receipt: receipt,
        items: items,
        activePeople: [me, alice, bob],
        peopleMap: {me.personId: me, alice.personId: alice, bob.personId: bob},
      );

      expect(state.total, closeTo(850.0, 0.001));
      expect(state.untaggedCount, 1);
      expect(state.untaggedTotal, closeTo(150.0, 0.001));

      final splits = state.personSplits;
      expect(splits.length, 3);
      // Payer (Alice) is sorted first
      expect(splits[0].personId, alice.personId);
      expect(splits[0].isPayer, isTrue);
      expect(splits[0].totalShare, closeTo(200.0, 0.001));

      // Next highest share is Bob (200 + 100 = 300)
      expect(splits[1].personId, bob.personId);
      expect(splits[1].totalShare, closeTo(300.0, 0.001));
      expect(splits[1].itemCount, 2);
      expect(splits[1].allSettled, isFalse);

      // Me (200, all settled)
      expect(splits[2].personId, Person.selfId);
      expect(splits[2].totalShare, closeTo(200.0, 0.001));
      expect(splits[2].allSettled, isTrue);

      final text = state.buildReceiptSplitText('₱');
      expect(text, contains('Samgyup'));
      expect(text, contains('Paid by: Alice'));
      expect(text, contains('Total: ₱850.00'));
      expect(text, contains('• Alice (Paid): ₱200.00 (1 item)'));
      expect(text, contains('• Bob: ₱300.00 (2 items)'));
      expect(text, contains('• Me (Settled): ₱200.00 (1 item)'));
      expect(text, contains('• Untagged: ₱150.00 (1 item)'));
    });

    testWidgets(
      'ReceiptsView exposes Add Receipt, Camera, and Manual Receipt actions',
      (tester) async {
        late SembastService service;
        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'receipts_view_scan_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: const MaterialApp(home: ReceiptsView()),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        // Empty state quick actions
        expect(find.text('Add Receipt'), findsOneWidget);
        expect(find.text('Camera'), findsOneWidget);
        expect(find.text('Manual'), findsOneWidget);

        // Tapping Add Receipt without an API key prompts to configure Settings
        await tester.tap(find.text('Add Receipt'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Please set your Gemini API key in Settings first'),
          findsOneWidget,
        );

        // Opening the Receipts SpeedDial exposes all three receipt creation options
        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();
        expect(find.text('Take Photo'), findsOneWidget);
        expect(find.text('Manual Receipt'), findsOneWidget);
        expect(find.text('Add Receipt'), findsNWidgets(2));
      },
    );

    test('ShareIntentService consumes pending shared images and dispatches warm-start shares', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      String? pending = '/cache/shared_receipt_cold.jpg';
      messenger.setMockMethodCallHandler(ShareIntentService.channel, (
        call,
      ) async {
        if (call.method == 'consumePendingSharedImage') {
          final current = pending;
          pending = null;
          return current;
        }
        return null;
      });
      addTearDown(() {
        ShareIntentService.clearOnSharedImage();
        messenger.setMockMethodCallHandler(ShareIntentService.channel, null);
      });

      // Cold-start consume returns path once, then null
      expect(
        await ShareIntentService.consumePendingSharedImage(),
        '/cache/shared_receipt_cold.jpg',
      );
      expect(await ShareIntentService.consumePendingSharedImage(), isNull);

      // Warm-start callback receives paths pushed from native onNewIntent
      final received = <String>[];
      ShareIntentService.setOnSharedImage(received.add);

      const codec = StandardMethodCodec();
      final message = codec.encodeMethodCall(
        const MethodCall('onSharedImage', '/cache/shared_receipt_warm.jpg'),
      );
      await messenger.handlePlatformMessage(
        ShareIntentService.channel.name,
        message,
        (_) {},
      );
      expect(received, ['/cache/shared_receipt_warm.jpg']);
    });

    test('ReceiptDedupe detects exact image hashes, receipt numbers, and store/date/total matches', () async {
      final hashA1 = ReceiptDedupe.fingerprintBytes(
        Uint8List.fromList([1, 2, 3, 4]),
      );
      final hashA2 = ReceiptDedupe.fingerprintBytes(
        Uint8List.fromList([1, 2, 3, 4]),
      );
      final hashB = ReceiptDedupe.fingerprintBytes(
        Uint8List.fromList([1, 2, 3, 5]),
      );
      expect(hashA1, hashA2);
      expect(hashA1, isNot(hashB));

      final existing = Receipt(
        receiptId: 'r-existing',
        name: 'PPI HOLDINGS, INC.',
        store: 'PPI HOLDINGS, INC.',
        date: DateTime(2026, 11, 27),
        currency: '₱',
        receiptNumber: 'SI-0012345',
      );
      final totals = {'r-existing': 1425.60};

      // 1. Matches by normalized receipt number
      final byNum = ReceiptDedupe.findContentDuplicate(
        existingReceipts: [existing],
        existingTotals: totals,
        store: 'PPI Holdings Inc',
        date: DateTime(2026, 11, 27),
        total: 1400.00,
        currency: '₱',
        receiptNumber: 'SI 0012345',
      );
      expect(byNum?.reason, ReceiptDuplicateReason.sameReceiptNumber);
      expect(byNum?.existingReceipt.receiptId, 'r-existing');

      // 2. Matches by normalized store + same day + same total (even without receipt #)
      final byContent = ReceiptDedupe.findContentDuplicate(
        existingReceipts: [existing],
        existingTotals: totals,
        store: 'ppi holdings inc',
        date: DateTime(2026, 11, 27, 14, 30),
        total: 1425.60,
        currency: '₱',
      );
      expect(byContent?.reason, ReceiptDuplicateReason.sameStoreDateTotal);

      // 3. Different total on same day -> NOT flagged
      final diffTotal = ReceiptDedupe.findContentDuplicate(
        existingReceipts: [existing],
        existingTotals: totals,
        store: 'PPI HOLDINGS, INC.',
        date: DateTime(2026, 11, 27),
        total: 299.00,
        currency: '₱',
      );
      expect(diffTotal, isNull);

      // 4. Different date -> NOT flagged
      final diffDate = ReceiptDedupe.findContentDuplicate(
        existingReceipts: [existing],
        existingTotals: totals,
        store: 'PPI HOLDINGS, INC.',
        date: DateTime(2026, 11, 28),
        total: 1425.60,
        currency: '₱',
      );
      expect(diffDate, isNull);

      // 5. AiReceiptParser extracts receiptNumber
      final parsed = AiReceiptParser.parseJsonResponse('''
      {
        "storeName": "PPI HOLDINGS, INC.",
        "receiptDate": "11/27/2026",
        "receiptNumber": "SI-0012345",
        "currency": "PHP",
        "category": "food_dining",
        "totalDue": 299.00,
        "items": [{"itemName": "SM MY BOX RICE", "itemPrice": 299.00, "itemQty": 1}]
      }
      ''');
      expect(parsed.receiptNumber, 'SI-0012345');
    });

    test('ReceiptsController blocks exact-image re-scans without calling AI and withholds content duplicates', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'receipt_dedupe_ctrl_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final tempDir = await Directory.systemTemp.createTemp(
        'butterfly_dedupe_',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final photo1 = File('${tempDir.path}/receipt_a.jpg')
        ..writeAsBytesSync([10, 20, 30, 40, 50]);
      final photo2DifferentBytes = File('${tempDir.path}/receipt_b.jpg')
        ..writeAsBytesSync([99, 88, 77, 66, 55]);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);
      final sub = container.listen(receiptsControllerProvider, (_, _) {});
      addTearDown(sub.close);

      var parserCalls = 0;
      Future<ParsedReceiptData?> fakeParser(File _, String _) async {
        parserCalls++;
        return ParsedReceiptData(
          storeName: 'PPI HOLDINGS, INC.',
          receiptDate: DateTime(2026, 11, 27),
          currency: '₱',
          categoryId: 'food_dining',
          receiptNumber: 'SI-998877',
          items: [
            Item(
              itemId: 'i-$parserCalls',
              receiptId: '',
              itemName: 'SM MY BOX RICE',
              itemPrice: 299.00,
              itemQty: 1,
              splitType: 'equal',
              assignedPersonIds: [],
            ),
          ],
        );
      }

      Future<File> fakeSaveImage(String src, String fileName) async {
        final dst = File('${tempDir.path}/$fileName');
        await File(src).copy(dst.path);
        return dst;
      }

      final ctrl = container.read(receiptsControllerProvider.notifier);

      // 1. First scan succeeds and persists receipt
      final first = await ctrl.importAndParseReceipt(
        photo1.path,
        'fake-key',
        parser: fakeParser,
        saveImage: fakeSaveImage,
      );
      expect(first.isDuplicate, isFalse);
      expect(parserCalls, 1);
      expect((await service.getAllReceipts()).length, 1);

      // 2. Re-sharing the exact same photo is blocked BEFORE calling Gemini Vision
      final secondSamePhoto = await ctrl.importAndParseReceipt(
        photo1.path,
        'fake-key',
        parser: fakeParser,
        saveImage: fakeSaveImage,
      );
      expect(secondSamePhoto.isDuplicate, isTrue);
      expect(secondSamePhoto.duplicateReason, ReceiptDuplicateReason.sameImage);
      expect(secondSamePhoto.duplicateOf!.receiptId, first.receipt.receiptId);
      expect(parserCalls, 1); // Zero extra Gemini API calls!
      expect((await service.getAllReceipts()).length, 1);

      // 3. Re-photographing the same receipt (different JPEG bytes) is caught after parsing and withheld
      final thirdRephoto = await ctrl.importAndParseReceipt(
        photo2DifferentBytes.path,
        'fake-key',
        parser: fakeParser,
        saveImage: fakeSaveImage,
      );
      expect(thirdRephoto.isDuplicate, isTrue);
      expect(
        thirdRephoto.duplicateReason,
        ReceiptDuplicateReason.sameReceiptNumber,
      );
      expect(thirdRephoto.pendingScan, isNotNull);
      expect((await service.getAllReceipts()).length, 1);

      // 4. Explicit override commits the pending scan
      final committed = await ctrl.commitPendingScan(
        thirdRephoto.pendingScan!,
        saveImage: fakeSaveImage,
      );
      expect(committed.receiptId, isNot(first.receipt.receiptId));
      expect((await service.getAllReceipts()).length, 2);
    });
  });

  group('Phase 3 — Android Notification Auto-Capture, Matching & Reconciliation', () {
    test('NotificationParser parses Google Wallet, GCash, Maya, and bank alerts & drops noise', () {
      final baseTs = DateTime(2026, 11, 28, 12, 30).millisecondsSinceEpoch;

      // 1. Google Wallet tap (PHP + Visa last 4)
      final gw1 = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: 'Jollibee',
          text: '₱299.00 with Visa •••• 1234',
          postTimeMillis: baseTs,
        ),
      );
      expect(gw1, isNotNull);
      expect(gw1!.type, TransactionType.expense);
      expect(gw1.amount, closeTo(299.0, 0.001));
      expect(gw1.currency, '₱');
      expect(gw1.merchant, 'Jollibee');
      expect(gw1.lastFourDigits, '1234');
      expect(gw1.cardNetwork, 'Visa');

      // 2. Google Wallet USD + Mastercard last 4
      final gw2 = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: 'Google Store',
          text: '\$12.50 with Mastercard •••• 5678',
          postTimeMillis: baseTs,
        ),
      );
      expect(gw2, isNotNull);
      expect(gw2!.amount, closeTo(12.50, 0.001));
      expect(gw2.currency, '\$');
      expect(gw2.lastFourDigits, '5678');
      expect(gw2.cardNetwork, 'Mastercard');

      // 3. Google Wallet refund -> income
      final gwRefund = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: 'Grab',
          text: 'Refund of ₱145.00 to Visa •••• 1234',
          postTimeMillis: baseTs,
        ),
      );
      expect(gwRefund, isNotNull);
      expect(gwRefund!.type, TransactionType.income);
      expect(gwRefund.amount, closeTo(145.0, 0.001));

      // 4. GCash payment & receive
      final gcashPay = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.gcashPackage,
          title: 'GCash',
          text: 'You have paid PHP 450.00 to STARBUCKS BGC. Ref No. 982341',
          postTimeMillis: baseTs,
        ),
      );
      expect(gcashPay, isNotNull);
      expect(gcashPay!.type, TransactionType.expense);
      expect(gcashPay.amount, closeTo(450.0, 0.001));
      expect(gcashPay.currency, '₱');
      expect(gcashPay.merchant.toUpperCase(), contains('STARBUCKS BGC'));

      final gcashReceive = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.gcashPackage,
          title: 'GCash',
          text: 'You have received PHP 1,200.00 from JUAN DELA CRUZ.',
          postTimeMillis: baseTs,
        ),
      );
      expect(gcashReceive, isNotNull);
      expect(gcashReceive!.type, TransactionType.income);
      expect(gcashReceive.amount, closeTo(1200.0, 0.001));
      expect(gcashReceive.merchant.toUpperCase(), contains('JUAN DELA CRUZ'));

      // 5. Maya payment
      final mayaPay = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'Your Maya card ending in 7890 was charged PHP 320.50 at MERCURY DRUG.',
          postTimeMillis: baseTs,
        ),
      );
      expect(mayaPay, isNotNull);
      expect(mayaPay!.type, TransactionType.expense);
      expect(mayaPay.amount, closeTo(320.50, 0.001));
      expect(mayaPay.lastFourDigits, '7890');
      expect(mayaPay.merchant.toUpperCase(), contains('MERCURY DRUG'));

      // 6. Bank alert (BPI)
      final bpiAlert = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.bpiPackage,
          title: 'BPI Debit Alert',
          text: 'PHP 2,500.00 was debited from account ending 4321 at SM HYPERMARKET.',
          postTimeMillis: baseTs,
        ),
      );
      expect(bpiAlert, isNotNull);
      expect(bpiAlert!.type, TransactionType.expense);
      expect(bpiAlert.amount, closeTo(2500.0, 0.001));
      expect(bpiAlert.lastFourDigits, '4321');

      // 7. Noise filtering: OTP, login alert, declined payment, promo -> null
      expect(
        NotificationParser.parse(
          CapturedNotification(
            packageName: SupportedFinanceApp.gcashPackage,
            title: 'GCash OTP',
            text: 'Your One-Time PIN is 123456. Never share this OTP.',
            postTimeMillis: baseTs,
          ),
        ),
        isNull,
      );
      expect(
        NotificationParser.parse(
          CapturedNotification(
            packageName: SupportedFinanceApp.bpiPackage,
            title: 'Payment Declined',
            text: 'Your transaction of PHP 500.00 was declined due to insufficient funds.',
            postTimeMillis: baseTs,
          ),
        ),
        isNull,
      );
      expect(
        NotificationParser.parse(
          CapturedNotification(
            packageName: SupportedFinanceApp.mayaPackage,
            title: 'Promo Cashback',
            text: 'Get up to PHP 500 cashback on your next purchase!',
            postTimeMillis: baseTs,
          ),
        ),
        isNull,
      );
    });

    test(
      'AccountMatcher prioritizes lastFourDigits over keywords over app name',
      () {
        final baseTs = DateTime(2026, 11, 28, 12, 30).millisecondsSinceEpoch;
        final bdoVisa = Account(
          accountId: 'acc-bdo',
          name: 'BDO Visa',
          type: AccountType.creditCard,
          currency: '₱',
          lastFourDigits: '1234',
          matchKeywords: ['Google Wallet', 'Visa'],
        );
        final ubMaster = Account(
          accountId: 'acc-ub',
          name: 'UB Mastercard',
          type: AccountType.creditCard,
          currency: '₱',
          lastFourDigits: '5678',
          matchKeywords: ['Google Wallet', 'Mastercard'],
        );
        final gcashWallet = Account(
          accountId: 'acc-gcash',
          name: 'My E-Wallet',
          type: AccountType.ewallet,
          currency: '₱',
          matchKeywords: ['GCash'],
        );

        final parsedCard2 = NotificationParser.parse(
          CapturedNotification(
            packageName: SupportedFinanceApp.googleWalletPackage,
            title: 'Starbucks',
            text: '₱185.00 with Mastercard •••• 5678',
            postTimeMillis: baseTs,
          ),
        )!;
        final matched2 = AccountMatcher.match(
          parsed: parsedCard2,
          activeAccounts: [bdoVisa, ubMaster, gcashWallet],
        );
        expect(matched2?.accountId, 'acc-ub');

        final parsedGcash = NotificationParser.parse(
          CapturedNotification(
            packageName: SupportedFinanceApp.gcashPackage,
            title: 'GCash',
            text: 'You have paid PHP 99.00 to 7-ELEVEN.',
            postTimeMillis: baseTs,
          ),
        )!;
        final matchedGcash = AccountMatcher.match(
          parsed: parsedGcash,
          activeAccounts: [bdoVisa, ubMaster, gcashWallet],
        );
        expect(matchedGcash?.accountId, 'acc-gcash');
      },
    );

    test('NotificationInboxController ingests, deduplicates, learns MerchantRules, and reconciles with receipts without double-counting', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'phase3_inbox_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      // Seed a wallet with last 4 digits = 1234
      final visa = await container
          .read(accountsControllerProvider.notifier)
          .addAccount(
            name: 'BPI Visa',
            type: AccountType.creditCard,
            currency: '₱',
            openingBalance: 5000.0,
            lastFourDigits: '1234',
          );

      final inboxCtrl = container.read(
        notificationInboxControllerProvider.notifier,
      );
      final t0 = DateTime(2026, 11, 28, 12, 0);

      // 1. Ingest a Google Wallet payment -> lands in Pending Inbox
      final captured1 = CapturedNotification(
        packageName: SupportedFinanceApp.googleWalletPackage,
        title: 'PPI HOLDINGS INC',
        text: '₱600.00 with Visa •••• 1234',
        postTimeMillis: t0.millisecondsSinceEpoch,
      );
      final tx1 = await inboxCtrl.ingestCapturedNotification(captured1);
      expect(tx1, isNotNull);
      expect(tx1!.status, TransactionStatus.pending);
      expect(tx1.accountId, visa.accountId);
      expect(tx1.amount, closeTo(600.0, 0.001));

      // Duplicate within 2-minute bucket is ignored
      final dup = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: 'PPI HOLDINGS INC',
          text: '₱600.00 with Visa •••• 1234',
          postTimeMillis: t0
              .add(const Duration(seconds: 30))
              .millisecondsSinceEpoch,
        ),
      );
      expect(dup, isNull);

      // Real test trigger runs strictly in-memory (sandbox) and writes 0 rows to Sembast
      final countBeforeTest = (await service.getAllTransactions()).length;
      final testTx = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: 'PPI HOLDINGS INC',
          text: '₱600.00 with Visa •••• 1234',
          postTimeMillis: t0
              .add(const Duration(seconds: 35))
              .millisecondsSinceEpoch,
          isTestTrigger: true,
        ),
      );
      expect(testTx, isNotNull);
      expect((await service.getAllTransactions()).length, countBeforeTest);

      // 2. Confirm tx1 with clean display name & category -> learns MerchantRule
      await inboxCtrl.confirmTransaction(
        tx1,
        title: 'Pizza Hut',
        categoryId: FinanceCategory.foodDiningId,
        updateCategory: true,
      );

      final learned = await service.getMerchantRuleByNormalized(
        NotificationParser.normalizeMerchant('PPI HOLDINGS INC'),
      );
      expect(learned, isNotNull);
      expect(learned!.displayName, 'Pizza Hut');
      expect(learned.categoryId, FinanceCategory.foodDiningId);

      // Even if legacy auto-confirm setting is enabled, captured notifications
      // always land in the Notification Inbox as pending for explicit confirmation
      // while still auto-prefilling the learned merchant name & category.
      await service.saveSetting(
        NotificationSettingsController.keyAutoConfirm,
        'true',
      );

      final tx2 = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: 'PPI HOLDINGS INC',
          text: '₱350.00 with Visa •••• 1234',
          postTimeMillis: t0
              .add(const Duration(minutes: 10))
              .millisecondsSinceEpoch,
        ),
      );
      expect(tx2, isNotNull);
      expect(tx2!.title, 'Pizza Hut');
      expect(tx2.categoryId, FinanceCategory.foodDiningId);
      expect(tx2.status, TransactionStatus.pending);

      await inboxCtrl.confirmTransaction(tx2);
      final confirmedTx2 = (await service.getAllTransactions()).firstWhere(
        (t) => t.txId == tx2.txId,
      );
      expect(confirmedTx2.status, TransactionStatus.confirmed);

      // 3. Smart Receipt Reconciliation: scan/save a ₱600 receipt from Pizza Hut
      final receipt = Receipt(
        receiptId: 'r-pizza',
        name: 'Pizza Hut',
        store: 'Pizza Hut',
        date: t0.add(const Duration(minutes: 5)),
        currency: '₱',
      );
      await service.saveReceipt(receipt);
      await service.saveItem(
        Item(
          itemId: 'i-p1',
          receiptId: 'r-pizza',
          itemName: 'Pepperoni Box',
          itemPrice: 600.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId],
        ),
      );

      final matches = await inboxCtrl.findMatchingTransactionsForReceiptModel(
        receipt,
      );
      expect(matches.length, 1);
      expect(matches.single.txId, tx1.txId);

      await inboxCtrl.linkTransactionToReceipt(tx: tx1, receipt: receipt);

      // Receipt inherits wallet & category from linked payment notification
      final updatedReceipt = await service.getReceiptById('r-pizza');
      expect(updatedReceipt?.accountId, visa.accountId);
      expect(updatedReceipt?.categoryId, FinanceCategory.foodDiningId);

      // FinanceController & AccountsController must NOT double-count ₱600!
      // Total spending for Nov 2026 = ₱600 (receipt) + ₱350 (tx2) = ₱950
      container.read(selectedMonthProvider.notifier).setMonth(t0);
      final finance = await container.read(financeControllerProvider.future);
      expect(finance.spendingTotals.amountFor('₱'), closeTo(950.0, 0.001));

      // BPI Visa wallet balance = 5000 - 600 (receipt) - 350 (tx2) = 4050
      final wallets = await container.read(accountsControllerProvider.future);
      final visaBal = wallets.firstWhere(
        (w) => w.account.accountId == visa.accountId,
      );
      expect(visaBal.currentBalance, closeTo(4050.0, 0.001));
    });

    test('MerchantResolver resolves built-in PH merchants, legal names, and POS suffixes offline', () {
      final res = MerchantResolver.resolveOffline(
        rawMerchant: 'STARBUCKS BGC',
        type: TransactionType.expense,
      );
      expect(res.categoryId, FinanceCategory.coffeeSnacksId);
      expect(res.displayName, 'Starbucks');
      expect(res.matchedBrandAlias, isTrue);

      final ppi = MerchantResolver.resolveOffline(
        rawMerchant: 'PPI HOLDINGS, INC.',
        type: TransactionType.expense,
      );
      expect(ppi.displayName, 'Pizza Hut');
      expect(ppi.categoryId, FinanceCategory.foodDiningId);

      final mcd = MerchantResolver.resolveOffline(
        rawMerchant: 'GOLDEN ARCHES DEV CORP',
        type: TransactionType.expense,
      );
      expect(mcd.displayName, "McDonald's");
      expect(mcd.categoryId, FinanceCategory.foodDiningId);

      final grab = MerchantResolver.resolveOffline(
        rawMerchant: 'GRAB* TRANSPORT',
        type: TransactionType.expense,
      );
      expect(grab.displayName, 'Grab');
      expect(grab.categoryId, FinanceCategory.transportId);

      // Unknown POS merchant gets corporate suffixes stripped and Title Cased
      final custom = MerchantResolver.resolveOffline(
        rawMerchant: 'COFFEE PROJECT BGC BRANCH #042',
        type: TransactionType.expense,
      );
      expect(custom.displayName, 'Coffee Project BGC');
      expect(custom.categoryId, FinanceCategory.coffeeSnacksId);
    });

    test('NotificationPlatformService dispatches live captured events via MethodChannel', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      final calls = <String>[];
      messenger.setMockMethodCallHandler(NotificationPlatformService.channel, (
        call,
      ) async {
        calls.add(call.method);
        if (call.method == 'postTestNotification') return true;
        if (call.method == 'setKeepAliveEnabled') return true;
        return null;
      });
      addTearDown(() {
        NotificationPlatformService.clearOnNotificationCaptured();
        messenger.setMockMethodCallHandler(
          NotificationPlatformService.channel,
          null,
        );
      });

      final received = <String>[];
      NotificationPlatformService.setOnNotificationCaptured(received.add);

      const codec = StandardMethodCodec();
      const sampleJson =
          '{"packageName":"com.google.android.apps.walletnfcrel","title":"Jollibee","text":"₱299.00 with Visa •••• 1234","postTime":1700000000000,"isTestTrigger":true}';
      await messenger.handlePlatformMessage(
        NotificationPlatformService.channel.name,
        codec.encodeMethodCall(
          const MethodCall('onNotificationCaptured', sampleJson),
        ),
        (_) {},
      );
      expect(received, [sampleJson]);
    });
  });

  group(
    'ReceiptDetailView — UX, State Preservation & Untagged-First Ordering',
    () {
      testWidgets(
        'keeps receipt image hidden after tagging and always puts untagged items on top',
        (tester) async {
          tester.view.physicalSize = const Size(412, 915);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          late SembastService service;
          late Receipt receipt;
          late Item itemTagged;
          late Item itemUntaggedA;
          late Item itemUntaggedB;

          await tester.runAsync(() async {
            final db = await databaseFactoryMemory.openDatabase(
              'receipt_detail_ux_${DateTime.now().microsecondsSinceEpoch}.db',
            );
            addTearDown(db.close);
            service = await SembastService.createForTesting(db);

            await service.savePerson(Person(personId: 'alice', name: 'Alice'));
            receipt = Receipt(
              receiptId: 'r-ux',
              name: 'Pizza Place',
              store: 'Pizza Place',
              date: DateTime(2026, 11, 28),
              receiptImg: '/nonexistent/receipt_test.jpg',
            );
            await service.saveReceipt(receipt);

            // Save tagged item FIRST in DB, untagged items AFTER
            itemTagged = Item(
              itemId: 'i-tagged',
              receiptId: 'r-ux',
              itemName: 'Already Tagged Pizza',
              itemPrice: 300.0,
              itemQty: 1,
              splitType: 'equal',
              assignedPersonIds: ['alice'],
            );
            itemUntaggedA = Item(
              itemId: 'i-untagged-a',
              receiptId: 'r-ux',
              itemName: 'Untagged Fries',
              itemPrice: 120.0,
              itemQty: 1,
              splitType: 'equal',
            );
            itemUntaggedB = Item(
              itemId: 'i-untagged-b',
              receiptId: 'r-ux',
              itemName: 'Untagged Soda',
              itemPrice: 60.0,
              itemQty: 1,
              splitType: 'equal',
            );
            await service.saveItem(itemTagged);
            await service.saveItem(itemUntaggedA);
            await service.saveItem(itemUntaggedB);
          });

          tester.view.physicalSize = const Size(800, 1000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final container = ProviderContainer(
            overrides: [dbProvider.overrideWithValue(service)],
          );
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(home: ReceiptDetailView(receipt: receipt)),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await tester.pumpAndSettle();

          // 1. Untagged items appear ABOVE already-tagged items
          final untaggedAY = tester.getTopLeft(find.text('Untagged Fries')).dy;
          final untaggedBY = tester.getTopLeft(find.text('Untagged Soda')).dy;
          final taggedY = tester
              .getTopLeft(find.text('Already Tagged Pizza'))
              .dy;
          expect(untaggedAY, lessThan(taggedY));
          expect(untaggedBY, lessThan(taggedY));
          expect(find.text('TAGGED (1)'), findsOneWidget);

          // 2. Hide receipt image preview
          await tester.tap(find.byTooltip('Hide preview'));
          await tester.pumpAndSettle();
          expect(find.text('Show Receipt Image'), findsOneWidget);

          // 3. Tag "Untagged Fries" via controller (same dataRevisionProvider bump as TagItemSheet)
          await tester.runAsync(() async {
            await container
                .read(itemTaggingControllerProvider)
                .saveTags(
                  itemUntaggedA,
                  assignedPersonIds: ['alice'],
                  splitEqually: true,
                );
            await Future<void>.delayed(const Duration(milliseconds: 80));
          });
          await tester.pumpAndSettle();

          // Receipt image MUST remain hidden (not re-expanded!)
          expect(find.text('Show Receipt Image'), findsOneWidget);

          // "Untagged Soda" is now on top, and "Untagged Fries" moved below under TAGGED (2)
          expect(find.text('TAGGED (2)'), findsOneWidget);
          final sodaYAfter = tester.getTopLeft(find.text('Untagged Soda')).dy;
          final friesYAfter = tester.getTopLeft(find.text('Untagged Fries')).dy;
          expect(sodaYAfter, lessThan(friesYAfter));
        },
      );
    },
  );

  group('Real-Time Balances, Credit Card Limits, Daily Graphs & Home Widgets', () {
    test('Credit Card limits auto-update on spend & payment, and Maya Wallet <-> Maya Savings notifications move balances in real time', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'realtime_cc_maya_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final accountsCtrl = container.read(accountsControllerProvider.notifier);
      final mayaWallet = await accountsCtrl.addAccount(
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 10000.0,
        matchKeywords: ['Maya Wallet'],
      );
      final mayaSavings = await accountsCtrl.addAccount(
        name: 'Maya Savings',
        type: AccountType.bank,
        currency: '₱',
        openingBalance: 25000.0,
        matchKeywords: ['Maya Savings'],
      );
      final bpiCard = await accountsCtrl.addAccount(
        name: 'BPI Visa',
        type: AccountType.creditCard,
        currency: '₱',
        openingBalance: 0.0,
        creditLimit: 50000.0,
        lastFourDigits: '1234',
        matchKeywords: ['BPI Visa', 'BPI Credit Card'],
      );

      final inboxCtrl = container.read(
        notificationInboxControllerProvider.notifier,
      );
      final t0 = DateTime(2026, 11, 28, 10, 0);

      // 1. Spend ₱2,000 on BPI Visa -> owed ₱2,000, available credit ₱48,000
      await container
          .read(financeControllerProvider.notifier)
          .addTransaction(
            type: TransactionType.expense,
            amount: 2000.0,
            currency: '₱',
            title: 'Pizza Hut',
            categoryId: FinanceCategory.foodDiningId,
            accountId: bpiCard.accountId,
            date: t0,
          );

      var balances = await container.read(accountsControllerProvider.future);
      var cardBal = balances.firstWhere(
        (b) => b.account.accountId == bpiCard.accountId,
      );
      expect(cardBal.amountOwed, closeTo(2000.0, 0.001));
      expect(cardBal.availableCredit, closeTo(48000.0, 0.001));
      expect(cardBal.utilizationFraction, closeTo(2000.0 / 50000.0, 0.001));

      // 2. Notification: Maya Wallet -> Maya Savings ₱1,500 lands in Notification Inbox first,
      // then moves balances once the user confirms it!
      final transferTx = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You moved ₱1,500.00 from Maya Wallet to Maya Savings.',
          postTimeMillis: t0
              .add(const Duration(minutes: 5))
              .millisecondsSinceEpoch,
        ),
      );
      expect(transferTx, isNotNull);
      expect(transferTx!.type, TransactionType.transfer);
      expect(transferTx.status, TransactionStatus.pending);
      expect(transferTx.accountId, mayaWallet.accountId);
      expect(transferTx.toAccountId, mayaSavings.accountId);

      // Balances remain untouched until confirmed
      balances = await container.read(accountsControllerProvider.future);
      expect(
        balances
            .firstWhere((b) => b.account.accountId == mayaWallet.accountId)
            .currentBalance,
        closeTo(10000.0, 0.001),
      );

      await inboxCtrl.confirmTransaction(transferTx);

      balances = await container.read(accountsControllerProvider.future);
      expect(
        balances
            .firstWhere((b) => b.account.accountId == mayaWallet.accountId)
            .currentBalance,
        closeTo(8500.0, 0.001),
      );
      expect(
        balances
            .firstWhere((b) => b.account.accountId == mayaSavings.accountId)
            .currentBalance,
        closeTo(26500.0, 0.001),
      );

      // 3. Notification: Pay BPI Visa Credit Card ₱2,000 from Maya Wallet -> pending until confirmed,
      // then restores full ₱50,000 limit!
      final payCcTx = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Credit Card Payment',
          text: 'You paid PHP 2,000.00 from Maya Wallet to BPI Visa Credit Card ending in 1234.',
          postTimeMillis: t0
              .add(const Duration(minutes: 10))
              .millisecondsSinceEpoch,
        ),
      );
      expect(payCcTx, isNotNull);
      expect(payCcTx!.type, TransactionType.transfer);
      expect(payCcTx.status, TransactionStatus.pending);
      expect(payCcTx.accountId, mayaWallet.accountId);
      expect(payCcTx.toAccountId, bpiCard.accountId);

      await inboxCtrl.confirmTransaction(payCcTx);

      balances = await container.read(accountsControllerProvider.future);
      cardBal = balances.firstWhere(
        (b) => b.account.accountId == bpiCard.accountId,
      );
      final walletBal = balances.firstWhere(
        (b) => b.account.accountId == mayaWallet.accountId,
      );
      expect(walletBal.currentBalance, closeTo(6500.0, 0.001));
      expect(cardBal.amountOwed, closeTo(0.0, 0.001));
      expect(cardBal.availableCredit, closeTo(50000.0, 0.001));
    });

    test('computes daily spending, 7-day series, 6-month trend, and HomeWidgetService JSON snapshot', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'daily_charts_widget_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      final lastMonth = DateTime(now.year, now.month - 1, 15);

      await container
          .read(accountsControllerProvider.notifier)
          .addAccount(
            name: 'BPI Visa',
            type: AccountType.creditCard,
            currency: '₱',
            openingBalance: -1000.0,
            creditLimit: 50000.0,
            lastFourDigits: '1234',
          );

      final finCtrl = container.read(financeControllerProvider.notifier);
      await finCtrl.addTransaction(
        type: TransactionType.expense,
        amount: 350.0,
        currency: '₱',
        title: 'Coffee & Lunch',
        categoryId: FinanceCategory.foodDiningId,
        date: now,
      );
      await finCtrl.addTransaction(
        type: TransactionType.expense,
        amount: 700.0,
        currency: '₱',
        title: 'Groceries',
        categoryId: FinanceCategory.groceriesId,
        date: yesterday,
      );
      await finCtrl.addTransaction(
        type: TransactionType.income,
        amount: 25000.0,
        currency: '₱',
        title: 'Salary',
        categoryId: FinanceCategory.salaryId,
        date: lastMonth,
      );

      final dash = await container.read(dashboardControllerProvider.future);
      expect(dash.todaySpending.amountFor('₱'), closeTo(350.0, 0.001));
      expect(dash.last7Days.length, 7);
      expect(dash.last7Days.last.isToday, isTrue);
      expect(dash.last7Days.last.amount, closeTo(350.0, 0.001));
      expect(dash.last7Days[5].amount, closeTo(700.0, 0.001));

      final fin = await container.read(financeControllerProvider.future);
      expect(fin.sixMonthTrend.length, 6);
      expect(fin.sixMonthTrend[4].income, closeTo(25000.0, 0.001));

      // Home widget snapshot JSON contains daily gauge limit, total owed, and card limit info
      final accounts = await container.read(accountsControllerProvider.future);
      final jsonStr = HomeWidgetService.buildSnapshotJson(
        dashboard: dash,
        accounts: accounts,
        defaultCurrency: '₱',
        dailyLimit: 500.0,
        now: now,
      );
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      expect(decoded['todayFormatted'], '₱350.00');
      expect(decoded['dailyLimit'], 500.0);
      expect(decoded['dailyRatio'], closeTo(0.7, 0.001));
      expect(decoded['isOverLimit'], isFalse);
      expect(decoded['totalOwed'], closeTo(1000.0, 0.001));
      expect((decoded['last7Days'] as List).length, 7);
      final widgetAccounts = decoded['accounts'] as List;
      expect(
        widgetAccounts.any(
          (a) =>
              (a as Map<String, dynamic>)['name'].toString().contains(
                'BPI Visa',
              ) &&
              a['hasLimit'] == true &&
              a['utilizationPercent'] == 2,
        ),
        isTrue,
      );
    });

    test('Accounting-style Opening Balance and Balance Reconciliation post ledger line items without skewing spending', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'accounting_reconcile_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final accCtrl = container.read(accountsControllerProvider.notifier);

      // 1. Opening Balance is stored as a ledger line item, not static field
      final maya = await accCtrl.addAccount(
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 10000.0,
      );
      expect(maya.openingBalance, 0.0);

      final bpi = await accCtrl.addAccount(
        name: 'BPI Visa',
        type: AccountType.creditCard,
        currency: '₱',
        openingBalance: -1500.0,
        creditLimit: 50000.0,
        lastFourDigits: '1234',
      );
      expect(bpi.openingBalance, 0.0);

      var balances = await container.read(accountsControllerProvider.future);
      var mayaBal = balances.firstWhere(
        (b) => b.account.accountId == maya.accountId,
      );
      var bpiBal = balances.firstWhere(
        (b) => b.account.accountId == bpi.accountId,
      );
      expect(mayaBal.currentBalance, closeTo(10000.0, 0.001));
      expect(bpiBal.amountOwed, closeTo(1500.0, 0.001));
      expect(bpiBal.availableCredit, closeTo(48500.0, 0.001));

      // Verify Opening Balance appears in ledger
      final initialLedger = await container.read(
        accountLedgerProvider(maya.accountId).future,
      );
      expect(initialLedger.length, 1);
      expect(initialLedger.first.title, 'Opening Balance');
      expect(initialLedger.first.delta, closeTo(10000.0, 0.001));

      // 2. Reconcile Maya Wallet from 10,000 down to actual 9,250 -> -750 adjustment
      final adjTx = await accCtrl.reconcileAccountBalance(
        current: mayaBal,
        actualTargetBalance: 9250.0,
        notes: 'Cash count check',
      );
      expect(adjTx, isNotNull);
      expect(adjTx!.type, TransactionType.adjustment);
      expect(adjTx.title, 'Balance Adjustment');
      expect(adjTx.amount, closeTo(-750.0, 0.001));

      // 3. Reconcile Credit Card owed from 1,500 to 2,200 (-2200) -> -700 adjustment
      final ccAdj = await accCtrl.reconcileAccountBalance(
        current: bpiBal,
        actualTargetBalance: -2200.0,
      );
      expect(ccAdj, isNotNull);
      expect(ccAdj!.amount, closeTo(-700.0, 0.001));

      balances = await container.read(accountsControllerProvider.future);
      mayaBal = balances.firstWhere(
        (b) => b.account.accountId == maya.accountId,
      );
      bpiBal = balances.firstWhere((b) => b.account.accountId == bpi.accountId);
      expect(mayaBal.currentBalance, closeTo(9250.0, 0.001));
      expect(bpiBal.amountOwed, closeTo(2200.0, 0.001));
      expect(bpiBal.availableCredit, closeTo(47800.0, 0.001));

      // 4. Adjustments MUST NOT skew Daily Spending / Monthly Spending / Income
      final fin = await container.read(financeControllerProvider.future);
      expect(fin.spendingTotals.amountFor('₱'), 0.0);
      expect(fin.incomeTotals.amountFor('₱'), 0.0);
      expect(
        fin.feedItems.any((f) => f.kind == FinanceFeedKind.adjustment),
        isTrue,
      );

      // 5. DailySpendGaugeChart color thresholds (Green -> Yellow -> Red -> Darker Red for over budget)
      expect(
        DailySpendGaugeChart.gaugeColorForRatio(0.40),
        DailySpendGaugeChart.gradientGreen,
      );
      expect(
        DailySpendGaugeChart.gaugeColorForRatio(0.65),
        DailySpendGaugeChart.gradientYellow,
      );
      expect(
        DailySpendGaugeChart.gaugeColorForRatio(0.95),
        DailySpendGaugeChart.gradientRed,
      );
      expect(
        DailySpendGaugeChart.gaugeColorForRatio(1.15),
        DailySpendGaugeChart.gradientDarkRed,
      );
    });

    testWidgets(
      'DashboardView renders DailySpendGaugeChart & Total Owed while FinanceView renders full charts cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late SembastService service;
        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'charts_render_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          await service.saveAccount(
            Account(
              accountId: 'acc-bpi',
              name: 'BPI Visa',
              type: AccountType.creditCard,
              currency: '₱',
              openingBalance: -1500.0,
              creditLimit: 50000.0,
              lastFourDigits: '1234',
            ),
          );
          await service.saveTransaction(
            FinanceTransaction(
              txId: 'tx-today',
              type: TransactionType.expense,
              amount: 420.0,
              currency: '₱',
              categoryId: FinanceCategory.foodDiningId,
              accountId: 'acc-bpi',
              title: 'Jollibee',
              date: DateTime.now(),
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: const MaterialApp(home: DashboardView()),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DailySpendGaugeChart), findsOneWidget);
        expect(find.textContaining('Due · '), findsOneWidget);
        expect(find.text('To Collect'), findsOneWidget);
        expect(find.text('Add Receipt'), findsWidgets);
        expect(find.text('BPI Visa'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: const MaterialApp(home: FinanceView()),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byType(DailySpendingBarChart),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(DailySpendingBarChart), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byType(CategoryDonutChart),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(CategoryDonutChart), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byType(MonthlyCashflowChart),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(MonthlyCashflowChart), findsOneWidget);
      },
    );
  });

  group('Split Bills & Installments (Atome, Luvit, Maya CC) — Option 1 & Auto-Tick', () {
    test('generates centavo-accurate minis with pre-ticked paid minis, Option 1 daily spend, and unmark undo', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'installments_option1_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final accCtrl = container.read(accountsControllerProvider.notifier);
      final gcash = await accCtrl.addAccount(
        name: 'GCash',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 5000.0,
      );
      final atome = await accCtrl.addAccount(
        name: 'Atome',
        type: AccountType.creditCard,
        currency: '₱',
        openingBalance: 0.0,
        creditLimit: 10000.0,
        matchKeywords: ['Atome'],
      );

      final instCtrl = container.read(installmentsControllerProvider.notifier);
      final now = DateTime.now();

      // Create ₱3,000 / 3-mo plan with Mini 1/3 already ticked as paid
      final plan = await instCtrl.createPlan(
        account: atome,
        title: 'Atome Sneakers',
        totalAmount: 3000.0,
        termMonths: 3,
        firstDueDate: DateTime(now.year, now.month - 1, now.day),
        initiallyPaidIndices: {1},
        categoryId: FinanceCategory.shoppingId,
      );

      expect(plan.paidCount, 1);
      expect(plan.unpaidCount, 2);
      expect(plan.remainingAmount, closeTo(2000.0, 0.001));

      // Unpaid ₱2,000 immediately locks Atome Owed & Available Credit,
      // while today's Daily Spend stays ₱0.00 (Option 1)!
      var balances = await container.read(accountsControllerProvider.future);
      var atomeBal = balances.firstWhere(
        (b) => b.account.accountId == atome.accountId,
      );
      expect(atomeBal.amountOwed, closeTo(2000.0, 0.001));
      expect(atomeBal.availableCredit, closeTo(8000.0, 0.001));

      var dash = await container.read(dashboardControllerProvider.future);
      expect(dash.todaySpending.amountFor('₱'), closeTo(0.0, 0.001));

      // Pay Mini 2/3 (₱1,000) from GCash -> GCash drops to 4,000, Atome Owed
      // drops to 1,000, Available Credit rises to 9,000, AND Daily Spend = ₱1,000!
      final payTx = await instCtrl.payMini(
        plan: plan,
        miniIndex: 2,
        fromAccountId: gcash.accountId,
        paidDate: now,
        excludeFromDailySpend: false,
      );
      expect(payTx, isNotNull);
      expect(payTx!.countsAsInstallmentSpending, isTrue);

      balances = await container.read(accountsControllerProvider.future);
      atomeBal = balances.firstWhere(
        (b) => b.account.accountId == atome.accountId,
      );
      final gcashBal = balances.firstWhere(
        (b) => b.account.accountId == gcash.accountId,
      );
      expect(gcashBal.currentBalance, closeTo(4000.0, 0.001));
      expect(atomeBal.amountOwed, closeTo(1000.0, 0.001));
      expect(atomeBal.availableCredit, closeTo(9000.0, 0.001));

      dash = await container.read(dashboardControllerProvider.future);
      expect(dash.todaySpending.amountFor('₱'), closeTo(1000.0, 0.001));

      // Unmark Mini 2/3 -> cleanly reverts GCash, Atome Owed, and Daily Spend!
      final reloaded = (await service.getInstallmentPlanById(plan.planId))!;
      await instCtrl.unmarkMiniPaid(plan: reloaded, miniIndex: 2);

      balances = await container.read(accountsControllerProvider.future);
      atomeBal = balances.firstWhere(
        (b) => b.account.accountId == atome.accountId,
      );
      expect(atomeBal.amountOwed, closeTo(2000.0, 0.001));
      expect(
        balances
            .firstWhere((b) => b.account.accountId == gcash.accountId)
            .currentBalance,
        closeTo(5000.0, 0.001),
      );
      dash = await container.read(dashboardControllerProvider.future);
      expect(dash.todaySpending.amountFor('₱'), closeTo(0.0, 0.001));
    });

    test('notification auto-ticks Atome & Luvit minis, prevents cross-app double-tick, backfills source wallet, and handles combined cycle payments', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'installments_notif_autotick_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final accCtrl = container.read(accountsControllerProvider.notifier);
      final gcash = await accCtrl.addAccount(
        name: 'GCash',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 10000.0,
      );
      final maya = await accCtrl.addAccount(
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 10000.0,
        matchKeywords: ['Maya Wallet'],
      );
      final atome = await accCtrl.addAccount(
        name: 'Atome',
        type: AccountType.creditCard,
        currency: '₱',
        openingBalance: 0.0,
        creditLimit: 15000.0,
        matchKeywords: ['Atome'],
      );
      final luvit = await accCtrl.addAccount(
        name: 'Luvit',
        type: AccountType.creditCard,
        currency: '₱',
        openingBalance: 0.0,
        creditLimit: 20000.0,
        matchKeywords: ['Luvit', 'WeFund'],
      );

      final instCtrl = container.read(installmentsControllerProvider.notifier);
      final inboxCtrl = container.read(
        notificationInboxControllerProvider.notifier,
      );
      final t0 = DateTime.now();

      // Plan A on Atome: 3 x ₱1,000 (Mini 1 already paid)
      final atomePlan = await instCtrl.createPlan(
        account: atome,
        title: 'Atome Uniqlo',
        totalAmount: 3000.0,
        termMonths: 3,
        firstDueDate: DateTime(t0.year, t0.month - 1, t0.day),
        initiallyPaidIndices: {1},
      );

      // 1. GCash notification arrives first: "You have paid PHP 1,000.00 to ATOME"
      // Stays pending in Notification Inbox until confirmed (does not tick Mini 2/3 early).
      final gcashTx = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.gcashPackage,
          title: 'GCash',
          text: 'You have paid PHP 1,000.00 to ATOME. Ref No. 441209',
          postTimeMillis: t0.millisecondsSinceEpoch,
        ),
      );
      expect(gcashTx, isNotNull);
      expect(gcashTx!.status, TransactionStatus.pending);
      expect(gcashTx.accountId, gcash.accountId);
      expect(gcashTx.toAccountId, atome.accountId);
      expect(gcashTx.linkedInstallmentPlanId, isNull);
      expect(gcashTx.linkedInstallmentIndices, isEmpty);

      var savedAtome = (await service.getInstallmentPlanById(
        atomePlan.planId,
      ))!;
      expect(savedAtome.paidCount, 1); // Mini 2/3 waits for confirmation

      // 2. Atome's own confirmation arrives 10s later -> cross-app duplicate guard
      // MUST merge onto the pending notification instead of creating a duplicate!
      final atomeDup = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.atomePackage,
          title: 'Atome',
          text:
              'Payment of ₱1,000.00 received! Your installment has been paid.',
          postTimeMillis: t0
              .add(const Duration(seconds: 10))
              .millisecondsSinceEpoch,
        ),
      );
      expect(atomeDup?.txId, gcashTx.txId);

      // Confirming the notification ticks Mini 2/3 exactly once
      await inboxCtrl.confirmTransaction(gcashTx);
      final confirmedGcashTx = (await service.getAllTransactions()).firstWhere(
        (t) => t.txId == gcashTx.txId,
      );
      expect(confirmedGcashTx.status, TransactionStatus.confirmed);
      expect(confirmedGcashTx.linkedInstallmentPlanId, atomePlan.planId);
      expect(confirmedGcashTx.linkedInstallmentIndices, [2]);
      expect(confirmedGcashTx.countsAsInstallmentSpending, isTrue);

      savedAtome = (await service.getInstallmentPlanById(atomePlan.planId))!;
      expect(savedAtome.paidCount, 2); // Mini 2/3 ticked!
      expect(savedAtome.minis[1].paid, isTrue);
      expect(savedAtome.minis[2].paid, isFalse);

      // 3. Reverse order on Luvit: Luvit's own notification arrives FIRST
      // (pending, without source wallet); then Maya arrives 8s later -> backfills
      // accountId = Maya Wallet on the pending notification; confirming ticks Mini 1/3 once!
      final luvitPlan1 = await instCtrl.createPlan(
        account: luvit,
        title: 'Luvit Nov Bill',
        totalAmount: 3600.0,
        termMonths: 3,
        firstDueDate: t0,
      );

      final luvitFirst = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.luvitPackage,
          title: 'Luvit',
          text: 'Thank you for your payment of ₱1,200.00. Your credit limit has been restored.',
          postTimeMillis: t0
              .add(const Duration(minutes: 20))
              .millisecondsSinceEpoch,
        ),
      );
      expect(luvitFirst, isNotNull);
      expect(luvitFirst!.status, TransactionStatus.pending);
      expect(luvitFirst.accountId, isNull); // Source wallet unknown yet
      expect(luvitFirst.toAccountId, luvit.accountId);

      final mayaBackfill = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You paid ₱1,200.00 from Maya Wallet to Luvit.',
          postTimeMillis: t0
              .add(const Duration(minutes: 20, seconds: 8))
              .millisecondsSinceEpoch,
        ),
      );
      expect(mayaBackfill?.txId, luvitFirst.txId);
      expect(mayaBackfill?.status, TransactionStatus.pending);
      expect(mayaBackfill?.accountId, maya.accountId); // Backfilled!

      await inboxCtrl.confirmTransaction(mayaBackfill!);

      final savedLuvit1 = (await service.getInstallmentPlanById(
        luvitPlan1.planId,
      ))!;
      expect(savedLuvit1.paidCount, 1); // Ticked Mini 1/3 once on confirmation!

      final balances = await container.read(accountsControllerProvider.future);
      expect(
        balances
            .firstWhere((b) => b.account.accountId == maya.accountId)
            .currentBalance,
        closeTo(8800.0, 0.001),
      );

      // 4. Combined billing-cycle match across 2 active Luvit plans
      // (Plan 1 Mini 2 = ₱1,200 + Plan 2 Mini 1 = ₱500 = ₱1,700)
      final luvitPlan2 = await instCtrl.createPlan(
        account: luvit,
        title: 'Luvit Headphones',
        totalAmount: 1500.0,
        termMonths: 3,
        firstDueDate: t0.add(const Duration(days: 5)),
      );
      final combinedMatch = InstallmentMatcher.matchMinisForPayment(
        accountId: luvit.accountId,
        amount: 1700.0,
        paymentDate: t0.add(const Duration(days: 10)),
        plans: [savedLuvit1, luvitPlan2],
      );
      expect(combinedMatch.kind, InstallmentMatchKind.combinedCycle);
      expect(combinedMatch.matches.length, 2);
    });
  });

  group(
    'HyperOS 4 UI & narrow-screen overflow audit (360x780 @ 1.15x scale)',
    () {
      Future<SembastService> seedRealisticData(WidgetTester tester) async {
        late SembastService service;
        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'hyperos4_audit_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          final now = DateTime.now();
          final atome = Account(
            accountId: 'acc-atome',
            name: 'Atome PayLater Card',
            type: AccountType.creditCard,
            currency: '₱',
            openingBalance: 0.0,
            creditLimit: 50000.0,
            lastFourDigits: '4321',
          );
          final gcash = Account(
            accountId: 'acc-gcash',
            name: 'GCash Main Wallet',
            type: AccountType.ewallet,
            currency: '₱',
            openingBalance: 0.0,
          );
          await service.saveAccount(atome);
          await service.saveAccount(gcash);

          await service.saveTransaction(
            FinanceTransaction(
              txId: 'tx-open-gcash',
              type: TransactionType.adjustment,
              amount: 12500.50,
              currency: '₱',
              accountId: gcash.accountId,
              title: 'Opening Balance',
              date: now.subtract(const Duration(days: 5)),
            ),
          );
          await service.saveTransaction(
            FinanceTransaction(
              txId: 'tx-today-1',
              type: TransactionType.expense,
              amount: 1125.00,
              currency: '₱',
              categoryId: FinanceCategory.foodDiningId,
              accountId: gcash.accountId,
              title: 'Jollibee Supermeal & Coffee',
              date: now,
            ),
          );
          await service.saveTransaction(
            FinanceTransaction(
              txId: 'tx-pending-1',
              type: TransactionType.expense,
              amount: 299.00,
              currency: '₱',
              categoryId: FinanceCategory.foodDiningId,
              accountId: atome.accountId,
              title: 'Jollibee',
              source: TransactionSource.notification,
              status: TransactionStatus.pending,
              date: now,
            ),
          );

          final alex = Person(personId: 'p-alex', name: 'Alexandar Dela Cruz');
          await service.savePerson(alex);

          final receipt = Receipt(
            receiptId: 'r-dinner',
            name: 'Dinner Split',
            store: 'Manam Comfort Filipino',
            date: now,
            currency: '₱',
            accountId: gcash.accountId,
          );
          await service.saveReceipt(receipt);
          await service.saveItem(
            Item(
              itemId: 'i-1',
              receiptId: receipt.receiptId,
              itemName: 'House Crispy Sisig',
              itemPrice: 997.0,
              itemQty: 1,
              splitType: 'equal',
              assignedPersonIds: [alex.personId],
            ),
          );
          await service.saveItem(
            Item(
              itemId: 'i-2',
              receiptId: receipt.receiptId,
              itemName: 'Sinigang na Beef Short Rib',
              itemPrice: 545.0,
              itemQty: 1,
              splitType: 'equal',
              assignedPersonIds: const [],
            ),
          );

          final container = ProviderContainer(
            overrides: [dbProvider.overrideWithValue(service)],
          );
          addTearDown(container.dispose);
          await container
              .read(installmentsControllerProvider.notifier)
              .createPlan(
                account: atome,
                title: 'Atome Running Shoes',
                totalAmount: 3000.0,
                termMonths: 3,
                firstDueDate: now.subtract(const Duration(days: 15)),
                initiallyPaidIndices: const {1},
              );

          // Seed Phase 4.1 Monthly Budgets & Phase 4.2 Recurring Rules
          await service.saveBudget(
            Budget(
              budgetId: 'b-overall',
              amount: 25000.0,
              currency: '₱',
              updatedAt: now,
            ),
          );
          await service.saveBudget(
            Budget(
              budgetId: 'b-food',
              categoryId: FinanceCategory.foodDiningId,
              amount: 6000.0,
              currency: '₱',
              updatedAt: now,
            ),
          );
          await service.saveRecurringRule(
            RecurringRule(
              ruleId: 'rec-internet',
              title: 'Fiber Internet Bill',
              type: TransactionType.expense,
              amount: 1500.0,
              currency: '₱',
              categoryId: FinanceCategory.billsUtilitiesId,
              accountId: gcash.accountId,
              frequency: RecurringFrequency.monthly,
              nextDueDate: DateTime(now.year, now.month, now.day),
              autoLog: false,
              active: true,
            ),
          );
          await service.saveRecurringRule(
            RecurringRule(
              ruleId: 'rec-spotify',
              title: 'Spotify Duo',
              type: TransactionType.expense,
              amount: 229.0,
              currency: '₱',
              categoryId: FinanceCategory.entertainmentId,
              accountId: atome.accountId,
              frequency: RecurringFrequency.monthly,
              nextDueDate: DateTime(
                now.year,
                now.month,
                now.day,
              ).add(const Duration(days: 4)),
              autoLog: true,
              active: true,
            ),
          );
        });
        return service;
      }

      Widget wrapNarrow({
        required SembastService service,
        required Widget child,
        required ThemeData theme,
      }) {
        return ProviderScope(
          overrides: [dbProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: theme,
            builder: (context, inner) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.15)),
              child: inner!,
            ),
            home: child,
          ),
        );
      }

      testWidgets(
        'all 4 tabs, floating dock, Quick Actions, and Settings render without overflow',
        (tester) async {
          tester.view.physicalSize = const Size(360, 780);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final service = await seedRealisticData(tester);

          // Pump MainView in Dark mode (HyperOS 4 primary surface)
          await tester.pumpWidget(
            wrapNarrow(
              service: service,
              theme: AppTheme.darkTheme,
              child: const MainView(),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 120)),
          );
          await tester.pumpAndSettle();

          // Home tab checks (incl. Phase 4.1 budget strip, 4.2 due recurring banner & collapsible header)
          expect(find.byType(DailySpendGaugeChart), findsOneWidget);
          expect(find.text('1 untagged item'), findsOneWidget);
          await tester.drag(
            find.byType(CustomScrollView).first,
            const Offset(0, -320),
          );
          await tester.pumpAndSettle();
          expect(find.byType(DueRecurringBanner), findsOneWidget);
          expect(find.textContaining('Fiber Internet Bill'), findsOneWidget);
          expect(find.textContaining('Monthly Budget'), findsOneWidget);

          // Tap floating '+' action orb to open frosted Quick Actions sheet
          await tester.tap(find.byTooltip('Quick Actions'));
          await tester.pumpAndSettle();
          expect(find.text('Quick Actions'), findsOneWidget);
          expect(find.text('Add Receipt'), findsWidgets);
          Navigator.of(tester.element(find.text('Quick Actions'))).pop();
          await tester.pumpAndSettle();

          // Switch to Finance tab and scroll down through budgets, recurring, & charts
          await tester.tap(find.text('Finance'));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byType(DailySpendingBarChart),
            320,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.byType(DailySpendingBarChart), findsOneWidget);
          await tester.scrollUntilVisible(
            find.byType(BudgetsSectionCard),
            320,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.byType(BudgetsSectionCard), findsOneWidget);
          await tester.scrollUntilVisible(
            find.byType(RecurringSectionCard),
            320,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.byType(RecurringSectionCard), findsOneWidget);

          // Switch to Receipts tab
          await tester.tap(find.text('Receipts'));
          await tester.pumpAndSettle();
          expect(find.text('Manam Comfort Filipino'), findsOneWidget);

          // Switch to People tab
          await tester.tap(find.text('People'));
          await tester.pumpAndSettle();
          expect(find.text('Alexandar Dela Cruz'), findsOneWidget);

          // SettingsView in Light mode
          await tester.pumpWidget(
            wrapNarrow(
              service: service,
              theme: AppTheme.lightTheme,
              child: const SettingsView(),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pumpAndSettle();
          expect(find.text('APPEARANCE'), findsOneWidget);
          expect(find.text('Default Currency'), findsOneWidget);
        },
      );

      testWidgets(
        'SettingsView ABOUT & LICENSE section displays legal notices, opens AGPL dialogs, and copies repo URL',
        (tester) async {
          PackageInfo.setMockInitialValues(
            appName: 'Butterfly',
            packageName: 'com.angyorg.butterfly',
            version: '1.0.2',
            buildNumber: '3',
            buildSignature: '',
          );

          String? copiedText;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
              return null;
            }
            if (call.method == 'Clipboard.getData') {
              return <String, dynamic>{'text': copiedText};
            }
            return null;
          });
          addTearDown(() {
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null);
          });

          final service = await seedRealisticData(tester);

          await tester.pumpWidget(
            wrapNarrow(
              service: service,
              theme: AppTheme.darkTheme,
              child: DefaultAssetBundle(
                bundle: MockLicenseAssetBundle(),
                child: const SettingsView(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Scroll down to reveal ABOUT & LICENSE section
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -500),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -500),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -250),
          );
          await tester.pump(const Duration(milliseconds: 100));

          // 1. Verify section title and tiles are present
          expect(find.text('ABOUT & LICENSE'), findsOneWidget);
          expect(find.text('About Butterfly'), findsOneWidget);
          expect(find.text('View AGPL-3.0 License'), findsOneWidget);
          expect(find.text('Source Repository'), findsOneWidget);
          expect(find.text('Open-Source Licenses'), findsOneWidget);

          // 2. Tap About Butterfly -> opens dialog with copyright, AGPL notice, and no-warranty statement
          await tester.ensureVisible(find.text('About Butterfly'));
          await tester.pump();
          await tester.tap(find.text('About Butterfly'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(
            find.textContaining('Copyright (C) 2026 angyNeko'),
            findsWidgets,
          );
          expect(find.textContaining('AGPL-3.0-or-later'), findsWidgets);
          expect(find.textContaining('NO WARRANTY'), findsWidgets);

          // Close the About dialog
          final closeBtn = find.text('Close').evaluate().isNotEmpty
              ? find.text('Close')
              : find.text('CLOSE');
          await tester.tap(closeBtn);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          // 3. Tap View AGPL-3.0 License -> loads bundled LICENSE asset via DefaultAssetBundle
          await tester.ensureVisible(find.text('View AGPL-3.0 License'));
          await tester.pump();
          await tester.tap(find.text('View AGPL-3.0 License'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('GNU AGPL-3.0 License'), findsOneWidget);
          expect(
            find.textContaining('GNU AFFERO GENERAL PUBLIC LICENSE'),
            findsOneWidget,
          );

          // Close the license viewer dialog
          await tester.tap(find.text('Close'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          // 4. Tap Source Repository -> copies URL and shows SnackBar confirmation
          await tester.ensureVisible(find.text('Source Repository'));
          await tester.pump();

          await tester.tap(find.text('Source Repository'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(
            find.text(
              'Repository URL copied: https://github.com/angyNeko/butterfly',
            ),
            findsOneWidget,
          );

          final clipboardData = await tester.runAsync(
            () => Clipboard.getData(Clipboard.kTextPlain),
          );
          expect(clipboardData?.text, 'https://github.com/angyNeko/butterfly');

          // Pump to clear active SnackBar timer
          await tester.pump(const Duration(seconds: 5));
        },
      );

      testWidgets(
        'dialogs & bottom sheets render without overflow at 360x780 @ 1.15x',
        (tester) async {
          tester.view.physicalSize = const Size(360, 780);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final service = await seedRealisticData(tester);

          late BuildContext hostContext;
          late AccountBalance atomeBalance;
          await tester.runAsync(() async {
            final container = ProviderContainer(
              overrides: [dbProvider.overrideWithValue(service)],
            );
            addTearDown(container.dispose);
            final balances = await container.read(
              accountsControllerProvider.future,
            );
            atomeBalance = balances.firstWhere(
              (b) => b.account.accountId == 'acc-atome',
            );
          });

          await tester.pumpWidget(
            wrapNarrow(
              service: service,
              theme: AppTheme.darkTheme,
              child: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    hostContext = ctx;
                    return const Center(child: Text('Host'));
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // 1. AddEditAccountDialog (Credit Card)
          showAddEditAccountDialog(hostContext, existing: atomeBalance.account);
          await tester.pumpAndSettle();
          expect(find.text('Edit Credit Card'), findsOneWidget);
          Navigator.of(hostContext).pop();
          await tester.pumpAndSettle();

          // 2. AddEditTransactionSheet
          showAddEditTransactionSheet(hostContext);
          await tester.pumpAndSettle();
          expect(find.text('New Transaction'), findsOneWidget);
          Navigator.of(hostContext).pop();
          await tester.pumpAndSettle();

          // 3. AddInstallmentPlanSheet
          showAddInstallmentPlanSheet(
            hostContext,
            account: atomeBalance.account,
          );
          await tester.pumpAndSettle();
          expect(find.text('Add Installment'), findsOneWidget);
          Navigator.of(hostContext).pop();
          await tester.pumpAndSettle();

          // 4. AccountLedgerSheet with active installment
          showAccountLedgerSheet(hostContext, initialBalance: atomeBalance);
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pumpAndSettle();
          expect(find.text('Installments'), findsOneWidget);
          expect(find.text('Atome Running Shoes'), findsOneWidget);
          Navigator.of(hostContext).pop();
          await tester.pumpAndSettle();

          // 5. AddEditBudgetSheet (Phase 4.1)
          showAddEditBudgetSheet(hostContext);
          await tester.pumpAndSettle();
          expect(find.text('New Monthly Budget'), findsOneWidget);
          Navigator.of(hostContext).pop();
          await tester.pumpAndSettle();

          // 6. AddEditRecurringSheet (Phase 4.2)
          showAddEditRecurringSheet(hostContext);
          await tester.pumpAndSettle();
          expect(find.text('New Recurring Bill / Income'), findsOneWidget);
          Navigator.of(hostContext).pop();
          await tester.pumpAndSettle();
        },
      );
    },
  );

  group('Phase 4.1 Monthly Budgets & Phase 4.2 Recurring Bills/Income', () {
    test('RecurringRule.advanceDueDate handles month-end & leap-year clamping cleanly', () {
      // Weekly + Biweekly
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2026, 5, 1),
          RecurringFrequency.weekly,
        ),
        DateTime(2026, 5, 8),
      );
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2026, 5, 1),
          RecurringFrequency.biweekly,
        ),
        DateTime(2026, 5, 15),
      );

      // Monthly month-end clamping: Jan 31 -> Feb 28 (non-leap) and Feb 29 (leap 2028)
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2026, 1, 31),
          RecurringFrequency.monthly,
        ),
        DateTime(2026, 2, 28),
      );
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2028, 1, 31),
          RecurringFrequency.monthly,
        ),
        DateTime(2028, 2, 29),
      );

      // Yearly leap-day clamping: Feb 29 2028 -> Feb 28 2029
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2028, 2, 29),
          RecurringFrequency.yearly,
        ),
        DateTime(2029, 2, 28),
      );

      // remainingOccurrencesInMonth counts occurrences within same month only
      final weeklyRule = RecurringRule(
        ruleId: 'r-w',
        title: 'Weekly Allowance',
        type: TransactionType.expense,
        amount: 500,
        currency: '₱',
        frequency: RecurringFrequency.weekly,
        nextDueDate: DateTime(2026, 6, 10),
      );
      expect(
        weeklyRule.remainingOccurrencesInMonth(
          month: DateTime(2026, 6, 1),
          fromDate: DateTime(2026, 6, 5),
        ),
        3,
      ); // Jun 10, 17, 24
      // Next due date already in July -> 0 remaining occurrences in June
      final julyRule = weeklyRule.copyWith(nextDueDate: DateTime(2026, 7, 1));
      expect(
        julyRule.remainingOccurrencesInMonth(
          month: DateTime(2026, 6, 1),
          fromDate: DateTime(2026, 6, 25),
        ),
        0,
      );
    });

    test(
      'RecurringController logs, skips, and idempotently auto-logs due rules',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'recurring_ctrl_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(db.close);
        final service = await SembastService.createForTesting(db);

        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final container = ProviderContainer(
          overrides: [dbProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);

        // 1. Create an auto-log rule due 1 day ago
        final autoRule = await container
            .read(recurringControllerProvider.notifier)
            .createRule(
              title: 'iCloud+ 200GB',
              type: TransactionType.expense,
              amount: 149.0,
              currency: '₱',
              categoryId: FinanceCategory.billsUtilitiesId,
              frequency: RecurringFrequency.monthly,
              nextDueDate: today.subtract(const Duration(days: 1)),
              autoLog: true,
            );

        // 2. Create a manual rule due today
        final manualRule = await container
            .read(recurringControllerProvider.notifier)
            .createRule(
              title: 'Meralco Electric Bill',
              type: TransactionType.expense,
              amount: 3200.0,
              currency: '₱',
              categoryId: FinanceCategory.billsUtilitiesId,
              frequency: RecurringFrequency.monthly,
              nextDueDate: today,
              autoLog: false,
            );

        // 3. Create an auto-log rule due in 5 days (should NOT auto-log yet)
        await container
            .read(recurringControllerProvider.notifier)
            .createRule(
              title: 'Future Gym Membership',
              type: TransactionType.expense,
              amount: 2500.0,
              currency: '₱',
              frequency: RecurringFrequency.monthly,
              nextDueDate: today.add(const Duration(days: 5)),
              autoLog: true,
            );

        // Run processAutoLogDueRules — only autoRule should log
        final loggedCount = await container
            .read(recurringControllerProvider.notifier)
            .processAutoLogDueRules(now: today);
        expect(loggedCount, 1);

        // Second run must be idempotent (0 new logs)
        final secondRunCount = await container
            .read(recurringControllerProvider.notifier)
            .processAutoLogDueRules(now: today);
        expect(secondRunCount, 0);

        var txs = await service.getAllTransactions();
        expect(txs.length, 1);
        expect(txs.first.title, 'iCloud+ 200GB');
        expect(txs.first.source, TransactionSource.recurring);
        expect(txs.first.status, TransactionStatus.confirmed);

        final updatedAuto = await service.getRecurringRuleById(autoRule.ruleId);
        expect(updatedAuto!.nextDueDate.isAfter(today), isTrue);
        expect(updatedAuto.lastLoggedAt, isNotNull);

        // Manual rule is surfaced in dueManualRecurringRulesProvider
        await container.read(recurringControllerProvider.future);
        final dueManual = container.read(dueManualRecurringRulesProvider);
        expect(dueManual.map((r) => r.ruleId), contains(manualRule.ruleId));

        // 1-tap Log Now on manual rule
        await container
            .read(recurringControllerProvider.notifier)
            .logRuleNow(manualRule, loggedAt: today);
        txs = await service.getAllTransactions();
        expect(txs.length, 2);
        expect(txs.any((t) => t.title == 'Meralco Electric Bill'), isTrue);

        final updatedManual = await service.getRecurringRuleById(
          manualRule.ruleId,
        );
        final expectedAfterLog = RecurringRule.advanceDueDate(
          today,
          RecurringFrequency.monthly,
        );
        expect(updatedManual!.nextDueDate, expectedAfterLog);

        // Skip next occurrence advances schedule without creating a transaction
        await container
            .read(recurringControllerProvider.notifier)
            .skipNextOccurrence(updatedManual);
        final afterSkip = await service.getRecurringRuleById(manualRule.ruleId);
        expect(
          afterSkip!.nextDueDate,
          RecurringRule.advanceDueDate(
            expectedAfterLog,
            RecurringFrequency.monthly,
          ),
        );
        expect((await service.getAllTransactions()).length, 2);
      },
    );

    test('BudgetsController computes overall & category progress, warning/exceeded thresholds, upcoming bills, and deduplicates by scope', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'budgets_ctrl_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      // Seed direct Food expense (₱4,500) + Receipt "Me" share (₱1,000) -> ₱5,500 Food total
      // Plus a receipt item assigned to someone else (₱800) -> NOT counted in user's spending
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-food-1',
          type: TransactionType.expense,
          amount: 4500.0,
          currency: '₱',
          categoryId: FinanceCategory.foodDiningId,
          title: 'Weekly Groceries',
          date: monthStart,
        ),
      );
      final receipt = Receipt(
        receiptId: 'r-budget-1',
        name: 'Lunch',
        store: 'Ramen Nagi',
        date: monthStart,
        currency: '₱',
        categoryId: FinanceCategory.foodDiningId,
      );
      await service.saveReceipt(receipt);
      await service.saveItem(
        Item(
          itemId: 'i-me',
          receiptId: receipt.receiptId,
          itemName: 'Butao King',
          itemPrice: 1000.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: const [Person.selfId],
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-friend',
          receiptId: receipt.receiptId,
          itemName: 'Red King',
          itemPrice: 800.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: const ['p-other'],
        ),
      );

      // Seed an upcoming recurring bill later this month (₱1,500) — if today is last day of month, use today
      final lastDay = DateTime(now.year, now.month + 1, 0).day;
      final upcomingDate = DateTime(
        now.year,
        now.month,
        now.day < lastDay ? now.day + 1 : now.day,
      );
      await service.saveRecurringRule(
        RecurringRule(
          ruleId: 'rec-upcoming',
          title: 'Water Bill',
          type: TransactionType.expense,
          amount: 1500.0,
          currency: '₱',
          categoryId: FinanceCategory.billsUtilitiesId,
          frequency: RecurringFrequency.monthly,
          nextDueDate: upcomingDate,
          active: true,
        ),
      );

      // Save Overall budget (₱10,000) and then update it via saveBudget (should upsert, not duplicate!)
      await container
          .read(budgetsControllerProvider.notifier)
          .saveBudget(amount: 8000.0, currency: '₱');
      await container
          .read(budgetsControllerProvider.notifier)
          .saveBudget(amount: 10000.0, currency: '₱');
      // Save Food budget (₱5,000 -> 110% exceeded)
      await container
          .read(budgetsControllerProvider.notifier)
          .saveBudget(
            categoryId: FinanceCategory.foodDiningId,
            amount: 5000.0,
            currency: '₱',
          );

      final allStored = await service.getAllBudgets();
      expect(allStored.length, 2); // Deduplicated overall + 1 food

      final progresses = await container.read(budgetsControllerProvider.future);
      expect(progresses.length, 2);

      // Overall is sorted first
      final overall = progresses.first;
      expect(overall.budget.isOverall, isTrue);
      expect(overall.budget.amount, 10000.0);
      expect(overall.spent, closeTo(5500.0, 0.01)); // 4500 + 1000 (not 800)
      expect(overall.upcomingBills, closeTo(1500.0, 0.01));
      expect(overall.isExceeded, isFalse);
      // Daily safe-to-spend = (10000 - 5500 - 1500) / daysLeft
      final daysLeft = BudgetsController.computeDaysRemainingInMonth(
        month: DateTime(now.year, now.month, 1),
        now: now,
      );
      expect(overall.dailySafeToSpend, closeTo(3000.0 / daysLeft, 0.01));

      // Food budget is exceeded (5500 / 5000 = 1.1)
      final food = progresses.last;
      expect(food.budget.categoryId, FinanceCategory.foodDiningId);
      expect(food.spent, closeTo(5500.0, 0.01));
      expect(food.isExceeded, isTrue);
      expect(food.isWarning, isFalse);
      expect(food.remaining, closeTo(-500.0, 0.01));
      expect(food.dailySafeToSpend, 0.0);
    });

    test('Semi-monthly payroll -> loan auto-debit -> wallet transfer -> payables routine updates real-time balances & cashflow accurately', () async {
      // 1. Verify 15th & 30th semi-monthly schedule progression (incl. February clamping)
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2026, 11, 15),
          RecurringFrequency.semiMonthly,
        ),
        DateTime(2026, 11, 30),
      );
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2026, 11, 30),
          RecurringFrequency.semiMonthly,
        ),
        DateTime(2026, 12, 15),
      );
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2026, 2, 15),
          RecurringFrequency.semiMonthly,
        ),
        DateTime(2026, 2, 28),
      );
      expect(
        RecurringRule.advanceDueDate(
          DateTime(2028, 2, 15),
          RecurringFrequency.semiMonthly,
        ),
        DateTime(2028, 2, 29),
      );

      // 2. End-to-end payday routine in Sembast
      final db = await databaseFactoryMemory.openDatabase(
        'payday_routine_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      // Seed accounts: Payroll Bank (Bank) + Primary E-Wallet (E-Wallet)
      final bank = Account(
        accountId: 'acc-bank',
        name: 'Payroll Bank',
        type: AccountType.bank,
        currency: '₱',
      );
      final wallet = Account(
        accountId: 'acc-wallet',
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
      );
      await service.saveAccount(bank);
      await service.saveAccount(wallet);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      const netIncome = 15000.0;
      const loanDebit = 2500.0;
      const transferToWallet = netIncome - loanDebit; // 12,500.00
      const internetBill = 1500.0;
      const electricBill = 3000.0;

      final recCtrl = container.read(recurringControllerProvider.notifier);

      // Create the 5 recurring rules (all due today)
      await recCtrl.createRule(
        title: 'Payroll (Net)',
        type: TransactionType.income,
        amount: netIncome,
        currency: '₱',
        categoryId: FinanceCategory.salaryId,
        accountId: bank.accountId,
        frequency: RecurringFrequency.semiMonthly,
        nextDueDate: today,
      );
      await recCtrl.createRule(
        title: 'Monthly Loan Auto-Debit',
        type: TransactionType.expense,
        amount: loanDebit,
        currency: '₱',
        categoryId: FinanceCategory.billsUtilitiesId,
        accountId: bank.accountId,
        frequency: RecurringFrequency.semiMonthly,
        nextDueDate: today,
      );
      await recCtrl.createRule(
        title: 'Payroll to Wallet',
        type: TransactionType.transfer,
        amount: transferToWallet,
        currency: '₱',
        accountId: bank.accountId,
        toAccountId: wallet.accountId,
        frequency: RecurringFrequency.semiMonthly,
        nextDueDate: today,
      );
      await recCtrl.createRule(
        title: 'Fiber Internet Bill',
        type: TransactionType.expense,
        amount: internetBill,
        currency: '₱',
        categoryId: FinanceCategory.billsUtilitiesId,
        accountId: wallet.accountId,
        frequency: RecurringFrequency.monthly,
        nextDueDate: today,
      );
      await recCtrl.createRule(
        title: 'Electric Bill',
        type: TransactionType.expense,
        amount: electricBill,
        currency: '₱',
        categoryId: FinanceCategory.billsUtilitiesId,
        accountId: wallet.accountId,
        frequency: RecurringFrequency.monthly,
        nextDueDate: today,
      );

      // Confirm payday ordering in dueManualRecurringRulesProvider:
      // Income first -> Transfer next -> Expenses after
      await container.read(recurringControllerProvider.future);
      final dueRules = container.read(dueManualRecurringRulesProvider);
      expect(dueRules.length, 5);
      expect(dueRules.first.type, TransactionType.income);
      expect(dueRules[1].type, TransactionType.transfer);

      // Execute the full payday routine in one batch ("Log all 5 due entries")
      final loggedCount = await recCtrl.logRulesBatch(
        dueRules,
        loggedAt: today,
      );
      expect(loggedCount, 5);

      // Verify live wallet balances
      final balances = await container.read(accountsControllerProvider.future);
      final bankBal = balances.firstWhere(
        (b) => b.account.accountId == bank.accountId,
      );
      final walletBal = balances.firstWhere(
        (b) => b.account.accountId == wallet.accountId,
      );

      // Bank: +15,000 - 2,500 (Loan) - 12,500 (to Wallet) = 0.00
      expect(bankBal.currentBalance, closeTo(0.0, 0.01));
      // Wallet: +12,500 - 1,500 (Internet) - 3,000 (Electric) = 8,000.00
      expect(walletBal.currentBalance, closeTo(8000.0, 0.01));

      // Verify monthly cashflow does NOT double-count the Bank -> Wallet transfer!
      final summary = await container.read(financeControllerProvider.future);
      expect(summary.incomeTotals.amountFor('₱'), closeTo(netIncome, 0.01));
      expect(
        summary.spendingTotals.amountFor('₱'),
        closeTo(loanDebit + internetBill + electricBill, 0.01),
      );
      expect(
        summary.netTotals.amountFor('₱'),
        closeTo(walletBal.currentBalance, 0.01),
      );

      // Verify all 5 rules advanced past today (no longer due)
      await container.read(recurringControllerProvider.future);
      expect(container.read(dueManualRecurringRulesProvider), isEmpty);
    });
  });

  group('Bills & Debt Paid Graph, Fixed Bill Gauge Exclusion, Bank / BNPL Notifs & Partial Advance Payments', () {
    test('Fixed recurring bills are excluded from Daily Spend Gauge but counted in Monthly Spending, Bills & Debt Paid, and Wallet Balances', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'bills_vs_daily_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final maya = Account(
        accountId: 'acc-maya',
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
      );
      await service.saveAccount(maya);
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-open-maya',
          type: TransactionType.adjustment,
          amount: 20000.0,
          currency: '₱',
          accountId: maya.accountId,
          title: 'Opening Balance',
          date: today,
        ),
      );

      final recCtrl = container.read(recurringControllerProvider.notifier);
      final loanRule = await recCtrl.createRule(
        title: 'Monthly Loan Auto-Debit',
        type: TransactionType.expense,
        amount: 2500.0,
        currency: '₱',
        categoryId: FinanceCategory.billsUtilitiesId,
        accountId: maya.accountId,
        frequency: RecurringFrequency.semiMonthly,
        nextDueDate: today,
      );
      final internetRule = await recCtrl.createRule(
        title: 'Fiber Internet Bill',
        type: TransactionType.expense,
        amount: 1500.0,
        currency: '₱',
        categoryId: FinanceCategory.billsUtilitiesId,
        accountId: maya.accountId,
        frequency: RecurringFrequency.monthly,
        nextDueDate: today,
      );

      // Default excludeFromDailySpend is true for recurring expense rules
      expect(loanRule.excludeFromDailySpend, isTrue);
      expect(internetRule.excludeFromDailySpend, isTrue);

      await recCtrl.logRulesBatch([loanRule, internetRule], loggedAt: today);

      // Add a normal daily spending entry (₱250 lunch)
      await container
          .read(financeControllerProvider.notifier)
          .addTransaction(
            type: TransactionType.expense,
            amount: 250.0,
            currency: '₱',
            title: 'Jollibee Lunch',
            categoryId: FinanceCategory.foodDiningId,
            accountId: maya.accountId,
            date: today,
          );

      // 1. Home Daily Spend Gauge & Today's Spend must ONLY show ₱250 (NOT ₱4,250!)
      final dash = await container.read(dashboardControllerProvider.future);
      expect(dash.todaySpending.amountFor('₱'), closeTo(250.0, 0.01));

      // 2. Monthly Spending & Wallet Balance include ALL entries accurately
      final balances = await container.read(accountsControllerProvider.future);
      final mayaBal = balances.firstWhere(
        (b) => b.account.accountId == maya.accountId,
      );
      expect(
        mayaBal.currentBalance,
        closeTo(20000.0 - 2500.0 - 1500.0 - 250.0, 0.01),
      );

      final summary = await container.read(financeControllerProvider.future);
      expect(summary.spendingTotals.amountFor('₱'), closeTo(4250.0, 0.01));
      expect(summary.todaySpending.amountFor('₱'), closeTo(250.0, 0.01));

      // 3. Bills & Debt Paid graph splits ₱4,000 bills vs ₱250 daily spending
      expect(summary.billsVsDaily.billsTotal, closeTo(4000.0, 0.01));
      expect(summary.billsVsDaily.dailyTotal, closeTo(250.0, 0.01));
      expect(summary.billsVsDaily.items.length, 2);
      expect(summary.billsVsDaily.items.first.title, 'Monthly Loan Auto-Debit');
      expect(summary.billsVsDaily.items.first.amount, closeTo(2500.0, 0.01));
      expect(summary.billsVsDaily.items[1].title, 'Fiber Internet Bill');
      expect(summary.billsVsDaily.items[1].amount, closeTo(1500.0, 0.01));
    });

    test('Lazada partial / advance payments on RecurringRule track remaining balance, preserve due date, group in Bills chart, and finish cycle cleanly', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'lazada_recurring_advance_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final maya = Account(
        accountId: 'acc-maya',
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
      );
      await service.saveAccount(maya);
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-open-maya',
          type: TransactionType.adjustment,
          amount: 10000.0,
          currency: '₱',
          accountId: maya.accountId,
          title: 'Opening Balance',
          date: DateTime.now(),
        ),
      );

      final now = DateTime.now();
      final due = DateTime(now.year, now.month, now.day);
      final recCtrl = container.read(recurringControllerProvider.notifier);

      final lazadaRule = await recCtrl.createRule(
        title: 'Lazada PayLater',
        type: TransactionType.expense,
        amount: 2400.0,
        currency: '₱',
        categoryId: FinanceCategory.billsUtilitiesId,
        accountId: maya.accountId,
        frequency: RecurringFrequency.monthly,
        nextDueDate: due,
      );

      // 1. Pay ₱1,000 in advance (not the whole month!)
      final step1 = await recCtrl.logPartialPayment(
        lazadaRule,
        amountPaid: 1000.0,
        accountId: maya.accountId,
        paidAt: now,
      );
      expect(step1.cycleCompleted, isFalse);
      expect(step1.updatedRule.paidThisCycle, closeTo(1000.0, 0.01));
      expect(step1.updatedRule.remainingThisCycle, closeTo(1400.0, 0.01));
      expect(step1.updatedRule.nextDueDate, due); // Same cycle preserved!

      // Upcoming bills reservation drops immediately from ₱2,400 to ₱1,400!
      expect(
        RecurringController.computeUpcomingMonthlyBills(
          rules: [step1.updatedRule],
          month: DateTime(now.year, now.month, 1),
          now: due,
          currency: '₱',
        ),
        closeTo(1400.0, 0.01),
      );

      // 2. Pay another ₱600 in advance -> total paid ₱1,600, ₱800 left
      final step2 = await recCtrl.logPartialPayment(
        step1.updatedRule,
        amountPaid: 600.0,
        accountId: maya.accountId,
        paidAt: now,
      );
      expect(step2.cycleCompleted, isFalse);
      expect(step2.updatedRule.paidThisCycle, closeTo(1600.0, 0.01));
      expect(step2.updatedRule.remainingThisCycle, closeTo(800.0, 0.01));

      // Bills & Debt Paid chart groups both Lazada advances cleanly under 1 row (2x, ₱1,600)
      var summary = await container.read(financeControllerProvider.future);
      expect(summary.billsVsDaily.billsTotal, closeTo(1600.0, 0.01));
      expect(summary.billsVsDaily.items.length, 1);
      expect(summary.billsVsDaily.items.first.title, 'Lazada PayLater');
      expect(summary.billsVsDaily.items.first.count, 2);
      expect(summary.todaySpending.amountFor('₱'), closeTo(0.0, 0.01));

      // 3. Tap "Pay Left" (logRuleNow) -> logs ONLY the remaining ₱800, resets paidThisCycle, and advances due date!
      final finalTx = await recCtrl.logRuleNow(
        step2.updatedRule,
        loggedAt: now,
      );
      expect(finalTx.amount, closeTo(800.0, 0.01));

      final afterFinal = (await service.getRecurringRuleById(
        lazadaRule.ruleId,
      ))!;
      expect(afterFinal.paidThisCycle, closeTo(0.0, 0.01));
      expect(
        afterFinal.nextDueDate,
        RecurringRule.advanceDueDate(due, RecurringFrequency.monthly),
      );

      // Maya balance = 10,000 - 1,000 - 600 - 800 = 7,600
      final balances = await container.read(accountsControllerProvider.future);
      expect(
        balances
            .firstWhere((b) => b.account.accountId == maya.accountId)
            .currentBalance,
        closeTo(7600.0, 0.01),
      );

      summary = await container.read(financeControllerProvider.future);
      expect(summary.billsVsDaily.billsTotal, closeTo(2400.0, 0.01));
      expect(summary.billsVsDaily.items.first.count, 3);
    });

    test('Lazada partial / advance payments on InstallmentMini restore credit immediately, match remaining balance, and unmark cleanly', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'lazada_mini_advance_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final accCtrl = container.read(accountsControllerProvider.notifier);
      final maya = await accCtrl.addAccount(
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 10000.0,
      );
      final lazPay = await accCtrl.addAccount(
        name: 'LazPayLater',
        type: AccountType.creditCard,
        currency: '₱',
        openingBalance: 0.0,
        creditLimit: 15000.0,
        matchKeywords: ['LazPayLater', 'Lazada'],
      );

      final instCtrl = container.read(installmentsControllerProvider.notifier);
      final now = DateTime.now();

      final plan = await instCtrl.createPlan(
        account: lazPay,
        title: 'Lazada Monitor',
        totalAmount: 3600.0, // 3 x ₱1,200
        termMonths: 3,
        firstDueDate: now,
        categoryId: FinanceCategory.shoppingId,
      );

      // Pay ₱500 advance on Mini 1/3 (₱1,200)
      final partialTx = await instCtrl.payMiniPartial(
        plan: plan,
        miniIndex: 1,
        amountPaid: 500.0,
        fromAccountId: maya.accountId,
        paidDate: now,
        excludeFromDailySpend: true,
      );
      expect(partialTx, isNotNull);
      expect(partialTx!.amount, closeTo(500.0, 0.01));

      var reloaded = (await service.getInstallmentPlanById(plan.planId))!;
      expect(reloaded.minis.first.paid, isFalse);
      expect(reloaded.minis.first.paidAmount, closeTo(500.0, 0.01));
      expect(reloaded.minis.first.remainingAmount, closeTo(700.0, 0.01));
      expect(reloaded.remainingAmount, closeTo(3100.0, 0.01));

      // Owed drops immediately to ₱3,100 & Available Credit restores to ₱11,900
      var balances = await container.read(accountsControllerProvider.future);
      var lazBal = balances.firstWhere(
        (b) => b.account.accountId == lazPay.accountId,
      );
      expect(lazBal.amountOwed, closeTo(3100.0, 0.01));
      expect(lazBal.availableCredit, closeTo(11900.0, 0.01));

      // InstallmentMatcher matches remaining ₱700 cleanly!
      final match = InstallmentMatcher.matchMinisForPayment(
        accountId: lazPay.accountId,
        amount: 700.0,
        paymentDate: now,
        plans: [reloaded],
      );
      expect(match.kind, InstallmentMatchKind.singleExact);
      expect(match.matches.first.mini.index, 1);

      // Paying remaining balance via payMini charges only ₱700 and marks Mini 1 paid
      final finishTx = await instCtrl.payMini(
        plan: reloaded,
        miniIndex: 1,
        fromAccountId: maya.accountId,
        paidDate: now,
      );
      expect(finishTx!.amount, closeTo(700.0, 0.01));
      reloaded = (await service.getInstallmentPlanById(plan.planId))!;
      expect(reloaded.minis.first.paid, isTrue);
      expect(reloaded.remainingAmount, closeTo(2400.0, 0.01));

      // Unmarking Mini 1 reverts both partial (₱500) + finish (₱700) cleanly!
      await instCtrl.unmarkMiniPaid(plan: reloaded, miniIndex: 1);
      reloaded = (await service.getInstallmentPlanById(plan.planId))!;
      expect(reloaded.minis.first.paid, isFalse);
      expect(reloaded.minis.first.paidAmount, closeTo(0.0, 0.01));
      balances = await container.read(accountsControllerProvider.future);
      expect(
        balances
            .firstWhere((b) => b.account.accountId == maya.accountId)
            .currentBalance,
        closeTo(10000.0, 0.01),
      );
    });

    test('NotificationParser & AccountMatcher handle Security Bank (com.securitybank.bbx) and Lazada (com.lazada.android) alerts', () {
      final t0 = DateTime(2026, 11, 28, 12, 0).millisecondsSinceEpoch;
      final accounts = [
        Account(
          accountId: 'acc-sb',
          name: 'Security Bank',
          type: AccountType.bank,
          currency: '₱',
          matchKeywords: ['Security Bank', 'SecBank'],
        ),
        Account(
          accountId: 'acc-maya',
          name: 'Maya Wallet',
          type: AccountType.ewallet,
          currency: '₱',
          matchKeywords: ['Maya Wallet'],
        ),
        Account(
          accountId: 'acc-laz',
          name: 'LazPayLater',
          type: AccountType.creditCard,
          currency: '₱',
          creditLimit: 15000,
          matchKeywords: ['LazPayLater', 'Lazada'],
        ),
      ];

      // 1. Security Bank Payroll Credit -> income
      final sbPayroll = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.securityBankPackage,
          title: 'Security Bank',
          text: 'Your account was credited PHP 15,000.00 for Payroll.',
          postTimeMillis: t0,
        ),
      );
      expect(sbPayroll, isNotNull);
      expect(sbPayroll!.type, TransactionType.income);
      expect(sbPayroll.amount, 15000.0);
      expect(sbPayroll.merchant, 'Security Bank Payroll');
      expect(
        AccountMatcher.match(
          parsed: sbPayroll,
          activeAccounts: accounts,
        )?.accountId,
        'acc-sb',
      );

      // 2. Security Bank loan auto-debit -> expense excluded from daily gauge
      final loanAutoDebit = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.securityBankPackage,
          title: 'Security Bank',
          text: 'Auto-debit of PHP 2,500.00 for Salary Advance Loan.',
          postTimeMillis: t0,
        ),
      );
      expect(loanAutoDebit, isNotNull);
      expect(loanAutoDebit!.type, TransactionType.expense);
      expect(loanAutoDebit.amount, 2500.0);
      expect(loanAutoDebit.excludeFromDailySpend, isTrue);
      final resolvedLoan = MerchantResolver.resolveOffline(
        rawMerchant: loanAutoDebit.merchant,
        type: loanAutoDebit.type,
      );
      expect(resolvedLoan.categoryId, FinanceCategory.billsUtilitiesId);

      // 3. Security Bank -> Maya Wallet InstaPay transfer
      final sbToMaya = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.securityBankPackage,
          title: 'Security Bank',
          text: 'You transferred PHP 12,500.00 to Maya Wallet via InstaPay.',
          postTimeMillis: t0,
        ),
      );
      expect(sbToMaya, isNotNull);
      expect(sbToMaya!.type, TransactionType.transfer);
      expect(sbToMaya.amount, 12500.0);
      final sbTransferAccounts = AccountMatcher.matchTransferAccounts(
        parsed: sbToMaya,
        activeAccounts: accounts,
      );
      expect(sbTransferAccounts.source?.accountId, 'acc-sb');
      expect(sbTransferAccounts.destination?.accountId, 'acc-maya');

      // 4. Maya -> LazPayLater advance repayment & Lazada confirmation
      final payLaz = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You paid ₱1,000.00 from Maya Wallet to LazPayLater.',
          postTimeMillis: t0,
        ),
      );
      expect(payLaz, isNotNull);
      expect(payLaz!.type, TransactionType.transfer);
      expect(payLaz.isCreditCardPayment, isTrue);
      final lazAccounts = AccountMatcher.matchTransferAccounts(
        parsed: payLaz,
        activeAccounts: accounts,
      );
      expect(lazAccounts.source?.accountId, 'acc-maya');
      expect(lazAccounts.destination?.accountId, 'acc-laz');

      final lazConfirm = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.lazadaPackage,
          title: 'Lazada',
          text: 'LazPayLater payment of ₱1,000.00 received! Thank you.',
          postTimeMillis: t0,
        ),
      );
      expect(lazConfirm, isNotNull);
      expect(lazConfirm!.type, TransactionType.transfer);
      expect(lazConfirm.isCreditCardPayment, isTrue);
      expect(lazConfirm.destinationAccountHint, 'LazPayLater');
    });

    testWidgets(
      'BillsVsDailyChart, partially-paid RecurringSectionCard, and PartialRecurringPaySheet render without overflow at 360x780 @ 1.15x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late SembastService service;
        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'bills_ui_audit_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);
        });

        final now = DateTime.now();
        final partialRule = RecurringRule(
          ruleId: 'rec-bnpl-partial',
          title: 'BNPL Monthly Bill',
          type: TransactionType.expense,
          amount: 2400.0,
          currency: '₱',
          categoryId: FinanceCategory.billsUtilitiesId,
          accountId: Account.defaultCashId,
          frequency: RecurringFrequency.monthly,
          nextDueDate: now.add(const Duration(days: 5)),
          paidThisCycle: 1000.0,
        );

        const sampleBillsSummary = BillsVsDailySummary(
          billsTotal: 5000.0,
          dailyTotal: 1425.50,
          items: [
            BillSpendItem(
              title: 'Monthly Loan Auto-Debit',
              amount: 2500.0,
              count: 1,
              shareOfBills: 2500.0 / 5000.0,
            ),
            BillSpendItem(
              title: 'Fiber Internet Bill',
              amount: 1500.0,
              count: 1,
              shareOfBills: 1500.0 / 5000.0,
            ),
            BillSpendItem(
              title: 'BNPL Monthly Bill',
              amount: 1000.0,
              count: 2,
              shareOfBills: 1000.0 / 5000.0,
              isInstallment: true,
            ),
          ],
        );

        late BuildContext hostContext;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              builder: (context, inner) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.15)),
                child: inner!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    hostContext = ctx;
                    return ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const BillsVsDailyChart(
                          summary: sampleBillsSummary,
                          currency: '₱',
                        ),
                        const SizedBox(height: 16),
                        RecurringSectionCard(rules: [partialRule]),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bills & Debt'), findsOneWidget);
        expect(find.text('Monthly Loan Auto-Debit'), findsOneWidget);
        expect(find.text('Advance'), findsOneWidget);
        expect(find.text('Pay Left'), findsOneWidget);

        showPartialRecurringPaySheet(hostContext, rule: partialRule);
        await tester.pumpAndSettle();
        expect(find.text('Advance / Partial Pay'), findsOneWidget);
        expect(find.text('Record Advance Payment'), findsOneWidget);
        Navigator.of(hostContext).pop();
        await tester.pumpAndSettle();
      },
    );
  });

  group('Phase 5 — Backup Schema v2, v1 Compatibility & Finance Ledger CSV', () {
    test('exports and restores all 12 stores in Schema v2 while preserving gemini_api_key', () async {
      final srcDb = await databaseFactoryMemory.openDatabase(
        'backup_v2_src_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final dstDb = await databaseFactoryMemory.openDatabase(
        'backup_v2_dst_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(srcDb.close);
      addTearDown(dstDb.close);

      final src = await SembastService.createForTesting(srcDb);
      final dst = await SembastService.createForTesting(dstDb);

      await src.saveSetting('gemini_api_key', 'SOURCE_SECRET_KEY');
      await src.saveSetting('default_currency', '₱');
      await src.saveSetting('daily_spend_limit', '1200.00');

      await src.saveCategory(
        FinanceCategory(
          categoryId: 'cat-custom-pets',
          name: 'Pets',
          iconKey: 'pets',
          colorValue: 0xFF4C9AFF,
          type: CategoryType.expense,
        ),
      );
      await src.saveAccount(
        Account(
          accountId: 'acc-maya-cc',
          name: 'Maya CC',
          type: AccountType.creditCard,
          currency: '₱',
          openingBalance: 0,
          creditLimit: 30000,
          lastFourDigits: '4321',
          matchKeywords: ['Maya CC'],
        ),
      );
      await src.saveTransaction(
        FinanceTransaction(
          txId: 'tx-loan',
          type: TransactionType.expense,
          amount: 2500.0,
          currency: '₱',
          categoryId: FinanceCategory.billsUtilitiesId,
          accountId: 'acc-maya-cc',
          title: 'Monthly Loan Auto-Debit',
          date: DateTime(2026, 11, 15),
          source: TransactionSource.recurring,
          excludeFromDailySpend: true,
        ),
      );
      await src.saveInstallmentPlan(
        InstallmentPlan(
          planId: 'plan-bnpl',
          accountId: 'acc-maya-cc',
          title: 'BNPL Order',
          currency: '₱',
          totalAmount: 3000.0,
          termMonths: 3,
          createdAt: DateTime(2026, 11, 1),
          minis: [
            InstallmentMini(
              index: 1,
              dueDate: DateTime(2026, 12, 1),
              amount: 1000.0,
              paidAmount: 400.0,
              partialTxIds: const ['tx-partial-1'],
            ),
            InstallmentMini(
              index: 2,
              dueDate: DateTime(2027, 1, 1),
              amount: 1000.0,
            ),
            InstallmentMini(
              index: 3,
              dueDate: DateTime(2027, 2, 1),
              amount: 1000.0,
            ),
          ],
        ),
      );
      await src.saveMerchantRule(
        MerchantRule(
          ruleId: 'rule-loan',
          normalizedMerchant: 'monthly loan',
          displayName: 'Monthly Loan Auto-Debit',
          categoryId: FinanceCategory.billsUtilitiesId,
        ),
      );
      await src.saveBudget(
        Budget(budgetId: 'bud-overall', amount: 15000.0, currency: '₱'),
      );
      await src.saveRecurringRule(
        RecurringRule(
          ruleId: 'rec-internet',
          title: 'Fiber Internet Bill',
          type: TransactionType.expense,
          amount: 1500.0,
          currency: '₱',
          categoryId: FinanceCategory.billsUtilitiesId,
          accountId: 'acc-maya-cc',
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2026, 12, 28),
          excludeFromDailySpend: true,
          paidThisCycle: 750.0,
        ),
      );

      final backupJson = await DataTransferService.exportBackupJson(src);
      expect(backupJson.contains('SOURCE_SECRET_KEY'), isFalse);

      final summary = DataTransferService.inspectBackupJson(backupJson);
      expect(summary.schemaVersion, 2);
      expect(summary.hasFinanceData, isTrue);
      expect(summary.accountsCount, greaterThanOrEqualTo(2));
      expect(summary.transactionsCount, 1);
      expect(summary.installmentPlansCount, 1);
      expect(summary.merchantRulesCount, 1);
      expect(summary.budgetsCount, 1);
      expect(summary.recurringRulesCount, 1);

      // Destination already has its own API key that must be preserved.
      await dst.saveSetting('gemini_api_key', 'DEST_SECRET_KEY');
      await DataTransferService.restoreFromBackupJson(dst, backupJson);

      expect(await dst.getSetting('gemini_api_key'), 'DEST_SECRET_KEY');
      expect(await dst.getSetting('daily_spend_limit'), '1200.00');

      final dstCategories = await dst.getAllCategories();
      expect(
        dstCategories.any((c) => c.categoryId == 'cat-custom-pets'),
        isTrue,
      );

      final dstAccounts = await dst.getAllAccounts();
      final restoredCc = dstAccounts.firstWhere(
        (a) => a.accountId == 'acc-maya-cc',
      );
      expect(restoredCc.creditLimit, closeTo(30000.0, 0.001));
      expect(restoredCc.lastFourDigits, '4321');

      final dstTxs = await dst.getAllTransactions();
      expect(dstTxs.single.excludeFromDailySpend, isTrue);

      final dstPlans = await dst.getAllInstallmentPlans();
      expect(dstPlans.single.minis.first.paidAmount, closeTo(400.0, 0.001));

      final dstRules = await dst.getAllMerchantRules();
      expect(dstRules.single.displayName, 'Monthly Loan Auto-Debit');

      final dstBudgets = await dst.getAllBudgets();
      expect(dstBudgets.single.amount, closeTo(15000.0, 0.001));

      final dstRecurring = await dst.getAllRecurringRules();
      expect(dstRecurring.single.paidThisCycle, closeTo(750.0, 0.001));
      expect(dstRecurring.single.excludeFromDailySpend, isTrue);
    });

    test('restores legacy Schema v1 backups cleanly and re-seeds built-in categories & Cash account', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'backup_v1_compat_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      const legacyV1 = '''
      {
        "app": "butterfly",
        "schemaVersion": 1,
        "exportedAt": "2026-10-01T00:00:00.000",
        "people": [{"personId": "p1", "name": "Sam"}],
        "receipts": [{"receiptId": "r1", "name": "Lunch", "store": "Jollibee", "date": "2026-10-01T12:00:00.000"}],
        "items": [],
        "settlements": [],
        "settings": {"default_currency": "\$"}
      }
      ''';

      final summary = await DataTransferService.restoreFromBackupJson(
        service,
        legacyV1,
      );
      expect(summary.schemaVersion, 1);
      expect(summary.hasFinanceData, isFalse);
      expect(summary.receiptsCount, 1);
      expect(summary.peopleCount, 1);

      final accounts = await service.getAllAccounts();
      expect(accounts, isNotEmpty);
      expect(accounts.first.currency, '\$');

      final categories = await service.getAllCategories();
      expect(
        categories.any((c) => c.categoryId == FinanceCategory.foodDiningId),
        isTrue,
      );
    });

    test('buildFinanceLedgerCsv combines transactions and Me receipt shares without double-counting', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'finance_csv_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final maya = Account(
        accountId: 'acc-maya',
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
      );
      final sb = Account(
        accountId: 'acc-sb',
        name: 'Security Bank',
        type: AccountType.bank,
        currency: '₱',
      );
      await service.saveAccount(maya);
      await service.saveAccount(sb);
      await service.savePerson(Person(personId: 'alex', name: 'Alex'));

      // 1. Recurring fixed bill
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-1',
          type: TransactionType.expense,
          amount: 2500.0,
          currency: '₱',
          categoryId: FinanceCategory.billsUtilitiesId,
          accountId: sb.accountId,
          title: 'Loan, Auto-Debit',
          date: DateTime(2026, 11, 15),
          source: TransactionSource.recurring,
          excludeFromDailySpend: true,
          notes: 'Payroll "Nov 15" deduction',
        ),
      );
      // 2. Transfer
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-2',
          type: TransactionType.transfer,
          amount: 12500.0,
          currency: '₱',
          accountId: sb.accountId,
          toAccountId: maya.accountId,
          title: 'Payroll to Maya',
          date: DateTime(2026, 11, 15),
        ),
      );
      // 3. Pending notification (must be excluded)
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-pending',
          type: TransactionType.expense,
          amount: 250.0,
          currency: '₱',
          title: 'Pending Alert',
          date: DateTime(2026, 11, 16),
          status: TransactionStatus.pending,
        ),
      );
      // 4. Receipt + linked notification (notification must be excluded; Me share included)
      await service.saveReceipt(
        Receipt(
          receiptId: 'r-dinner',
          name: 'Dinner',
          store: 'Manam',
          date: DateTime(2026, 11, 20),
          currency: '₱',
          categoryId: FinanceCategory.foodDiningId,
          accountId: maya.accountId,
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-sisig',
          receiptId: 'r-dinner',
          itemName: 'Crispy Sisig',
          itemPrice: 500.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, 'alex'],
        ),
      );
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-linked',
          type: TransactionType.expense,
          amount: 500.0,
          currency: '₱',
          title: 'Manam Linked Dup',
          date: DateTime(2026, 11, 20),
          linkedReceiptId: 'r-dinner',
        ),
      );

      final csv = await DataTransferService.buildFinanceLedgerCsv(
        service,
        defaultCurrency: '₱',
      );
      final lines = csv.trim().split('\n');
      expect(
        lines.first.trim(),
        'Date,Source,Type,Title,Merchant,Category,Account,To Account,Currency,Amount,Fixed Bill,Notes',
      );
      // Header + 3 rows (Loan Auto-Debit, Transfer, Crispy Sisig Me share)
      expect(lines.length, 4);
      expect(
        csv,
        contains(
          'Receipt (Me),Expense,Crispy Sisig,Manam,Food & Dining,Maya Wallet,,₱,250.00,No,Split 2 ways',
        ),
      );
      expect(csv, contains('"Loan, Auto-Debit"'));
      expect(csv, contains('"Payroll ""Nov 15"" deduction"'));
      expect(csv, contains('Yes'));
      expect(csv, contains('Security Bank,Maya Wallet,₱,12500.00'));
      expect(csv, isNot(contains('Pending Alert')));
      expect(csv, isNot(contains('Manam Linked Dup')));
    });

    test('Date Settled, Note, Multi-Person Batch Collect & CSV Date Settled work atomically', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'batch_collect_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final maya = Account(
        accountId: 'acc-maya',
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
      );
      await service.saveAccount(maya);
      await service.savePerson(Person(personId: 'alice', name: 'Alice'));
      await service.savePerson(Person(personId: 'bob', name: 'Bob'));

      await service.saveReceipt(
        Receipt(
          receiptId: 'r-group',
          name: 'Samgyup',
          store: 'Samgyupsalamat',
          date: DateTime(2026, 11, 20),
          currency: '₱',
          accountId: maya.accountId,
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-a',
          receiptId: 'r-group',
          itemName: 'Set A',
          itemPrice: 600.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: ['alice'],
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-b',
          receiptId: 'r-group',
          itemName: 'Set B',
          itemPrice: 500.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: ['bob'],
        ),
      );

      final customDate = DateTime(2026, 11, 25, 12, 0);
      final batchSettlements = await service.settlePeopleBatch(
        personIds: const ['alice', 'bob'],
        accountId: maya.accountId,
        settledDate: customDate,
        note: 'Nov 25 payday batch',
      );

      expect(batchSettlements.length, 2);
      expect(batchSettlements[0].batchId, isNotNull);
      expect(batchSettlements[0].batchId, batchSettlements[1].batchId);
      expect(batchSettlements[0].date, customDate);
      expect(batchSettlements[0].note, 'Nov 25 payday batch');
      expect(batchSettlements[1].accountId, maya.accountId);

      // CSV includes the exact backdated Date Settled
      final csv = await DataTransferService.buildItemsCsv(
        service,
        defaultCurrency: '₱',
      );
      expect(csv, contains('Alice,Alice,Settled,2026-11-25'));
      expect(csv, contains('Bob,Bob,Settled,2026-11-25'));

      // Undoing Alice only restores Alice; Bob stays settled
      final aliceSettlement = batchSettlements.firstWhere(
        (s) => s.personId == 'alice',
      );
      await service.undoSettlement(aliceSettlement);
      final items = await service.getAllItems();
      final itemA = items.firstWhere((i) => i.itemId == 'i-a');
      final itemB = items.firstWhere((i) => i.itemId == 'i-b');
      expect(itemA.settledPersonIds, isEmpty);
      expect(itemB.settledPersonIds, ['bob']);
    });

    test('DB version migration v1->v2 normalizes legacy records and skips corrupt entries safely', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'migration_safety_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);

      // Seed raw v1-style records directly in Sembast
      final txStore = stringMapStoreFactory.store('transactions');
      await txStore.record('legacy-bill').put(db, {
        'txId': 'legacy-bill',
        'type': 'expense',
        'amount': 2500.0,
        'currency': '₱',
        'title': 'Monthly Loan Auto-Debit',
        'date': '2026-11-15T00:00:00.000',
        'source': 'recurring',
        'status': 'confirmed',
        // excludeFromDailySpend intentionally missing (legacy v1)
      });
      await txStore.record('corrupt-entry').put(db, {
        'txId': 'corrupt-entry',
        'amount': 'not-a-number',
      });

      final itemsStore = stringMapStoreFactory.store('items');
      await itemsStore.record('orphan-item').put(db, {
        'itemId': 'orphan-item',
        'receiptId': 'r1',
        'itemName': 'Coffee',
        'itemPrice': 150.0,
        'itemQty': 1,
        'splitType': 'equal',
        'assignedPersonIds': ['alice'],
        'settledPersonIds': ['alice', 'removed_person'],
      });

      await SembastService.runMigrationsForTesting(db, 1, 2);

      // Verify migration backfilled excludeFromDailySpend on disk
      final migratedRaw = await txStore.record('legacy-bill').get(db);
      expect(migratedRaw?['excludeFromDailySpend'], isTrue);

      // Verify orphaned settledPersonId was pruned
      final cleanedItem = await itemsStore.record('orphan-item').get(db);
      expect(cleanedItem?['settledPersonIds'], ['alice']);

      // Verify service safely loads valid transactions and skips corrupt one
      final service = await SembastService.createForTesting(db);
      final txs = await service.getAllTransactions();
      expect(txs.length, 1);
      expect(txs.single.txId, 'legacy-bill');
      expect(txs.single.excludeFromDailySpend, isTrue);
    });

    test('MerchantResolver.sanitizeMerchantForAi strips card digits, reference IDs, and currency amounts', () {
      final sanitized = MerchantResolver.sanitizeMerchantForAi(
        'PPI HOLDINGS INC PHP 1,425.60 ending in 4321 Ref No. 982341 •••• 5678',
      );
      expect(sanitized, 'PPI HOLDINGS INC');
      expect(sanitized, isNot(contains('1,425')));
      expect(sanitized, isNot(contains('4321')));
      expect(sanitized, isNot(contains('982341')));
      expect(sanitized, isNot(contains('5678')));
    });

    testWidgets(
      'PeopleView Batch Collect & Batch Settle Dialog render cleanly on 360x780 @ 1.15x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late SembastService service;
        final alice = Person(personId: 'alice', name: 'Alice Cruz');
        final bob = Person(personId: 'bob', name: 'Bob Santos');

        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'people_batch_ui_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);
          await service.savePerson(alice);
          await service.savePerson(bob);
          await service.saveReceipt(
            Receipt(
              receiptId: 'r1',
              name: 'Dinner',
              store: 'Manam',
              date: DateTime(2026, 11, 20),
              currency: '₱',
            ),
          );
          await service.saveItem(
            Item(
              itemId: 'i1',
              receiptId: 'r1',
              itemName: 'Sisig',
              itemPrice: 400.0,
              itemQty: 1,
              splitType: 'equal',
              assignedPersonIds: ['alice', 'bob'],
            ),
          );
        });

        late BuildContext hostContext;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              builder: (context, inner) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.15)),
                child: inner!,
              ),
              home: Builder(
                builder: (ctx) {
                  hostContext = ctx;
                  return const PeopleView(showEmbeddedFab: false);
                },
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        // Enter Batch Collect mode via checklist button
        await tester.tap(find.byTooltip('Batch collect'));
        await tester.pumpAndSettle();
        expect(find.text('Collect (2)'), findsOneWidget);

        // Open Batch Settle Dialog and verify Date Settled + Note render without overflow
        showBatchSettleBalanceDialog(
          hostContext,
          people: [alice, bob],
          itemCount: 2,
          netBalance: CurrencyTotals.fromMap(const {'₱': 400.0}),
        );
        await tester.pumpAndSettle();
        expect(find.text('Date Settled'), findsOneWidget);
        expect(find.text('Collect All'), findsOneWidget);
        Navigator.of(hostContext).pop();
        await tester.pumpAndSettle();
      },
    );

    test('semi-monthly (2x/month) & biweekly installment schedules generate exact due dates, clamp Feb, sum monthly due, and stay backward-compatible', () async {
      // 1. 12x 2x/month plan starting Dec 15, 2026 -> 6 calendar months ending May 30, 2027
      final payday15 = InstallmentPlan.generateMinis(
        totalAmount: 12000.0,
        termMonths: 12,
        firstDueDate: DateTime(2026, 12, 15),
        frequency: InstallmentFrequency.semiMonthly,
      );
      expect(payday15.length, 12);
      expect(payday15[0].dueDate, DateTime(2026, 12, 15));
      expect(payday15[1].dueDate, DateTime(2026, 12, 30));
      expect(payday15[2].dueDate, DateTime(2027, 1, 15));
      expect(payday15[3].dueDate, DateTime(2027, 1, 30));
      expect(payday15[4].dueDate, DateTime(2027, 2, 15));
      expect(payday15[5].dueDate, DateTime(2027, 2, 28)); // Feb clamped!
      expect(payday15[6].dueDate, DateTime(2027, 3, 15));
      expect(payday15[7].dueDate, DateTime(2027, 3, 30));
      expect(payday15[11].dueDate, DateTime(2027, 5, 30));
      expect(payday15.first.amount, closeTo(1000.0, 0.001));

      // 2. Starting on 2nd cutoff (Nov 30) alternates cleanly to 15th & 30th
      final payday30 = InstallmentPlan.generateMinis(
        totalAmount: 4000.0,
        termMonths: 4,
        firstDueDate: DateTime(2026, 11, 30),
        frequency: InstallmentFrequency.semiMonthly,
      );
      expect(payday30.map((m) => m.dueDate).toList(), [
        DateTime(2026, 11, 30),
        DateTime(2026, 12, 15),
        DateTime(2026, 12, 30),
        DateTime(2027, 1, 15),
      ]);

      // 3. Custom day pair (5th & 20th)
      final customPair = InstallmentPlan.generateMinis(
        totalAmount: 2000.0,
        termMonths: 4,
        firstDueDate: DateTime(2026, 12, 5),
        frequency: InstallmentFrequency.semiMonthly,
      );
      expect(customPair.map((m) => m.dueDate).toList(), [
        DateTime(2026, 12, 5),
        DateTime(2026, 12, 20),
        DateTime(2027, 1, 5),
        DateTime(2027, 1, 20),
      ]);

      // 4. Month-end anchor (Jan 31 -> 15th & month-end)
      final monthEnd = InstallmentPlan.generateMinis(
        totalAmount: 2500.0,
        termMonths: 5,
        firstDueDate: DateTime(2027, 1, 31),
        frequency: InstallmentFrequency.semiMonthly,
      );
      expect(monthEnd.map((m) => m.dueDate).toList(), [
        DateTime(2027, 1, 31),
        DateTime(2027, 2, 15),
        DateTime(2027, 2, 28),
        DateTime(2027, 3, 15),
        DateTime(2027, 3, 31),
      ]);

      // 5. Biweekly (every 14 days)
      final biweekly = InstallmentPlan.generateMinis(
        totalAmount: 1500.0,
        termMonths: 3,
        firstDueDate: DateTime(2026, 12, 1),
        frequency: InstallmentFrequency.biweekly,
      );
      expect(biweekly.map((m) => m.dueDate).toList(), [
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 15),
        DateTime(2026, 12, 29),
      ]);

      // 6. dueThroughMonthAmount sums BOTH unpaid semi-monthly minis in Dec
      final plan = InstallmentPlan(
        planId: 'p-semi',
        accountId: 'acc-bnpl',
        title: 'BNPL 12x',
        termMonths: 12,
        frequency: InstallmentFrequency.semiMonthly,
        totalAmount: 12000.0,
        minis: payday15,
      );
      expect(
        plan.dueThroughMonthAmount(DateTime(2026, 12, 10)),
        closeTo(2000.0, 0.001),
      );

      // 7. Round-trip & backward compatibility (legacy v1.0.0 map without frequency)
      final roundTrip = InstallmentPlan.fromMap(plan.toMap());
      expect(roundTrip.frequency, InstallmentFrequency.semiMonthly);

      final legacyMap = Map<String, dynamic>.from(plan.toMap())
        ..remove('frequency');
      final legacyPlan = InstallmentPlan.fromMap(legacyMap);
      expect(legacyPlan.frequency, InstallmentFrequency.monthly);

      // 8. Persists through InstallmentsController.createPlan
      final db = await databaseFactoryMemory.openDatabase(
        'semi_monthly_plan_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final service = await SembastService.createForTesting(db);
      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(() {
        container.dispose();
        db.close();
      });

      final bnpl = Account(
        accountId: 'bnpl-1',
        name: 'Sample BNPL',
        type: AccountType.creditCard,
        creditLimit: 20000.0,
      );
      await service.saveAccount(bnpl);

      final created = await container
          .read(installmentsControllerProvider.notifier)
          .createPlan(
            account: bnpl,
            title: 'Gadget 12x',
            totalAmount: 12000.0,
            termMonths: 12,
            firstDueDate: DateTime(2026, 12, 15),
            frequency: InstallmentFrequency.semiMonthly,
          );
      final stored = (await service.getInstallmentPlanById(created.planId))!;
      expect(stored.frequency, InstallmentFrequency.semiMonthly);
      expect(stored.minis.length, 12);
      expect(stored.minis.last.dueDate, DateTime(2027, 5, 30));
    });

    testWidgets(
      'AddInstallmentPlanSheet creates a 12x 2x/month plan at 360x780 @ 1.15x without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = await databaseFactoryMemory.openDatabase(
          'semi_monthly_sheet_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        late final SembastService service;
        await tester.runAsync(() async {
          service = await SembastService.createForTesting(db);
        });
        addTearDown(() => db.close());

        final bnpl = Account(
          accountId: 'bnpl-ui',
          name: 'Sample BNPL',
          type: AccountType.creditCard,
          creditLimit: 20000.0,
        );
        await tester.runAsync(() => service.saveAccount(bnpl));

        late BuildContext hostContext;
        InstallmentPlan? createdPlan;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              builder: (context, inner) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.15)),
                child: inner!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    hostContext = ctx;
                    return Center(
                      child: ElevatedButton(
                        onPressed: () async {
                          createdPlan = await showAddInstallmentPlanSheet(
                            hostContext,
                            account: bnpl,
                          );
                        },
                        child: const Text('Open'),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        // Scroll down to Payment Schedule (first drag expands DraggableScrollableSheet)
        final listView = find.byType(ListView).first;
        await tester.drag(listView, const Offset(0, -200));
        await tester.pumpAndSettle();
        await tester.drag(listView, const Offset(0, -250));
        await tester.pumpAndSettle();
        await tester.tap(find.text('2× / Month'));
        await tester.pumpAndSettle();
        expect(find.text('Number of Payments'), findsOneWidget);
        expect(find.text('12×'), findsOneWidget);

        await tester.tap(find.text('12×'));
        await tester.pumpAndSettle();

        // Scroll back up to Per Mini & Plan Title / Amount
        await tester.drag(listView, const Offset(0, 350));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Per Mini'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Plan Title'),
          'Laptop Loan',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Per-Payment Mini Amount (₱)'),
          '500',
        );
        await tester.pumpAndSettle();

        // Verify Save button reflects 12 x 500 = 6,000 left
        expect(find.textContaining('6,000'), findsWidgets);

        await tester.tap(find.textContaining('Save Plan'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        expect(createdPlan, isNotNull);
        expect(createdPlan!.frequency, InstallmentFrequency.semiMonthly);
        expect(createdPlan!.termMonths, 12);
        expect(createdPlan!.totalAmount, closeTo(6000.0, 0.001));
        expect(createdPlan!.minis.length, 12);
      },
    );

    test('AiInstallmentParser parses uneven bills, drops zero-balance rows, deduplicates overlapping screenshots, detects 2x/month, and merges follow-up scans', () {
      final rawJson = jsonEncode({
        'title': 'Sample PayLater Bills',
        'frequency': 'monthly',
        'currency': 'PHP',
        'totalPayable': 10000.0,
        'minis': [
          {'dueDate': '2026-12-16', 'amount': 0.0, 'paid': true},
          {'dueDate': '2027-06-16', 'amount': 2500.0, 'paid': false},
          {'dueDate': '2027-05-16', 'amount': 3500.0, 'paid': false},
          // Overlapping duplicate from second screenshot:
          {'dueDate': '2027-06-16', 'amount': 2500.0, 'paid': false},
        ],
        'note': 'Skipped 1 zero-balance month.',
      });

      final parsed = AiInstallmentParser.parseJsonResponse(rawJson);
      expect(parsed.title, 'Sample PayLater Bills');
      expect(parsed.currency, '₱');
      expect(parsed.frequency, InstallmentFrequency.monthly);
      expect(parsed.minis.length, 2);
      expect(parsed.minis[0].dueDate, DateTime(2027, 5, 16));
      expect(parsed.minis[0].amount, closeTo(3500.0, 0.001));
      expect(parsed.minis[1].dueDate, DateTime(2027, 6, 16));
      expect(parsed.minis[1].amount, closeTo(2500.0, 0.001));
      expect(parsed.hasUnaccountedTotal, isTrue);
      expect(parsed.missingFromTotalPayable, closeTo(4000.0, 0.001));

      // Merge second scrolling screenshot (with duplicate Jun 16 + new Jul 16)
      final merged = AiInstallmentParser.mergeMinis(
        [
          for (var i = 0; i < parsed.minis.length; i++)
            parsed.minis[i].toInstallmentMini(i + 1),
        ],
        [
          ParsedInstallmentMini(dueDate: DateTime(2027, 6, 16), amount: 2500.0),
          ParsedInstallmentMini(dueDate: DateTime(2027, 7, 16), amount: 4000.0),
        ],
      );
      expect(merged.length, 3);
      expect(merged.map((m) => m.index).toList(), [1, 2, 3]);
      expect(merged.map((m) => m.amount).toList(), [3500.0, 2500.0, 4000.0]);

      // Auto-detects semi-monthly cadence from 15th & 30th dates even if JSON
      // omits explicit frequency.
      final semiJson = jsonEncode({
        'title': 'BNPL 2x Plan',
        'minis': [
          {'dueDate': '2026-12-15', 'amount': 500.0, 'paid': false},
          {'dueDate': '2026-12-30', 'amount': 500.0, 'paid': false},
          {'dueDate': '2027-01-15', 'amount': 500.0, 'paid': false},
        ],
      });
      final semiParsed = AiInstallmentParser.parseJsonResponse(semiJson);
      expect(semiParsed.frequency, InstallmentFrequency.semiMonthly);
    });

    testWidgets(
      'AddInstallmentPlanSheet scans screenshot, merges Scan More, edits a mini amount, and saves uneven custom plan at 360x780 @ 1.15x',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = await databaseFactoryMemory.openDatabase(
          'ai_scan_sheet_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        late final SembastService service;
        await tester.runAsync(() async {
          service = await SembastService.createForTesting(db);
        });
        addTearDown(() => db.close());

        final bnpl = Account(
          accountId: 'bnpl-ai-ui',
          name: 'Sample PayLater',
          type: AccountType.creditCard,
          creditLimit: 30000.0,
        );
        await tester.runAsync(() => service.saveAccount(bnpl));

        var scanCall = 0;
        Future<ParsedInstallmentData?> fakeScan() async {
          scanCall++;
          if (scanCall == 1) {
            return ParsedInstallmentData(
              title: 'PayLater Upcoming',
              frequency: InstallmentFrequency.monthly,
              totalPayable: 10000.0,
              note: 'Skipped 2 zero-balance months.',
              minis: [
                ParsedInstallmentMini(
                  dueDate: DateTime(2027, 5, 16),
                  amount: 3500.0,
                ),
                ParsedInstallmentMini(
                  dueDate: DateTime(2027, 6, 16),
                  amount: 2500.0,
                ),
              ],
            );
          }
          // Second screenshot overlaps Jun 16 and adds Jul 16
          return ParsedInstallmentData(
            title: 'PayLater Upcoming',
            frequency: InstallmentFrequency.monthly,
            totalPayable: 10000.0,
            minis: [
              ParsedInstallmentMini(
                dueDate: DateTime(2027, 6, 16),
                amount: 2500.0,
              ),
              ParsedInstallmentMini(
                dueDate: DateTime(2027, 7, 16),
                amount: 4000.0,
              ),
            ],
          );
        }

        late BuildContext hostContext;
        InstallmentPlan? createdPlan;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              builder: (context, inner) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.15)),
                child: inner!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    hostContext = ctx;
                    return Center(
                      child: ElevatedButton(
                        onPressed: () async {
                          createdPlan = await showAddInstallmentPlanSheet(
                            hostContext,
                            account: bnpl,
                            scanOverride: fakeScan,
                          );
                        },
                        child: const Text('Open'),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        // 1st scan: 2 uneven minis (₱6,000 of ₱10,000 -> shows gap warning)
        await tester.tap(find.text('Upload'));
        await tester.pumpAndSettle();
        expect(find.textContaining('more below'), findsOneWidget);
        expect(find.text('Scan More'), findsOneWidget);

        // 2nd scan (merge): adds Jul 16 ₱4,000 & deduplicates Jun 16 -> matches ₱10,000!
        await tester.tap(find.text('Scan More'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Matches'), findsOneWidget);

        // Manually edit Mini 3 from 4,000 -> 4,200
        final listView = find.byType(ListView).first;
        await tester.dragUntilVisible(
          find.byTooltip('Edit mini 3'),
          listView,
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Edit mini 3'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Mini Amount (₱)'),
          '4200',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        // Save uneven custom plan (3,500 + 2,500 + 4,200 = 10,200)
        await tester.tap(find.textContaining('Save Plan'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        expect(createdPlan, isNotNull);
        expect(createdPlan!.title, 'PayLater Upcoming');
        expect(createdPlan!.termMonths, 3);
        expect(createdPlan!.totalAmount, closeTo(10200.0, 0.001));
        expect(createdPlan!.minis.map((m) => m.amount).toList(), [
          3500.0,
          2500.0,
          4200.0,
        ]);
        expect(createdPlan!.minis.map((m) => m.dueDate).toList(), [
          DateTime(2027, 5, 16),
          DateTime(2027, 6, 16),
          DateTime(2027, 7, 16),
        ]);
      },
    );

    test('installment interest excluded from credit limit keeps Available Credit accurate across creation, partial payment, full payoff, and unmark', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'excluded_interest_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final service = await SembastService.createForTesting(db);
      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(() {
        container.dispose();
        db.close();
      });

      final bnpl = Account(
        accountId: 'bnpl-interest',
        name: 'PayLater Card',
        type: AccountType.creditCard,
        creditLimit: 50000.0,
      );
      final wallet = Account(
        accountId: 'wallet-interest',
        name: 'Main Wallet',
        type: AccountType.ewallet,
        openingBalance: 20000.0,
      );
      await service.saveAccount(bnpl);
      await service.saveAccount(wallet);

      // Total Payable = ₱15,000 (3 x ₱5,000), Principal / Used Credit = ₱12,000
      // (₱3,000 interest = 20% excluded from credit limit).
      final ratio = InstallmentPlan.computeExcludedInterestRatio(
        unpaidPayable: 15000.0,
        principalUsedCredit: 12000.0,
      );
      expect(ratio, closeTo(0.20, 0.0001));

      final instCtrl = container.read(installmentsControllerProvider.notifier);
      final plan = await instCtrl.createPlan(
        account: bnpl,
        title: 'Multi-Order Bills',
        totalAmount: 15000.0,
        termMonths: 3,
        firstDueDate: DateTime(2027, 5, 16),
        excludedInterestRatio: ratio,
      );

      Future<AccountBalance> readBnpl() async {
        final all = await container.read(accountsControllerProvider.future);
        return all.firstWhere((b) => b.account.accountId == bnpl.accountId);
      }

      // 1. Creation: Total Owed = 15,000, Credit Used = 12,000, Avail = 38,000
      var bal = await readBnpl();
      expect(bal.amountOwed, closeTo(15000.0, 0.01));
      expect(bal.interestExcludedFromLimit, closeTo(3000.0, 0.01));
      expect(bal.creditUsed, closeTo(12000.0, 0.01));
      expect(bal.availableCredit, closeTo(38000.0, 0.01));
      expect(bal.utilizationFraction, closeTo(0.24, 0.001));

      // 2. Pay Mini 1 (₱5,000): Owed -> 10,000, Credit Used -> 8,000, Avail -> 42,000
      await instCtrl.payMini(
        plan: plan,
        miniIndex: 1,
        fromAccountId: wallet.accountId,
      );
      bal = await readBnpl();
      expect(bal.amountOwed, closeTo(10000.0, 0.01));
      expect(bal.creditUsed, closeTo(8000.0, 0.01));
      expect(bal.availableCredit, closeTo(42000.0, 0.01));

      // 3. Partial advance payment of ₱2,500 on Mini 2: Owed -> 7,500, Avail -> 44,000
      var reloaded = (await service.getInstallmentPlanById(plan.planId))!;
      await instCtrl.payMiniPartial(
        plan: reloaded,
        miniIndex: 2,
        amountPaid: 2500.0,
        fromAccountId: wallet.accountId,
      );
      bal = await readBnpl();
      expect(bal.amountOwed, closeTo(7500.0, 0.01));
      expect(bal.creditUsed, closeTo(6000.0, 0.01));
      expect(bal.availableCredit, closeTo(44000.0, 0.01));

      // 4. Finish Mini 2 (₱2,500 left) + Mini 3 (₱5,000): Owed -> 0, Avail -> 50,000
      reloaded = (await service.getInstallmentPlanById(plan.planId))!;
      await instCtrl.payMini(
        plan: reloaded,
        miniIndex: 2,
        fromAccountId: wallet.accountId,
      );
      reloaded = (await service.getInstallmentPlanById(plan.planId))!;
      await instCtrl.payMini(
        plan: reloaded,
        miniIndex: 3,
        fromAccountId: wallet.accountId,
      );
      bal = await readBnpl();
      expect(bal.amountOwed, closeTo(0.0, 0.01));
      expect(bal.creditUsed, closeTo(0.0, 0.01));
      expect(bal.availableCredit, closeTo(50000.0, 0.01));

      // 5. Unmark Mini 3 -> cleanly reverts Owed to 5,000 & Avail to 46,000
      reloaded = (await service.getInstallmentPlanById(plan.planId))!;
      await instCtrl.unmarkMiniPaid(plan: reloaded, miniIndex: 3);
      bal = await readBnpl();
      expect(bal.amountOwed, closeTo(5000.0, 0.01));
      expect(bal.creditUsed, closeTo(4000.0, 0.01));
      expect(bal.availableCredit, closeTo(46000.0, 0.01));

      // 6. AiInstallmentParser extracts usedCredit alongside totalPayable
      final parsed = AiInstallmentParser.parseJsonResponse(
        jsonEncode({
          'title': 'PayLater Bills',
          'frequency': 'monthly',
          'totalPayable': 15000.0,
          'usedCredit': 12000.0,
          'minis': [
            {'dueDate': '2027-05-16', 'amount': 5000.0, 'paid': false},
            {'dueDate': '2027-06-16', 'amount': 5000.0, 'paid': false},
            {'dueDate': '2027-07-16', 'amount': 5000.0, 'paid': false},
          ],
        }),
      );
      expect(parsed.usedCredit, closeTo(12000.0, 0.001));
    });

    test('NotificationParser captures verified bank/wallet SMS alerts, dedupes with app push, and ignores personal texts', () {
      final ts = DateTime(2026, 11, 29, 0, 45).millisecondsSinceEpoch;

      // 1. Maya SMS via Google Messages (ellipsized `text`, full `bigText` from EXTRA_MESSAGES)
      final mayaSms = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleMessagesPackage,
          title: 'Maya',
          text: 'You paid PHP350.00 at GRAB using card e...',
          bigText: 'You paid PHP350.00 at GRAB using card ending in 4321. Ref 998877.',
          postTimeMillis: ts,
        ),
      );
      expect(mayaSms, isNotNull);
      expect(mayaSms!.packageName, SupportedFinanceApp.mayaPackage);
      expect(mayaSms.type, TransactionType.expense);
      expect(mayaSms.amount, closeTo(350.0, 0.001));
      expect(mayaSms.currency, '₱');
      expect(mayaSms.merchant, 'GRAB');
      expect(mayaSms.lastFourDigits, '4321');

      // 2. Cross-channel dedupe: Maya app push within 2 minutes yields identical dedupeKey
      final mayaPush = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Payment Successful',
          text: 'You paid ₱350.00 at GRAB using card ending in 4321.',
          postTimeMillis: ts + 15000,
        ),
      );
      expect(mayaPush, isNotNull);
      expect(mayaPush!.dedupeKey, mayaSms.dedupeKey);

      // 3. AccountMatcher matches Maya Card by lastFourDigits from SMS
      final accounts = [
        Account(
          accountId: 'acc_maya_wallet',
          name: 'Maya Wallet',
          type: AccountType.ewallet,
          openingBalance: 1000,
        ),
        Account(
          accountId: 'acc_maya_card',
          name: 'Maya Card',
          type: AccountType.creditCard,
          creditLimit: 20000,
          lastFourDigits: '4321',
        ),
      ];
      final matched = AccountMatcher.match(
        parsed: mayaSms,
        activeAccounts: accounts,
      );
      expect(matched?.accountId, 'acc_maya_card');

      // 4. Privacy gate: personal SMS via Google Messages or System SMS is strictly rejected
      final personalSms = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleMessagesPackage,
          title: 'Alex',
          text: 'You paid PHP500.00 at Dinner right?',
          postTimeMillis: ts,
        ),
      );
      expect(personalSms, isNull);

      final unknownNumberSms = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.systemSmsPackage,
          title: '+639171234567',
          text: 'Sent you PHP 1,000.00 already!',
          postTimeMillis: ts,
        ),
      );
      expect(unknownNumberSms, isNull);

      // 5. Other verified bank/wallet SMS senders resolve cleanly
      final bpiSms = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleMessagesPackage,
          title: 'BPI',
          text: 'Your BPI card ending in 8899 was used for PHP 1,250.00 at MERCURY DRUG.',
          postTimeMillis: ts,
        ),
      );
      expect(bpiSms, isNotNull);
      expect(bpiSms!.packageName, SupportedFinanceApp.bpiPackage);
      expect(bpiSms.amount, closeTo(1250.0, 0.001));
      expect(bpiSms.lastFourDigits, '8899');
      expect(bpiSms.merchant, 'MERCURY DRUG');

      final gcashSms = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.systemSmsPackage,
          title: 'GCash',
          text: 'You have paid PHP 420.00 to JOLLIBEE.',
          postTimeMillis: ts,
        ),
      );
      expect(gcashSms, isNotNull);
      expect(gcashSms!.packageName, SupportedFinanceApp.gcashPackage);
      expect(gcashSms.amount, closeTo(420.0, 0.001));
      expect(gcashSms.merchant, 'JOLLIBEE');
    });

    test('NotificationParser captures MayaSavings transactional OTP SMS transfers while dropping plain OTPs', () {
      final ts = DateTime(2026, 11, 30, 11, 35).millisecondsSinceEpoch;

      // 1. MayaSavings -> Maya Wallet OTP safety check SMS
      final toMayaWallet = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleMessagesPackage,
          title: 'MayaSavings',
          text:
              "OTP SAFETY CHECK: You're sending PHP 2000.00 to Maya Wallet ending in 3055. If you're sure it's safe, use OTP 745173. NEVER SHARE YOUR OTP. Not you? Call 8845-7788.",
          postTimeMillis: ts,
        ),
      );
      expect(toMayaWallet, isNotNull);
      expect(toMayaWallet!.packageName, SupportedFinanceApp.mayaPackage);
      expect(toMayaWallet.type, TransactionType.transfer);
      expect(toMayaWallet.amount, closeTo(2000.0, 0.001));
      expect(toMayaWallet.currency, '₱');
      expect(toMayaWallet.merchant, 'Maya Savings → Maya Wallet');
      expect(toMayaWallet.sourceAccountHint, 'maya savings');
      expect(toMayaWallet.destinationAccountHint, 'maya wallet');
      expect(toMayaWallet.lastFourDigits, '3055');

      // 2. MayaSavings -> BDO Unibank multiline OTP SMS (with duplicated "PHP PHP")
      final toBdo = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleMessagesPackage,
          title: 'MayaSavings',
          text:
              "You're transferring PHP PHP 5000.00 to BDO Unibank, Inc. account ending in 1245.\n\nIf you're sure it's safe, use OTP 391825.\n\nNEVER SHARE YOUR OTP. Not you? Call +632 8845-7788 now.",
          postTimeMillis: ts + 60000,
        ),
      );
      expect(toBdo, isNotNull);
      expect(toBdo!.packageName, SupportedFinanceApp.mayaPackage);
      expect(toBdo.type, TransactionType.transfer);
      expect(toBdo.amount, closeTo(5000.0, 0.001));
      expect(toBdo.currency, '₱');
      expect(toBdo.merchant, 'Maya Savings → BDO Unibank');
      expect(toBdo.sourceAccountHint, 'Maya Savings');
      expect(toBdo.destinationAccountHint, 'BDO Unibank');
      expect(toBdo.lastFourDigits, '1245');

      // 3. AccountMatcher maps MayaSavings source and exact destination accounts
      final accounts = [
        Account(
          accountId: 'acc_maya_savings',
          name: 'Maya Savings',
          type: AccountType.bank,
          openingBalance: 10000,
        ),
        Account(
          accountId: 'acc_maya_wallet',
          name: 'Maya Wallet',
          type: AccountType.ewallet,
          openingBalance: 1000,
          lastFourDigits: '3055',
        ),
        Account(
          accountId: 'acc_bdo_other',
          name: 'BDO Payroll',
          type: AccountType.bank,
          openingBalance: 2000,
          lastFourDigits: '9999',
        ),
        Account(
          accountId: 'acc_bdo_1245',
          name: 'BDO Savings',
          type: AccountType.bank,
          openingBalance: 5000,
          lastFourDigits: '1245',
        ),
      ];

      final walletTransferMatch = AccountMatcher.matchTransferAccounts(
        parsed: toMayaWallet,
        activeAccounts: accounts,
      );
      expect(walletTransferMatch.source?.accountId, 'acc_maya_savings');
      expect(walletTransferMatch.destination?.accountId, 'acc_maya_wallet');

      final bdoTransferMatch = AccountMatcher.matchTransferAccounts(
        parsed: toBdo,
        activeAccounts: accounts,
      );
      expect(bdoTransferMatch.source?.accountId, 'acc_maya_savings');
      expect(bdoTransferMatch.destination?.accountId, 'acc_bdo_1245');

      // 4. Plain non-transactional OTPs (including "OTP 654321" which ends in P)
      //    are still dropped
      final plainOtp = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleMessagesPackage,
          title: 'MayaSavings',
          text:
              'Your OTP is 654321. NEVER SHARE YOUR OTP. Not you? Call 8845-7788.',
          postTimeMillis: ts,
        ),
      );
      expect(plainOtp, isNull);

      final otpWithoutAmount = NotificationParser.parse(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleMessagesPackage,
          title: 'MayaSavings',
          text:
              'Use OTP 654321 to confirm your transfer. NEVER SHARE YOUR OTP.',
          postTimeMillis: ts,
        ),
      );
      expect(otpWithoutAmount, isNull);
    });

    test('MonthlyDueSummary scopes Home owed strictly to current month bills & splits', () {
      final now = DateTime(2026, 11, 20);
      final plan = InstallmentPlan(
        planId: 'p1',
        accountId: 'cc1',
        title: 'Phone Split',
        currency: '₱',
        termMonths: 4,
        totalAmount: 4000,
        minis: [
          // Paid in Nov
          InstallmentMini(
            index: 1,
            amount: 1000,
            dueDate: DateTime(2026, 11, 2),
            paid: true,
          ),
          // Partially paid in Nov (400 paid, 600 remaining)
          InstallmentMini(
            index: 2,
            amount: 1000,
            dueDate: DateTime(2026, 11, 16),
            paidAmount: 400,
          ),
          // Future months (Dec & Jan) must NOT inflate Nov's due total
          InstallmentMini(
            index: 3,
            amount: 1000,
            dueDate: DateTime(2026, 12, 1),
          ),
          InstallmentMini(
            index: 4,
            amount: 1000,
            dueDate: DateTime(2027, 1, 1),
          ),
        ],
      );

      final internetBill = RecurringRule(
        ruleId: 'r1',
        title: 'Fiber Internet',
        type: TransactionType.expense,
        amount: 1500,
        currency: '₱',
        nextDueDate: DateTime(2026, 11, 25),
      );
      final salaryIncome = RecurringRule(
        ruleId: 'r2',
        title: 'Payroll',
        type: TransactionType.income,
        amount: 25000,
        currency: '₱',
        nextDueDate: DateTime(2026, 11, 30),
      );

      final due = MonthlyDueSummary.compute(
        installmentPlans: [plan],
        recurringRules: [internetBill, salaryIncome],
        splitsYouOwe: 250.0,
        currency: '₱',
        now: now,
      );

      // Total for Nov = 1000 (paid) + 1000 (partial) + 1500 (bill) + 250 (splits)
      expect(due.totalForMonth, closeTo(3750.0, 0.01));
      expect(due.paidForMonth, closeTo(1400.0, 0.01));
      // Remaining due = 600 + 1500 + 250 = 2350 (Dec/Jan minis & income excluded!)
      expect(due.remainingDue, closeTo(2350.0, 0.01));
      expect(due.totalBillsCount, 3);
      expect(due.paidBillsCount, 1);
      expect(due.unpaidBillsCount, 2);
    });

    test('PH brand color presets, Account showOnHome filtering, and drag-reorder sortOrder persist cleanly', () async {
      expect(Account.colorPresets.length, greaterThanOrEqualTo(25));
      expect(Account.suggestColorForName('GCash'), 0xFF007DFE);
      expect(Account.suggestColorForName('Maya Wallet'), 0xFF28B463);
      expect(Account.suggestColorForName('Maya Black'), 0xFF1F2937);
      expect(Account.suggestColorForName('BPI Visa'), 0xFFB11116);
      expect(Account.suggestColorForName('Atome Card'), 0xFFC4D600);
      expect(Account.suggestColorForName('GoTyme Savings'), 0xFF00B8C4);
      expect(Account.colorNameFor(0xFF007DFE), 'GCash Blue');

      final memDb = await databaseFactoryMemory.openDatabase(
        'accounts_manage_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(memDb.close);
      final service = await SembastService.createForTesting(memDb);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(accountsControllerProvider.notifier);
      final gcash = await ctrl.addAccount(
        name: 'GCash',
        type: AccountType.ewallet,
        currency: '₱',
        colorValue: 0xFF007DFE,
      );
      final maya = await ctrl.addAccount(
        name: 'Maya',
        type: AccountType.ewallet,
        currency: '₱',
        colorValue: 0xFF28B463,
      );
      final bpi = await ctrl.addAccount(
        name: 'BPI Visa',
        type: AccountType.creditCard,
        currency: '₱',
        creditLimit: 50000,
        colorValue: 0xFFB11116,
        showOnHome: false,
      );

      // Reorder: Maya -> GCash -> BPI -> Cash
      final cash = (await service.getActiveAccounts()).firstWhere(
        (a) => a.accountId == Account.defaultCashId,
      );
      await ctrl.reorderAccounts([maya, gcash, bpi, cash]);

      final ordered = await service.getActiveAccounts();
      expect(ordered.map((a) => a.name).toList(), [
        'Maya',
        'GCash',
        'BPI Visa',
        'Cash',
      ]);
      expect(ordered[2].showOnHome, isFalse);

      // Toggle visibility on Home
      await ctrl.setShowOnHome(cash, false);
      final reloaded = await service.getActiveAccounts();
      expect(reloaded.where((a) => a.showOnHome).map((a) => a.name).toList(), [
        'Maya',
        'GCash',
      ]);

      // Round-trip serialization preserves sortOrder & showOnHome
      final restored = Account.fromMap(reloaded[2].toMap());
      expect(restored.sortOrder, 2);
      expect(restored.showOnHome, isFalse);
    });

    testWidgets(
      'DashboardView hides unselected wallets while ManageAccountsView displays and toggles them',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late SembastService service;
        await tester.runAsync(() async {
          final memDb = await databaseFactoryMemory.openDatabase(
            'manage_ui_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(memDb.close);
          service = await SembastService.createForTesting(memDb);
          await service.saveAccount(
            Account(
              accountId: 'acc-gcash',
              name: 'GCash Main',
              type: AccountType.ewallet,
              colorValue: 0xFF007DFE,
              showOnHome: true,
              sortOrder: 0,
            ),
          );
          await service.saveAccount(
            Account(
              accountId: 'acc-hidden-cc',
              name: 'Hidden Backup Card',
              type: AccountType.creditCard,
              creditLimit: 40000,
              colorValue: 0xFFB11116,
              showOnHome: false,
              sortOrder: 1,
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: const MaterialApp(home: DashboardView()),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        expect(find.text('GCash Main'), findsOneWidget);
        expect(find.text('Hidden Backup Card'), findsNothing);
        expect(find.text('Manage'), findsOneWidget);

        // Open ManageAccountsView (defaults to By Source)
        await tester.tap(find.text('Manage'));
        await tester.pumpAndSettle();

        expect(find.byType(ManageAccountsView), findsOneWidget);
        expect(find.text('GCash'), findsOneWidget);
        expect(find.text('Hidden Backup Card'), findsOneWidget);
        expect(find.textContaining('shown on Home'), findsOneWidget);

        // Switch to All Cards tab
        await tester.tap(find.textContaining('All ('));
        await tester.pumpAndSettle();
        expect(find.text('GCash Main'), findsOneWidget);
        expect(find.text('Hidden Backup Card'), findsOneWidget);
      },
    );

    testWidgets(
      'Sources group Maya Wallet, Savings, Landers CC & Black CC under Maya and HomeWidgetService emits dailyPercent & monthlyDue',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Inference & explicit sourceName checks
        expect(Account.inferSourceName('Maya Wallet'), 'Maya');
        expect(Account.inferSourceName('Landers CC'), 'Maya');
        expect(Account.inferSourceName('BPI Visa'), 'BPI');
        final blackCard = Account(
          accountId: 'maya-black',
          name: 'Black CC',
          type: AccountType.creditCard,
          sourceName: 'Maya',
          lastFourDigits: '9988',
        );
        expect(blackCard.effectiveSourceName, 'Maya');
        expect(blackCard.subtitleWithSource, 'Maya · Credit Card •••• 9988');
        expect(Account.fromMap(blackCard.toMap()).sourceName, 'Maya');

        late SembastService service;
        await tester.runAsync(() async {
          final memDb = await databaseFactoryMemory.openDatabase(
            'sources_maya_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(memDb.close);
          service = await SembastService.createForTesting(memDb);

          await service.saveAccountsBatch([
            Account(
              accountId: 'm-wallet',
              name: 'Maya Wallet',
              type: AccountType.ewallet,
              sourceName: 'Maya',
              colorValue: 0xFF28B463,
              sortOrder: 0,
            ),
            Account(
              accountId: 'm-savings',
              name: 'Savings',
              type: AccountType.bank,
              sourceName: 'Maya',
              colorValue: 0xFF28B463,
              sortOrder: 1,
            ),
            Account(
              accountId: 'm-landers',
              name: 'Landers CC',
              type: AccountType.creditCard,
              sourceName: 'Maya',
              creditLimit: 30000,
              colorValue: 0xFF28B463,
              sortOrder: 2,
            ),
            Account(
              accountId: 'm-black',
              name: 'Black CC',
              type: AccountType.creditCard,
              sourceName: 'Maya',
              creditLimit: 50000,
              colorValue: 0xFF1F2937,
              sortOrder: 3,
            ),
          ]);
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: const MaterialApp(home: ManageAccountsView()),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pumpAndSettle();

        // Maya source card shows count badge '4' and navigates into SourceAccountsView
        expect(find.text('Maya'), findsOneWidget);
        expect(find.text('4'), findsOneWidget);

        await tester.tap(find.text('Maya'));
        await tester.pumpAndSettle();

        expect(find.byType(SourceAccountsView), findsOneWidget);
        expect(find.text('Maya Wallet'), findsOneWidget);
        expect(find.text('Savings'), findsOneWidget);
        expect(find.text('Landers CC'), findsOneWidget);
        expect(find.text('Black CC'), findsOneWidget);

        // Verify HomeWidgetService emits dailyPercent & monthlyDue cleanly
        final now = DateTime(2026, 11, 29);
        final snap = HomeWidgetService.buildSnapshotJson(
          dashboard: DashboardSummary(
            people: const [],
            balancesByPerson: const {},
            unpaidItemCountsByPerson: const {},
            grandTotal: const CurrencyTotals.empty(),
            myShare: const CurrencyTotals.empty(),
            todaySpending: CurrencyTotals.fromMap({'₱': 260.0}),
            primaryCurrency: '₱',
            recentReceipts: const [],
            receiptTotals: const {},
            receiptItemCounts: const {},
            receiptUntaggedCounts: const {},
            untaggedCount: 0,
          ),
          accounts: [
            AccountBalance(account: blackCard, currentBalance: -15000.0),
          ],
          defaultCurrency: '₱',
          dailyLimit: 700.0,
          installments: [
            InstallmentPlan(
              planId: 'p-nov',
              accountId: 'maya-black',
              title: 'Split',
              currency: '₱',
              termMonths: 3,
              totalAmount: 3000,
              minis: [
                InstallmentMini(
                  index: 1,
                  amount: 1000,
                  dueDate: DateTime(2026, 11, 30),
                ),
                InstallmentMini(
                  index: 2,
                  amount: 1000,
                  dueDate: DateTime(2026, 12, 30),
                ),
              ],
            ),
          ],
          now: now,
        );
        final decoded = jsonDecode(snap) as Map<String, dynamic>;
        expect(decoded['dailyPercent'], 37);
        expect(decoded['dailyRatio'], closeTo(0.3714, 0.001));
        expect(decoded['monthlyDue'], closeTo(1000.0, 0.01));
        expect(decoded['monthlyDueCompact'], '₱1k');
      },
    );

    testWidgets(
      'FinanceView shows only last 10 movements, colors negative movements red, and opens ActivityView for full history',
      (tester) async {
        // Unit check: movement classification & red color for negative movements
        final expenseItem = FinanceFeedItem(
          id: 'e1',
          kind: FinanceFeedKind.expense,
          title: 'Coffee',
          subtitle: 'Food',
          date: DateTime(2026, 11, 29),
          amount: 180,
          currency: '₱',
        );
        final incomeItem = FinanceFeedItem(
          id: 'i1',
          kind: FinanceFeedKind.income,
          title: 'Salary',
          subtitle: 'Maya',
          date: DateTime(2026, 11, 29),
          amount: 5000,
          currency: '₱',
        );
        final transferItem = FinanceFeedItem(
          id: 't1',
          kind: FinanceFeedKind.transfer,
          title: 'Card Payment',
          subtitle: 'Maya → Black CC',
          date: DateTime(2026, 11, 29),
          amount: 1200,
          currency: '₱',
        );
        final negAdjItem = FinanceFeedItem(
          id: 'a1',
          kind: FinanceFeedKind.adjustment,
          title: 'Reconcile',
          subtitle: 'Ledger · Maya',
          date: DateTime(2026, 11, 29),
          amount: -250,
          currency: '₱',
        );

        expect(expenseItem.isMovement, isTrue);
        expect(expenseItem.isNegative, isTrue);
        expect(transferItem.isMovement, isTrue);
        expect(transferItem.isNegative, isFalse);
        expect(incomeItem.isMovement, isTrue);
        expect(incomeItem.isPositive, isTrue);
        expect(negAdjItem.isMovement, isFalse);
        expect(negAdjItem.isNegative, isTrue);

        expect(
          ActivityFeedTile.amountColorFor(
            expenseItem,
            brightness: Brightness.dark,
            neutralColor: Colors.white,
          ),
          ActivityFeedTile.negativeDark,
        );
        expect(
          ActivityFeedTile.amountColorFor(
            negAdjItem,
            brightness: Brightness.light,
            neutralColor: Colors.black,
          ),
          ActivityFeedTile.negativeLight,
        );
        expect(
          ActivityFeedTile.amountColorFor(
            incomeItem,
            brightness: Brightness.dark,
            neutralColor: Colors.white,
          ),
          ActivityFeedTile.positiveDark,
        );
        expect(
          ActivityFeedTile.amountColorFor(
            transferItem,
            brightness: Brightness.dark,
            neutralColor: Colors.white,
          ),
          Colors.white,
        );

        // Widget check: 12 movements + 1 adjustment -> FinanceView shows only last 10 movements
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late SembastService service;
        final now = DateTime.now();
        final baseDay = DateTime(now.year, now.month, 1, 9, 0);

        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'activity_page_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          await service.saveAccount(
            Account(
              accountId: 'acc-maya',
              name: 'Maya Wallet',
              type: AccountType.ewallet,
              currency: '₱',
            ),
          );
          await service.saveAccount(
            Account(
              accountId: 'acc-bpi',
              name: 'BPI Savings',
              type: AccountType.bank,
              currency: '₱',
            ),
          );

          // Add 12 movements (10 expenses + 2 transfers) with ascending timestamps
          for (var i = 1; i <= 12; i++) {
            final isTransfer = i == 11 || i == 12;
            await service.saveTransaction(
              FinanceTransaction(
                txId: 'mv-$i',
                type: isTransfer
                    ? TransactionType.transfer
                    : TransactionType.expense,
                amount: 100.0 * i,
                currency: '₱',
                accountId: 'acc-maya',
                toAccountId: isTransfer ? 'acc-bpi' : null,
                title: 'Movement $i',
                date: baseDay.add(Duration(hours: i)),
              ),
            );
          }

          // Add a ledger adjustment newer than all movements — must NOT appear in last-10 movements
          await service.saveTransaction(
            FinanceTransaction(
              txId: 'adj-open',
              type: TransactionType.adjustment,
              amount: -50.0,
              currency: '₱',
              accountId: 'acc-maya',
              title: 'Opening Balance Hold',
              date: baseDay.add(const Duration(hours: 20)),
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const FinanceView(),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        // Scroll down to Recent Activity
        await tester.scrollUntilVisible(
          find.text('Recent Activity'),
          400,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        // Must show exactly 10 ActivityFeedTile rows (newest 12 down to 3)
        // and exclude Opening Balance adjustment + movements 1 & 2
        expect(find.byType(ActivityFeedTile), findsNWidgets(10));
        expect(
          find.descendant(
            of: find.byType(ActivityFeedTile),
            matching: find.text('Movement 12'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ActivityFeedTile),
            matching: find.text('Movement 10'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ActivityFeedTile),
            matching: find.text('Opening Balance Hold'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(ActivityFeedTile),
            matching: find.text('Movement 2'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(ActivityFeedTile),
            matching: find.text('Movement 1'),
          ),
          findsNothing,
        );

        // Verify negative movement amount text is colored red
        final expenseAmountFinder = find.descendant(
          of: find.byType(ActivityFeedTile),
          matching: find.text('-₱1,000.00'),
        );
        await tester.scrollUntilVisible(
          expenseAmountFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        final expenseText = tester.widget<Text>(expenseAmountFinder);
        expect(expenseText.style?.color, ActivityFeedTile.negativeDark);

        // Tap "See all 12 movements" footer to open the dedicated ActivityView page
        final seeAllFinder = find.text('See all 12 movements');
        await tester.scrollUntilVisible(
          seeAllFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(seeAllFinder);
        await tester.pumpAndSettle();

        expect(find.byType(ActivityView), findsOneWidget);
        expect(find.text('12 entries'), findsOneWidget);

        // Older movement 1 is visible on ActivityView
        await tester.scrollUntilVisible(
          find.text('Movement 1'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Movement 1'), findsOneWidget);
      },
    );

    testWidgets(
      'DuesView groups monthly dues by Source and opens from Home Due card',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final dueDate = DateTime(now.year, now.month, 25);
        final nextMonth = DateTime(now.year, now.month + 1, 1);

        final mayaLanders = Account(
          accountId: 'acc-maya-landers',
          name: 'Landers CC',
          sourceName: 'Maya',
          type: AccountType.creditCard,
          currency: '₱',
          colorValue: 0xFF00B14F,
        );
        final mayaBlack = Account(
          accountId: 'acc-maya-black',
          name: 'Black CC',
          sourceName: 'Maya',
          type: AccountType.creditCard,
          currency: '₱',
          colorValue: 0xFF1F2937,
        );
        final atomeCard = Account(
          accountId: 'acc-atome',
          name: 'Atome Card',
          sourceName: 'Atome',
          type: AccountType.creditCard,
          currency: '₱',
          colorValue: 0xFFF59E0B,
        );

        final planLanders = InstallmentPlan(
          planId: 'plan-landers',
          accountId: mayaLanders.accountId,
          title: 'Grocery Split',
          currency: '₱',
          termMonths: 3,
          totalAmount: 3000,
          minis: [
            InstallmentMini(index: 1, amount: 1000, dueDate: dueDate),
            InstallmentMini(
              index: 2,
              amount: 1000,
              dueDate: DateTime(nextMonth.year, nextMonth.month, 25),
            ),
          ],
        );
        final planBlack = InstallmentPlan(
          planId: 'plan-black',
          accountId: mayaBlack.accountId,
          title: 'Laptop Installment',
          currency: '₱',
          termMonths: 6,
          totalAmount: 15000,
          minis: [
            InstallmentMini(
              index: 1,
              amount: 2500,
              dueDate: dueDate,
              paid: true,
            ),
          ],
        );
        final planAtome = InstallmentPlan(
          planId: 'plan-atome',
          accountId: atomeCard.accountId,
          title: 'Sneakers 3-Pay',
          currency: '₱',
          termMonths: 3,
          totalAmount: 4500,
          minis: [InstallmentMini(index: 1, amount: 1500, dueDate: dueDate)],
        );
        final recurringFiber = RecurringRule(
          ruleId: 'rec-fiber',
          title: 'PLDT Fiber',
          type: TransactionType.expense,
          amount: 1699,
          currency: '₱',
          accountId: mayaLanders.accountId,
          frequency: RecurringFrequency.monthly,
          nextDueDate: dueDate,
        );

        // Unit check on MonthlyDuesSnapshot grouping & future projection
        final currentSnap = MonthlyDuesSnapshot.compute(
          month: DateTime(now.year, now.month),
          installmentPlans: [planLanders, planBlack, planAtome],
          recurringRules: [recurringFiber],
          accountsMap: {
            mayaLanders.accountId: mayaLanders,
            mayaBlack.accountId: mayaBlack,
            atomeCard.accountId: atomeCard,
          },
          splitsYouOwe: 350,
          currency: '₱',
          now: now,
        );
        expect(currentSnap.bySource.length, 3); // Maya, Atome, Friends & Splits
        expect(currentSnap.bySource.first.sourceName, 'Maya');
        expect(currentSnap.bySource.first.remainingAmount, closeTo(2699, 0.01));
        expect(currentSnap.bySource.first.paidAmount, closeTo(2500, 0.01));
        expect(currentSnap.remainingAmount, closeTo(4549, 0.01));

        // Future month projects recurring bills + next month's installment mini
        final nextSnap = MonthlyDuesSnapshot.compute(
          month: nextMonth,
          installmentPlans: [planLanders, planBlack, planAtome],
          recurringRules: [recurringFiber],
          accountsMap: {
            mayaLanders.accountId: mayaLanders,
            mayaBlack.accountId: mayaBlack,
            atomeCard.accountId: atomeCard,
          },
          splitsYouOwe: 350,
          currency: '₱',
          now: now,
        );
        expect(nextSnap.bySource.length, 1);
        expect(nextSnap.bySource.first.sourceName, 'Maya');
        expect(nextSnap.remainingAmount, closeTo(2699, 0.01));

        // Widget test: Home -> tap Due card -> DuesView displays sources & toggles
        late SembastService service;
        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'dues_page_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          await service.saveAccount(mayaLanders);
          await service.saveAccount(mayaBlack);
          await service.saveAccount(atomeCard);
          await service.saveInstallmentPlan(planLanders);
          await service.saveInstallmentPlan(planBlack);
          await service.saveInstallmentPlan(planAtome);
          await service.saveRecurringRule(recurringFiber);
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const DashboardView(),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        // Tap the Home "Due · <Month>" KPI card
        await tester.tap(find.textContaining('Due · '));
        await tester.pumpAndSettle();

        expect(find.byType(DuesView), findsOneWidget);
        expect(find.text('Monthly Dues'), findsOneWidget);
        expect(find.text('Maya'), findsOneWidget);
        expect(find.text('Atome'), findsOneWidget);
        expect(find.text('Grocery Split'), findsOneWidget);
        expect(find.text('PLDT Fiber'), findsOneWidget);
        expect(find.text('Sneakers 3-Pay'), findsOneWidget);

        // Switch to "By Due Date" mode
        await tester.tap(find.text('By Due Date'));
        await tester.pumpAndSettle();
        expect(find.text('Grocery Split'), findsOneWidget);
        expect(find.text('Sneakers 3-Pay'), findsOneWidget);

        // Filter to Paid only -> shows Laptop Installment only
        await tester.tap(find.text('Paid (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Laptop Installment'), findsOneWidget);
        expect(find.text('Sneakers 3-Pay'), findsNothing);
      },
    );

    testWidgets(
      'AccountLedgerSheet shows only next unpaid mini by default and Edit Installment shifts due dates +1 mo cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late SembastService service;
        late Account card;
        late InstallmentPlan createdPlan;

        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'edit_installment_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          card = Account(
            accountId: 'acc-maya-cc',
            name: 'Maya Black CC',
            sourceName: 'Maya',
            type: AccountType.creditCard,
            currency: '₱',
            creditLimit: 50000,
          );
          await service.saveAccount(card);

          final container = ProviderContainer(
            overrides: [dbProvider.overrideWithValue(service)],
          );
          addTearDown(container.dispose);

          // Logged 1 month early (Oct 15, Nov 15, Dec 15) with mini 1 already paid
          createdPlan = await container
              .read(installmentsControllerProvider.notifier)
              .createPlan(
                account: card,
                title: 'Monitor 3-Pay',
                totalAmount: 3000,
                termMonths: 3,
                firstDueDate: DateTime(2026, 10, 15),
                initiallyPaidIndices: {1},
              );
        });

        late BuildContext hostContext;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    hostContext = ctx;
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        showAccountLedgerSheet(
          hostContext,
          initialBalance: AccountBalance(account: card, currentBalance: -2000),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        // Renamed labels: Installment button + Installments header
        expect(find.text('Installment'), findsOneWidget);
        expect(find.text('Installments'), findsOneWidget);

        // Shows ONLY the next unpaid mini (2/3 · Nov 15), NOT 1/3 or 3/3
        expect(find.textContaining('Next · 2/3'), findsOneWidget);
        expect(find.textContaining('Nov 15'), findsOneWidget);
        expect(find.textContaining('Oct 15'), findsNothing);
        expect(find.textContaining('Dec 15'), findsNothing);

        // Tap Edit Installment button
        await tester.tap(find.byTooltip('Edit installment'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Installment'), findsOneWidget);

        // Shift all due dates forward +1 month (Oct/Nov/Dec -> Nov/Dec/Jan)
        final shiftPlusOne = find.text('+1 mo');
        final dialogVerticalScroll = find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last;
        await tester.scrollUntilVisible(
          shiftPlusOne,
          200,
          scrollable: dialogVerticalScroll,
        );
        // Nudge further up so +1 mo sits well above the sticky Save Changes footer
        await tester.drag(dialogVerticalScroll, const Offset(0, -180));
        await tester.pumpAndSettle();
        await tester.tap(shiftPlusOne);
        await tester.pumpAndSettle();

        // Save changes
        await tester.tap(find.textContaining('Save Changes'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        // Verify persisted plan has shifted dates & preserved balance lock
        final persisted = await tester.runAsync(
          () => service.getInstallmentPlansForAccount(card.accountId),
        );
        expect(persisted, isNotNull);
        final updated = persisted!.firstWhere(
          (p) => p.planId == createdPlan.planId,
        );
        expect(updated.minis[0].dueDate, DateTime(2026, 11, 15));
        expect(updated.minis[1].dueDate, DateTime(2026, 12, 15));
        expect(updated.minis[2].dueDate, DateTime(2027, 1, 15));
        expect(updated.minis[0].paid, isTrue);
        expect(updated.minis[1].paid, isFalse);
        expect(updated.remainingAmount, closeTo(2000, 0.01));

        // Back on ledger sheet, next unpaid chip now reflects Dec 15!
        expect(find.textContaining('Next · 2/3'), findsOneWidget);
        expect(find.textContaining('Dec 15'), findsOneWidget);
      },
    );

    test('AiReceiptParser escalates across 3 models (3.5 Flash-Lite -> 3.8 Flash -> 4 Hydrogen) and fails fast on invalid key', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'butterfly_ai_retry_',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final fakePhoto = File('${tempDir.path}/receipt.jpg');
      await fakePhoto.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

      const validJson = '''
{
  "storeName": "Jollibee",
  "receiptDate": "11/29/2026",
  "receiptNumber": "SI-9921",
  "currency": "PHP",
  "category": "food_dining",
  "totalDue": 199.00,
  "items": [
    {"itemName": "Chickenjoy 2pc", "itemPrice": 199.00, "itemQty": 1, "components": []}
  ]
}
''';

      // 1. Fails on attempt 1 (high traffic) & attempt 2 -> succeeds on attempt 3 (Hydrogen)
      final calledModels = <String>[];
      final attemptLog = <String>[];
      final result = await AiReceiptParser.parseReceipt(
        fakePhoto,
        'test-key',
        retryDelay: Duration.zero,
        onAttempt: (attempt, total, modelId) {
          attemptLog.add('$attempt/$total:$modelId');
        },
        generateContentOverride: (modelId, _) async {
          calledModels.add(modelId);
          if (calledModels.length < 3) {
            throw Exception('The model is experiencing high traffic (503).');
          }
          return validJson;
        },
      );

      expect(calledModels, [
        'gemini-3.5-flash-lite',
        'gemini-3.8-flash',
        'gemini-4-hydrogen',
      ]);
      expect(attemptLog, [
        '1/3:gemini-3.5-flash-lite',
        '2/3:gemini-3.8-flash',
        '3/3:gemini-4-hydrogen',
      ]);
      expect(result, isNotNull);
      expect(result!.storeName, 'Jollibee');
      expect(result.modelUsed, 'gemini-4-hydrogen');
      expect(result.items.length, 1);

      // 2. Fails on attempt 1 -> succeeds on attempt 2 (3.8 Flash), does not call attempt 3
      final called2 = <String>[];
      final result2 = await AiReceiptParser.parseReceipt(
        fakePhoto,
        'test-key',
        retryDelay: Duration.zero,
        generateContentOverride: (modelId, _) async {
          called2.add(modelId);
          if (called2.length == 1) {
            throw Exception('503 Service Unavailable');
          }
          return validJson;
        },
      );
      expect(called2, ['gemini-3.5-flash-lite', 'gemini-3.8-flash']);
      expect(result2!.modelUsed, 'gemini-3.8-flash');

      // 3. Invalid API key fails fast on attempt 1 without burning retries
      final called3 = <String>[];
      await expectLater(
        AiReceiptParser.parseReceipt(
          fakePhoto,
          'bad-key',
          retryDelay: Duration.zero,
          generateContentOverride: (modelId, _) async {
            called3.add(modelId);
            throw Exception('API_KEY_INVALID: API key not valid.');
          },
        ),
        throwsA(isA<Exception>()),
      );
      expect(called3, ['gemini-3.5-flash-lite']);

      // 4. All 3 attempts fail -> throws clear error
      final called4 = <String>[];
      await expectLater(
        AiReceiptParser.parseReceipt(
          fakePhoto,
          'test-key',
          retryDelay: Duration.zero,
          generateContentOverride: (modelId, _) async {
            called4.add(modelId);
            throw Exception('Model overloaded');
          },
        ),
        throwsA(
          predicate(
            (e) =>
                e.toString().contains('Failed after 3 attempts') &&
                e.toString().contains('Model overloaded'),
          ),
        ),
      );
      expect(called4.length, 3);
    });

    testWidgets(
      'ReceiptDetailView surfaces Resend to Gemini on parse error and resendToGemini repopulates receipt',
      (tester) async {
        late SembastService service;
        late Directory tempDir;
        late File savedPhoto;
        late Receipt failedReceipt;

        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'resend_gemini_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          tempDir = await Directory.systemTemp.createTemp(
            'butterfly_resend_ui_',
          );
          addTearDown(() async {
            PaintingBinding.instance.imageCache.clear();
            try {
              await tempDir.delete(recursive: true);
            } catch (_) {
              // Windows may hold Image.file handle briefly during teardown.
            }
          });
          savedPhoto = File('${tempDir.path}/receipt.jpg');
          await savedPhoto.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, 9, 8, 7, 6]);

          failedReceipt = Receipt(
            receiptId: 'r-failed-1',
            name: 'New Receipt',
            store: 'New Receipt',
            date: DateTime(2026, 11, 29),
            receiptImg: savedPhoto.path,
          );
          await service.saveReceipt(failedReceipt);
        });

        final container = ProviderContainer(
          overrides: [dbProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: ReceiptDetailView(
                receipt: failedReceipt,
                initialParseError: 'Failed after 3 attempts: The model is experiencing high traffic',
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();

        // Error banner + Resend to Gemini action buttons are visible
        expect(find.text("Gemini couldn't read this receipt"), findsOneWidget);
        expect(find.text('Resend to Gemini'), findsWidgets);

        // Execute resendToGemini through controller and verify receipt & items update
        await tester.runAsync(() async {
          final parsed = await container
              .read(
                receiptDetailControllerProvider(failedReceipt.receiptId)
                    .notifier,
              )
              .resendToGemini(
                failedReceipt,
                'test-key',
                parser: (_, _) async => ParsedReceiptData(
                  storeName: 'McDonald\'s',
                  receiptDate: DateTime(2026, 11, 29),
                  currency: '₱',
                  categoryId: FinanceCategory.foodDiningId,
                  receiptNumber: 'OR-7788',
                  modelUsed: 'gemini-3.8-flash',
                  items: [
                    Item(
                      itemId: 'item-1',
                      receiptId: '',
                      itemName: 'Big Mac Meal',
                      itemPrice: 260.0,
                      itemQty: 1,
                      splitType: 'equal',
                      assignedPersonIds: [],
                    ),
                  ],
                ),
              );
          expect(parsed.modelUsed, 'gemini-3.8-flash');
        });
        await tester.pumpAndSettle();

        final updatedReceipt = await tester.runAsync(
          () => service.getReceiptById(failedReceipt.receiptId),
        );
        final updatedItems = await tester.runAsync(
          () => service.getItemsForReceipt(failedReceipt.receiptId),
        );
        expect(updatedReceipt?.store, "McDonald's");
        expect(updatedReceipt?.receiptNumber, 'OR-7788');
        expect(updatedReceipt?.categoryId, FinanceCategory.foodDiningId);
        expect(updatedItems?.length, 1);
        expect(updatedItems?.single.itemName, 'Big Mac Meal');
        expect(updatedItems?.single.itemPrice, closeTo(260.0, 0.01));
      },
    );

    testWidgets(
      'Settle balance wallet picker shows Cash, E-Wallet, and Bank accounts while hiding Credit Cards',
      (tester) async {
        late SembastService service;
        final person = Person(personId: 'p-jen', name: 'Ms Jen');

        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'settle_wallet_filter_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          await service.saveAccount(
            Account(
              accountId: 'acc-maya-w',
              name: 'Maya Wallet',
              type: AccountType.ewallet,
              currency: '₱',
              openingBalance: 3500.0,
            ),
          );
          await service.saveAccount(
            Account(
              accountId: 'acc-maya-s',
              name: 'Maya Savings',
              type: AccountType.bank,
              currency: '₱',
              openingBalance: 5800.0,
            ),
          );
          await service.saveAccount(
            Account(
              accountId: 'acc-maya-cc',
              name: 'Maya Landers',
              type: AccountType.creditCard,
              currency: '₱',
              openingBalance: 0.0,
              creditLimit: 12000.0,
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () => showSettleBalanceDialog(
                        ctx,
                        person: person,
                        itemCount: 2,
                        netBalance: CurrencyTotals.fromMap({'₱': 331.40}),
                      ),
                      child: const Text('Open Settle'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Settle'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Receive Into Wallet'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        // Cash, E-Wallet, and Bank are visible; Credit Card is hidden
        expect(find.text('Cash'), findsWidgets);
        expect(find.text('Maya Wallet'), findsOneWidget);
        expect(find.text('Maya Savings'), findsOneWidget);
        expect(find.text('Maya Landers'), findsNothing);
      },
    );

    test('Split receipt reduces full total (1499) on card while counting only personal share (399) in spend, and reconciles Google Wallet notifications across midnight', () async {
      final db = await databaseFactoryMemory.openDatabase(
        'receipt_card_reconcile_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      final container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final card = Account(
        accountId: 'acc-landers',
        name: 'Maya Landers',
        type: AccountType.creditCard,
        currency: '₱',
        openingBalance: 0.0,
        creditLimit: 12000.0,
        lastFourDigits: '5018',
      );
      final gcash = Account(
        accountId: 'acc-gcash',
        name: 'GCash',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 1000.0,
      );
      await service.saveAccount(card);
      await service.saveAccount(gcash);
      await service.savePerson(Person(personId: 'p-friend', name: 'Friend'));

      // Receipt date parsed from MM/DD/YYYY -> midnight Nov 28
      final receiptDate = DateTime(2026, 11, 28);
      final receipt = Receipt(
        receiptId: 'r-dinner',
        name: 'Samgyupsal',
        store: 'Samgyupsal',
        date: receiptDate,
        currency: '₱',
      );
      await service.saveReceipt(receipt);
      await service.saveItem(
        Item(
          itemId: 'i-me',
          receiptId: receipt.receiptId,
          itemName: 'My Set',
          itemPrice: 399.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId],
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-friend',
          receiptId: receipt.receiptId,
          itemName: 'Friends Set',
          itemPrice: 1100.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: ['p-friend'],
        ),
      );

      // Google Wallet notification arrives Nov 29 01:15 AM (25h15m after midnight receipt date)
      final inboxCtrl = container.read(
        notificationInboxControllerProvider.notifier,
      );
      final gwTx = await inboxCtrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: 'SAMGYUPSAL',
          text: '₱1,499.00 with Visa •••• 5018',
          postTimeMillis: DateTime(2026, 11, 29, 1, 15).millisecondsSinceEpoch,
        ),
      );
      expect(gwTx, isNotNull);
      expect(gwTx!.status, TransactionStatus.pending);
      expect(gwTx.accountId, card.accountId);

      // 1. Both forward (Receipt -> Notification) & reverse (Notification -> Receipt) match!
      final forwardMatches = await inboxCtrl
          .findMatchingTransactionsForReceiptModel(receipt);
      expect(forwardMatches.length, 1);
      expect(forwardMatches.single.txId, gwTx.txId);

      final reverseCandidates = await inboxCtrl
          .findLinkableReceiptsForTransaction(gwTx);
      expect(reverseCandidates.exactMatches.length, 1);
      expect(
        reverseCandidates.exactMatches.single.receipt.receiptId,
        receipt.receiptId,
      );

      // 2. Link & reconcile Google Wallet notification to receipt
      await inboxCtrl.linkTransactionToReceipt(
        tx: gwTx,
        receipt: receipt,
        adoptTransactionAccount: true,
      );

      // Card available credit is reduced by FULL ₱1,499 (once — never double-deducted!)
      var balances = await container.read(accountsControllerProvider.future);
      var cardBal = balances.firstWhere(
        (b) => b.account.accountId == card.accountId,
      );
      expect(cardBal.amountOwed, closeTo(1499.0, 0.01));
      expect(cardBal.availableCredit, closeTo(10501.0, 0.01));

      // Monthly personal spending counts ONLY your tagged ₱399 share!
      container.read(selectedMonthProvider.notifier).setMonth(receiptDate);
      final finance = await container.read(financeControllerProvider.future);
      expect(finance.spendingTotals.amountFor('₱'), closeTo(399.0, 0.01));

      // Pending inbox is now empty because the notification was reconciled
      final pending = await service.getPendingTransactions();
      expect(pending, isEmpty);

      // 3. Friend pays back ₱1,100 into GCash -> GCash increases to ₱2,100 while card stays ₱1,499 owed
      await service.settlePerson(
        'p-friend',
        defaultCurrency: '₱',
        accountId: gcash.accountId,
        onlyItemIds: {'i-friend'},
        settledDate: DateTime(2026, 11, 29),
      );
      container.read(dataRevisionProvider.notifier).bump();
      balances = await container.read(accountsControllerProvider.future);
      expect(
        balances
            .firstWhere((b) => b.account.accountId == gcash.accountId)
            .currentBalance,
        closeTo(2100.0, 0.01),
      );
      expect(
        balances
            .firstWhere((b) => b.account.accountId == card.accountId)
            .amountOwed,
        closeTo(1499.0, 0.01),
      );

      // 4. Deleting the receipt cleanly unlinks the transaction instead of stranding it
      await service.deleteReceipt(receipt.receiptId);
      final txsAfterDelete = await service.getAllTransactions();
      final unlinkedTx = txsAfterDelete.firstWhere((t) => t.txId == gwTx.txId);
      expect(unlinkedTx.linkedReceiptId, isNull);
    });

    testWidgets(
      'NotificationInboxView surfaces 1-tap Link banner for matching receipt and ReceiptDetailView shows Linked status',
      (tester) async {
        late SembastService service;
        late Receipt receipt;
        late Account card;

        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'inbox_receipt_link_ui_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          card = Account(
            accountId: 'acc-bpi',
            name: 'BPI Visa',
            type: AccountType.creditCard,
            currency: '₱',
            openingBalance: 0.0,
            creditLimit: 50000.0,
            lastFourDigits: '4242',
          );
          await service.saveAccount(card);

          receipt = Receipt(
            receiptId: 'r-ui-1',
            name: 'Chili\'s',
            store: 'Chili\'s',
            date: DateTime(2026, 11, 29),
            currency: '₱',
          );
          await service.saveReceipt(receipt);
          await service.saveItem(
            Item(
              itemId: 'i-u1',
              receiptId: receipt.receiptId,
              itemName: 'Ribs Platter',
              itemPrice: 1499.0,
              itemQty: 1,
              splitType: 'equal',
              assignedPersonIds: [Person.selfId],
            ),
          );

          await service.saveTransaction(
            FinanceTransaction(
              txId: 'tx-gw-ui',
              type: TransactionType.expense,
              amount: 1499.0,
              currency: '₱',
              accountId: card.accountId,
              title: 'CHILIS',
              date: DateTime(2026, 11, 29, 13, 30),
              source: TransactionSource.notification,
              status: TransactionStatus.pending,
              notificationPackage: SupportedFinanceApp.googleWalletPackage,
              rawNotificationText: '₱1,499.00 with Visa •••• 4242',
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: const MaterialApp(home: NotificationInboxView()),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();

        // Match banner appears right on the pending Google Wallet notification card
        expect(
          find.textContaining('Matches receipt: Chili\'s'),
          findsOneWidget,
        );
        await tester.tap(find.text('Link'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();

        // Now ReceiptDetailView shows Linked · Google Wallet and BPI Visa
        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(home: ReceiptDetailView(receipt: receipt)),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();

        expect(find.text('BPI Visa'), findsOneWidget);
        expect(find.text('Linked · Google Wallet'), findsOneWidget);
      },
    );
  });
}
