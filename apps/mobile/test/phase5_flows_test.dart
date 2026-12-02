// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/main.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:butterfly_ui_compact/compact_ui.dart';
import 'package:butterfly_ui_wide/wide_ui.dart';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Future<({AppDatabase db, SharedPreferences prefs})> seedFullScenario() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.inMemory();
    final ledger = DriftLedgerRepository(db);
    final accountRepo = DriftAccountRepository(db);
    final groupRepo = DriftAccountGroupRepository(db);
    final personRepo = DriftPersonRepository(db);
    final cadenceRepo = DriftScheduleCadenceRepository(db);
    final scheduleRepo = DriftScheduleRepository(db);

    final me = await personRepo.getSelf();
    final alice = Person(uuid: newUuidV7(), name: 'Alice');
    final bob = Person(uuid: newUuidV7(), name: 'Bob');
    final carla = Person(uuid: newUuidV7(), name: 'Carla');
    await personRepo.upsert(alice);
    await personRepo.upsert(bob);
    await personRepo.upsert(carla);

    final groups = await groupRepo.watchAll().first;
    final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');

    final wallet = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: ewalletGroup.uuid,
      currencyCode: 'PHP',
      name: 'Maya Wallet',
      nature: AccountNature.asset,
      showOnHome: true,
    );
    await accountRepo.upsert(wallet);

    final allAccounts = await accountRepo.watchAll().first;
    final foodAcc = allAccounts.firstWhere((a) => a.name == 'Food & Dining');
    final billsAcc =
        allAccounts.firstWhere((a) => a.name == 'Bills & Utilities');
    final grossSalary = allAccounts.firstWhere((a) => a.name == 'Gross Salary');
    final birTax =
        allAccounts.firstWhere((a) => a.name == 'BIR Withholding Tax');
    final sssAcc = allAccounts.firstWhere((a) => a.name == 'SSS Contribution');

    final today = todayIsoDate();

    // 1. Opening Balance ₱5,000 + Direct Expense ₱250
    await ledger.postOpeningBalance(
      date: today,
      accountUuid: wallet.uuid,
      amountMinor: 500000,
      currencyCode: 'PHP',
    );
    await ledger.postExpense(
      date: today,
      memo: 'Coffee & Lunch',
      expenseAccountUuid: foodAcc.uuid,
      paymentAccountUuid: wallet.uuid,
      amountMinor: 25000,
      currencyCode: 'PHP',
    );

    // 2. Split Receipt ₱480 across Me + Alice + Bob + Carla (₱120 each -> ₱360 AR)
    await ledger.postReceipt(
      date: today,
      memo: 'Samgyup Dinner',
      payerPersonUuid: me.uuid,
      paymentAccountUuid: wallet.uuid,
      currencyCode: 'PHP',
      items: [
        ReceiptItemDraft(
          name: 'Pork & Beef Set',
          qty: 1,
          unitPriceMinor: 48000,
          lineTotalMinor: 48000,
          expenseAccountUuid: foodAcc.uuid,
          assigneePersonUuids: [me.uuid, alice.uuid, bob.uuid, carla.uuid],
        ),
      ],
    );

    // 3. Partial Settlement from Alice: ₱100 -> Alice remaining AR ₱20
    await ledger.postFriendPayment(
      date: today,
      personUuid: alice.uuid,
      isReceivingFromFriend: true,
      accountUuid: wallet.uuid,
      amountMinor: 10000,
      currencyCode: 'PHP',
      memo: 'Alice GCash partial',
    );

    // 4. PH Payslip: ₱30,000 gross, ₱3,000 BIR, ₱900 SSS -> ₱26,100 net deposit
    await ledger.postPayslip(
      date: today,
      memo: '15th Payroll',
      depositAccountUuid: wallet.uuid,
      netDepositMinor: 2610000,
      currencyCode: 'PHP',
      incomeByAccountUuid: {grossSalary.uuid: 3000000},
      deductionsByAccountUuid: {birTax.uuid: 300000, sssAcc.uuid: 90000},
    );

    // 5. Active Monthly Schedule
    final cadences = await cadenceRepo.watchAll().first;
    final monthly = cadences.firstWhere((c) => c.name == 'Monthly');
    await scheduleRepo.upsert(
      LedgerSchedule(
        uuid: newUuidV7(),
        name: 'Converge Fiber 1500',
        kind: ScheduleKind.bill,
        cadenceUuid: monthly.uuid,
        nextRunDate: today,
        templateJson: ScheduleTemplate(
          amountMinor: 150000,
          currencyCode: 'PHP',
          expenseOrIncomeAccountUuid: billsAcc.uuid,
          paymentOrDepositAccountUuid: wallet.uuid,
        ).toJsonString(),
      ),
    );

    return (db: db, prefs: prefs);
  }

  testWidgets(
      'Phase 5 Compact flows: Dashboard charts, Opening+Expense, Split Receipt AR, Partial Settlement, PH Payslip & Schedules',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = (await tester.runAsync(seedFullScenario))!;
    addTearDown(() => tester.runAsync(env.db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides:
            buildMobileRepositoryOverrides(db: env.db, prefs: env.prefs),
        child: const ButterflyMobileApp(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();

    // Home Dashboard renders Gauge + Maya Wallet
    expect(find.byType(CompactDashboardView), findsOneWidget);
    expect(find.byType(DailySpendGaugeChart), findsOneWidget);
    expect(find.text('Maya Wallet'), findsWidgets);

    // Switch to Wallets tab & cycle Wallets -> History -> Bills
    await tester.tap(find.text('Wallets'));
    await tester.pumpAndSettle();
    expect(find.byType(CompactLedgerView), findsOneWidget);
    expect(find.text('Maya Wallet'), findsWidgets);

    await tester.tap(find.text('History'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coffee & Lunch'), findsOneWidget);
    expect(find.text('15th Payroll'), findsOneWidget);

    await tester.tap(find.text('Bills'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Converge Fiber 1500'), findsWidgets);

    // Switch to Receipts tab
    await tester.tap(find.text('Receipts'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactReceiptsView), findsOneWidget);
    expect(find.text('Samgyup Dinner'), findsOneWidget);

    // Switch to People tab and confirm AR totals (Alice ₱20, Bob ₱120, Carla ₱120 -> Total ₱260)
    await tester.tap(find.text('People'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactPeopleView), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('Carla'), findsOneWidget);
    expect(find.text('₱260.00'), findsWidgets);
    expect(find.textContaining('Owes me ₱20.00'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Phase 5 WideShell navigates cleanly across all 6 destinations',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = (await tester.runAsync(seedFullScenario))!;
    addTearDown(() => tester.runAsync(env.db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides:
            buildMobileRepositoryOverrides(db: env.db, prefs: env.prefs),
        child: const ButterflyMobileApp(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WideShell), findsOneWidget);
    expect(find.byType(WideDashboardView), findsOneWidget);

    // Cycle all 6 rail tabs: Ledger, Receipts, People, Schedules, Manage, Home
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideLedgerView), findsOneWidget);

    await tester.tap(find.byIcon(Icons.receipt_long_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideReceiptsView), findsOneWidget);

    await tester.tap(find.byIcon(Icons.people_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(WidePeopleView), findsOneWidget);

    await tester.tap(find.byIcon(Icons.event_repeat_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideSchedulesView), findsOneWidget);

    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideManageHub), findsOneWidget);

    await tester.tap(find.byIcon(Icons.space_dashboard_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideDashboardView), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
