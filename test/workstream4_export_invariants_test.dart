// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly/core/database/database_provider.dart';
import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/core/services/data_transfer_service.dart';
import 'package:butterfly/core/theme/app_theme.dart';
import 'package:butterfly/features/accounts/controllers/accounts_controller.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/budgets/views/widgets/budgets_section_card.dart';
import 'package:butterfly/features/categories/controllers/categories_controller.dart';
import 'package:butterfly/features/categories/models/category_model.dart';
import 'package:butterfly/features/categories/views/widgets/category_picker_sheet.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/finance/views/finance_view.dart';
import 'package:butterfly/features/installments/controllers/installments_controller.dart';
import 'package:butterfly/features/notifications/controllers/notification_inbox_controller.dart';
import 'package:butterfly/features/notifications/models/captured_notification.dart';
import 'package:butterfly/features/people/controllers/people_controller.dart';
import 'package:butterfly/features/people/models/person_model.dart';
import 'package:butterfly/features/receipts/models/item_model.dart';
import 'package:butterfly/features/receipts/models/receipt_model.dart';
import 'package:butterfly/features/settings/controllers/settings_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

/// Simple RFC-4180 CSV parser for verifying exported rows in tests.
List<Map<String, String>> _parseCsvRows(String csv) {
  final rows = <List<String>>[];
  final currentRow = <String>[];
  final buf = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < csv.length; i++) {
    final ch = csv[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < csv.length && csv[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        buf.write(ch);
      }
    } else {
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        currentRow.add(buf.toString());
        buf.clear();
      } else if (ch == '\r') {
        continue;
      } else if (ch == '\n') {
        currentRow.add(buf.toString());
        buf.clear();
        if (currentRow.any((c) => c.isNotEmpty)) {
          rows.add(List<String>.from(currentRow));
        }
        currentRow.clear();
      } else {
        buf.write(ch);
      }
    }
  }
  if (buf.isNotEmpty || currentRow.isNotEmpty) {
    currentRow.add(buf.toString());
    if (currentRow.any((c) => c.isNotEmpty)) {
      rows.add(currentRow);
    }
  }

  if (rows.length < 2) return const [];
  final headers = rows.first;
  return [
    for (var r = 1; r < rows.length; r++)
      {
        for (var c = 0; c < headers.length && c < rows[r].length; c++)
          headers[c]: rows[r][c],
      },
  ];
}

