// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly/core/database/database_provider.dart';
import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/categories/models/category_model.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/notifications/controllers/notification_inbox_controller.dart';
import 'package:butterfly/features/notifications/models/captured_notification.dart';
import 'package:butterfly/features/notifications/services/merchant_resolver.dart';
import 'package:butterfly/features/notifications/services/notification_parser.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  group('Workstream 1 — Notification Dedupe, Filter, Parser & Merchant Rules', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    setUp(() async {
      counter++;
      db = await databaseFactoryMemory.openDatabase(
        'ws1_notif_test_${DateTime.now().microsecondsSinceEpoch}_$counter.db',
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
      'cross-package dedupe (Maya + Google Wallet within 2 min) keeps 1 com.paymaya row mapped to Maya Landers regardless of arrival order',
      () async {
        final mayaWallet = Account(
          accountId: 'acc-maya-wallet',
          name: 'Maya Wallet',
          type: AccountType.ewallet,
          currency: '₱',
          matchKeywords: ['maya wallet'],
        );
        final mayaLanders = Account(
          accountId: 'acc-maya-landers',
          name: 'Maya Landers',
          type: AccountType.creditCard,
          currency: '₱',
          lastFourDigits: '5018',
          matchKeywords: ['landers', '5018'],
        );
        await service.saveAccount(mayaWallet);
        await service.saveAccount(mayaLanders);

        final ctrl = container.read(
          notificationInboxControllerProvider.notifier,
        );
        final t0 = DateTime(2026, 12, 1, 12, 0, 0);

        // Order A: Google Wallet arrives FIRST, then native Maya arrives 20s later.
        await ctrl.ingestCapturedNotification(
          CapturedNotification(
            packageName: SupportedFinanceApp.googleWalletPackage,
            title: '7-Eleven',
            text: '₱149.00 with Visa •••• 5018',
            postTimeMillis: t0.millisecondsSinceEpoch,
          ),
        );
        await ctrl.ingestCapturedNotification(
          CapturedNotification(
            packageName: SupportedFinanceApp.mayaPackage,
            title: 'Maya',
            text:
                'You paid PHP 149.00 at 7-Eleven-ST0870 using your Maya Landers card ending in 5018.',
            postTimeMillis: t0
                .add(const Duration(seconds: 20))
                .millisecondsSinceEpoch,
          ),
        );

        var txs = await service.getAllTransactions();
        expect(txs.length, 1);
        expect(txs.first.notificationPackage, SupportedFinanceApp.mayaPackage);
        expect(txs.first.accountId, mayaLanders.accountId);
        expect(txs.first.amount, closeTo(149.0, 0.001));

        // Order B: Native Maya arrives FIRST, then Google Wallet arrives 45s later.
        final t1 = DateTime(2026, 12, 1, 14, 0, 0);
        await ctrl.ingestCapturedNotification(
          CapturedNotification(
            packageName: SupportedFinanceApp.mayaPackage,
            title: 'Maya',
            text:
                'You paid PHP 149.00 at 7-Eleven-ST0870 using your Maya Landers card ending in 5018.',
            postTimeMillis: t1.millisecondsSinceEpoch,
          ),
        );
        final gwDup = await ctrl.ingestCapturedNotification(
          CapturedNotification(
            packageName: SupportedFinanceApp.googleWalletPackage,
            title: '7-Eleven',
            text: '₱149.00 with Visa •••• 5018',
            postTimeMillis: t1
                .add(const Duration(seconds: 45))
                .millisecondsSinceEpoch,
          ),
        );
        expect(gwDup, isNull);

        txs = await service.getAllTransactions();
        expect(txs.length, 2);
        expect(
          txs.every(
            (t) =>
                t.notificationPackage == SupportedFinanceApp.mayaPackage &&
                t.accountId == mayaLanders.accountId,
          ),
          isTrue,
        );
      },
    );

    test(
      'promo and non-transactional alerts (Cashback, Limit Up, raffle, 0% interest, being processed, scratch, win) create 0 rows',
      () async {
        final ctrl = container.read(
          notificationInboxControllerProvider.notifier,
        );
        final now = DateTime(2026, 12, 1, 10, 0).millisecondsSinceEpoch;
        final promoSamples = [
          CapturedNotification(
            packageName: SupportedFinanceApp.mayaPackage,
            title: 'Scratch And Reveal',
            text: 'Congrats! Scratch to claim PHP 500 cashback reward!',
            postTimeMillis: now,
          ),
          CapturedNotification(
            packageName: SupportedFinanceApp.atomePackage,
            title: 'Limit Up!',
            text: 'Your credit limit is now PHP 8,400.00!',
            postTimeMillis: now + 1000,
          ),
          CapturedNotification(
            packageName: SupportedFinanceApp.mayaPackage,
            title: 'Raffle Entry Earned',
            text: 'You earned a raffle entry to win PHP 5,000!',
            postTimeMillis: now + 2000,
          ),
          CapturedNotification(
            packageName: SupportedFinanceApp.mayaPackage,
            title: '0% Interest Promo',
            text: 'Enjoy 0% interest installment up to PHP 10,000!',
            postTimeMillis: now + 3000,
          ),
          CapturedNotification(
            packageName: SupportedFinanceApp.mayaPackage,
            title: 'Transfer Update',
            text: 'Your transfer of PHP 14,000.00 is being processed.',
            postTimeMillis: now + 4000,
          ),
          CapturedNotification(
            packageName: SupportedFinanceApp.gcashPackage,
            title: 'Sure-Win Deals',
            text: 'Sure-win PHP 1,000 voucher waiting for you!',
            postTimeMillis: now + 5000,
          ),
        ];

        for (final sample in promoSamples) {
          final tx = await ctrl.ingestCapturedNotification(sample);
          expect(tx, isNull, reason: 'Should drop promo: ${sample.title}');
        }

        expect(await service.getAllTransactions(), isEmpty);
        expect(await service.getAllMerchantRules(), isEmpty);
      },
    );

    test(
      'Maya · Success! You paid PHP1500.00 at Atome parses exact amount 1500.00 (not 150.00)',
      () {
        final cases = [
          'Success! You paid PHP1500.00 at Atome',
          'Success! You paid PHP 1,500.00 at Atome',
          'Success! You paid ₱1,500.00 at Atome',
          'Success! You paid php1500.00 at Atome',
        ];
        for (final text in cases) {
          final parsed = NotificationParser.parse(
            CapturedNotification(
              packageName: SupportedFinanceApp.mayaPackage,
              title: 'Maya',
              text: text,
              postTimeMillis: DateTime(2026, 12, 1, 9, 0).millisecondsSinceEpoch,
            ),
          );
          expect(parsed, isNotNull, reason: 'Failed to parse: $text');
          expect(parsed!.amount, closeTo(1500.0, 0.001), reason: text);
          expect(parsed.currency, '₱');
        }
      },
    );

    test('test notification simulator writes 0 records to Sembast', () async {
      final ctrl = container.read(
        notificationInboxControllerProvider.notifier,
      );
      final preview = await ctrl.ingestCapturedNotification(
        CapturedNotification(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You paid ₱299.00 at Jollibee.',
          postTimeMillis: DateTime(2026, 12, 1, 11, 0).millisecondsSinceEpoch,
          isTestTrigger: true,
        ),
      );
      expect(preview, isNotNull);
      expect(container.read(lastCapturedNotificationProvider), isNotNull);
      expect(await service.getAllTransactions(), isEmpty);
      expect(await service.getAllMerchantRules(), isEmpty);
    });

    test(
      'ignoring a notification creates 0 MerchantRule rows, and boilerplate/stopwords are normalized or rejected',
      () async {
        final ctrl = container.read(
          notificationInboxControllerProvider.notifier,
        );
        final tx = await ctrl.ingestCapturedNotification(
          CapturedNotification(
            packageName: SupportedFinanceApp.mayaPackage,
            title: 'Maya',
            text: 'You paid PHP 100.00 at Google One London GBR is complete.',
            postTimeMillis: DateTime(2026, 12, 1, 15, 0).millisecondsSinceEpoch,
          ),
        );
        expect(tx, isNotNull);
        expect(await service.getAllMerchantRules(), isEmpty);

        await ctrl.ignoreTransaction(tx!);
        expect(await service.getAllMerchantRules(), isEmpty);

        // Boilerplate normalization check
        expect(
          NotificationParser.normalizeMerchant(
            'google google one london gbr is complete',
          ),
          'google google one london gbr',
        );
        expect(
          NotificationParser.normalizeMerchant('scratch and reveal yours'),
          'scratch and reveal',
        );

        // Generic single-word stopwords rejected
        expect(MerchantResolver.isValidMerchantRuleKey('pay'), isFalse);
        expect(MerchantResolver.isValidMerchantRuleKey('php'), isFalse);
        expect(MerchantResolver.isValidMerchantRuleKey('maya'), isFalse);
        expect(
          MerchantResolver.isValidMerchantRuleKey('google one london gbr'),
          isTrue,
        );

        // Confirming a generic stopword merchant does NOT create a junk rule
        final junkTx = FinanceTransaction(
          txId: 'tx-stopword',
          type: TransactionType.expense,
          amount: 50.0,
          currency: '₱',
          title: 'Pay',
          merchant: 'pay',
          date: DateTime(2026, 12, 1, 16, 0),
          source: TransactionSource.notification,
          status: TransactionStatus.pending,
        );
        await service.saveTransaction(junkTx);
        await ctrl.confirmTransaction(
          junkTx,
          categoryId: FinanceCategory.otherId,
        );
        expect(await service.getAllMerchantRules(), isEmpty);
      },
    );
  });
}
