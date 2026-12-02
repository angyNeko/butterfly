// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly/core/database/database_provider.dart';
import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/core/services/data_transfer_service.dart';
import 'package:butterfly/core/theme/app_theme.dart';
import 'package:butterfly/features/accounts/controllers/accounts_controller.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/accounts/views/widgets/account_ledger_sheet.dart';
import 'package:butterfly/features/categories/models/category_model.dart';
import 'package:butterfly/features/finance/controllers/finance_controller.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/people/controllers/people_controller.dart';
import 'package:butterfly/features/people/models/person_model.dart';
import 'package:butterfly/features/people/models/settlement_model.dart';
import 'package:butterfly/features/receipts/models/item_model.dart';
import 'package:butterfly/features/receipts/models/receipt_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  group('Workstream 3 — Opening Balance Anchor & Reconcile UX', () {
    test(
      'Opening Balance 334.04 anchored at 2026-11-29 excludes prior 2026-11-27 settlement (+331.40) from live balance while keeping Person Balance paid and Finance history intact',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'ws3_anchor_settlement_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(db.close);
        final service = await SembastService.createForTesting(db);

        final container = ProviderContainer(
          overrides: [dbProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);

        final friend = Person(personId: 'p-alice', name: 'Alice');
        await service.savePerson(friend);

        final accCtrl = container.read(accountsControllerProvider.notifier);
        final gotyme = await accCtrl.addAccount(
          name: 'GoTyme Bank',
          type: AccountType.bank,
          currency: '₱',
          openingBalance: 334.04,
          openingBalanceAt: DateTime(2026, 11, 29),
        );
        expect(gotyme.openingBalanceAt, DateTime(2026, 11, 29));

        // Pre-anchor receipt on 2026-11-26 paid from GoTyme (Me + Alice split)
        final receipt = Receipt(
          receiptId: 'r-pre',
          name: 'Samgyupsal',
          store: 'Samgyupsal',
          date: DateTime(2026, 11, 26),
          currency: '₱',
          accountId: gotyme.accountId,
        );
        await service.saveReceipt(receipt);
        final item = Item(
          itemId: 'i-pre-1',
          receiptId: receipt.receiptId,
          itemName: 'Dinner Set',
          itemPrice: 662.80,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, friend.personId],
          settledPersonIds: [friend.personId],
        );
        await service.saveItem(item);

        // Pre-anchor settlement +331.40 on 2026-11-27 into GoTyme
        final settlement = Settlement(
          settlementId: 's-pre-1',
          personId: friend.personId,
          amount: 331.40,
          currency: '₱',
          accountId: gotyme.accountId,
          date: DateTime(2026, 11, 27),
          itemIds: [item.itemId],
        );
        await service.saveSettlement(settlement);

        // 1. Live GoTyme balance MUST remain 334.04 (NOT 665.44 or 2.64)
        final balances = await container.read(accountsControllerProvider.future);
        final gtBal = balances.firstWhere(
          (b) => b.account.accountId == gotyme.accountId,
        );
        expect(gtBal.currentBalance, closeTo(334.04, 0.001));

        // 2. Person Balance MUST still consider Alice fully settled (0 owed)
        final peopleOverview = await container.read(
          peopleControllerProvider.future,
        );
        expect(
          peopleOverview.balanceFor(friend.personId).amountFor('₱'),
          closeTo(0.0, 0.001),
        );

        // 3. FinanceController MUST still preserve full historical Me spending
        //    (Switch period to Nov 2026 to verify historical reporting)
        container
            .read(selectedMonthProvider.notifier)
            .setMonth(DateTime(2026, 11, 1));
        final fin = await container.read(financeControllerProvider.future);
        expect(fin.spendingTotals.amountFor('₱'), closeTo(331.40, 0.01));

        // 4. Account ledger keeps pre-anchor rows visible for auditability,
        //    flagged with isBeforeOpeningAnchor = true.
        final ledger = await container.read(
          accountLedgerProvider(gotyme.accountId).future,
        );
        final preSettlementEntry = ledger.firstWhere(
          (e) => e.settlement?.settlementId == settlement.settlementId,
        );
        expect(preSettlementEntry.isBeforeOpeningAnchor, isTrue);

        // 5. Post-anchor expense on 2026-11-30 DOES reduce live balance
        await service.saveTransaction(
          FinanceTransaction(
            txId: 'tx-post-1',
            type: TransactionType.expense,
            amount: 100.0,
            currency: '₱',
            categoryId: FinanceCategory.foodDiningId,
            accountId: gotyme.accountId,
            title: 'Post-anchor coffee',
            date: DateTime(2026, 11, 30, 9, 0),
          ),
        );
        container.read(dataRevisionProvider.notifier).bump();
        final updatedBalances = await container.read(
          accountsControllerProvider.future,
        );
        final updatedGt = updatedBalances.firstWhere(
          (b) => b.account.accountId == gotyme.accountId,
        );
        expect(updatedGt.currentBalance, closeTo(234.04, 0.001));

        // 6. Export All Data CSV emits opening_anchor=2026-11-29 on Account row
        final csv = await DataTransferService.buildAllDataCsv(
          service,
          defaultCurrency: '₱',
        );
        expect(csv, contains('opening_anchor=2026-11-29'));
      },
    );

    test(
      'Timestamped opening anchor includes same-day date-only receipt while excluding earlier same-day notification tx, and infers anchor from existing Opening Balance tx in Schema v2 backups',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'ws3_anchor_v2_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(db.close);
        final service = await SembastService.createForTesting(db);

        // Simulate Schema v2 account without explicit openingBalanceAt,
        // anchored only by its existing "Opening Balance" adjustment tx
        final maya = Account(
          accountId: 'acc-maya-v2',
          name: 'Maya Wallet',
          type: AccountType.ewallet,
          currency: '₱',
        );
        await service.saveAccount(maya);
        await service.saveTransaction(
          FinanceTransaction(
            txId: 'tx-open-maya-v2',
            type: TransactionType.adjustment,
            amount: 1000.0,
            currency: '₱',
            accountId: maya.accountId,
            title: 'Opening Balance',
            date: DateTime(2026, 11, 29, 14, 30),
          ),
        );

        // Run idempotent v2 -> v3 migration to backfill openingBalanceAt
        await SembastService.runMigrationsForTesting(db, 2, 3);
        // Re-running must be strictly idempotent
        await SembastService.runMigrationsForTesting(db, 2, 3);
        final migratedAccounts = await service.getAllAccounts();
        final migratedMaya = migratedAccounts.firstWhere(
          (a) => a.accountId == maya.accountId,
        );
        expect(migratedMaya.openingBalanceAt, DateTime(2026, 11, 29, 14, 30));

        // Morning tx BEFORE 14:30 anchor -> excluded
        await service.saveTransaction(
          FinanceTransaction(
            txId: 'tx-morning',
            type: TransactionType.expense,
            amount: 150.0,
            currency: '₱',
            accountId: maya.accountId,
            title: 'Morning Coffee',
            date: DateTime(2026, 11, 29, 9, 0),
          ),
        );

        // Same-day date-only receipt (00:00:00) -> INCLUDED so today's OCR receipts are never lost
        await service.saveReceipt(
          Receipt(
            receiptId: 'r-same-day',
            name: '7-Eleven',
            store: '7-Eleven',
            date: DateTime(2026, 11, 29),
            currency: '₱',
            accountId: maya.accountId,
          ),
        );
        await service.saveItem(
          Item(
            itemId: 'i-same-day',
            receiptId: 'r-same-day',
            itemName: 'Snacks',
            itemPrice: 200.0,
            itemQty: 1,
            splitType: 'equal',
            assignedPersonIds: [Person.selfId],
          ),
        );

        // Afternoon tx AFTER 14:30 anchor -> INCLUDED
        await service.saveTransaction(
          FinanceTransaction(
            txId: 'tx-afternoon',
            type: TransactionType.expense,
            amount: 50.0,
            currency: '₱',
            accountId: maya.accountId,
            title: 'Afternoon Snack',
            date: DateTime(2026, 11, 29, 16, 0),
          ),
        );

        final container = ProviderContainer(
          overrides: [dbProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);

        final balances = await container.read(accountsControllerProvider.future);
        final mayaBal = balances.firstWhere(
          (b) => b.account.accountId == maya.accountId,
        );
        // 1000 - 200 (same-day receipt) - 50 (afternoon tx) = 750.00
        // Morning tx (150) is excluded!
        expect(mayaBal.currentBalance, closeTo(750.0, 0.001));

        // Account.toMap / fromMap round-trip for openingBalanceAt
        final anchored = Account(
          accountId: 'acc-rt',
          name: 'RoundTrip',
          openingBalanceAt: DateTime(2026, 11, 29, 12, 0),
        );
        final restored = Account.fromMap(anchored.toMap());
        expect(restored.openingBalanceAt, DateTime(2026, 11, 29, 12, 0));
      },
    );

    testWidgets(
      'Cash ledger shows Set Current Balance while Digital reconcile dialog previews pending notifications',
      (tester) async {
        late SembastService service;
        final gotyme = Account(
          accountId: 'acc-gt',
          name: 'GoTyme Bank',
          type: AccountType.bank,
          currency: '₱',
          openingBalanceAt: DateTime(2026, 11, 29),
        );

        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'ws3_reconcile_ux_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(() => db.close());
          service = await SembastService.createForTesting(db);
          await service.saveAccount(gotyme);
          await service.saveTransaction(
            FinanceTransaction(
              txId: 'tx-pending-gt',
              type: TransactionType.expense,
              amount: 250.0,
              currency: '₱',
              accountId: gotyme.accountId,
              title: 'Jollibee Pending',
              source: TransactionSource.notification,
              status: TransactionStatus.pending,
              date: DateTime(2026, 11, 30),
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Column(
                    children: [
                      ElevatedButton(
                        onPressed: () => showAccountLedgerSheet(
                          context,
                          initialBalance: AccountBalance(
                            account: Account.defaultCash(),
                            currentBalance: 500.0,
                          ),
                        ),
                        child: const Text('Open Cash'),
                      ),
                      ElevatedButton(
                        onPressed: () => showReconcileBalanceDialog(
                          context,
                          balance: AccountBalance(
                            account: gotyme,
                            currentBalance: 1000.0,
                          ),
                        ),
                        child: const Text('Reconcile GoTyme'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // 1. Cash sheet uses "Set Current Balance"
        await tester.tap(find.text('Open Cash'));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Set Current Balance'), findsOneWidget);
        Navigator.of(tester.element(find.text('Set Current Balance'))).pop();
        await tester.pump(const Duration(milliseconds: 300));

        // 2. Digital account reconcile dialog previews pending notification
        await tester.tap(find.text('Reconcile GoTyme'));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Reconcile GoTyme Bank'), findsOneWidget);
        expect(
          find.textContaining('1 pending notification not yet confirmed'),
          findsOneWidget,
        );
        expect(find.textContaining('Jollibee Pending'), findsOneWidget);
        expect(find.text('Review Inbox'), findsOneWidget);
      },
    );
  });
}
