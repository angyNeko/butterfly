// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly/core/database/database_provider.dart';
import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/dashboard/views/dashboard_view.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/installments/models/installment_plan_model.dart';
import 'package:butterfly/features/notifications/controllers/notification_inbox_controller.dart';
import 'package:butterfly/features/notifications/models/captured_notification.dart';
import 'package:butterfly/features/notifications/services/notification_platform_service.dart';
import 'package:butterfly/features/people/models/settlement_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

String _encodeNotif({
  required String packageName,
  required String title,
  required String text,
  String bigText = '',
  required DateTime time,
  String? notificationKey,
  bool isTestTrigger = false,
}) {
  return jsonEncode({
    'packageName': packageName,
    'title': title,
    'text': text,
    'bigText': bigText,
    'subText': '',
    'postTime': time.millisecondsSinceEpoch,
    'isTestTrigger': isTestTrigger,
    'notificationKey': ?notificationKey,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Status-bar rescan & deduplication hardening', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    List<String> mockDrainLines = const [];
    List<String> mockActiveLines = const [];

    setUp(() async {
      counter++;
      mockDrainLines = const [];
      mockActiveLines = const [];
      NotificationPlatformService.debugOverrideIsAndroid = true;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(NotificationPlatformService.channel, (
            MethodCall call,
          ) async {
            switch (call.method) {
              case 'drainInbox':
                final copy = List<String>.from(mockDrainLines);
                mockDrainLines = const [];
                return copy;
              case 'scanActiveNotifications':
                return List<String>.from(mockActiveLines);
              default:
                return null;
            }
          });

      db = await databaseFactoryMemory.openDatabase(
        'status_bar_rescan_${DateTime.now().microsecondsSinceEpoch}_$counter.db',
      );
      service = await SembastService.createForTesting(db);
      container = ProviderContainer(
        overrides: [dbProvider.overrideWithValue(service)],
      );
    });

    tearDown(() async {
      NotificationPlatformService.debugOverrideIsAndroid = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(NotificationPlatformService.channel, null);
      container.dispose();
      await db.close();
    });

    test(
      'repeated status-bar rescans do not duplicate Pending, Confirmed, or Ignored notifications',
      () async {
        final t0 = DateTime(2026, 12, 2, 10, 0, 0);
        final notifA = _encodeNotif(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You paid PHP 250.00 at Jollibee.',
          time: t0,
          notificationKey: '0|com.paymaya|101|null|1000',
        );
        final notifB = _encodeNotif(
          packageName: SupportedFinanceApp.gcashPackage,
          title: 'GCash',
          text: 'You have paid PHP 120.00 to Starbucks.',
          time: t0.add(const Duration(minutes: 5)),
          notificationKey: '0|com.globe.gcash.android|202|null|1000',
        );
        final notifC = _encodeNotif(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You paid PHP 75.00 at Mercury Drug.',
          time: t0.add(const Duration(minutes: 10)),
          notificationKey: '0|com.paymaya|103|null|1000',
        );

        mockActiveLines = [notifA, notifB, notifC];

        final ctrl = container.read(
          notificationInboxControllerProvider.notifier,
        );

        // First rescan captures all 3.
        final firstCount = await ctrl.syncFromDeviceNotifications();
        expect(firstCount, 3);
        var all = await service.getAllTransactions();
        expect(all.length, 3);

        // Leave A pending, confirm B (with rename), ignore C.
        final txB = all.firstWhere((t) => (t.amount - 120.0).abs() < 0.01);
        final txC = all.firstWhere((t) => (t.amount - 75.0).abs() < 0.01);
        await ctrl.confirmTransaction(txB, title: 'Morning Coffee');
        await ctrl.ignoreTransaction(txC);

        // Second rescan with exact same notifications still in the bar: 0 new!
        final secondCount = await ctrl.syncFromDeviceNotifications();
        expect(secondCount, 0);

        all = await service.getAllTransactions();
        expect(all.length, 3);
        expect(
          all.where((t) => t.status == TransactionStatus.pending).length,
          1,
        );
        expect(
          all.where((t) => t.status == TransactionStatus.confirmed).length,
          1,
        );
        expect(
          all.where((t) => t.status == TransactionStatus.ignored).length,
          1,
        );
      },
    );

    test(
      'Google Wallet + native Maya both sitting in status bar deduplicate to 1 Maya row across rescans even after confirm & rename',
      () async {
        final mayaLanders = Account(
          accountId: 'acc-maya-landers',
          name: 'Maya Landers',
          type: AccountType.creditCard,
          currency: '₱',
          lastFourDigits: '5018',
          matchKeywords: ['landers', '5018'],
        );
        await service.saveAccount(mayaLanders);

        final t0 = DateTime(2026, 12, 2, 12, 0, 0);
        final gwLine = _encodeNotif(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: '7-Eleven',
          text: '₱149.00 with Visa •••• 5018',
          time: t0,
          notificationKey: '0|com.google.android.apps.walletnfcrel|1|null|1000',
        );
        final mayaLine = _encodeNotif(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text:
              'You paid PHP 149.00 at 7-Eleven-ST0870 using your Maya Landers card ending in 5018.',
          time: t0.add(const Duration(seconds: 18)),
          notificationKey: '0|com.paymaya|2|null|1000',
        );

        // Both sit in status bar ordered oldest-first (Google Wallet -> Maya).
        mockActiveLines = [gwLine, mayaLine];

        final ctrl = container.read(
          notificationInboxControllerProvider.notifier,
        );
        final found1 = await ctrl.syncFromDeviceNotifications();
        expect(found1, 1);

        var all = await service.getAllTransactions();
        expect(all.length, 1);
        expect(all.first.notificationPackage, SupportedFinanceApp.mayaPackage);
        expect(all.first.accountId, mayaLanders.accountId);
        expect(all.first.mergedDedupeKeys, isNotEmpty);

        // Confirm and rename the transaction to something completely different.
        await ctrl.confirmTransaction(all.first, title: 'Late Night Snacks');

        // Re-scan again with both notifications still in the status bar.
        final found2 = await ctrl.syncFromDeviceNotifications();
        expect(found2, 0);

        all = await service.getAllTransactions();
        expect(all.length, 1);
        expect(all.first.title, 'Late Night Snacks');
      },
    );

    test(
      'confirmed notification mutated to Collection (settlement) or Transfer (installment) is not duplicated by companion alert on rescan',
      () async {
        final t0 = DateTime(2026, 12, 2, 15, 0, 0);
        final ctrl = container.read(
          notificationInboxControllerProvider.notifier,
        );

        // 1. Income notification linked to a split settlement -> becomes Collection.
        final mayaIncomeLine = _encodeNotif(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You have received PHP 450.00 from Alex Cruz.',
          time: t0,
          notificationKey: '0|com.paymaya|301|null|1000',
        );
        final incomeTx = await ctrl.ingestRawJsonLine(mayaIncomeLine);
        expect(incomeTx, isNotNull);
        await ctrl.linkTransactionToSettlement(
          tx: incomeTx!,
          settlement: Settlement(
            settlementId: 'settle-1',
            personId: 'person-alex',
            amount: 450.0,
            date: t0,
            itemIds: const [],
            currency: '₱',
          ),
        );

        // Companion SMS notification arrives 25s later (different bucket/source).
        final smsIncomeLine = _encodeNotif(
          packageName: SupportedFinanceApp.googleMessagesPackage,
          title: 'Maya',
          text: 'You have received PHP 450.00 from Alex Cruz.',
          time: t0.add(const Duration(seconds: 25)),
          notificationKey: '0|com.google.android.apps.messaging|99|null|1000',
        );

        // 2. Expense notification applied to an installment mini -> becomes Transfer.
        final atomeCard = Account(
          accountId: 'acc-atome',
          name: 'Atome Card',
          type: AccountType.creditCard,
          currency: '₱',
          matchKeywords: ['atome'],
        );
        await service.saveAccount(atomeCard);
        final plan = InstallmentPlan(
          planId: 'plan-1',
          accountId: atomeCard.accountId,
          title: 'Headphones',
          totalAmount: 1000.0,
          termMonths: 2,
          createdAt: t0,
          minis: [
            InstallmentMini(
              index: 1,
              dueDate: t0,
              amount: 500.0,
              paid: false,
            ),
            InstallmentMini(
              index: 2,
              dueDate: t0.add(const Duration(days: 30)),
              amount: 500.0,
              paid: false,
            ),
          ],
        );
        await service.saveInstallmentPlan(plan);

        final mayaExpenseLine = _encodeNotif(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You paid PHP 500.00 at Headphones Store.',
          time: t0.add(const Duration(minutes: 10)),
          notificationKey: '0|com.paymaya|302|null|1000',
        );
        final expTx = await ctrl.ingestRawJsonLine(mayaExpenseLine);
        expect(expTx, isNotNull);
        await ctrl.applyNotificationToInstallmentMini(
          tx: expTx!,
          plan: plan,
          mini: plan.minis.first,
        );

        // Google Wallet alert for the same card tap 15s later.
        final gwExpenseLine = _encodeNotif(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: 'Headphones Store',
          text: '₱500.00 with Visa •••• 1234',
          time: t0.add(const Duration(minutes: 10, seconds: 15)),
          notificationKey: '0|com.google.android.apps.walletnfcrel|55|null|1000',
        );

        mockActiveLines = [
          mayaIncomeLine,
          smsIncomeLine,
          mayaExpenseLine,
          gwExpenseLine,
        ];
        final found = await ctrl.syncFromDeviceNotifications();
        expect(found, 0);

        final all = await service.getAllTransactions();
        expect(all.length, 2);
        expect(
          all.where((t) => t.type == TransactionType.collection).length,
          1,
        );
        expect(all.where((t) => t.type == TransactionType.transfer).length, 1);
      },
    );

    test(
      'in-place status-bar update (same notificationKey, shifted postTime +5 min) is deduplicated, while a genuine repeat purchase 3 hours later IS captured',
      () async {
        final t0 = DateTime(2026, 12, 2, 9, 0, 0);
        const sameKey = '0|com.google.android.apps.walletnfcrel|7|null|1000';

        final original = _encodeNotif(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: '7-Eleven',
          text: '₱85.00 with Visa •••• 5018',
          time: t0,
          notificationKey: sameKey,
        );
        final refreshedInPlace = _encodeNotif(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: '7-Eleven',
          text: '₱85.00 with Visa •••• 5018',
          time: t0.add(const Duration(minutes: 5)),
          notificationKey: sameKey,
        );
        final genuineLaterPurchase = _encodeNotif(
          packageName: SupportedFinanceApp.googleWalletPackage,
          title: '7-Eleven',
          text: '₱85.00 with Visa •••• 5018',
          time: t0.add(const Duration(hours: 3)),
          notificationKey: sameKey,
        );

        final ctrl = container.read(
          notificationInboxControllerProvider.notifier,
        );

        mockActiveLines = [original];
        expect(await ctrl.syncFromDeviceNotifications(), 1);

        // Same slot updated +5 minutes later -> must NOT duplicate.
        mockActiveLines = [refreshedInPlace];
        expect(await ctrl.syncFromDeviceNotifications(), 0);
        expect((await service.getAllTransactions()).length, 1);

        // Genuine repeat purchase 3 hours later -> MUST capture.
        mockActiveLines = [genuineLaterPurchase];
        expect(await ctrl.syncFromDeviceNotifications(), 1);
        expect((await service.getAllTransactions()).length, 2);
      },
    );

    test(
      'concurrent live notification + drainNativeInbox + rescanActiveNotifications for the same alert creates exactly 1 row',
      () async {
        final t0 = DateTime(2026, 12, 2, 18, 30, 0);
        final payload = _encodeNotif(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You paid PHP 320.00 at McDonalds.',
          time: t0,
          notificationKey: '0|com.paymaya|999|null|1000',
        );

        mockDrainLines = [payload];
        mockActiveLines = [payload];

        final ctrl = container.read(
          notificationInboxControllerProvider.notifier,
        );

        // Fire all 3 ingestion paths concurrently!
        await Future.wait<Object?>([
          ctrl.ingestRawJsonLine(payload),
          ctrl.drainNativeInbox(),
          ctrl.rescanActiveNotifications(),
          ctrl.ingestRawJsonLine(payload),
        ]);

        final all = await service.getAllTransactions();
        expect(all.length, 1);
        expect(all.first.amount, closeTo(320.0, 0.001));
      },
    );
  });

  testWidgets(
    'pull-to-refresh on DashboardView rescans status bar without duplicating on second pull',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final t0 = DateTime(2026, 12, 2, 13, 15, 0);
      var drainCallCount = 0;
      var scanActiveCallCount = 0;
      final mockActiveLines = [
        _encodeNotif(
          packageName: SupportedFinanceApp.mayaPackage,
          title: 'Maya',
          text: 'You paid PHP 199.00 at GrabFood.',
          time: t0,
          notificationKey: '0|com.paymaya|555|null|1000',
        ),
      ];

      NotificationPlatformService.debugOverrideIsAndroid = true;
      addTearDown(() {
        NotificationPlatformService.debugOverrideIsAndroid = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(NotificationPlatformService.channel, null);
      });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(NotificationPlatformService.channel, (
            MethodCall call,
          ) async {
            switch (call.method) {
              case 'drainInbox':
                drainCallCount++;
                return const <String>[];
              case 'scanActiveNotifications':
                scanActiveCallCount++;
                return List<String>.from(mockActiveLines);
              default:
                return null;
            }
          });

      late SembastService service;
      await tester.runAsync(() async {
        final db = await databaseFactoryMemory.openDatabase(
          'dashboard_rescan_ui_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(db.close);
        service = await SembastService.createForTesting(db);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [dbProvider.overrideWithValue(service)],
          child: const MaterialApp(home: DashboardView(showEmbeddedFab: false)),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      final initialTxs = await tester.runAsync(service.getAllTransactions);
      expect(initialTxs, isEmpty);

      Future<void> triggerPullToRefresh() async {
        final indicator = tester.widget<RefreshIndicator>(
          find.byType(RefreshIndicator),
        );
        var completed = false;
        final future = indicator.onRefresh().whenComplete(() {
          completed = true;
        });
        for (var i = 0; i < 20 && !completed; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(completed, isTrue, reason: 'RefreshIndicator.onRefresh timed out');
        await future;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
      }

      // First pull-to-refresh captures the status-bar movement and shows toast.
      await triggerPullToRefresh();

      expect(drainCallCount, 1);
      expect(scanActiveCallCount, 1);
      final afterFirst = await tester.runAsync(service.getAllTransactions);
      expect(afterFirst?.length, 1);
      expect(
        find.text('Found 1 new notification in status bar'),
        findsOneWidget,
      );

      // Dismiss SnackBar timer before pulling a second time.
      await tester.pump(const Duration(seconds: 5));

      // Second pull-to-refresh with the same notification still in bar: 0 dupes.
      await triggerPullToRefresh();

      expect(drainCallCount, 2);
      expect(scanActiveCallCount, 2);
      final afterSecond = await tester.runAsync(service.getAllTransactions);
      expect(afterSecond?.length, 1);
      expect(
        find.text('No new notifications found in status bar'),
        findsOneWidget,
      );

      // Clear SnackBar timer before test exits.
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