void main() {
  group('Workstream 4 — UI Streamlining, Export & Accounting Invariants', () {
    test(
      'Section 6.4 CSV invariants: zero double-counting for linked receipts, exact plan==mini remaining totals, and Schema v2 backup round-trip',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'ws4_invariants_${DateTime.now().microsecondsSinceEpoch}.db',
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
          openingBalance: 15000.0,
          openingBalanceAt: DateTime(2026, 11, 29),
        );
        final atome = await accCtrl.addAccount(
          name: 'Atome',
          type: AccountType.creditCard,
          currency: '₱',
          openingBalance: 0.0,
          creditLimit: 20000.0,
        );

        // Receipt paid by Me (₱500 total: Me ₱250, Alex ₱250) + linked notification tx
        await service.savePerson(Person(personId: 'alex', name: 'Alex'));
        final receipt = Receipt(
          receiptId: 'rec-inv-1',
          name: 'Lunch',
          store: 'Jollibee',
          date: DateTime(2026, 12, 1),
          currency: '₱',
          accountId: maya.accountId,
          categoryId: FinanceCategory.foodDiningId,
        );
        await service.saveReceipt(receipt);
        await service.saveItem(
          Item(
            itemId: 'item-inv-1',
            receiptId: receipt.receiptId,
            itemName: 'Bucket Meal',
            itemPrice: 500.0,
            itemQty: 1,
            splitType: 'equal',
            assignedPersonIds: [Person.selfId, 'alex'],
          ),
        );
        final notifTx = FinanceTransaction(
          txId: 'tx-notif-jbee',
          type: TransactionType.expense,
          amount: 500.0,
          currency: '₱',
          accountId: maya.accountId,
          categoryId: FinanceCategory.foodDiningId,
          title: 'Jollibee',
          date: DateTime(2026, 12, 1, 12, 30),
          source: TransactionSource.notification,
          status: TransactionStatus.pending,
        );
        await service.saveTransaction(notifTx);
        await container
            .read(notificationInboxControllerProvider.notifier)
            .linkTransactionToReceipt(tx: notifTx, receipt: receipt);

        // Card-backed plan + standalone loan with partial payment
        final instCtrl = container.read(
          installmentsControllerProvider.notifier,
        );
        final cardPlan = await instCtrl.createPlan(
          account: atome,
          title: 'Atome Phone',
          totalAmount: 9000.0,
          termMonths: 3,
          firstDueDate: DateTime(2026, 12, 5),
        );
        await instCtrl.payMiniPartial(
          plan: cardPlan,
          miniIndex: 1,
          amountPaid: 1000.0,
          fromAccountId: maya.accountId,
          paidDate: DateTime(2026, 12, 1),
        );
        await instCtrl.createPlan(
          account: null,
          providerName: 'Home Credit',
          title: 'XIAOMI Loan',
          currency: '₱',
          totalAmount: 40754.0,
          termMonths: 10,
          firstDueDate: DateTime(2026, 12, 10),
        );

        await container
            .read(settingsControllerProvider.notifier)
            .setEnableMonthlyBudgets(true);

        // 1. Verify Export All Data (CSV) invariants
        final csv = await DataTransferService.buildAllDataCsv(
          service,
          defaultCurrency: '₱',
        );
        final rows = _parseCsvRows(csv);
        expect(rows, isNotEmpty);

        // 1a. Zero double-counting between Receipt Item Split & linked_to_receipt tx
        final linkedTxRow = rows.firstWhere(
          (r) =>
              r['Record Type'] == 'Transaction' &&
              r['Record ID'] == 'tx-notif-jbee',
        );
        expect(linkedTxRow['Flags'], contains('linked_to_receipt'));
        expect(linkedTxRow['Flags'], contains('excluded_from_ledger_dedupe'));

        final personalReceiptSpend = rows
            .where(
              (r) =>
                  r['Record Type'] == 'Receipt Item Split' &&
                  (r['Subtype'] == 'Self Share' || r['Subtype'] == 'You Owe'),
            )
            .fold<double>(
              0.0,
              (s, r) => s + (double.tryParse(r['Amount'] ?? '') ?? 0.0),
            );
        final personalTxSpend = rows
            .where((r) {
              if (r['Record Type'] != 'Transaction' ||
                  r['Status'] != 'Confirmed') {
                return false;
              }
              final flags = r['Flags'] ?? '';
              final isDedupedExpense =
                  r['Subtype'] == 'Expense' &&
                  !flags.contains('excluded_from_ledger_dedupe');
              final isInstallmentTransfer =
                  r['Subtype'] == 'Transfer' &&
                  flags.contains('counts_as_installment_spending');
              return isDedupedExpense || isInstallmentTransfer;
            })
            .fold<double>(
              0.0,
              (s, r) => s + (double.tryParse(r['Amount'] ?? '') ?? 0.0),
            );
        // Only Me's ₱250 receipt share + ₱1,000 installment payment = ₱1,250 (NOT ₱1,750!)
        expect(personalReceiptSpend, closeTo(250.0, 0.01));
        expect(personalTxSpend, closeTo(1000.0, 0.01));

        // 1b. Exact equality between Installment Plan remaining & sum of Installment Mini remaining
        final planRemainingSum = rows
            .where((r) => r['Record Type'] == 'Installment Plan')
            .fold<double>(
              0.0,
              (s, r) =>
                  s + (double.tryParse(r['Unpaid / Remaining'] ?? '') ?? 0.0),
            );
        final miniRemainingSum = rows
            .where((r) => r['Record Type'] == 'Installment Mini')
            .fold<double>(
              0.0,
              (s, r) =>
                  s + (double.tryParse(r['Unpaid / Remaining'] ?? '') ?? 0.0),
            );
        expect(planRemainingSum, closeTo(miniRemainingSum, 0.01));
        expect(planRemainingSum, closeTo(8000.0 + 40754.0, 0.01));

        // 2. Schema v3 Backup Export / Restore round-trip preserves all 12 stores + v3 fields
        final backupJson = await DataTransferService.exportBackupJson(service);
        final decoded = jsonDecode(backupJson) as Map<String, dynamic>;
        expect(decoded['schemaVersion'], 3);
        expect(decoded['dbVersion'], SembastService.currentDbVersion);
        expect(
          decoded.keys,
          containsAll([
            'people',
            'receipts',
            'items',
            'settlements',
            'categories',
            'accounts',
            'transactions',
            'installmentPlans',
            'merchantRules',
            'budgets',
            'recurringRules',
            'settings',
          ]),
        );

        final db2 = await databaseFactoryMemory.openDatabase(
          'ws4_restore_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(db2.close);
        final service2 = await SembastService.createForTesting(db2);
        final summary = await DataTransferService.restoreFromBackupJson(
          service2,
          backupJson,
        );
        expect(summary.schemaVersion, 3);
        expect(summary.installmentPlansCount, 2);
        expect(summary.receiptsCount, 1);

        final restoredMaya = (await service2.getAllAccounts()).firstWhere(
          (a) => a.accountId == maya.accountId,
        );
        expect(restoredMaya.openingBalanceAt, DateTime(2026, 11, 29));

        final restoredPlans = await service2.getAllInstallmentPlans();
        final restoredStandalone = restoredPlans.firstWhere(
          (p) => p.isStandaloneLoan,
        );
        expect(restoredStandalone.accountId, isNull);
        expect(restoredStandalone.effectiveProviderName, 'Home Credit');
        expect(restoredStandalone.remainingAmount, closeTo(40754.0, 0.01));

        expect(
          await service2.getSetting(
            SettingsController.enableMonthlyBudgetsSetting,
          ),
          'true',
        );
      },
    );

    test(
      'Schema v3 backup exports & restores ALL v3 fields (collection, notificationKey, mergedDedupeKeys, archived/ignored/inactive) and migrates legacy v2 backups on restore',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'backup_v3_full_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(db.close);
        final src = await SembastService.createForTesting(db);

        // Archived account with openingBalanceAt
        await src.saveAccount(
          Account(
            accountId: 'acc-archived',
            name: 'Old Wallet',
            type: AccountType.ewallet,
            currency: '₱',
            openingBalance: 100.0,
            openingBalanceAt: DateTime(2026, 11, 20, 8, 30),
            archived: true,
            showOnHome: false,
            sortOrder: 9,
          ),
        );
        // Inactive person
        await src.savePerson(
          Person(personId: 'p-inactive', name: 'Former Colleague', active: false),
        );
        // Confirmed Collection + Pending + Ignored notification transactions with v3 fields
        await src.saveTransaction(
          FinanceTransaction(
            txId: 'tx-collection',
            type: TransactionType.collection,
            amount: 461.0,
            currency: '₱',
            accountId: 'acc-archived',
            title: 'Split Payback',
            merchant: 'Alex Cruz',
            date: DateTime(2026, 12, 1, 10, 0),
            source: TransactionSource.notification,
            status: TransactionStatus.confirmed,
            linkedSettlementId: 'settle-v3',
            notificationPackage: 'com.paymaya',
            rawNotificationText: 'Maya · Received PHP 461.00 from Alex Cruz',
            dedupeKey: 'com.paymaya|₱|46100|alex cruz|100',
            notificationKey: '0|com.paymaya|501|null|1000',
            mergedDedupeKeys: const [
              'com.google.android.apps.messaging|₱|46100|alex cruz|100',
            ],
          ),
        );
        await src.saveTransaction(
          FinanceTransaction(
            txId: 'tx-ignored',
            type: TransactionType.expense,
            amount: 50.0,
            currency: '₱',
            title: 'Ignored Alert',
            date: DateTime(2026, 12, 1, 11, 0),
            source: TransactionSource.notification,
            status: TransactionStatus.ignored,
          ),
        );
        await src.saveTransaction(
          FinanceTransaction(
            txId: 'tx-pending',
            type: TransactionType.expense,
            amount: 149.0,
            currency: '₱',
            title: '7-Eleven',
            date: DateTime(2026, 12, 1, 12, 0),
            source: TransactionSource.notification,
            status: TransactionStatus.pending,
          ),
        );
        await src.saveSetting('gemini_api_key', 'SECRET_DO_NOT_EXPORT');

        final v3Json = await DataTransferService.exportBackupJson(src);
        expect(v3Json, isNot(contains('SECRET_DO_NOT_EXPORT')));

        final dbDst = await databaseFactoryMemory.openDatabase(
          'backup_v3_dst_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(dbDst.close);
        final dst = await SembastService.createForTesting(dbDst);
        final restoredSummary = await DataTransferService.restoreFromBackupJson(
          dst,
          v3Json,
        );
        expect(restoredSummary.schemaVersion, 3);
        expect(restoredSummary.transactionsCount, 3);

        final dstAccounts = await dst.getAllAccounts();
        final restoredArchived = dstAccounts.firstWhere(
          (a) => a.accountId == 'acc-archived',
        );
        expect(restoredArchived.archived, isTrue);
        expect(restoredArchived.openingBalanceAt, DateTime(2026, 11, 20, 8, 30));

        final dstPeople = await dst.getAllPeople();
        expect(
          dstPeople.any((p) => p.personId == 'p-inactive' && !p.active),
          isTrue,
        );

        final dstTxs = await dst.getAllTransactions();
        final restoredCol = dstTxs.firstWhere((t) => t.txId == 'tx-collection');
        expect(restoredCol.type, TransactionType.collection);
        expect(restoredCol.notificationKey, '0|com.paymaya|501|null|1000');
        expect(
          restoredCol.mergedDedupeKeys,
          ['com.google.android.apps.messaging|₱|46100|alex cruz|100'],
        );
        expect(
          dstTxs.any(
            (t) =>
                t.txId == 'tx-ignored' && t.status == TransactionStatus.ignored,
          ),
          isTrue,
        );
        expect(
          dstTxs.any(
            (t) =>
                t.txId == 'tx-pending' && t.status == TransactionStatus.pending,
          ),
          isTrue,
        );

        // Legacy Schema v2 backup still restores cleanly and backfills openingBalanceAt.
        final legacyV2 = jsonEncode({
          'app': 'butterfly',
          'schemaVersion': 2,
          'exportedAt': '2026-11-30T00:00:00.000',
          'people': [
            {'personId': 'self', 'name': 'Me', 'active': true, 'isSelf': true},
          ],
          'receipts': const [],
          'items': const [],
          'settlements': const [],
          'accounts': [
            {
              'accountId': 'acc-v2-maya',
              'name': 'Maya Wallet',
              'type': 'ewallet',
              'currency': '₱',
              'openingBalance': 0.0,
            },
          ],
          'transactions': [
            {
              'txId': 'tx-v2-open',
              'type': 'adjustment',
              'amount': 334.04,
              'currency': '₱',
              'accountId': 'acc-v2-maya',
              'title': 'Opening Balance',
              'date': '2026-11-29T00:00:00.000',
              'source': 'manual',
              'status': 'confirmed',
            },
          ],
          'settings': const {'default_currency': '₱'},
        });
        final v2Summary = await DataTransferService.restoreFromBackupJson(
          dst,
          legacyV2,
        );
        expect(v2Summary.schemaVersion, 2);
        final v2Maya = (await dst.getAllAccounts()).firstWhere(
          (a) => a.accountId == 'acc-v2-maya',
        );
        expect(v2Maya.openingBalanceAt, DateTime(2026, 11, 29));
      },
    );

    test(
      'Incoming notification matches open Owed to You person balance and 1-tap settlePersonFromNotification settles & links with rounding adjustment',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'ws4_person_notif_settle_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(db.close);
        final service = await SembastService.createForTesting(db);

        final container = ProviderContainer(
          overrides: [dbProvider.overrideWithValue(service)],
        );
        addTearDown(container.dispose);

        final accCtrl = container.read(accountsControllerProvider.notifier);
        final gotyme = await accCtrl.addAccount(
          name: 'GoTyme',
          type: AccountType.bank,
          currency: '₱',
          openingBalance: 1000.0,
        );

        final person = Person(personId: 'p-ben', name: 'Ben Mendoza');
        await service.savePerson(person);
        final receipt = Receipt(
          receiptId: 'rec-ben-1',
          name: 'Dinner',
          store: 'Samgyupsal',
          date: DateTime(2026, 11, 30),
          currency: '₱',
          accountId: gotyme.accountId,
        );
        await service.saveReceipt(receipt);
        await service.saveItem(
          Item(
            itemId: 'item-ben-1',
            receiptId: receipt.receiptId,
            itemName: 'Set',
            itemPrice: 920.80,
            itemQty: 1,
            splitType: 'equal',
            assignedPersonIds: [Person.selfId, person.personId],
          ),
        );

        // Incoming GoTyme notification for ₱461.00 (Ben rounded ₱460.40 up by ₱0.60)
        final notifCtrl = container.read(
          notificationInboxControllerProvider.notifier,
        );
        final pendingTx = await notifCtrl.ingestCapturedNotification(
          CapturedNotification(
            packageName: 'ph.com.gotyme',
            title: 'GoTyme Bank',
            text: 'You received PHP 461.00 from Ben Mendoza.',
            postTimeMillis: DateTime(2026, 12, 1, 15, 0).millisecondsSinceEpoch,
          ),
        );
        expect(pendingTx, isNotNull);

        final personMatches = await container.read(
          pendingNotificationPersonBalanceMatchesProvider.future,
        );
        expect(personMatches.containsKey(pendingTx!.txId), isTrue);
        expect(personMatches[pendingTx.txId]!.person.personId, person.personId);
        expect(personMatches[pendingTx.txId]!.owedAmount, closeTo(460.40, 0.01));

        // 1-tap settle directly from notification
        final settlement = await notifCtrl.settlePersonFromNotification(
          tx: pendingTx,
          person: person,
          accountId: gotyme.accountId,
        );
        expect(settlement, isNotNull);

        final overview = await container.read(peopleControllerProvider.future);
        expect(overview.balanceFor(person.personId).amountFor('₱'), closeTo(0.0, 0.01));

        final allTxs = await service.getAllTransactions();
        final confirmed = allTxs.firstWhere((t) => t.txId == pendingTx.txId);
        expect(confirmed.type, TransactionType.collection);
        expect(confirmed.status, TransactionStatus.confirmed);
        expect(confirmed.linkedSettlementId, settlement!.settlementId);

        // Wallet reflects exact ₱461.00 received (+₱0.60 truth adjustment)
        // Starting 1000 - 920.80 (receipt) + 460.40 (settlement) + 0.60 (adj) = 540.20
        final balances = await container.read(accountsControllerProvider.future);
        final gtBal = balances.firstWhere(
          (b) => b.account.accountId == gotyme.accountId,
        );
        expect(gtBal.currentBalance, closeTo(1000.0 - 920.80 + 461.00, 0.01));
      },
    );

    testWidgets(
      'Monthly Budgets feature flag defaults to false (hidden when 0 budgets) and CategoryPickerSheet sorts most-used categories first',
      (tester) async {
        late SembastService service;
        await tester.runAsync(() async {
          final db = await databaseFactoryMemory.openDatabase(
            'ws4_ui_${DateTime.now().microsecondsSinceEpoch}.db',
          );
          addTearDown(db.close);
          service = await SembastService.createForTesting(db);

          // Seed 3 Transport txs and 1 Coffee tx so Transport sorts above default Food & Dining
          for (var i = 0; i < 3; i++) {
            await service.saveTransaction(
              FinanceTransaction(
                txId: 'tx-trans-$i',
                type: TransactionType.expense,
                amount: 100.0,
                currency: '₱',
                categoryId: FinanceCategory.transportId,
                title: 'Grab $i',
                date: DateTime(2026, 12, 1),
              ),
            );
          }
          await service.saveTransaction(
            FinanceTransaction(
              txId: 'tx-coffee-1',
              type: TransactionType.expense,
              amount: 150.0,
              currency: '₱',
              categoryId: FinanceCategory.coffeeSnacksId,
              title: 'Coffee',
              date: DateTime(2026, 12, 1),
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dbProvider.overrideWithValue(service)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const FinanceView(showEmbeddedFab: false),
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // BudgetsSectionCard is hidden by default when enableMonthlyBudgets=false and 0 budgets
        expect(find.byType(BudgetsSectionCard), findsNothing);
        expect(find.text('Monthly Budgets'), findsNothing);

        // Verify CategoryPickerSheet sorts Transport (3) ahead of Coffee & Snacks (1) ahead of Food & Dining (0)
        final container = ProviderScope.containerOf(
          tester.element(find.byType(FinanceView)),
        );
        final counts = await tester.runAsync(
          () => container.read(categoryUsageCountsProvider.future),
        );
        expect(counts![FinanceCategory.transportId], 3);
        expect(counts[FinanceCategory.coffeeSnacksId], 1);

        showCategoryPickerSheet(tester.element(find.byType(FinanceView)));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 300));

        final transportDy = tester.getTopLeft(find.text('Transport')).dy;
        final coffeeDy = tester.getTopLeft(find.text('Coffee & Snacks')).dy;
        final foodDy = tester.getTopLeft(find.text('Food & Dining')).dy;
        expect(transportDy, lessThan(coffeeDy));
        expect(coffeeDy, lessThan(foodDy));
      },
    );
  });
}
