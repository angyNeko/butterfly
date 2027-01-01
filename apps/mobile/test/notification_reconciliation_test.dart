// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/native/notifications/notification_capture_service.dart';
import 'package:butterfly_mobile/native/notifications/notification_parser_v2.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Future<
      ({
        AppDatabase db,
        DriftLedgerRepository ledger,
        DriftAccountRepository accounts,
        DriftPersonRepository people,
        DriftStagedEventRepository staged,
        MobileNotificationCaptureService service,
        Person me,
        Person alice,
        Person diego,
        LedgerAccount maya,
        LedgerAccount bpiSavings,
        LedgerAccount bpiCard,
        LedgerAccount food,
      })> createEnv() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.inMemory();
    final ledger = DriftLedgerRepository(db);
    final accountRepo = DriftAccountRepository(db);
    final groupRepo = DriftAccountGroupRepository(db);
    final personRepo = DriftPersonRepository(db);
    final providerRepo = DriftProviderRepository(db);
    final merchantRepo = DriftMerchantRepository(db);
    final stagedRepo = DriftStagedEventRepository(db);
    final prefsRepo = SharedPrefsAppPreferencesRepository(prefs);

    final service = MobileNotificationCaptureService(
      db: db,
      ledgerRepo: ledger,
      providerRepo: providerRepo,
      merchantRepo: merchantRepo,
      stagedEventRepo: stagedRepo,
      preferencesRepo: prefsRepo,
    );

    final me = await personRepo.getSelf();
    final alice = Person(uuid: newUuidV7(), name: 'Alice Santos');
    final diego = Person(uuid: newUuidV7(), name: 'Diego Cruz');
    await personRepo.upsert(alice);
    await personRepo.upsert(diego);

    final groups = await groupRepo.watchAll().first;
    final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
    final bankGroup = groups.firstWhere((g) => g.name == 'Bank');
    final ccGroup = groups.firstWhere((g) => g.name == 'Credit Card');

    final maya = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: ewalletGroup.uuid,
      currencyCode: 'PHP',
      name: 'Maya Wallet',
      nature: AccountNature.asset,
    );
    final bpiSavings = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: bankGroup.uuid,
      currencyCode: 'PHP',
      name: 'BPI Savings',
      nature: AccountNature.asset,
    );
    final bpiCard = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: ccGroup.uuid,
      currencyCode: 'PHP',
      name: 'BPI Rewards Card',
      nature: AccountNature.liability,
    );
    await accountRepo.upsert(maya);
    await accountRepo.upsert(bpiSavings);
    await accountRepo.upsert(bpiCard);

    final allAccs = await accountRepo.watchAll().first;
    final food = allAccs.firstWhere((a) => a.name == 'Food & Dining');

    final today = todayIsoDate();
    await ledger.postOpeningBalance(
      date: today,
      accountUuid: maya.uuid,
      amountMinor: 100000,
      currencyCode: 'PHP',
    );
    await ledger.postOpeningBalance(
      date: today,
      accountUuid: bpiSavings.uuid,
      amountMinor: 500000,
      currencyCode: 'PHP',
    );
    await ledger.postOpeningBalance(
      date: today,
      accountUuid: bpiCard.uuid,
      amountMinor: 100000,
      currencyCode: 'PHP',
    );

    return (
      db: db,
      ledger: ledger,
      accounts: accountRepo,
      people: personRepo,
      staged: stagedRepo,
      service: service,
      me: me,
      alice: alice,
      diego: diego,
      maya: maya,
      bpiSavings: bpiSavings,
      bpiCard: bpiCard,
      food: food,
    );
  }

  Future<int> walletBalance(
    DriftLedgerRepository ledger,
    String accountUuid,
  ) async {
    final bals = await ledger.watchAccountBalances().first;
    return bals.firstWhere((b) => b.account.uuid == accountUuid).balanceMinor;
  }

  Future<int> personNetBalance(
    DriftLedgerRepository ledger,
    String personUuid,
  ) async {
    final bals = await ledger.watchPeopleBalances(currencyCode: 'PHP').first;
    return bals
            .where((b) => b.person.uuid == personUuid)
            .firstOrNull
            ?.netMinor ??
        0;
  }

  test(
      'Notification-first Collection auto-suggests person and settles ₱0.60 rounding cleanly',
      () async {
    final env = await createEnv();
    addTearDown(env.db.close);

    // Split receipt where Alice owes ₱120.60 (total ₱241.20 split 2 ways)
    await env.ledger.postReceipt(
      date: todayIsoDate(),
      payerPersonUuid: env.me.uuid,
      paymentAccountUuid: env.maya.uuid,
      currencyCode: 'PHP',
      memo: 'Lunch Split',
      items: [
        ReceiptItemDraft(
          name: 'Lunch',
          qty: 1,
          unitPriceMinor: 24120,
          lineTotalMinor: 24120,
          expenseAccountUuid: env.food.uuid,
          assigneePersonUuids: [env.me.uuid, env.alice.uuid],
        ),
      ],
    );
    expect(await personNetBalance(env.ledger, env.alice.uuid), 12060);

    // Incoming Maya alert for rounded ₱120.00 (₱0.60 diff)
    final event = StagedEvent(
      uuid: newUuidV7(),
      receivedAt: DateTime.now().millisecondsSinceEpoch,
      androidPackage: 'com.paymaya',
      rawTitle: 'Money Received',
      rawBody: 'You received PHP 120.00 from Alice in your Maya Wallet',
      parsedAmountMinor: 12000,
      parsedCurrency: 'PHP',
      dedupeHash: 'hash-alice-120',
    );
    await env.staged.insertIfNew(event);

    final suggestion = await env.service.prepareStagedEventReview(event);
    expect(suggestion.suggestedAction, StagedEventActionKind.collection);
    expect(suggestion.collectionIsReceiving, isTrue);
    expect(suggestion.suggestedPersonUuid, env.alice.uuid);
    expect(suggestion.suggestedWalletUuid, env.maya.uuid);

    await env.service.confirmStagedEvent(
      event: event,
      paymentAccountUuid: env.maya.uuid,
      isCollection: true,
      collectionIsReceiving: true,
      collectionPersonUuid: env.alice.uuid,
      collectionRoundingWriteOffMinor: 60,
      merchantName: 'Alice rounded payment',
    );

    // Alice settled to ₱0.00, Maya wallet credited by exact ₱120.00 (1000 - 241.20 + 120.00 = 878.80)
    expect(await personNetBalance(env.ledger, env.alice.uuid), 0);
    expect(await walletBalance(env.ledger, env.maya.uuid), 87880);
    final updatedEvent = await env.staged.getByUuid(event.uuid);
    expect(updatedEvent?.status, StagedEventStatus.confirmed);
  });

  test(
      'Already-confirmed alert + People settle converts duplicate alert into 1 Collection entry with ₱0.60 rounding',
      () async {
    final env = await createEnv();
    addTearDown(env.db.close);

    // Diego paid for a ₱241.20 dinner -> I owe Diego ₱120.60
    await env.ledger.postReceipt(
      date: todayIsoDate(),
      payerPersonUuid: env.diego.uuid,
      currencyCode: 'PHP',
      memo: 'Dinner with Diego',
      items: [
        ReceiptItemDraft(
          name: 'Dinner',
          qty: 1,
          unitPriceMinor: 24120,
          lineTotalMinor: 24120,
          expenseAccountUuid: env.food.uuid,
          assigneePersonUuids: [env.me.uuid, env.diego.uuid],
        ),
      ],
    );
    expect(await personNetBalance(env.ledger, env.diego.uuid), -12060);

    // User sent ₱120.00 (rounded) via Maya and accidentally confirmed the alert as an Expense first
    final event = StagedEvent(
      uuid: newUuidV7(),
      receivedAt: DateTime.now().millisecondsSinceEpoch,
      androidPackage: 'com.paymaya',
      rawTitle: 'Maya Transfer',
      rawBody: 'You sent PHP 120.00 via Maya Wallet',
      parsedAmountMinor: 12000,
      parsedCurrency: 'PHP',
      dedupeHash: 'hash-diego-120',
    );
    await env.staged.insertIfNew(event);
    final dupExpenseUuid = await env.service.confirmStagedEvent(
      event: event,
      expenseOrIncomeAccountUuid: env.food.uuid,
      paymentAccountUuid: env.maya.uuid,
      merchantName: 'Maya Transfer',
    );
    expect(await walletBalance(env.ledger, env.maya.uuid), 88000);

    // Now user opens People -> Diego -> conflict detector finds the confirmed ₱120.00 alert (diff ₱0.60)
    final conflicts = await env.service.findCollectionAlertConflicts(
      personUuid: env.diego.uuid,
      expectedAmountMinor: 12060,
      isReceiving: false,
      currencyCode: 'PHP',
    );
    expect(conflicts, hasLength(1));
    expect(conflicts.first.isAlreadyConfirmed, isTrue);
    expect(conflicts.first.alertAmountMinor, 12000);

    // Convert instead of logging a second transaction!
    final newPaymentUuid = await env.service.settleCollectionFromConflict(
      conflict: conflicts.first,
      date: todayIsoDate(),
      personUuid: env.diego.uuid,
      accountUuid: env.maya.uuid,
      amountMinor: 12000,
      currencyCode: 'PHP',
      isReceiving: false,
      roundingWriteOffMinor: 60,
      memo: 'Payment to Diego',
    );

    // Diego settled to ₱0.00, Maya wallet STILL ₱880.00 (only deducted ONCE, NOT twice!)
    expect(await personNetBalance(env.ledger, env.diego.uuid), 0);
    expect(await walletBalance(env.ledger, env.maya.uuid), 88000);

    // Original duplicate expense is voided and staged event points to new Collection payment
    final oldEntry = await env.ledger.watchEntryDetails(dupExpenseUuid).first;
    expect(oldEntry?.entry.status, EntryStatus.voided);
    final linkedEvent = await env.staged.getByUuid(event.uuid);
    expect(linkedEvent?.linkedEntryUuid, newPaymentUuid);
  });

  test(
      'People-first settlement + late notification uses Link & Sync for ₱0.60 round-up diff without duplicating',
      () async {
    final env = await createEnv();
    addTearDown(env.db.close);

    // I owe Diego ₱119.40
    await env.ledger.postReceipt(
      date: todayIsoDate(),
      payerPersonUuid: env.diego.uuid,
      currencyCode: 'PHP',
      memo: 'Snacks',
      items: [
        ReceiptItemDraft(
          name: 'Snacks',
          qty: 1,
          unitPriceMinor: 23880,
          lineTotalMinor: 23880,
          expenseAccountUuid: env.food.uuid,
          assigneePersonUuids: [env.me.uuid, env.diego.uuid],
        ),
      ],
    );
    // User records exact ₱119.40 in People first
    final initialPayUuid = await env.ledger.postFriendPayment(
      date: todayIsoDate(),
      personUuid: env.diego.uuid,
      accountUuid: env.maya.uuid,
      amountMinor: 11940,
      currencyCode: 'PHP',
      isReceivingFromFriend: false,
      memo: 'Pay Diego',
    );
    expect(await personNetBalance(env.ledger, env.diego.uuid), 0);
    expect(await walletBalance(env.ledger, env.maya.uuid), 88060);

    // E-wallet alert arrives for rounded-up ₱120.00 (diff +₱0.60)
    final event = StagedEvent(
      uuid: newUuidV7(),
      receivedAt: DateTime.now().millisecondsSinceEpoch,
      androidPackage: 'com.paymaya',
      rawTitle: 'Maya Send Money',
      rawBody: 'You sent PHP 120.00 to Diego from Maya Wallet',
      parsedAmountMinor: 12000,
      parsedCurrency: 'PHP',
      dedupeHash: 'hash-diego-roundup-120',
    );
    await env.staged.insertIfNew(event);

    final matches = await env.service.findReceiptMatches(event);
    expect(matches, hasLength(1));
    expect(matches.first.entryUuid, initialPayUuid);
    expect(matches.first.kind, EntryKind.payment);
    expect(matches.first.differenceMinor, 60);

    // Link & Sync adjusts wallet to exact ₱120.00 with -60 rounding while keeping Diego at ₱0.00
    await env.service.confirmStagedEvent(
      event: event,
      linkToExistingEntryUuid: initialPayUuid,
      syncMatchedEntryAmount: true,
    );

    expect(await personNetBalance(env.ledger, env.diego.uuid), 0);
    expect(await walletBalance(env.ledger, env.maya.uuid), 88000);
    final updatedEvent = await env.staged.getByUuid(event.uuid);
    expect(updatedEvent?.status, StagedEventStatus.confirmed);
  });

  test(
      'Wallet-to-Wallet Transfer succeeds for asset wallets and rejects credit cards',
      () async {
    final env = await createEnv();
    addTearDown(env.db.close);

    // Parser must NOT classify credit card payment alerts as transfers
    final ccParsed = NotificationParserV2.parse(
      RawAndroidNotification(
        packageName: 'com.bpi.ng.mobilebanking',
        title: 'BPI Credit Card Payment',
        text: 'Your credit card payment of PHP 5,000.00 was processed',
        postTimeMillis: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    expect(ccParsed, isNotNull);
    expect(ccParsed!.isTransfer, isFalse);

    final event = StagedEvent(
      uuid: newUuidV7(),
      receivedAt: DateTime.now().millisecondsSinceEpoch,
      androidPackage: 'com.bpi.ng.mobilebanking',
      rawTitle: 'BPI Transfer',
      rawBody: 'Transferred PHP 1,500.00 to your Maya Wallet',
      parsedAmountMinor: 150000,
      parsedCurrency: 'PHP',
      dedupeHash: 'hash-transfer-1500',
    );
    await env.staged.insertIfNew(event);

    // Credit card destination must be rejected
    await expectLater(
      env.service.confirmStagedEvent(
        event: event,
        paymentAccountUuid: env.bpiSavings.uuid,
        transferToAccountUuid: env.bpiCard.uuid,
        isTransfer: true,
      ),
      throwsA(isA<InvalidPostingException>()),
    );

    // Asset-to-asset wallet transfer succeeds
    await env.service.confirmStagedEvent(
      event: event,
      paymentAccountUuid: env.bpiSavings.uuid,
      transferToAccountUuid: env.maya.uuid,
      isTransfer: true,
      merchantName: 'Top up Maya',
    );

    expect(await walletBalance(env.ledger, env.bpiSavings.uuid), 350000);
    expect(await walletBalance(env.ledger, env.maya.uuid), 250000);
    final updatedEvent = await env.staged.getByUuid(event.uuid);
    expect(updatedEvent?.status, StagedEventStatus.confirmed);
  });

  test(
      'Reused Google Messages thread notificationKey does not block future Maya SMS while identical scans still dedupe',
      () async {
    final env = await createEnv();
    addTearDown(env.db.close);

    const threadKey =
        '0|com.google.android.apps.messaging|2|com.google.android.apps.messaging:incoming_message:1|10199';
    final day1Time = DateTime(2026, 12, 3, 12, 0).millisecondsSinceEpoch;
    final day2Time = DateTime(2026, 12, 4, 8, 17).millisecondsSinceEpoch;

    // Day 1 Maya SMS staged with Google Messages thread key
    final day1Line =
        '{"packageName":"com.google.android.apps.messaging","title":"Maya","text":"You paid PHP250.00 at Jollibee","bigText":"You paid PHP250.00 at Jollibee","postTime":$day1Time,"notificationKey":"$threadKey"}';
    expect(await env.service.ingestJsonLines([day1Line]), 1);

    // Rescanning the exact same status-bar notification (same key + postTime) must dedupe
    expect(await env.service.ingestJsonLines([day1Line]), 0);

    // Day 2 Maya SMS reuses the exact same Google Messages thread key with a new postTime & body
    final day2Line =
        '{"packageName":"com.google.android.apps.messaging","title":"Maya","text":"You paid PHP120.00 at UL RESEARCH CAFE","bigText":"You paid PHP120.00 at UL RESEARCH CAFE","postTime":$day2Time,"notificationKey":"$threadKey"}';
    expect(await env.service.ingestJsonLines([day2Line]), 1);

    final pending = await env.staged.watchAll(status: StagedEventStatus.pending).first;
    expect(pending, hasLength(2));
    expect(pending.first.parsedAmountMinor, 12000);
    expect(pending.first.androidPackage, 'com.paymaya');
  });

  test(
      'NotificationParserV2 maps all PH bank/wallet SMS senders, parses PhP/Php., and keeps transactions with promo footers',
      () {
    final now = DateTime.now().millisecondsSinceEpoch;

    // Previously dropped SMS senders must all resolve cleanly
    final expectedMappings = <String, String>{
      'Maya': 'com.paymaya',
      'MayaPH': 'com.paymaya',
      'MariBank': 'ph.seabank.seabank',
      'Luvit': 'com.wefund.luvit.app',
      'WeFund': 'com.wefund.luvit.app',
      'Lazada': 'com.lazada.android',
      'LazPayLater': 'com.lazada.android',
      'Home Credit': 'ph.homecredit.capp',
      'ShopeePay': 'com.shopee.ph',
      'SPayLater': 'com.shopee.ph',
      'GrabPay': 'com.grabtaxi.passenger',
      'UBP': 'com.unionbankph.online',
      'UnionBankPH': 'com.unionbankph.online',
      'SecurityBankPH': 'com.securitybank.bbx',
      'SBOL': 'com.securitybank.bbx',
      'BDO Pay': 'ph.com.bdo.pay',
      'MetrobankCard': 'ph.com.metrobank.mcc.mbonline',
      'RCBCBankard': 'com.rcbc.pulz',
      'EastWest': 'com.eastwestbanker.easyway',
      'PayPal': 'com.paypal.android.p2pmobile',
      'CIMB Bank': 'com.cimb.octoph',
    };
    for (final entry in expectedMappings.entries) {
      expect(
        NotificationParserV2.resolveSmsPackage(entry.key),
        entry.value,
        reason: 'SMS sender "${entry.key}" should map to ${entry.value}',
      );
    }

    // Personal contact names resembling short tokens must still be rejected
    expect(NotificationParserV2.resolveSmsPackage('Mayang'), isNull);
    expect(NotificationParserV2.resolveSmsPackage('Grabriel'), isNull);
    expect(NotificationParserV2.resolveSmsPackage('Jennifer P.'), isNull);

    // Mixed-case PhP and Php. amounts parse cleanly
    final bdoParsed = NotificationParserV2.parse(
      RawAndroidNotification(
        packageName: 'com.google.android.apps.messaging',
        title: 'BDO Alert',
        text: 'You paid PhP 1,245.50 at SM Supermarket using your BDO Card ending 4321.',
        postTimeMillis: now,
      ),
    );
    expect(bdoParsed, isNotNull);
    expect(bdoParsed!.amountMinor, 124550);
    expect(bdoParsed.currencyCode, 'PHP');
    expect(bdoParsed.lastFourDigits, '4321');

    final dotPhpParsed = NotificationParserV2.parse(
      RawAndroidNotification(
        packageName: 'com.google.android.apps.messaging',
        title: 'SecurityBankPH',
        text: 'Your payment of Php. 350.00 at Starbucks was approved.',
        postTimeMillis: now,
      ),
    );
    expect(dotPhpParsed, isNotNull);
    expect(dotPhpParsed!.amountMinor, 35000);
    expect(dotPhpParsed.effectivePackage, 'com.securitybank.bbx');

    // Real payment with promo footer ("cashback" / "win") is KEPT
    final receiptWithPromo = NotificationParserV2.parse(
      RawAndroidNotification(
        packageName: 'com.google.android.apps.messaging',
        title: 'Maya',
        text: 'You paid PHP120.00 at UL RESEARCH CAFE. Earn up to 10% cashback and win prizes!',
        postTimeMillis: now,
      ),
    );
    expect(receiptWithPromo, isNotNull);
    expect(receiptWithPromo!.amountMinor, 12000);

    // Pure promo without completed transaction is STILL dropped
    final purePromo = NotificationParserV2.parse(
      RawAndroidNotification(
        packageName: 'com.google.android.apps.messaging',
        title: 'Maya',
        text: 'Spend PHP 500.00 this weekend to earn up to PHP 100.00 cashback and win prizes!',
        postTimeMillis: now,
      ),
    );
    expect(purePromo, isNull);

    // Declined / failed transaction is STILL dropped
    final declined = NotificationParserV2.parse(
      RawAndroidNotification(
        packageName: 'com.google.android.apps.messaging',
        title: 'Maya',
        text: 'Your payment of PHP 120.00 at UL RESEARCH CAFE was declined due to insufficient balance.',
        postTimeMillis: now,
      ),
    );
    expect(declined, isNull);

    // 3DS / Bank OTP prompt containing amount + payment verb is unconditionally dropped
    final otpPrompt = NotificationParserV2.parse(
      RawAndroidNotification(
        packageName: 'com.google.android.apps.messaging',
        title: 'BPI',
        text: 'Your OTP is 482910 for paying PHP 1,200.00 at Shopee. Never share your OTP.',
        postTimeMillis: now,
      ),
    );
    expect(otpPrompt, isNull);
  });

  test(
      'StagedEvent watchByLinkedEntry, voidAndRepost auto-relink, and Expense -> Split Receipt relink',
      () async {
    final env = await createEnv();
    addTearDown(env.db.close);

    final today = todayIsoDate();
    final event = StagedEvent(
      uuid: newUuidV7(),
      receivedAt: DateTime.now().millisecondsSinceEpoch,
      androidPackage: 'com.bpi.ng.mobilebanking',
      rawTitle: 'BPI Credit Card Purchase',
      rawBody: 'You spent PHP 1,534.50 at PIZZA HUT with your BPI Rewards Card',
      parsedAmountMinor: 153450,
      parsedCurrency: 'PHP',
      dedupeHash: 'hash-pizzahut-153450',
    );
    await env.staged.insertIfNew(event);

    // 1. Confirm bank alert as a full ₱1,534.50 Expense
    final expUuid = await env.service.confirmStagedEvent(
      event: event,
      paymentAccountUuid: env.bpiCard.uuid,
      expenseOrIncomeAccountUuid: env.food.uuid,
      merchantName: 'Pizza Hut',
    );

    final linkedInitial = await env.staged.watchByLinkedEntry(expUuid).first;
    expect(linkedInitial, hasLength(1));
    expect(linkedInitial.first.uuid, event.uuid);

    // 2. Edit & Replace via voidAndRepost automatically re-points staged_events
    final editedUuid = await env.ledger.voidAndRepost(
      expUuid,
      replacement: EntryDraft(
        date: today,
        kind: EntryKind.expense,
        memo: 'Pizza Hut Team Lunch',
        postings: [
          PostingDraft.debit(
            accountUuid: env.food.uuid,
            amountMinor: 153450,
            currencyCode: 'PHP',
          ),
          PostingDraft.credit(
            accountUuid: env.bpiCard.uuid,
            amountMinor: 153450,
            currencyCode: 'PHP',
          ),
        ],
      ),
    );
    expect(await env.staged.watchByLinkedEntry(expUuid).first, isEmpty);
    final linkedAfterEdit =
        await env.staged.watchByLinkedEntry(editedUuid).first;
    expect(linkedAfterEdit, hasLength(1));
    expect(linkedAfterEdit.first.uuid, event.uuid);

    // 3. Replace Expense with Split Receipt (Me + Alice + Diego = ₱511.50 each)
    await env.ledger.voidAndRepost(editedUuid);
    final splitUuid = await env.ledger.postReceipt(
      date: today,
      payerPersonUuid: env.me.uuid,
      paymentAccountUuid: env.bpiCard.uuid,
      currencyCode: 'PHP',
      memo: 'Pizza Hut Split',
      items: [
        ReceiptItemDraft(
          name: 'Pizza Bundle',
          qty: 1,
          unitPriceMinor: 153450,
          lineTotalMinor: 153450,
          expenseAccountUuid: env.food.uuid,
          assigneePersonUuids: [env.me.uuid, env.alice.uuid, env.diego.uuid],
        ),
      ],
    );
    await env.staged.relinkEntry(editedUuid, splitUuid);

    expect(await env.staged.watchByLinkedEntry(editedUuid).first, isEmpty);
    final linkedAfterSplit =
        await env.staged.watchByLinkedEntry(splitUuid).first;
    expect(linkedAfterSplit, hasLength(1));
    expect(linkedAfterSplit.first.rawBody, contains('PIZZA HUT'));

    // Personal food spend is now only my 1/3 share (₱511.50), not full ₱1,534.50!
    final details = await env.ledger.watchEntryDetails(splitUuid).first;
    expect(details, isNotNull);
    final myExpensePostings = details!.postings
        .where((p) => p.accountUuid == env.food.uuid && p.debitMinor > 0)
        .fold<int>(0, (s, p) => s + p.debitMinor);
    expect(myExpensePostings, 51150);
  });

  test(
    'USD card alert converts into PHP ledger postings while keeping merchant clean and preserving USD memo note',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final parsed = NotificationParserV2.parse(
        RawAndroidNotification(
          packageName: 'com.paymaya',
          title: 'You paid USD5.00 at Google CLOUD JMVBSD',
          text:
              'You paid USD5.00 at Google CLOUD JMVBSD using card ending in 5018. Ref. No. ac25dd48ce23',
          postTimeMillis: nowMs,
          notificationKey: 'maya:usd5',
        ),
      );
      expect(parsed, isNotNull);
      expect(parsed!.amountMinor, 500);
      expect(parsed.currencyCode, 'USD');

      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: nowMs,
        androidPackage: parsed.effectivePackage,
        rawTitle: 'You paid USD5.00 at Google CLOUD JMVBSD',
        rawBody:
            'You paid USD5.00 at Google CLOUD JMVBSD using card ending in 5018. Ref. No. ac25dd48ce23',
        parsedAmountMinor: parsed.amountMinor,
        parsedCurrency: parsed.currencyCode,
        dedupeHash: parsed.dedupeHash,
        notificationKey: 'maya:usd5',
      );
      await env.staged.insertIfNew(event);

      // Convert $5.00 USD -> ₱292.50 PHP on a PHP credit card
      final convertedMinor = CurrencyConverter.convertMinor(
        sourceMinor: event.parsedAmountMinor!,
        sourceSpec: CurrencySpec.usd,
        targetSpec: CurrencySpec.php,
        rate: 58.50,
      );
      expect(convertedMinor, 29250);

      final memoWithNote = CurrencyConverter.appendForeignNote(
        'Google CLOUD JMVBSD',
        sourceMinor: 500,
        sourceSpec: CurrencySpec.usd,
        rate: 58.50,
        targetSpec: CurrencySpec.php,
      );

      final entryUuid = await env.service.confirmStagedEvent(
        event: event,
        expenseOrIncomeAccountUuid: env.food.uuid,
        paymentAccountUuid: env.bpiCard.uuid,
        merchantName: 'Google CLOUD JMVBSD',
        memo: memoWithNote,
        overrideAmountMinor: convertedMinor,
        overrideCurrencyCode: 'PHP',
      );

      final details = await env.ledger.watchEntryDetails(entryUuid).first;
      expect(details, isNotNull);
      expect(details!.entry.memo, r'Google CLOUD JMVBSD ($5.00 @ ₱58.50)');
      expect(details.merchantName, 'Google CLOUD JMVBSD');
      expect(details.postings, hasLength(2));
      for (final p in details.postings) {
        expect(p.currencyCode, 'PHP');
      }
      expect(details.totalDebitMinor, 29250);

      // Verify PHP credit card balance reflects the converted PHP charge!
      // (Starting opening balance is ₱1,000.00 = 100000 + ₱292.50 = 129250)
      expect(await walletBalance(env.ledger, env.bpiCard.uuid), 129250);

      // Also verify cross-currency duplicate matching detects this PHP entry
      // against another USD5.00 alert within the ±6% FX spread.
      final dupEvent = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: nowMs + 60000,
        androidPackage: 'com.paymaya',
        rawTitle: 'Google CLOUD JMVBSD',
        rawBody: 'You paid USD5.00 at Google CLOUD JMVBSD using card 5018',
        parsedAmountMinor: 500,
        parsedCurrency: 'USD',
        dedupeHash: 'dup-usd-check',
        status: StagedEventStatus.pending,
      );
      final matches = await env.service.findReceiptMatches(dupEvent);
      expect(matches.any((m) => m.entryUuid == entryUuid), isTrue);
      expect(
        matches.firstWhere((m) => m.entryUuid == entryUuid).currencyCode,
        'PHP',
      );
    },
  );

  test(
    'Credit Card payment alerts auto-classify as cardPayment, lower card balance, and raise remaining limit',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      // 1. Parser recognizes credit card payments as isCardPayment = true (not isTransfer / isIncome)
      final paymentParsed = NotificationParserV2.parse(
        RawAndroidNotification(
          packageName: 'com.bpi.ng.mobilebanking',
          title: 'BPI Credit Card Payment',
          text: 'Your credit card payment of PHP 500.00 was processed',
          postTimeMillis: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      expect(paymentParsed, isNotNull);
      expect(paymentParsed!.isCardPayment, isTrue);
      expect(paymentParsed.isTransfer, isFalse);
      expect(paymentParsed.isIncome, isFalse);

      // 2. Normal credit card purchases are NOT misclassified as card payments
      final purchaseParsed = NotificationParserV2.parse(
        RawAndroidNotification(
          packageName: 'com.paymaya',
          title: 'Jollibee',
          text: 'You paid PHP 250.00 at Jollibee using your Maya Credit Card',
          postTimeMillis: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      expect(purchaseParsed, isNotNull);
      expect(purchaseParsed!.isCardPayment, isFalse);

      // 3. Staged card payment alert suggests StagedEventActionKind.cardPayment
      // with asset wallet -> credit card preselected!
      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: DateTime.now().millisecondsSinceEpoch,
        androidPackage: 'com.bpi.ng.mobilebanking',
        rawTitle: 'BPI Credit Card Payment',
        rawBody: 'Your credit card payment of PHP 500.00 was processed',
        parsedAmountMinor: 50000,
        parsedCurrency: 'PHP',
        dedupeHash: 'hash-cc-pay-500',
      );
      await env.staged.insertIfNew(event);

      final suggestion = await env.service.prepareStagedEventReview(event);
      expect(suggestion.suggestedAction, StagedEventActionKind.cardPayment);
      expect(suggestion.suggestedToWalletUuid, env.bpiCard.uuid);

      // 4. Confirming as isCardPayment lowers asset wallet AND lowers card owed
      final beforeSavings = await walletBalance(env.ledger, env.bpiSavings.uuid);
      final beforeCard = await walletBalance(env.ledger, env.bpiCard.uuid);

      final entryUuid = await env.service.confirmStagedEvent(
        event: event,
        paymentAccountUuid: env.bpiSavings.uuid,
        transferToAccountUuid: env.bpiCard.uuid,
        isCardPayment: true,
        merchantName: 'BPI Card Payment',
      );

      final afterSavings = await walletBalance(env.ledger, env.bpiSavings.uuid);
      final afterCard = await walletBalance(env.ledger, env.bpiCard.uuid);
      expect(afterSavings, beforeSavings - 50000);
      expect(afterCard, beforeCard - 50000);

      final details = await env.ledger.watchEntryDetails(entryUuid).first;
      expect(details?.entry.kind, EntryKind.transfer);
    },
  );

  test(
    'Card payment alert with interest split posts 3-line balanced entry (principal reduces card, only fee hits expense)',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      // Alert arrives for ₱1,050.00 payment (₱1,000.00 principal + ₱50.00 5% interest fee)
      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: DateTime.now().millisecondsSinceEpoch,
        androidPackage: 'com.paymaya',
        rawTitle: 'Maya Easy Credit Payment',
        rawBody: 'Your credit card payment of PHP 1,050.00 was processed',
        parsedAmountMinor: 105000,
        parsedCurrency: 'PHP',
        dedupeHash: 'hash-ec-pay-1050',
      );
      await env.staged.insertIfNew(event);

      final beforeSavings = await walletBalance(env.ledger, env.bpiSavings.uuid);
      final beforeCard = await walletBalance(env.ledger, env.bpiCard.uuid);
      final beforeFeeExp = await walletBalance(env.ledger, env.food.uuid);

      final entryUuid = await env.service.confirmStagedEvent(
        event: event,
        paymentAccountUuid: env.bpiSavings.uuid,
        transferToAccountUuid: env.bpiCard.uuid,
        isCardPayment: true,
        cardPaymentInterestMinor: 5000, // ₱50.00 fee
        cardPaymentInterestAccountUuid: env.food.uuid,
        merchantName: 'Maya Easy Credit Payment',
      );

      // Wallet drops by full ₱1,050.00
      expect(
        await walletBalance(env.ledger, env.bpiSavings.uuid),
        beforeSavings - 105000,
      );
      // Card liability drops by ₱1,000.00 principal ONLY
      expect(
        await walletBalance(env.ledger, env.bpiCard.uuid),
        beforeCard - 100000,
      );
      // Expense increases by ₱50.00 interest/fee ONLY
      expect(
        await walletBalance(env.ledger, env.food.uuid),
        beforeFeeExp + 5000,
      );

      final details = await env.ledger.watchEntryDetails(entryUuid).first;
      expect(details, isNotNull);
      expect(details!.postings, hasLength(3));
      expect(details.totalDebitMinor, 105000);
    },
  );

  test(
    'BNPL repayment alert auto-matches liability account and settles/splits linked ScheduleOccurrence',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      final groups = await env.db.select(env.db.accountGroups).get();
      final bnplGrp = groups.firstWhere(
        (g) => g.name.toLowerCase().contains('bnpl'),
      );
      final lazPay = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: bnplGrp.uuid,
        currencyCode: 'PHP',
        name: 'LazPayLater',
        nature: AccountNature.liability,
      );
      await DriftAccountRepository(env.db).upsert(lazPay);

      final schedRepo = DriftScheduleRepository(env.db);
      final schedUuid = newUuidV7();
      await schedRepo.upsertWithOccurrences(
        LedgerSchedule(
          uuid: schedUuid,
          name: 'LazPayLater',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: lazPay.uuid,
          nextRunDate: '2027-01-16',
          remainingCycles: 1,
          templateJson: ScheduleTemplate(
            amountMinor: 694253,
            currencyCode: 'PHP',
            liabilityAccountUuid: lazPay.uuid,
          ).toJsonString(),
        ),
        const [
          ScheduleOccurrenceDraft(
            sequence: 1,
            dueDate: '2027-01-16',
            amountMinor: 694253,
            currencyCode: 'PHP',
          ),
        ],
      );

      final parsed = NotificationParserV2.parse(
        RawAndroidNotification(
          packageName: 'com.paymaya',
          title: 'Maya',
          text: 'Success! You paid PHP3000.00 at LazPayLater.',
          postTimeMillis: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      expect(parsed?.isCardPayment, isTrue);

      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: DateTime.now().millisecondsSinceEpoch,
        androidPackage: 'com.paymaya',
        rawTitle: 'Maya',
        rawBody: 'Success! You paid PHP3000.00 at LazPayLater.',
        parsedAmountMinor: 300000,
        parsedCurrency: 'PHP',
        dedupeHash: 'hash-laz-3000',
      );
      await env.staged.insertIfNew(event);

      final suggestion = await env.service.prepareStagedEventReview(event);
      expect(suggestion.suggestedAction, StagedEventActionKind.cardPayment);
      expect(suggestion.suggestedToWalletUuid, lazPay.uuid);
      expect(suggestion.defaultSelectedScheduleDue, isNotNull);
      final due = suggestion.defaultSelectedScheduleDue!;

      final entryUuid = await env.service.confirmStagedEvent(
        event: event,
        paymentAccountUuid: env.bpiSavings.uuid,
        transferToAccountUuid: lazPay.uuid,
        isCardPayment: true,
        dueSettlement: CreditDueSettlementSelection(
          scheduleUuid: due.scheduleUuid,
          occurrenceUuid: due.occurrenceUuid,
          dueDate: due.dueDate,
          splitRemaining: true,
        ),
      );

      final occsAfter = await schedRepo.watchOccurrences(schedUuid).first;
      expect(occsAfter, hasLength(2));
      final paid = occsAfter.firstWhere((o) => o.isPaid);
      final unpaid = occsAfter.firstWhere((o) => !o.isPaid);
      expect(paid.amountMinor, 300000);
      expect(paid.linkedEntryUuid, entryUuid);
      expect(unpaid.amountMinor, 394253);
    },
  );

  test(
    'Google Wallet tap notification ("7-Eleven-ST0870" / "₱99.00 with Maya Landers") parses, matches Maya Landers card, and ingests cleanly',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      final ccGroup = (await env.db.select(env.db.accountGroups).get())
          .firstWhere((g) => g.nature == AccountNature.liability.dbValue);
      final mayaLanders = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ccGroup.uuid,
        currencyCode: 'PHP',
        name: 'Maya Landers',
        nature: AccountNature.liability,
      );
      await DriftAccountRepository(env.db).upsert(mayaLanders);

      final line =
          '{"packageName":"com.google.android.apps.walletnfcrel",'
          '"title":"7-Eleven-ST0870",'
          '"text":"₱99.00 with Maya Landers",'
          '"postTime":1796859407996,'
          '"notificationKey":"0|com.google.android.apps.walletnfcrel|1001|1764850668|10486"}';

      final inserted = await env.service.ingestJsonLines([line]);
      expect(inserted, 1);

      final pending = await env.staged
          .watchAll(status: StagedEventStatus.pending)
          .first;
      expect(pending, hasLength(1));
      expect(pending.first.androidPackage, 'com.google.android.apps.walletnfcrel');
      expect(pending.first.parsedAmountMinor, 9900);
      expect(pending.first.parsedCurrency, 'PHP');

      final raw = RawAndroidNotification.tryParseJsonLine(line)!;
      final parsed = NotificationParserV2.parse(raw)!;
      final matched = NotificationParserV2.matchAccount(
        parsed: parsed,
        rawText: raw.combinedText,
        accounts: await DriftAccountRepository(env.db).watchAll().first,
      );
      expect(matched?.uuid, mayaLanders.uuid);
    },
  );

  test(
    'Concurrent live-push and resume-scan ingestJsonLines calls serialize cleanly without duplicating cross-package MRT3 alerts',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      const walletLine =
          '{"packageName":"com.google.android.apps.walletnfcrel",'
          '"title":"DOTr-MRT3",'
          '"text":"₱10.00 with Maya Landers",'
          '"postTime":1796944778567,'
          '"notificationKey":"0|com.google.android.apps.walletnfcrel|1001|-504159950|10486@1796944778567"}';
      const mayaSmsLine =
          '{"packageName":"com.google.android.apps.messaging",'
          '"title":"Maya",'
          '"text":"You paid PHP10.00 at DOTr-MRT3 using card ending in 5018. Ref. No. c980b06564e2",'
          '"postTime":1796944776991,'
          '"notificationKey":"0|com.google.android.apps.messaging|2|msg#1"}';

      // Fire both concurrently (simulating live onNotificationCaptured +
      // AppLifecycleState.resumed scanStatusBarNow overlapping).
      await Future.wait([
        env.service.ingestJsonLines([walletLine]),
        env.service.ingestJsonLines([walletLine, mayaSmsLine]),
        env.service.ingestJsonLines([mayaSmsLine]),
      ]);

      final pending = await env.staged
          .watchAll(status: StagedEventStatus.pending)
          .first;
      expect(pending, hasLength(1));
      expect(pending.first.androidPackage, 'com.paymaya');
      expect(pending.first.parsedAmountMinor, 1000);
    },
  );

  test(
    'Alias learning never stores generic rawTitle "maya", purges poisoned aliases, deduplicates, and updates merchant default category',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      final merchantRepo = DriftMerchantRepository(env.db);
      final allAccs = await env.accounts.watchAll().first;
      final shopping = allAccs.firstWhere((a) => a.name == 'Shopping');
      final coffee = allAccs.firstWhere(
        (a) => a.name.toLowerCase().contains('coffee') || a.name == 'Food & Dining',
      );

      // Seed a legacy poisoned alias ("maya" -> unrelated merchant).
      final oldMerchant = Merchant(
        uuid: newUuidV7(),
        name: 'Old Merchant',
        defaultExpenseAccountUuid: coffee.uuid,
      );
      await merchantRepo.upsert(oldMerchant);
      await merchantRepo.upsertAlias(
        MerchantAlias(
          uuid: newUuidV7(),
          merchantUuid: oldMerchant.uuid,
          rawPattern: 'maya',
          defaultAccountUuid: env.maya.uuid,
        ),
      );

      const line1 =
          '{"packageName":"com.paymaya",'
          '"title":"Maya",'
          '"text":"You paid PHP 499.00 at SM STORE-MEGAMALL using card ending in 5018.",'
          '"postTime":1797400000000}';
      expect(await env.service.ingestJsonLines([line1]), 1);

      // Poisoned "maya" alias should be purged automatically.
      expect(await merchantRepo.resolveByRawPattern('maya'), isNull);

      final ev1 = (await env.staged.watchAll(status: StagedEventStatus.pending).first).first;
      // Unseen SM STORE-MEGAMALL should be guessed as Shopping, not Coffee!
      final suggestion1 = await env.service.prepareStagedEventReview(ev1);
      expect(suggestion1.suggestedCategoryUuid, shopping.uuid);

      // Confirm once as coffee, then confirm a second alert as Shopping -> default updates!
      await env.service.confirmStagedEvent(
        event: ev1,
        isIncome: false,
        paymentAccountUuid: env.maya.uuid,
        expenseOrIncomeAccountUuid: coffee.uuid,
        merchantName: 'SM STORE-MEGAMALL',
        memo: 'SM STORE-MEGAMALL',
      );

      const line2 =
          '{"packageName":"com.paymaya",'
          '"title":"Maya",'
          '"text":"You paid PHP 599.00 at SM STORE-MEGAMALL using card ending in 5018.",'
          '"postTime":1797400300000}';
      expect(await env.service.ingestJsonLines([line2]), 1);
      final ev2 = (await env.staged.watchAll(status: StagedEventStatus.pending).first).first;
      await env.service.confirmStagedEvent(
        event: ev2,
        isIncome: false,
        paymentAccountUuid: env.maya.uuid,
        expenseOrIncomeAccountUuid: shopping.uuid,
        merchantName: 'SM STORE-MEGAMALL',
        memo: 'SM STORE-MEGAMALL',
      );

      // Verify no "maya" alias was created, alias is deduplicated, and default category updated.
      expect(await merchantRepo.resolveByRawPattern('maya'), isNull);
      final activeAliases = await (env.db.select(env.db.merchantAliases)
            ..where((t) => t.deletedAt.isNull()))
          .get();
      expect(
        activeAliases.where((a) => a.rawPattern == 'sm store megamall').length,
        1,
      );
      final smMerch = (await merchantRepo.watchAll().first)
          .firstWhere((m) => m.name == 'SM STORE-MEGAMALL');
      expect(smMerch.defaultExpenseAccountUuid, shopping.uuid);
    },
  );

  test(
    'PH category classifier and GrabFood override suggest accurate categories for first-time merchants',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      final allAccs = await env.accounts.watchAll().first;
      final expenseCats = allAccs
          .where((a) => !a.isSystem && !a.archived && a.nature == AccountNature.expense)
          .toList();

      expect(
        NotificationParserV2.suggestExpenseCategory(
          merchantLabel: 'THE LANDMARK DEPARTMENT S',
          rawText: 'You paid PHP 519.00 at THE LANDMARK DEPARTMENT S',
          expenseCategories: expenseCats,
        )?.name,
        'Shopping',
      );
      expect(
        NotificationParserV2.suggestExpenseCategory(
          merchantLabel: 'TRINOMA CINEMAS-QC',
          rawText: 'You paid PHP 440.00 at TRINOMA CINEMAS-QC',
          expenseCategories: expenseCats,
        )?.name,
        'Entertainment',
      );
      expect(
        NotificationParserV2.suggestExpenseCategory(
          merchantLabel: 'DOTr MRT-3',
          rawText: 'You paid PHP 10.00 at DOTr MRT-3',
          expenseCategories: expenseCats,
        )?.name,
        'Transport',
      );
      expect(
        NotificationParserV2.suggestExpenseCategory(
          merchantLabel: 'Google Cloud',
          rawText: 'You paid USD 5.00 at Google CLOUD JMVBSD',
          expenseCategories: expenseCats,
        )?.name,
        'Bills & Utilities',
      );
      expect(
        NotificationParserV2.suggestExpenseCategory(
          merchantLabel: 'GrabFood',
          rawText: 'You paid PHP 189.68 at GrabFood',
          expenseCategories: expenseCats,
        )?.name,
        'Food & Dining',
      );
    },
  );

  test(
    'Transfer direction and Pay Card auto-fill handle Maya Savings/Wallet, GoalSave, ATM, and Maya Credit Cards',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      final groups = await DriftAccountGroupRepository(env.db).watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final bankGroup = groups.firstWhere((g) => g.name == 'Bank');
      final ccGroup = groups.firstWhere((g) => g.name == 'Credit Card');
      final providers = await DriftProviderRepository(env.db).watchAll().first;
      final mayaProv = providers.firstWhere((p) => p.name == 'Maya');
      final goTymeProv = providers.firstWhere((p) => p.name.contains('GoTyme'));

      // Attach Maya provider to Maya Wallet and add Maya Savings, Maya Landers, Maya Easy Credit, GoTyme, Goal Save.
      await env.accounts.upsert(env.maya.copyWith(providerUuid: mayaProv.uuid));
      final mayaSavings = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: bankGroup.uuid,
        providerUuid: mayaProv.uuid,
        currencyCode: 'PHP',
        name: 'Maya Savings',
        nature: AccountNature.asset,
      );
      final mayaLanders = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ccGroup.uuid,
        providerUuid: mayaProv.uuid,
        currencyCode: 'PHP',
        name: 'Maya Landers',
        nature: AccountNature.liability,
        lastFourDigits: '5018',
      );
      final mayaEasyCredit = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ccGroup.uuid,
        providerUuid: mayaProv.uuid,
        currencyCode: 'PHP',
        name: 'Maya Easy Credit',
        nature: AccountNature.liability,
      );
      final goTyme = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: bankGroup.uuid,
        providerUuid: goTymeProv.uuid,
        currencyCode: 'PHP',
        name: 'GoTyme',
        nature: AccountNature.asset,
      );
      final goalSave = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        providerUuid: goTymeProv.uuid,
        currencyCode: 'PHP',
        name: 'Goal Save',
        nature: AccountNature.asset,
      );
      final cashGroup = groups.firstWhere((g) => g.name == 'Cash');
      final cash = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: cashGroup.uuid,
        currencyCode: 'PHP',
        name: 'Cash',
        nature: AccountNature.asset,
      );
      for (final a in [mayaSavings, mayaLanders, mayaEasyCredit, goTyme, goalSave, cash]) {
        await env.accounts.upsert(a);
      }

      // 1. Maya Wallet Cash In -> Maya Savings -> Maya Wallet
      await env.service.ingestJsonLines([
        '{"packageName":"com.paymaya","title":"Wallet · Cash in successful 👍","text":"PHP 500.00 added to your Maya Wallet.","postTime":1797410000000}',
      ]);
      final ev1 = (await env.staged.watchAll(status: StagedEventStatus.pending).first).last;
      final s1 = await env.service.prepareStagedEventReview(ev1);
      expect(s1.suggestedAction, StagedEventActionKind.transfer);
      expect(s1.suggestedWalletUuid, mayaSavings.uuid);
      expect(s1.suggestedToWalletUuid, env.maya.uuid);

      // 2. Maya Savings Money Deposited -> Maya Wallet -> Maya Savings
      await env.service.ingestJsonLines([
        '{"packageName":"com.paymaya","title":"Savings · Money deposited 👍","text":"PHP 25,000.00 deposited to Maya Savings.","postTime":1797410600000}',
      ]);
      final ev2 = (await env.staged.watchAll(status: StagedEventStatus.pending).first)
          .firstWhere((e) => e.parsedAmountMinor == 2500000);
      final s2 = await env.service.prepareStagedEventReview(ev2);
      expect(s2.suggestedAction, StagedEventActionKind.transfer);
      expect(s2.suggestedWalletUuid, env.maya.uuid);
      expect(s2.suggestedToWalletUuid, mayaSavings.uuid);

      // 3. GoTyme GoalSave -> GoTyme -> Goal Save
      await env.service.ingestJsonLines([
        '{"packageName":"ph.com.gotyme","title":"GoalSave: Account opened and funds deposited","text":"PHP 1,000.00 deposited to GoalSave.","postTime":1797411200000}',
      ]);
      final ev3 = (await env.staged.watchAll(status: StagedEventStatus.pending).first)
          .firstWhere((e) => e.parsedAmountMinor == 100000);
      final s3 = await env.service.prepareStagedEventReview(ev3);
      expect(s3.suggestedAction, StagedEventActionKind.transfer);
      expect(s3.suggestedWalletUuid, goTyme.uuid);
      expect(s3.suggestedToWalletUuid, goalSave.uuid);

      // 4. BANCNET ATM -> Maya Wallet -> Cash
      await env.service.ingestJsonLines([
        '{"packageName":"com.paymaya","title":"Maya","text":"You withdrew PHP 1,918.00 at BANCNET ATM from your Maya Wallet.","postTime":1797411800000}',
      ]);
      final ev4 = (await env.staged.watchAll(status: StagedEventStatus.pending).first)
          .firstWhere((e) => e.parsedAmountMinor == 191800);
      final s4 = await env.service.prepareStagedEventReview(ev4);
      expect(s4.suggestedAction, StagedEventActionKind.transfer);
      expect(s4.suggestedWalletUuid, env.maya.uuid);
      expect(s4.suggestedToWalletUuid, cash.uuid);

      // 5. Maya Credit Cards bill payment -> Pay Card (Maya Wallet -> Maya Landers)
      await env.service.ingestJsonLines([
        '{"packageName":"com.paymaya","title":"Bill payment processing","text":"Your payment of PHP 3,728.08 to Maya Credit Cards is complete.","postTime":1797412400000}',
      ]);
      final ev5 = (await env.staged.watchAll(status: StagedEventStatus.pending).first)
          .firstWhere((e) => e.parsedAmountMinor == 372808);
      final s5 = await env.service.prepareStagedEventReview(ev5);
      expect(s5.suggestedAction, StagedEventActionKind.cardPayment);
      expect(s5.suggestedWalletUuid, env.maya.uuid);
      expect(s5.suggestedToWalletUuid, mayaLanders.uuid);

      // 6. Maya Easy Credit payment -> Pay Card (Maya Wallet -> Maya Easy Credit)
      await env.service.ingestJsonLines([
        '{"packageName":"com.paymaya","title":"Maya","text":"Payment of PHP 5,529.81 to Maya Easy Credit is complete.","postTime":1797413000000}',
      ]);
      final ev6 = (await env.staged.watchAll(status: StagedEventStatus.pending).first)
          .firstWhere((e) => e.parsedAmountMinor == 552981);
      final s6 = await env.service.prepareStagedEventReview(ev6);
      expect(s6.suggestedAction, StagedEventActionKind.cardPayment);
      expect(s6.suggestedWalletUuid, env.maya.uuid);
      expect(s6.suggestedToWalletUuid, mayaEasyCredit.uuid);
    },
  );

  test(
    'Landers Cashback refund alert bypasses promo noise filter, suggests Refund with original category, and posts balanced EntryKind.refund',
    () async {
      final env = await createEnv();
      addTearDown(env.db.close);

      final providers = await DriftProviderRepository(env.db).watchAll().first;
      final mayaProv = providers.firstWhere((p) => p.name == 'Maya');
      final groups = await DriftAccountGroupRepository(env.db).watchAll().first;
      final ccGroup = groups.firstWhere((g) => g.name == 'Credit Card');

      final landersCard = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ccGroup.uuid,
        providerUuid: mayaProv.uuid,
        currencyCode: 'PHP',
        name: 'Maya Landers Cashback',
        nature: AccountNature.liability,
        creditLimitMinor: 5000000,
      );
      await env.accounts.upsert(landersCard);

      final allAccs = await env.accounts.watchAll().first;
      final shopping = allAccs.firstWhere(
        (a) => a.nature == AccountNature.expense && a.name.toLowerCase().contains('shopping'),
      );

      // 1. Original purchase on Landers Cashback card at LAZADA PHILS (₱618.44)
      final today = todayIsoDate();
      final originalExpenseUuid = await env.ledger.postExpense(
        date: today,
        expenseAccountUuid: shopping.uuid,
        paymentAccountUuid: landersCard.uuid,
        amountMinor: 61844,
        currencyCode: 'PHP',
        memo: 'LAZADA PHILS',
      );
      expect(originalExpenseUuid, isNotEmpty);

      // 2. Notification alert mentions "Landers Cashback" (contains "cashback")
      //    and "refunded" — must NOT be dropped as promo noise, and must parse
      //    as isRefund=true (NOT isIncome or isCardPayment).
      final raw = RawAndroidNotification(
        packageName: 'com.paymaya',
        title: 'Maya',
        text:
            'Your purchase of PHP 618.44 at LAZADA PHILS has been refunded to your Maya Landers Cashback Credit Card.',
        postTimeMillis: DateTime.now().millisecondsSinceEpoch,
      );
      final parsed = NotificationParserV2.parse(raw);
      expect(parsed, isNotNull);
      expect(parsed!.isRefund, isTrue);
      expect(parsed.isIncome, isFalse);
      expect(parsed.isCardPayment, isFalse);
      expect(parsed.isTransfer, isFalse);
      expect(parsed.amountMinor, 61844);
      expect(parsed.merchantLabel, 'Lazada');

      // 3. Ingest & prepare review: must suggest StagedEventActionKind.refund,
      //    match the Landers Cashback card, pick the original Shopping category,
      //    and NOT suggest linking to the original outgoing expense as a dup.
      final inserted = await env.service.ingestJsonLines([
        '{"packageName":"com.paymaya","title":"Maya","text":"Your purchase of PHP 618.44 at LAZADA PHILS has been refunded to your Maya Landers Cashback Credit Card.","postTime":${raw.postTimeMillis}}',
      ]);
      expect(inserted, 1);

      final ev = (await env.staged.watchAll(status: StagedEventStatus.pending).first)
          .firstWhere((e) => e.parsedAmountMinor == 61844);
      final suggestion = await env.service.prepareStagedEventReview(ev);
      expect(suggestion.suggestedAction, StagedEventActionKind.refund);
      expect(suggestion.suggestedWalletUuid, landersCard.uuid);
      expect(suggestion.suggestedCategoryUuid, shopping.uuid);
      expect(suggestion.existingEntryMatches, isEmpty);

      // 4. Confirm as refund: posts DR Landers Cashback / CR Shopping
      final refundEntryUuid = await env.service.confirmStagedEvent(
        event: ev,
        paymentAccountUuid: suggestion.suggestedWalletUuid,
        expenseOrIncomeAccountUuid: suggestion.suggestedCategoryUuid,
        merchantName: suggestion.suggestedMerchantName,
        isRefund: true,
      );

      final refundDetails =
          await env.ledger.watchEntryDetails(refundEntryUuid).first;
      expect(refundDetails, isNotNull);
      expect(refundDetails!.entry.kind, EntryKind.refund);
      expect(refundDetails.totalDebitMinor, 61844);
      expect(
        refundDetails.postings.fold<int>(0, (s, p) => s + p.creditMinor),
        61844,
      );

      // Card balance owed returns to 0 (₱618.44 charge offset by ₱618.44 refund)
      final balances = await env.ledger.watchAccountBalances().first;
      final cardBal =
          balances.firstWhere((b) => b.account.uuid == landersCard.uuid);
      expect(cardBal.balanceMinor, 0);

      // Daily spend in Shopping also nets to 0
      final dailySpend = await env.ledger
          .watchDailySpend(DateRange(startDate: today, endDate: today))
          .first;
      expect(dailySpend.totalMinor, 0);

      // 5. A duplicate refund notification later finds the existing refund match
      final dupRaw = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: raw.postTimeMillis + 300000,
        androidPackage: 'com.paymaya',
        rawTitle: 'Refund Processed',
        rawBody: 'Refund of PHP 618.44 from LAZADA PHILS credited to Landers Cashback.',
        parsedAmountMinor: 61844,
        parsedCurrency: 'PHP',
        dedupeHash: 'dup-refund-test',
        status: StagedEventStatus.pending,
      );
      final matches = await env.service.findReceiptMatches(dupRaw);
      expect(matches.any((m) => m.entryUuid == refundEntryUuid && m.kind == EntryKind.refund), isTrue);
      expect(matches.any((m) => m.entryUuid == originalExpenseUuid), isFalse);
    },
  );

  test(
    'ignores banking login alerts and promo offers with or without amounts',
    () {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final noisySamples = <RawAndroidNotification>[
        RawAndroidNotification(
          packageName: 'com.bpi.ng.mobilebanking',
          title: 'BPI Mobile',
          text: 'Successful login to your BPI account on Xiaomi 15.',
          postTimeMillis: ts,
        ),
        RawAndroidNotification(
          packageName: 'ph.com.gotyme',
          title: 'GoTyme Bank',
          text: 'You have logged in to GoTyme Bank. Not you? Call us.',
          postTimeMillis: ts,
        ),
        RawAndroidNotification(
          packageName: 'com.paymaya',
          title: 'Maya',
          text: 'Special offer! Enjoy up to ₱500 off your next grocery run. Claim now!',
          postTimeMillis: ts,
        ),
        RawAndroidNotification(
          packageName: 'com.globe.gcash.android',
          title: 'GCash',
          text: 'Borrow up to PHP 50,000 with GLoan! Apply now.',
          postTimeMillis: ts,
        ),
        RawAndroidNotification(
          packageName: 'ph.seabank.seabank',
          title: 'SeaBank',
          text: 'Payday sale! Get PHP 200 free voucher when you shop now.',
          postTimeMillis: ts,
        ),
      ];

      for (final sample in noisySamples) {
        expect(
          NotificationParserV2.parse(sample),
          isNull,
          reason: 'Expected noise notification to be ignored: ${sample.text}',
        );
      }
    },
  );
}
