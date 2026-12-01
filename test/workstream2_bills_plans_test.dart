// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly/core/database/database_provider.dart';
import 'package:butterfly/core/database/sembast_service.dart';
import 'package:butterfly/core/services/data_transfer_service.dart';
import 'package:butterfly/features/accounts/controllers/accounts_controller.dart';
import 'package:butterfly/features/accounts/models/account_model.dart';
import 'package:butterfly/features/categories/models/category_model.dart';
import 'package:butterfly/features/dashboard/controllers/dashboard_controller.dart';
import 'package:butterfly/features/finance/models/monthly_dues.dart';
import 'package:butterfly/features/finance/models/transaction_model.dart';
import 'package:butterfly/features/installments/controllers/installments_controller.dart';
import 'package:butterfly/features/installments/models/installment_plan_model.dart';
import 'package:butterfly/features/notifications/controllers/notification_inbox_controller.dart';
import 'package:butterfly/features/notifications/models/captured_notification.dart';
import 'package:butterfly/features/recurring/controllers/recurring_controller.dart';
import 'package:butterfly/features/recurring/models/recurring_rule_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  group('Workstream 2 — Unify Loans, Installments & Recurring Bills', () {
    test(
      'Partial mini reaching full amount strictly transitions to paid=true, remaining=0, and non-null paidDate (model, controller & v2->v3 migration)',
      () async {
        // 1. Model constructor & fromMap normalization
        final deserialized = InstallmentMini.fromMap({
          'index': 1,
          'amount': 2437.33,
          'dueDate': DateTime(2026, 12, 17).toIso8601String(),
          'paid': false,
          'paidAmount': 2437.33,
        });
        expect(deserialized.paid, isTrue);
        expect(deserialized.remainingAmount, closeTo(0.0, 0.0001));
        expect(deserialized.hasPartialPayment, isFalse);
        expect(deserialized.paidDate, isNotNull);

        // 2. Controller payMiniPartial reaching full amount
        final db = await databaseFactoryMemory.openDatabase(
          'ws2_partial_paid_${DateTime.now().microsecondsSinceEpoch}.db',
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
        final laz = await accCtrl.addAccount(
          name: 'LazPayLater',
          type: AccountType.creditCard,
          currency: '₱',
          openingBalance: 0.0,
          creditLimit: 20000.0,
        );

        final instCtrl = container.read(
          installmentsControllerProvider.notifier,
        );
        final plan = await instCtrl.createPlan(
          account: laz,
          title: 'LazPayLater Dec',
          totalAmount: 2437.33,
          termMonths: 1,
          firstDueDate: DateTime(2026, 12, 17),
        );

        await instCtrl.payMiniPartial(
          plan: plan,
          miniIndex: 1,
          amountPaid: 1000.00,
          fromAccountId: maya.accountId,
          paidDate: DateTime(2026, 12, 1),
        );
        var reloaded = (await service.getInstallmentPlanById(plan.planId))!;
        expect(reloaded.minis.first.paid, isFalse);
        expect(reloaded.minis.first.remainingAmount, closeTo(1437.33, 0.01));

        // Pay the remaining 1437.33 via payMiniPartial -> must transition to paid=true
        await instCtrl.payMiniPartial(
          plan: reloaded,
          miniIndex: 1,
          amountPaid: 1437.33,
          fromAccountId: maya.accountId,
          paidDate: DateTime(2026, 12, 2),
        );
        reloaded = (await service.getInstallmentPlanById(plan.planId))!;
        expect(reloaded.minis.first.paid, isTrue);
        expect(reloaded.minis.first.remainingAmount, closeTo(0.0, 0.001));
        expect(reloaded.minis.first.paidDate, isNotNull);
        expect(reloaded.isCompleted, isTrue);

        // 3. Schema v2 -> v3 migration cleans up persisted stuck-Partial minis
        final dbName =
            'ws2_v2_partial_mig_${DateTime.now().microsecondsSinceEpoch}.db';
        final rawV2 = await databaseFactoryMemory.openDatabase(
          dbName,
          version: 2,
        );
        final plansStore = stringMapStoreFactory.store('installment_plans');
        await plansStore.record('plan_stuck').put(rawV2, {
          'planId': 'plan_stuck',
          'accountId': 'acc_laz',
          'title': 'Stuck Partial Plan',
          'currency': '₱',
          'totalAmount': 2437.33,
          'termMonths': 1,
          'frequency': 'monthly',
          'minis': [
            {
              'index': 1,
              'amount': 2437.33,
              'dueDate': DateTime(2026, 12, 17).toIso8601String(),
              'paid': false,
              'paidAmount': 2437.33,
            },
          ],
          'alreadyInCardBalance': false,
          'createdAt': DateTime(2026, 11, 20).toIso8601String(),
        });
        await rawV2.close();

        final upgraded = await databaseFactoryMemory.openDatabase(
          dbName,
          version: SembastService.currentDbVersion,
          onVersionChanged: SembastService.runMigrationsForTesting,
        );
        addTearDown(upgraded.close);

        final rawRecord = await plansStore.record('plan_stuck').get(upgraded);
        final rawMinis = (rawRecord!['minis'] as List)
            .cast<Map<String, dynamic>>();
        expect(rawMinis.first['paid'], isTrue);
        expect(rawMinis.first.containsKey('paidAmount'), isFalse);
        expect(rawMinis.first['paidDate'], isNotNull);
      },
    );

    test(
      'Standalone loan (accountId=null) creates no synthetic account, defaults repayments to fixed_bill + Bills & Utilities, and exports cleanly',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'ws2_standalone_loan_${DateTime.now().microsecondsSinceEpoch}.db',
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
          openingBalance: 20000.0,
        );
        final initialAccounts = await service.getAllAccounts();

        final instCtrl = container.read(
          installmentsControllerProvider.notifier,
        );
        final dueDate = DateTime(2026, 12, 15);
        final loan = await instCtrl.createPlan(
          account: null,
          providerName: 'Home Credit',
          title: 'XIAOMI Loan',
          currency: '₱',
          totalAmount: 40754.0,
          termMonths: 10,
          firstDueDate: dueDate,
        );

        expect(loan.isStandaloneLoan, isTrue);
        expect(loan.accountId, isNull);
        expect(loan.effectiveProviderName, 'Home Credit');
        expect(loan.alreadyInCardBalance, isFalse);
        expect(loan.categoryId, FinanceCategory.billsUtilitiesId);

        // Zero synthetic accounts created!
        final afterAccounts = await service.getAllAccounts();
        expect(afterAccounts.length, initialAccounts.length);

        // Appears in MonthlyDuesSnapshot grouped under Home Credit
        final dues = MonthlyDuesSnapshot.compute(
          month: DateTime(2026, 12),
          installmentPlans: [loan],
          recurringRules: const [],
          accountsMap: {maya.accountId: maya},
          splitsYouOwe: 0.0,
          currency: '₱',
          now: DateTime(2026, 12, 1),
        );
        expect(dues.items.length, 1);
        expect(dues.items.first.sourceName, 'Home Credit');
        expect(dues.items.first.accountName, 'Standalone Loan');
        expect(dues.remainingAmount, closeTo(4075.40, 0.01));

        // Paying Mini 1 logs an Expense (not transfer to a fake CC),
        // defaults to excludeFromDailySpend=true (fixed_bill) and Bills & Utilities
        final now = DateTime.now();
        final payTx = await instCtrl.payMini(
          plan: loan,
          miniIndex: 1,
          fromAccountId: maya.accountId,
          paidDate: now,
        );
        expect(payTx, isNotNull);
        expect(payTx!.type, TransactionType.expense);
        expect(payTx.accountId, maya.accountId);
        expect(payTx.toAccountId, isNull);
        expect(payTx.excludeFromDailySpend, isTrue);
        expect(payTx.categoryId, FinanceCategory.billsUtilitiesId);

        // Excluded from today's daily spend gauge, while Maya balance decreases
        final dash = await container.read(dashboardControllerProvider.future);
        expect(dash.todaySpending.amountFor('₱'), closeTo(0.0, 0.01));

        final balances = await container.read(
          accountsControllerProvider.future,
        );
        final mayaBal = balances.firstWhere(
          (b) => b.account.accountId == maya.accountId,
        );
        expect(mayaBal.currentBalance, closeTo(20000.0 - 4075.40, 0.01));

        // Export All Data CSV contains standalone_loan flag cleanly
        final csv = await DataTransferService.buildAllDataCsv(
          service,
          defaultCurrency: '₱',
        );
        expect(csv, contains('standalone_loan'));
        expect(csv, contains('XIAOMI Loan'));
        expect(csv, contains('Home Credit'));
      },
    );

    test(
      'Card-backed payMini defaults to excludeFromDailySpend=true (fixed_bill) and Bills & Utilities',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'ws2_card_defaults_${DateTime.now().microsecondsSinceEpoch}.db',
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
        final atome = await accCtrl.addAccount(
          name: 'Atome',
          type: AccountType.creditCard,
          currency: '₱',
          openingBalance: 0.0,
          creditLimit: 10000.0,
        );

        final instCtrl = container.read(
          installmentsControllerProvider.notifier,
        );
        final plan = await instCtrl.createPlan(
          account: atome,
          title: 'Atome Plan',
          totalAmount: 3000.0,
          termMonths: 3,
          firstDueDate: DateTime.now(),
        );

        final payTx = await instCtrl.payMini(
          plan: plan,
          miniIndex: 1,
          fromAccountId: maya.accountId,
          paidDate: DateTime.now(),
        );
        expect(payTx, isNotNull);
        expect(payTx!.excludeFromDailySpend, isTrue);
        expect(payTx.categoryId, FinanceCategory.billsUtilitiesId);
      },
    );

    test(
      'Outgoing notification (BillEase ₱1,038.04) auto-matches open standalone loan mini and 1-tap apply marks mini paid',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'ws2_notif_apply_${DateTime.now().microsecondsSinceEpoch}.db',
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

        final instCtrl = container.read(
          installmentsControllerProvider.notifier,
        );
        final today = DateTime(2026, 12, 1, 10, 0);
        final billease = await instCtrl.createPlan(
          account: null,
          providerName: 'BillEase',
          title: 'BillEase Cash Loan',
          currency: '₱',
          totalAmount: 2076.08,
          termMonths: 2,
          firstDueDate: DateTime(2026, 12, 5),
        );

        final notifCtrl = container.read(
          notificationInboxControllerProvider.notifier,
        );
        final pendingTx = await notifCtrl.ingestCapturedNotification(
          CapturedNotification(
            packageName: 'com.paymaya',
            title: 'Maya',
            text: 'You paid PHP 1,038.04 at BillEase.',
            postTimeMillis: today.millisecondsSinceEpoch,
          ),
        );
        expect(pendingTx, isNotNull);

        await container.read(installmentsControllerProvider.future);
        await container.read(notificationInboxControllerProvider.future);

        final matches = await container.read(
          pendingNotificationInstallmentMatchesProvider.future,
        );
        expect(matches.containsKey(pendingTx!.txId), isTrue);
        final matched = matches[pendingTx.txId]!;
        expect(matched.plan.planId, billease.planId);
        expect(matched.mini.index, 1);

        // 1-tap apply marks Mini 1 paid and confirms notification as fixed_bill
        await notifCtrl.applyNotificationToInstallmentMini(
          tx: pendingTx,
          plan: matched.plan,
          mini: matched.mini,
          fromAccountId: maya.accountId,
        );

        final updatedPlan = (await service.getInstallmentPlanById(
          billease.planId,
        ))!;
        expect(updatedPlan.minis.first.paid, isTrue);
        expect(updatedPlan.minis.first.paidTxId, pendingTx.txId);

        final confirmedTx = (await service.getAllTransactions()).firstWhere(
          (t) => t.txId == pendingTx.txId,
        );
        expect(confirmedTx.status, TransactionStatus.confirmed);
        expect(confirmedTx.excludeFromDailySpend, isTrue);
        expect(confirmedTx.categoryId, FinanceCategory.billsUtilitiesId);
      },
    );

    test(
      'Logging monthly recurring bill on 2026-12-01 for cycle due 2026-12-17 advances nextDueDate strictly to 2027-01-17',
      () async {
        final db = await databaseFactoryMemory.openDatabase(
          'ws2_recurring_advance_${DateTime.now().microsecondsSinceEpoch}.db',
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

        final recCtrl = container.read(recurringControllerProvider.notifier);
        final rule = await recCtrl.createRule(
          title: 'PLDT Fiber',
          type: TransactionType.expense,
          amount: 1699.0,
          currency: '₱',
          accountId: maya.accountId,
          categoryId: FinanceCategory.billsUtilitiesId,
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2026, 12, 17),
          excludeFromDailySpend: true,
        );

        await recCtrl.logRuleNow(
          rule,
          loggedAt: DateTime(2026, 12, 1, 9, 0),
        );

        final updated = (await service.getAllRecurringRules()).firstWhere(
          (r) => r.ruleId == rule.ruleId,
        );
        expect(updated.nextDueDate, DateTime(2027, 1, 17));
        expect(updated.paidThisCycle, closeTo(0.0, 0.001));
      },
    );
  });
}
