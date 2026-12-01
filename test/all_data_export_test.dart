// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/core/services/data_transfer_service.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/budgets/models/budget_model.dart';
import 'package:butterfly/features/categories/models/category_model.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/installments/models/installment_plan_model.dart';
import 'package:butterfly/features/notifications/models/merchant_rule_model.dart';
import 'package:butterfly/features/people/models/person_model.dart';
import 'package:butterfly/features/people/models/settlement_model.dart';
import 'package:butterfly/features/receipts/models/item_model.dart';
import 'package:butterfly/features/receipts/models/receipt_model.dart';
import 'package:butterfly/features/recurring/models/recurring_rule_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

/// Minimal RFC-4180 CSV parser for verifying row structure in tests.
List<List<String>> _parseCsv(String csv) {
  final rows = <List<String>>[];
  final currentRow = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < csv.length; i++) {
    final ch = csv[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < csv.length && csv[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(ch);
      }
    } else {
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        currentRow.add(cell.toString());
        cell.clear();
      } else if (ch == '\r') {
        // Ignore CR in CRLF.
      } else if (ch == '\n') {
        currentRow.add(cell.toString());
        cell.clear();
        if (currentRow.any((c) => c.isNotEmpty)) {
          rows.add(List<String>.from(currentRow));
        }
        currentRow.clear();
      } else {
        cell.write(ch);
      }
    }
  }
  if (cell.isNotEmpty || currentRow.isNotEmpty) {
    currentRow.add(cell.toString());
    rows.add(currentRow);
  }
  return rows;
}

