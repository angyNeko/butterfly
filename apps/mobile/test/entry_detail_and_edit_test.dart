// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/main.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:butterfly_ui_compact/compact_ui.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
      'EntryDetailSheet shows swipeable Receipt Details, Notification Detail, and Money Flow tabs',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seeded = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();

      final ledger = DriftLedgerRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final personRepo = DriftPersonRepository(db);
      final stagedRepo = DriftStagedEventRepository(db);

      final me = await personRepo.getSelf();
      final lance = Person(uuid: newUuidV7(), name: 'Lance');
      await personRepo.upsert(lance);

      final groups = await groupRepo.watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final maya = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(maya);

      final allAccs = await accountRepo.watchAll().first;
      final food = allAccs.firstWhere((a) => a.name == 'Food & Dining');
      final today = todayIsoDate();

      final receiptUuid = await ledger.postReceipt(
        date: today,
        payerPersonUuid: me.uuid,
        paymentAccountUuid: maya.uuid,
        currencyCode: 'PHP',
        memo: 'Pizza Hut Lunch',
        items: [
          ReceiptItemDraft(
            name: 'Hawaiian Supreme',
            qty: 1,
            unitPriceMinor: 60000,
            lineTotalMinor: 60000,
            expenseAccountUuid: food.uuid,
            assigneePersonUuids: [me.uuid, lance.uuid],
          ),
        ],
      );

      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: DateTime.now().millisecondsSinceEpoch,
        androidPackage: 'com.paymaya',
        rawTitle: 'Maya Payment',
        rawBody: 'You paid PHP 600.00 at PIZZA HUT',
        parsedAmountMinor: 60000,
        parsedCurrency: 'PHP',
        dedupeHash: 'hash-widget-pizzahut',
        status: StagedEventStatus.confirmed,
        linkedEntryUuid: receiptUuid,
      );
      await stagedRepo.insertIfNew(event);
      await stagedRepo.updateStatus(
        event.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: receiptUuid,
      );

      return (db: db, prefs: prefs, receiptUuid: receiptUuid);
    }))!;
    addTearDown(() => tester.runAsync(seeded.db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(
          db: seeded.db,
          prefs: seeded.prefs,
        ),
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: Consumer(
            builder: (ctx, ref, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showEntryDetailSheet(ctx, ref, seeded.receiptUuid),
                  child: const Text('Open Detail'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Detail'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    // All 3 tabs are present
    expect(find.text('Receipt Details'), findsOneWidget);
    expect(find.text('Notification Detail'), findsOneWidget);
    expect(find.text('Money Flow'), findsOneWidget);

    // Tab 0 (Receipt Details) displays Who Owes What & itemized line
    expect(find.text('WHO OWES WHAT'), findsOneWidget);
    expect(find.text('Hawaiian Supreme'), findsOneWidget);

    // Swipe left to Notification Detail -> shows raw bank/wallet alert text
    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('CAPTURED NOTIFICATION'), findsOneWidget);
    expect(find.text('You paid PHP 600.00 at PIZZA HUT'), findsOneWidget);

    // Swipe left again to Money Flow -> shows balanced double-entry table
    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('DOUBLE-ENTRY MONEY FLOW'), findsOneWidget);
    expect(find.text('Total (Balanced)'), findsOneWidget);

    // Tap Receipt Details pill to jump back directly to page 0
    await tester.ensureVisible(find.text('Receipt Details'));
    await tester.tap(find.text('Receipt Details'));
    await tester.pumpAndSettle();
    expect(find.text('WHO OWES WHAT'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Edit & Replace on an Expense pre-fills amount, category, account, merchant, memo, and tags',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seeded = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();

      final ledger = DriftLedgerRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final merchantRepo = DriftMerchantRepository(db);
      final tagRepo = DriftLedgerTagRepository(db);

      final groups = await groupRepo.watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final maya = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(maya);

      final merchant = Merchant(uuid: newUuidV7(), name: 'Coffee Project');
      await merchantRepo.upsert(merchant);

      final allAccs = await accountRepo.watchAll().first;
      final food = allAccs.firstWhere((a) => a.name == 'Food & Dining');
      final bills = allAccs.firstWhere((a) => a.name == 'Bills & Utilities');
      final tags = await tagRepo.watchAll().first;
      final pickedTag = tags.first;

      final today = todayIsoDate();
      final expUuid = await ledger.postExpense(
        date: today,
        expenseAccountUuid: food.uuid,
        paymentAccountUuid: maya.uuid,
        amountMinor: 24550,
        currencyCode: 'PHP',
        merchantUuid: merchant.uuid,
        memo: 'Morning Commute Coffee',
        tagUuids: [pickedTag.uuid],
      );

      return (
        db: db,
        prefs: prefs,
        ledger: ledger,
        expUuid: expUuid,
        maya: maya,
        merchant: merchant,
        bills: bills,
        pickedTag: pickedTag,
      );
    }))!;
    addTearDown(() => tester.runAsync(seeded.db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(
          db: seeded.db,
          prefs: seeded.prefs,
        ),
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: Consumer(
            builder: (ctx, ref, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showEntryDetailSheet(ctx, ref, seeded.expUuid),
                  child: const Text('Open Expense'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Expense'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    // Expense detail sheet exposes Split This Bill & Edit & Replace
    expect(find.text('Split This Bill'), findsOneWidget);
    expect(find.text('Edit & Replace'), findsOneWidget);

    await tester.tap(find.text('Edit & Replace'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    // Composer is pre-filled with existing amount, category, account, merchant!
    expect(find.text('245.50'), findsOneWidget);
    expect(find.text('Food & Dining'), findsOneWidget);
    expect(find.text('Coffee Project'), findsOneWidget);

    // Change ONLY the category from Food & Dining -> Bills & Utilities
    await tester.tap(find.text('Food & Dining'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bills & Utilities').last);
    await tester.pumpAndSettle();

    // Scroll to the bottom of the sheet and verify memo is pre-filled before saving
    final saveBtn = find.text('Save Replacement');
    await tester.scrollUntilVisible(
      saveBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(saveBtn);
    await tester.pumpAndSettle();
    expect(find.text('Morning Commute Coffee'), findsOneWidget);
    await tester.tap(saveBtn);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();

    // Verify old entry was voided and new entry kept amount, account, merchant, memo, tag, with new category!
    final posted = (await tester.runAsync(() async {
      final activeExpenses = await seeded.ledger
          .watchActivityFeed(const ActivityFilter(kind: EntryKind.expense))
          .first;
      return activeExpenses
          .where((e) => e.entry.status == EntryStatus.posted)
          .toList();
    }))!;
    expect(posted, hasLength(1));
    final replaced = posted.first;
    expect(replaced.entry.uuid, isNot(seeded.expUuid));
    expect(replaced.entry.memo, 'Morning Commute Coffee');
    expect(replaced.entry.merchantUuid, seeded.merchant.uuid);
    expect(replaced.totalDebitMinor, 24550);

    final expPosting = replaced.postings.firstWhere((p) => p.debitMinor > 0);
    expect(expPosting.accountUuid, seeded.bills.uuid);
    expect(expPosting.tagUuids, contains(seeded.pickedTag.uuid));
    final payPosting = replaced.postings.firstWhere((p) => p.creditMinor > 0);
    expect(payPosting.accountUuid, seeded.maya.uuid);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'EntryDetailSheet links a notification-backed Expense to an existing Split Receipt without double-counting',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seeded = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();

      final ledger = DriftLedgerRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final personRepo = DriftPersonRepository(db);
      final stagedRepo = DriftStagedEventRepository(db);

      final me = await personRepo.getSelf();
      final lance = Person(uuid: newUuidV7(), name: 'Lance');
      final betty = Person(uuid: newUuidV7(), name: 'Betty');
      await personRepo.upsert(lance);
      await personRepo.upsert(betty);

      final groups = await groupRepo.watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final maya = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        currencyCode: 'PHP',
        name: 'Maya',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(maya);

      final allAccs = await accountRepo.watchAll().first;
      final food = allAccs.firstWhere((a) => a.name == 'Food & Dining');
      final today = todayIsoDate();

      // 1. Existing Split Receipt (Me + Lance + Betty)
      final receiptUuid = await ledger.postReceipt(
        date: today,
        payerPersonUuid: me.uuid,
        paymentAccountUuid: maya.uuid,
        currencyCode: 'PHP',
        memo: 'Pizza Hut Split',
        items: [
          ReceiptItemDraft(
            name: 'Group Feast',
            qty: 1,
            unitPriceMinor: 153450,
            lineTotalMinor: 153450,
            expenseAccountUuid: food.uuid,
            assigneePersonUuids: [me.uuid, lance.uuid, betty.uuid],
          ),
        ],
      );

      // 2. Duplicate Expense logged from captured Maya notification
      final expUuid = await ledger.postExpense(
        date: today,
        expenseAccountUuid: food.uuid,
        paymentAccountUuid: maya.uuid,
        amountMinor: 153450,
        currencyCode: 'PHP',
        memo: 'Pizza Hut',
      );
      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: DateTime.now().millisecondsSinceEpoch,
        androidPackage: 'com.paymaya',
        rawTitle: 'Maya',
        rawBody: 'You paid PHP1534.50 at PIZZA HUT PIONEER CENTER',
        parsedAmountMinor: 153450,
        parsedCurrency: 'PHP',
        dedupeHash: 'hash-merge-exp-to-receipt',
        status: StagedEventStatus.confirmed,
        linkedEntryUuid: expUuid,
      );
      await stagedRepo.insertIfNew(event);
      await stagedRepo.updateStatus(
        event.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: expUuid,
      );

      return (
        db: db,
        prefs: prefs,
        ledger: ledger,
        stagedRepo: stagedRepo,
        receiptUuid: receiptUuid,
        expUuid: expUuid,
      );
    }))!;
    addTearDown(() => tester.runAsync(seeded.db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(
          db: seeded.db,
          prefs: seeded.prefs,
        ),
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: Consumer(
            builder: (ctx, ref, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showEntryDetailSheet(ctx, ref, seeded.expUuid),
                  child: const Text('Open Alert Expense'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Alert Expense'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    // Initially shows Notification Detail + Money Flow + Link Receipt button
    expect(find.text('Notification Detail'), findsOneWidget);
    expect(find.text('Link Receipt'), findsOneWidget);

    // Tap Link Receipt -> pick existing Pizza Hut Split -> confirm Link & Merge
    await tester.tap(find.text('Link Receipt'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pizza Hut Split'), findsOneWidget);
    await tester.tap(find.text('Pizza Hut Split'));
    await tester.pumpAndSettle();

    expect(find.text('Link & Merge'), findsOneWidget);
    await tester.tap(find.text('Link & Merge'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();

    // Sheet now displays ALL 3 tabs on the merged Split Receipt!
    expect(find.text('Receipt Details'), findsOneWidget);
    expect(find.text('Notification Detail'), findsOneWidget);
    expect(find.text('Money Flow'), findsOneWidget);

    // Verify DB state: duplicate expense voided, notification linked to receipt
    final state = (await tester.runAsync(() async {
      final exp = await seeded.ledger.watchEntryDetails(seeded.expUuid).first;
      final notifs =
          await seeded.stagedRepo.watchByLinkedEntry(seeded.receiptUuid).first;
      return (exp: exp, notifs: notifs);
    }))!;
    expect(state.exp?.entry.status, EntryStatus.voided);
    expect(state.notifs, hasLength(1));
    expect(state.notifs.first.rawBody, contains('PIZZA HUT PIONEER CENTER'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'EntryDetailSheet on Split Receipt can link a logged Notification and cancel its duplicate Expense',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seeded = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();

      final ledger = DriftLedgerRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final personRepo = DriftPersonRepository(db);
      final stagedRepo = DriftStagedEventRepository(db);

      final me = await personRepo.getSelf();
      final lance = Person(uuid: newUuidV7(), name: 'Lance');
      await personRepo.upsert(lance);

      final groups = await groupRepo.watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final maya = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        currencyCode: 'PHP',
        name: 'Maya',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(maya);

      final allAccs = await accountRepo.watchAll().first;
      final food = allAccs.firstWhere((a) => a.name == 'Food & Dining');
      final today = todayIsoDate();

      final receiptUuid = await ledger.postReceipt(
        date: today,
        payerPersonUuid: me.uuid,
        paymentAccountUuid: maya.uuid,
        currencyCode: 'PHP',
        memo: 'Pizza Hut Split',
        items: [
          ReceiptItemDraft(
            name: 'Pizza Box',
            qty: 1,
            unitPriceMinor: 153450,
            lineTotalMinor: 153450,
            expenseAccountUuid: food.uuid,
            assigneePersonUuids: [me.uuid, lance.uuid],
          ),
        ],
      );

      final expUuid = await ledger.postExpense(
        date: today,
        expenseAccountUuid: food.uuid,
        paymentAccountUuid: maya.uuid,
        amountMinor: 153450,
        currencyCode: 'PHP',
        memo: 'Pizza Hut',
      );
      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: DateTime.now().millisecondsSinceEpoch,
        androidPackage: 'com.paymaya',
        rawTitle: 'Maya',
        rawBody: 'You paid PHP1534.50 at PIZZA HUT PIONEER CENTER',
        parsedAmountMinor: 153450,
        parsedCurrency: 'PHP',
        dedupeHash: 'hash-link-notif-from-receipt',
        status: StagedEventStatus.confirmed,
        linkedEntryUuid: expUuid,
      );
      await stagedRepo.insertIfNew(event);
      await stagedRepo.updateStatus(
        event.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: expUuid,
      );

      return (
        db: db,
        prefs: prefs,
        ledger: ledger,
        stagedRepo: stagedRepo,
        receiptUuid: receiptUuid,
        expUuid: expUuid,
      );
    }))!;
    addTearDown(() => tester.runAsync(seeded.db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(
          db: seeded.db,
          prefs: seeded.prefs,
        ),
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: Consumer(
            builder: (ctx, ref, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showEntryDetailSheet(ctx, ref, seeded.receiptUuid),
                  child: const Text('Open Receipt'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Receipt'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    // Receipt initially has no Notification Detail tab, shows Link Notification button
    expect(find.text('Receipt Details'), findsOneWidget);
    expect(find.text('Notification Detail'), findsNothing);
    expect(find.text('Link Notification'), findsOneWidget);

    await tester.tap(find.text('Link Notification'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    // Tap the confirmed Maya notification -> choose Link & Cancel Duplicate
    await tester.tap(find.textContaining('PIZZA HUT PIONEER CENTER'));
    await tester.pumpAndSettle();

    expect(find.text('Link & Cancel Duplicate'), findsOneWidget);
    await tester.tap(find.text('Link & Cancel Duplicate'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();

    // All 3 tabs are now live on the Split Receipt!
    expect(find.text('Receipt Details'), findsOneWidget);
    expect(find.text('Notification Detail'), findsOneWidget);
    expect(find.text('Money Flow'), findsOneWidget);

    final state = (await tester.runAsync(() async {
      final exp = await seeded.ledger.watchEntryDetails(seeded.expUuid).first;
      final notifs =
          await seeded.stagedRepo.watchByLinkedEntry(seeded.receiptUuid).first;
      return (exp: exp, notifs: notifs);
    }))!;
    expect(state.exp?.entry.status, EntryStatus.voided);
    expect(state.notifs, hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'showEntryComposerSheet pre-fills transfer amount (excluding fee) and transaction fee when editing',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seeded = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();

      final ledger = DriftLedgerRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);

      final groups = await groupRepo.watchAll().first;
      final bankGroup = groups.firstWhere((g) => g.name == 'Bank');
      final bpi = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: bankGroup.uuid,
        currencyCode: 'PHP',
        name: 'BPI Savings',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(bpi);

      final allAccs = await accountRepo.watchAll().first;
      final cash = allAccs.firstWhere((a) => a.name == 'Cash on Hand');
      final fees =
          allAccs.firstWhere((a) => a.name == 'Bank & Transaction Fees');

      final trUuid = await ledger.postTransfer(
        date: todayIsoDate(),
        fromAccountUuid: bpi.uuid,
        toAccountUuid: cash.uuid,
        amountMinor: 100000, // ₱1,000.00
        feeMinor: 1800, // ₱18.00
        feeExpenseAccountUuid: fees.uuid,
        currencyCode: 'PHP',
        memo: 'ATM Withdrawal',
      );
      final details = await ledger.watchEntryDetails(trUuid).first;

      return (db: db, prefs: prefs, trUuid: trUuid, details: details!);
    }))!;
    addTearDown(() => tester.runAsync(seeded.db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(
          db: seeded.db,
          prefs: seeded.prefs,
        ),
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: Consumer(
            builder: (ctx, ref, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showEntryComposerSheet(
                    ctx,
                    ref,
                    initialMode: ManualEntryMode.transfer,
                    replaceEntryUuid: seeded.trUuid,
                    initialDetails: seeded.details,
                  ),
                  child: const Text('Edit Transfer'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit Transfer'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    // Transfer amount must be 1000.00 (NOT 1018.00), and fee must be 18.00
    expect(find.text('1000.00'), findsOneWidget);
    expect(find.text('18.00'), findsOneWidget);
    expect(find.text('1018.00'), findsNothing);
    expect(find.text('Total Deducted'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'EntryDetailSheet Record Refund pre-fills Refund composer from Expense and posts partial refund without voiding original',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final seeded = (await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final db = AppDatabase.inMemory();
        final ledger = DriftLedgerRepository(db);
        final accountRepo = DriftAccountRepository(db);
        final groupRepo = DriftAccountGroupRepository(db);

        final groups = await groupRepo.watchAll().first;
        final ccGroup = groups.firstWhere((g) => g.name == 'Credit Card');
        final card = LedgerAccount(
          uuid: newUuidV7(),
          accountGroupUuid: ccGroup.uuid,
          currencyCode: 'PHP',
          name: 'Landers Cashback',
          nature: AccountNature.liability,
          creditLimitMinor: 5000000,
          showOnHome: true,
        );
        await accountRepo.upsert(card);

        final allAccs = await accountRepo.watchAll().first;
        final shopping = allAccs.firstWhere(
          (a) => a.nature == AccountNature.expense && a.name.toLowerCase().contains('shopping'),
        );

        final expUuid = await ledger.postExpense(
          date: todayIsoDate(),
          expenseAccountUuid: shopping.uuid,
          paymentAccountUuid: card.uuid,
          amountMinor: 100000, // ₱1,000.00
          currencyCode: 'PHP',
          memo: 'LAZADA PHILS',
        );

        return (
          db: db,
          prefs: prefs,
          ledger: ledger,
          card: card,
          shopping: shopping,
          expUuid: expUuid,
        );
      }))!;
      addTearDown(() => tester.runAsync(seeded.db.close));

      await tester.pumpWidget(
        ProviderScope(
          overrides: buildMobileRepositoryOverrides(
            db: seeded.db,
            prefs: seeded.prefs,
          ),
          child: MaterialApp(
            theme: ThemeData.light(useMaterial3: true),
            home: Consumer(
              builder: (ctx, ref, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showEntryDetailSheet(
                      ctx,
                      ref,
                      seeded.expUuid,
                    ),
                    child: const Text('Open Expense'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Expense'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Record Refund'), findsOneWidget);
      await tester.tap(find.text('Record Refund'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      // Refund composer opens pre-filled from original Expense
      expect(find.text('Refund To Account'), findsOneWidget);
      expect(find.text('Original Expense Category'), findsOneWidget);
      expect(find.text('1000.00'), findsOneWidget);

      // Edit amount to a partial refund (₱618.44)
      final amountField = find.widgetWithText(TextField, '1000.00');
      await tester.enterText(amountField, '618.44');
      await tester.pumpAndSettle();

      // Scroll to bottom to verify pre-filled refund memo and tap Save
      final saveBtn = find.text('Save Transaction');
      await tester.scrollUntilVisible(
        saveBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      expect(find.text('Refund · LAZADA PHILS'), findsOneWidget);

      await tester.tap(saveBtn);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pumpAndSettle();

      // Verify BOTH the original expense AND the new partial refund are posted
      final result = (await tester.runAsync(() async {
        final orig =
            await seeded.ledger.watchEntryDetails(seeded.expUuid).first;
        final refunds = await seeded.ledger
            .watchActivityFeed(const ActivityFilter(kind: EntryKind.refund))
            .first;
        final balances = await seeded.ledger.watchAccountBalances().first;
        final cardBal =
            balances.firstWhere((b) => b.account.uuid == seeded.card.uuid);
        return (orig: orig, refunds: refunds, cardBal: cardBal);
      }))!;

      expect(result.orig?.entry.status, EntryStatus.posted);
      expect(result.refunds.length, 1);
      expect(result.refunds.first.entry.memo, 'Refund · LAZADA PHILS');
      expect(result.refunds.first.totalDebitMinor, 61844);
      // Card balance owed: 1000.00 - 618.44 = 381.56
      expect(result.cardBal.balanceMinor, 38156);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
