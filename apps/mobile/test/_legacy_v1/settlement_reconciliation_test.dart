// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly/core/database/database_provider.dart';
import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/features/accounts/controllers/accounts_controller.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/finance/controllers/finance_controller.dart';
import 'package:butterfly/features/finance/models/finance_summary.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/notifications/controllers/notification_inbox_controller.dart';
import 'package:butterfly/features/people/controllers/people_controller.dart';
import 'package:butterfly/features/people/models/person_model.dart';
import 'package:butterfly/features/people/models/settlement_model.dart';
import 'package:butterfly/features/receipts/models/item_model.dart';
import 'package:butterfly/features/receipts/models/receipt_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  group('Split Payback ↔ Payment Notification Reconciliation', () {
    late Database db;
    late SembastService service;
    late ProviderContainer container;
    var counter = 0;

    setUp(() async {
      counter++;
      db = await databaseFactoryMemory.openDatabase(
        'settlement_reconcile_test_$counter.db',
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
      'linking income notification (B. M +₱461.00) to Split Payback (+₱460.40) merges into Collection, posts +₱0.60 truth adjustment, and keeps GoTyme at ₱461.00',
      () async {
        final dec1 = DateTime(2026, 12, 1, 12, 30);
        final bm = Person(personId: 'p-bm', name: 'B. M');
        await service.savePerson(bm);

        final accountsCtrl = container.read(accountsControllerProvider.notifier);
        final gotyme = await accountsCtrl.addAccount(
          name: 'GoTyme',
          type: AccountType.ewallet,
          currency: '₱',
          openingBalance: 0.0,
        );

        // Receipt paid earlier from a different card; B. M owes ₱460.40.
        final card = await accountsCtrl.addAccount(
          name: 'Credit Card',
          type: AccountType.creditCard,
          currency: '₱',
        );
        await service.saveReceipt(
          Receipt(
            receiptId: 'r-lunch',
            name: 'Lunch',
            store: 'Lunch',
            date: DateTime(2026, 11, 30, 12, 0),
            paidByPersonId: Person.selfId,
            accountId: card.accountId,
            currency: '₱',
          ),
        );
        await service.saveItem(
          Item(
            itemId: 'i-bm',
            receiptId: 'r-lunch',
            itemName: 'Meal',
            itemPrice: 460.40,
            itemQty: 1,
            splitType: 'equal',
            assignedPersonIds: [bm.personId],
          ),
        );

        // GoTyme captured an incoming notification for ₱461.00 (the truth).
        final incomeTx = FinanceTransaction(
          txId: 'tx-bm-461',
          type: TransactionType.income,
          amount: 461.00,
          currency: '₱',
          accountId: gotyme.accountId,
          title: 'B. M',
          merchant: 'B. M',
          date: dec1,
          source: TransactionSource.notification,
          status: TransactionStatus.confirmed,
        );
        await service.saveTransaction(incomeTx);

        // User settles B. M into GoTyme -> creates Settlement (+₱460.40).
        final settlements = await container
            .read(peopleControllerProvider.notifier)
            .settlePerson(
              bm.personId,
              accountId: gotyme.accountId,
              settledDate: dec1,
            );
        expect(settlements.length, 1);
        final settlement = settlements.first;
        expect(settlement.amount, closeTo(460.40, 0.001));

        // Before linking: GoTyme was double-counted (460.40 + 461.00 = 921.40).
        var balances = await container.read(accountsControllerProvider.future);
        expect(
          balances
              .firstWhere((b) => b.account.accountId == gotyme.accountId)
              .currentBalance,
          closeTo(921.40, 0.001),
        );

        // Matching logic finds the confirmed B. M ₱461.00 transaction for the ₱460.40 settlement.
        final inboxCtrl = container.read(
          notificationInboxControllerProvider.notifier,
        );
        final matches = await inboxCtrl.findMatchingTransactionsForSettlement(
          signedAmount: settlement.amount,
          settlementDate: settlement.date,
          currency: '₱',
          accountId: gotyme.accountId,
        );
        expect(matches.map((t) => t.txId), contains(incomeTx.txId));

        // Link them: merges into Collection + creates +₱0.60 adjustment.
        await inboxCtrl.linkTransactionToSettlement(
          tx: incomeTx,
          settlement: settlement,
        );

        // Notification transaction was converted to TransactionType.collection.
        final allTxsAfterLink = await service.getAllTransactions();
        final linkedTx = allTxsAfterLink.firstWhere(
          (t) => t.txId == incomeTx.txId,
        );
        expect(linkedTx.type, TransactionType.collection);
        expect(linkedTx.linkedSettlementId, settlement.settlementId);

        // Truth adjustment (+₱0.60) was created.
        final adjId = NotificationInboxController.settlementAdjustmentTxId(
          settlement.settlementId,
        );
        final adjTx = allTxsAfterLink.firstWhere((t) => t.txId == adjId);
        expect(adjTx.type, TransactionType.adjustment);
        expect(adjTx.amount, closeTo(0.60, 0.001));
        expect(adjTx.accountId, gotyme.accountId);

        // GoTyme balance equals the EXACT notification truth: ₱461.00!
        balances = await container.read(accountsControllerProvider.future);
        expect(
          balances
              .firstWhere((b) => b.account.accountId == gotyme.accountId)
              .currentBalance,
          closeTo(461.00, 0.001),
        );

        // Account Ledger shows merged Collection/Split Payback (+₱460.40) + Adjustment (+₱0.60).
        final ledger = await container.read(
          accountLedgerProvider(gotyme.accountId).future,
        );
        expect(ledger.length, 2);
        final mergedEntry = ledger.firstWhere(
          (e) => e.settlement?.settlementId == settlement.settlementId,
        );
        expect(mergedEntry.title, 'B. M');
        expect(mergedEntry.subtitle, 'Collection · Split Payback');
        expect(mergedEntry.delta, closeTo(460.40, 0.001));
        final adjEntry = ledger.firstWhere((e) => e.isAdjustment);
        expect(adjEntry.delta, closeTo(0.60, 0.001));

        // Finance monthly summary does NOT count the Collection as personal Income.
        final summary = FinanceController.computeMonthlySummary(
          month: DateTime(2026, 12),
          defaultCurrency: '₱',
          receipts: const [],
          items: const [],
          transactions: allTxsAfterLink,
          categories: const [],
          accounts: [gotyme],
        );
        expect(summary.incomeTotals.amountFor('₱'), closeTo(0.0, 0.001));
        expect(
          summary.feedItems.any((f) => f.kind == FinanceFeedKind.collection),
          isTrue,
        );
        expect(
          summary.feedItems.any((f) => f.kind == FinanceFeedKind.income),
          isFalse,
        );

        // Undoing the settlement unlinks the tx AND deletes the auto-created adjustment.
        await container
            .read(peopleControllerProvider.notifier)
            .undoSettlement(settlement);
        final txsAfterUndo = await service.getAllTransactions();
        final restoredTx = txsAfterUndo.firstWhere(
          (t) => t.txId == incomeTx.txId,
        );
        expect(restoredTx.linkedSettlementId, isNull);
        expect(txsAfterUndo.any((t) => t.txId == adjId), isFalse);
      },
    );

    test(
      'pendingNotificationSettlementMatchesProvider detects pending income notification matching an existing Split Payback and unlink removes adjustment',
      () async {
        final dec1 = DateTime(2026, 12, 1, 12, 0);
        final jen = Person(personId: 'p-jen', name: 'Jennifer P.');
        await service.savePerson(jen);

        final accountsCtrl = container.read(accountsControllerProvider.notifier);
        final gotyme = await accountsCtrl.addAccount(
          name: 'GoTyme',
          type: AccountType.ewallet,
          currency: '₱',
        );

        // User settled Jennifer FIRST.
        final settlement = Settlement(
          settlementId: 's-jen-1',
          personId: jen.personId,
          amount: 460.40,
          date: dec1,
          itemIds: const ['i-1'],
          currency: '₱',
          accountId: gotyme.accountId,
        );
        await service.saveSettlement(settlement);

        // Then GoTyme fires a pending notification for ₱461.00.
        final pendingTx = FinanceTransaction(
          txId: 'tx-pending-jen',
          type: TransactionType.income,
          amount: 461.00,
          currency: '₱',
          accountId: gotyme.accountId,
          title: 'Jennifer P.',
          date: dec1.add(const Duration(minutes: 5)),
          source: TransactionSource.notification,
          status: TransactionStatus.pending,
        );
        await service.saveTransaction(pendingTx);
        container.read(dataRevisionProvider.notifier).bump();

        final matches = await container.read(
          pendingNotificationSettlementMatchesProvider.future,
        );
        expect(matches.containsKey(pendingTx.txId), isTrue);
        expect(matches[pendingTx.txId]!.settlement.settlementId, 's-jen-1');
        expect(matches[pendingTx.txId]!.personName, 'Jennifer P.');

        // Linking confirms as Collection, posts +₱0.60 adjustment, balance = ₱461.00.
        final inboxCtrl = container.read(
          notificationInboxControllerProvider.notifier,
        );
        await inboxCtrl.linkTransactionToSettlement(
          tx: pendingTx,
          settlement: settlement,
          adoptTransactionAccount: true,
        );

        final remainingPending = await service.getPendingTransactions();
        expect(remainingPending, isEmpty);

        final balances = await container.read(accountsControllerProvider.future);
        expect(
          balances
              .firstWhere((b) => b.account.accountId == gotyme.accountId)
              .currentBalance,
          closeTo(461.00, 0.001),
        );

        // Unlinking removes the auto-created adjustment too.
        await inboxCtrl.unlinkTransactionFromSettlement(pendingTx);
        final adjId = NotificationInboxController.settlementAdjustmentTxId(
          settlement.settlementId,
        );
        final txsAfterUnlink = await service.getAllTransactions();
        expect(txsAfterUnlink.any((t) => t.txId == adjId), isFalse);
      },
    );

    test(
      'exact-amount match creates no adjustment and outgoing settlement linked to expense does not double-deduct',
      () async {
        final now = DateTime(2026, 12, 1, 14, 0);
        final accountsCtrl = container.read(accountsControllerProvider.notifier);
        final gotyme = await accountsCtrl.addAccount(
          name: 'GoTyme',
          type: AccountType.ewallet,
          currency: '₱',
          openingBalance: 1000.0,
        );

        final settlement = Settlement(
          settlementId: 's-out-1',
          personId: 'p-alice',
          amount: -250.0,
          date: now,
          itemIds: const ['i-out'],
          selfSettledItemIds: const ['i-out'],
          currency: '₱',
          accountId: gotyme.accountId,
        );
        await service.saveSettlement(settlement);

        final expenseTx = FinanceTransaction(
          txId: 'tx-out-250',
          type: TransactionType.expense,
          amount: 250.0,
          currency: '₱',
          accountId: gotyme.accountId,
          title: 'Transfer to Alice',
          date: now,
          source: TransactionSource.notification,
          status: TransactionStatus.confirmed,
        );
        await service.saveTransaction(expenseTx);

        await container
            .read(notificationInboxControllerProvider.notifier)
            .linkTransactionToSettlement(
              tx: expenseTx,
              settlement: settlement,
            );

        // Exact amount -> no adjustment created.
        final adjId = NotificationInboxController.settlementAdjustmentTxId(
          settlement.settlementId,
        );
        final allTxs = await service.getAllTransactions();
        expect(allTxs.any((t) => t.txId == adjId), isFalse);

        // Balance is 1000 - 250 = 750 (NOT 500).
        final balances = await container.read(accountsControllerProvider.future);
        expect(
          balances
              .firstWhere((b) => b.account.accountId == gotyme.accountId)
              .currentBalance,
          closeTo(750.0, 0.001),
        );

        // Personal spending does NOT double-count the linked settlement expense.
        final dailySpend = FinanceController.computeSpendingForDay(
          day: now,
          defaultCurrency: '₱',
          receipts: const [],
          items: const [],
          transactions: allTxs,
        );
        expect(dailySpend.amountFor('₱'), closeTo(0.0, 0.001));
      },
    );
  });
}