void main() {
  test(
    'buildAllDataCsv exports all paid, unpaid, partial, pending, ignored, and metadata records without secrets',
    () async {
      final db = await databaseFactoryMemory.openDatabase(
        'all_data_csv_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      addTearDown(db.close);
      final service = await SembastService.createForTesting(db);

      // Accounts: active e-wallet, active credit card with limit, archived bank.
      final maya = Account(
        accountId: 'acc-maya',
        name: 'Maya Wallet',
        type: AccountType.ewallet,
        currency: '₱',
        openingBalance: 10000.0,
      );
      final atome = Account(
        accountId: 'acc-atome',
        name: 'Atome Card',
        type: AccountType.creditCard,
        currency: '₱',
        creditLimit: 20000.0,
        lastFourDigits: '4321',
        matchKeywords: ['atome'],
      );
      final oldBank = Account(
        accountId: 'acc-old',
        name: 'Old Bank',
        type: AccountType.bank,
        currency: '₱',
        archived: true,
      );
      await service.saveAccount(maya);
      await service.saveAccount(atome);
      await service.saveAccount(oldBank);

      // People: Alex (owes you), Sam (you owe), Archived Friend.
      await service.savePerson(Person(personId: 'alex', name: 'Alex'));
      await service.savePerson(Person(personId: 'sam', name: 'Sam'));
      await service.savePerson(
        Person(personId: 'old-friend', name: 'Old Friend', active: false),
      );

      // Transactions: confirmed, pending, ignored, receipt-linked, settlement-linked.
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-confirmed',
          type: TransactionType.expense,
          amount: 150.0,
          currency: '₱',
          categoryId: FinanceCategory.coffeeSnacksId,
          accountId: maya.accountId,
          title: 'Morning Coffee',
          date: DateTime(2026, 11, 20),
        ),
      );
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-pending',
          type: TransactionType.expense,
          amount: 499.0,
          currency: '₱',
          accountId: maya.accountId,
          title: 'Pending Grab',
          date: DateTime(2026, 11, 25),
          source: TransactionSource.notification,
          status: TransactionStatus.pending,
          rawNotificationText: 'You paid PHP 499.00 to Grab',
        ),
      );
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-ignored',
          type: TransactionType.expense,
          amount: 99.0,
          currency: '₱',
          title: 'Ignored Promo',
          date: DateTime(2026, 11, 24),
          source: TransactionSource.notification,
          status: TransactionStatus.ignored,
        ),
      );
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-linked-receipt',
          type: TransactionType.expense,
          amount: 900.0,
          currency: '₱',
          accountId: maya.accountId,
          title: 'Manam Linked Alert',
          date: DateTime(2026, 11, 22),
          source: TransactionSource.notification,
          linkedReceiptId: 'r-self',
        ),
      );

      // Receipt 1 (paid by Me): settled share + unsettled share + untagged item.
      await service.saveReceipt(
        Receipt(
          receiptId: 'r-self',
          name: 'Team Dinner',
          store: 'Manam',
          date: DateTime(2026, 11, 22),
          currency: '₱',
          categoryId: FinanceCategory.foodDiningId,
          accountId: maya.accountId,
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-settled',
          receiptId: 'r-self',
          itemName: 'Sisig',
          itemPrice: 400.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, 'alex'],
          settledPersonIds: ['alex'],
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-unsettled',
          receiptId: 'r-self',
          itemName: 'Sinigang',
          itemPrice: 300.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, 'alex'],
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-untagged',
          receiptId: 'r-self',
          itemName: 'Extra Rice',
          itemPrice: 200.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: const [],
        ),
      );

      // Receipt 2 (paid by Sam): you owe Sam 250.
      await service.saveReceipt(
        Receipt(
          receiptId: 'r-sam',
          name: 'Lunch',
          store: 'Jollibee',
          date: DateTime(2026, 11, 23),
          currency: '₱',
          paidByPersonId: 'sam',
        ),
      );
      await service.saveItem(
        Item(
          itemId: 'i-sam-1',
          receiptId: 'r-sam',
          itemName: 'Chickenjoy',
          itemPrice: 500.0,
          itemQty: 1,
          splitType: 'equal',
          assignedPersonIds: [Person.selfId, 'sam'],
        ),
      );

      // Settlement (reconciled to a collection transaction).
      await service.saveSettlement(
        Settlement(
          settlementId: 'set-1',
          personId: 'alex',
          amount: 200.0,
          date: DateTime(2026, 11, 23),
          itemIds: const ['i-settled'],
          currency: '₱',
          accountId: maya.accountId,
          note: 'GCash payback',
        ),
      );
      await service.saveTransaction(
        FinanceTransaction(
          txId: 'tx-set-1',
          type: TransactionType.collection,
          amount: 200.0,
          currency: '₱',
          accountId: maya.accountId,
          title: 'Alex Payback',
          date: DateTime(2026, 11, 23),
          linkedSettlementId: 'set-1',
        ),
      );

      // Installment Plan with Paid, Partial, Overdue, and Upcoming minis.
      await service.saveInstallmentPlan(
        InstallmentPlan(
          planId: 'plan-1',
          accountId: atome.accountId,
          title: 'Headphones 4-Pay',
          currency: '₱',
          termMonths: 4,
          totalAmount: 4000.0,
          excludedInterestRatio: 0.1,
          minis: [
            InstallmentMini(
              index: 1,
              amount: 1000.0,
              dueDate: DateTime(2026, 10, 15),
              paid: true,
              paidDate: DateTime(2026, 10, 14),
              paidTxId: 'tx-mini-1',
            ),
            InstallmentMini(
              index: 2,
              amount: 1000.0,
              dueDate: DateTime(2026, 11, 15),
              paid: false,
              paidAmount: 400.0,
              partialTxIds: const ['tx-partial-2'],
            ),
            InstallmentMini(
              index: 3,
              amount: 1000.0,
              dueDate: DateTime(2026, 11, 20),
              paid: false,
            ),
            InstallmentMini(
              index: 4,
              amount: 1000.0,
              dueDate: DateTime(2026, 12, 15),
              paid: false,
            ),
          ],
        ),
      );

      // Recurring Rules: Overdue, Partial, Upcoming, Paused.
      await service.saveRecurringRule(
        RecurringRule(
          ruleId: 'rec-overdue',
          title: 'Internet Bill',
          type: TransactionType.expense,
          amount: 1699.0,
          currency: '₱',
          accountId: maya.accountId,
          nextDueDate: DateTime(2026, 11, 20),
        ),
      );
      await service.saveRecurringRule(
        RecurringRule(
          ruleId: 'rec-partial',
          title: 'Lazada PayLater',
          type: TransactionType.expense,
          amount: 2000.0,
          currency: '₱',
          accountId: maya.accountId,
          nextDueDate: DateTime(2026, 12, 5),
          paidThisCycle: 500.0,
        ),
      );
      await service.saveRecurringRule(
        RecurringRule(
          ruleId: 'rec-paused',
          title: 'Old Gym',
          type: TransactionType.expense,
          amount: 1500.0,
          currency: '₱',
          nextDueDate: DateTime(2026, 12, 10),
          active: false,
        ),
      );

      // Budget, Merchant Rule, and Settings (including secret API key).
      await service.saveBudget(
        Budget(budgetId: 'bud-overall', amount: 30000.0, currency: '₱'),
      );
      await service.saveMerchantRule(
        MerchantRule(
          ruleId: 'mr-1',
          normalizedMerchant: 'ppi holdings inc',
          displayName: 'Pizza Hut',
          categoryId: FinanceCategory.foodDiningId,
          accountId: maya.accountId,
        ),
      );
      await service.saveSetting('default_currency', '₱');
      await service.saveSetting('gemini_api_key', 'SUPER_SECRET_KEY_123');

      final csv = await DataTransferService.buildAllDataCsv(
        service,
        defaultCurrency: '₱',
        now: DateTime(2026, 12, 1),
      );

      // Never leak secrets!
      expect(csv, isNot(contains('SUPER_SECRET_KEY_123')));
      expect(csv, isNot(contains('gemini_api_key')));

      final rows = _parseCsv(csv);
      final header = rows.first;
      expect(header.length, 23);
      expect(header.first, 'Record Type');
      expect(header.last, 'Record ID');

      // Every single row must match the header column count.
      for (final row in rows.skip(1)) {
        expect(row.length, header.length, reason: 'Bad column count: $row');
      }

      Map<String, String> findById(String recordId) {
        final match = rows.skip(1).firstWhere(
          (r) => r.last == recordId,
          orElse: () => fail('Missing recordId $recordId'),
        );
        return {for (var i = 0; i < header.length; i++) header[i]: match[i]};
      }

      // Accounts (active + archived + computed live balance)
      final mayaRow = findById('acc-maya');
      expect(mayaRow['Record Type'], 'Account');
      expect(mayaRow['Status'], 'Active');
      // 10000 opening - 150 coffee - 900 receipt + 200 settlement = 9150.00
      expect(mayaRow['Amount'], '9150.00');

      final oldBankRow = findById('acc-old');
      expect(oldBankRow['Status'], 'Archived');

      // Transactions: confirmed, pending, ignored, receipt-linked
      expect(findById('tx-confirmed')['Payment State'], 'Paid');
      expect(findById('tx-pending')['Status'], 'Pending');
      expect(findById('tx-pending')['Payment State'], 'Pending');
      expect(findById('tx-pending')['Unpaid / Remaining'], '499.00');
      expect(findById('tx-ignored')['Payment State'], 'Ignored');
      expect(
        findById('tx-linked-receipt')['Flags'],
        contains('excluded_from_ledger_dedupe'),
      );

      // Receipts & Splits (settled, unsettled, untagged, you owe)
      expect(findById('r-self')['Status'], 'Partially Tagged');
      expect(findById('r-sam')['Status'], 'Unsettled');
      expect(findById('r-sam')['Payment State'], 'Unpaid');

      final settledSplit = findById('i-settled:alex');
      expect(settledSplit['Subtype'], 'Owed to You');
      expect(settledSplit['Status'], 'Settled');
      expect(settledSplit['Payment State'], 'Paid');
      expect(settledSplit['Settled / Paid Date'], '2026-11-23');

      final unsettledSplit = findById('i-unsettled:alex');
      expect(unsettledSplit['Status'], 'Unsettled');
      expect(unsettledSplit['Payment State'], 'Unpaid');
      expect(unsettledSplit['Unpaid / Remaining'], '150.00');

      final untaggedSplit = findById('i-untagged:untagged');
      expect(untaggedSplit['Status'], 'Untagged');
      expect(untaggedSplit['Payment State'], 'Pending');
      expect(untaggedSplit['Unpaid / Remaining'], '200.00');

      final youOweSplit = findById('i-sam-1:${Person.selfId}');
      expect(youOweSplit['Subtype'], 'You Owe');
      expect(youOweSplit['Status'], 'Unsettled');
      expect(youOweSplit['Payment State'], 'Unpaid');
      expect(youOweSplit['Paid By'], 'Sam');
      expect(youOweSplit['Unpaid / Remaining'], '250.00');

      // Settlement (reconciled)
      final settlementRow = findById('set-1');
      expect(settlementRow['Status'], 'Settled (Reconciled)');
      expect(settlementRow['Linked IDs'], contains('tx:tx-set-1'));

      // Installment Plan + all 4 Minis
      final planRow = findById('plan-1');
      expect(planRow['Payment State'], 'Partial');
      expect(planRow['Paid Amount'], '1400.00');
      expect(planRow['Unpaid / Remaining'], '2600.00');

      expect(findById('plan-1#1')['Status'], 'Paid');
      expect(findById('plan-1#1')['Payment State'], 'Paid');
      expect(findById('plan-1#2')['Status'], 'Partial (Overdue)');
      expect(findById('plan-1#2')['Payment State'], 'Partial');
      expect(findById('plan-1#2')['Unpaid / Remaining'], '600.00');
      expect(findById('plan-1#3')['Status'], 'Overdue');
      expect(findById('plan-1#3')['Payment State'], 'Unpaid');
      expect(findById('plan-1#4')['Status'], 'Unpaid');
      expect(findById('plan-1#4')['Payment State'], 'Unpaid');

      // Recurring Rules
      expect(findById('rec-overdue')['Status'], 'Overdue');
      expect(findById('rec-overdue')['Payment State'], 'Unpaid');
      expect(findById('rec-partial')['Status'], 'Partial');
      expect(findById('rec-partial')['Paid Amount'], '500.00');
      expect(findById('rec-partial')['Unpaid / Remaining'], '1500.00');
      expect(findById('rec-paused')['Status'], 'Paused');
      expect(findById('rec-paused')['Payment State'], 'N/A');

      // Budgets, People Balances, Categories, Merchant Rules, Safe Settings
      expect(findById('bud-overall')['Amount'], '30000.00');
      expect(findById('alex:₱')['Status'], 'Owed to You');
      expect(findById('alex:₱')['Amount'], '150.00');
      expect(findById('alex:₱')['Paid Amount'], '200.00');
      expect(findById('sam:₱')['Status'], 'You Owe');
      expect(findById('sam:₱')['Amount'], '-250.00');
      expect(findById('old-friend:₱')['Status'], 'Settled (Archived)');
      expect(findById(FinanceCategory.foodDiningId)['Record Type'], 'Category');
      expect(findById('mr-1')['Title'], 'Pizza Hut');
      expect(findById('default_currency')['Notes'], '₱');
    },
  );
}
