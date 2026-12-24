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
    SharedPreferences.setMockInitialValues({
      'butterfly.pref.has_completed_onboarding': true,
    });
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
      'Phase 5 Compact flows: Home (Daily/Collect/Today), Finance (Wallets/Category/Bills/Activities), Transactions (Intake), People',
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

    // Home renders Swipeable Graphs Hero Row (Page 0: Daily Spending Gauge,
    // Page 1: Daily Spending by Category Donut with Daily/Actual toggle),
    // Wallets carousel, Collect & Repay carousel, and Today's Activity
    expect(find.byType(CompactDashboardView), findsOneWidget);
    expect(find.byType(DailySpendGaugeChart), findsOneWidget);
    expect(find.text('Daily Limit'), findsWidgets);
    expect(find.text('Actual Spend'), findsNothing);
    expect(find.text('By Category'), findsOneWidget);
    expect(find.text('WALLETS'), findsOneWidget);
    expect(find.text('Maya Wallet'), findsWidgets);
    expect(find.text('COLLECT & REPAY'), findsOneWidget);
    expect(find.text('₱260.00'), findsWidgets);

    // Swipe hero PageView left to view Spending by Category Donut
    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.byType(CategoryDonutChart), findsOneWidget);
    expect(find.text('Daily'), findsOneWidget);
    expect(find.text('Actual'), findsOneWidget);
    expect(find.text('Food & Dining'), findsWidgets);

    // Switch to Finance tab: My Spending + Wallets & Cards + Bills & Dues (next 5 days unpaid) + Category Donut
    // (No Total Balance card and no redundant Activities shortcut on Finance)
    await tester.tap(find.text('Finance'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactFinanceView), findsOneWidget);
    expect(find.textContaining('Total Balance'), findsNothing);
    expect(find.textContaining('My Spending'), findsOneWidget);
    expect(find.textContaining('Daily Avg'), findsOneWidget);
    expect(find.text('Activities'), findsNothing);
    expect(find.text('ACTIVITY & TRENDS'), findsOneWidget);
    expect(find.text('Daily'), findsOneWidget);
    expect(find.text('Weekly'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    final financeList = find
        .descendant(
          of: find.byType(CompactFinanceView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('BILLS & DUES'),
      200,
      scrollable: financeList,
    );
    expect(find.text('BILLS & DUES'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Converge Fiber 1500'),
      200,
      scrollable: financeList,
    );
    expect(find.text('Converge Fiber 1500'), findsOneWidget);
    expect(find.text('Maya Wallet'), findsWidgets);

    // Scroll back up to top of Finance
    await tester.scrollUntilVisible(
      find.textContaining('My Spending'),
      -200,
      scrollable: financeList,
    );

    // Open Daily Activity & step into tomorrow (future forecast)
    await tester.tap(find.text('Daily'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactDailyReportScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
    expect(find.text('Forecast'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Open Weekly Activity & step into next (future) week
    await tester.tap(find.text('Weekly'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactWeeklyReportScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Next week'));
    await tester.pumpAndSettle();
    expect(find.text('Forecast'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Open Monthly Trends & switch between 3M / 6M / 9M / 12M
    await tester.tap(find.text('Monthly'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactMonthlyReportScreen), findsOneWidget);
    await tester.tap(find.text('12M'));
    await tester.pumpAndSettle();
    expect(find.text('12-MONTH CASHFLOW & FORECAST'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Verify CategoryDonutChart is merged into the top My Spending card on Finance
    final financeScrollable = find
        .descendant(
          of: find.byType(CompactFinanceView),
          matching: find.byType(Scrollable),
        )
        .first;
    expect(find.byType(CategoryDonutChart), findsOneWidget);

    // Scroll down to Bills & Dues card → Bills & Dues page and switch to Active Bills
    await tester.scrollUntilVisible(
      find.text('Bills & Dues'),
      300,
      scrollable: financeScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bills & Dues'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Monthly Dues'), findsOneWidget);
    expect(find.text('Converge Fiber 1500'), findsWidgets);
    await tester.tap(find.text('Active Bills'));
    await tester.pumpAndSettle();
    expect(find.text('Active'), findsWidgets);
    expect(find.text('Converge Fiber 1500'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Switch to Transactions (intake data) tab & open Full Activities from Recent
    await tester.tap(find.text('Transactions'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactTransactionsView), findsOneWidget);
    expect(find.text('Samgyup Dinner'), findsOneWidget);

    await tester.tap(find.text('Recent'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Open Full Activities & Search'),
      200,
    );
    await tester.tap(find.text('Open Full Activities & Search'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coffee & Lunch'), findsOneWidget);
    expect(find.text('15th Payroll'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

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

  testWidgets('Phase 5 WideShell navigates cleanly across all 5 destinations',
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
    expect(find.byType(WideFloatingNavBar), findsOneWidget);
    expect(find.byType(WideDashboardView), findsOneWidget);

    // Cycle all 5 top-left pill nav tabs: Finance, Transactions, People, Manage, Home
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideLedgerView), findsOneWidget);
    expect(find.byType(CategoryDonutChart), findsOneWidget);

    await tester.tap(find.byIcon(Icons.swap_vert_circle_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideReceiptsView), findsOneWidget);

    await tester.tap(find.byIcon(Icons.people_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(WidePeopleView), findsOneWidget);

    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideManageHub), findsOneWidget);

    await tester.tap(find.byIcon(Icons.space_dashboard_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(WideDashboardView), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Home separates filtered Daily Spending from unfiltered Actual Daily Spending',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
      'butterfly.pref.has_completed_onboarding': true,
    });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      final ledger = DriftLedgerRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final tagRepo = DriftLedgerTagRepository(db);

      final groups = await groupRepo.watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final wallet = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        currencyCode: 'PHP',
        name: 'GCash',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(wallet);

      final accounts = await accountRepo.watchAll().first;
      final foodAcc = accounts.firstWhere((a) => a.name == 'Food & Dining');
      final billsAcc =
          accounts.firstWhere((a) => a.name == 'Bills & Utilities');
      final tags = await tagRepo.watchAll().first;
      final fixedBillTag = tags.firstWhere((t) => t.excludeFromDailyGauge);
      final today = todayIsoDate();

      await ledger.postExpense(
        date: today,
        memo: 'Lunch',
        expenseAccountUuid: foodAcc.uuid,
        paymentAccountUuid: wallet.uuid,
        amountMinor: 25000,
        currencyCode: 'PHP',
      );
      await ledger.postExpense(
        date: today,
        memo: 'Internet Bill',
        expenseAccountUuid: billsAcc.uuid,
        paymentAccountUuid: wallet.uuid,
        amountMinor: 150000,
        currencyCode: 'PHP',
        tagUuids: [fixedBillTag.uuid],
      );
      return (db: db, prefs: prefs);
    }))!;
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

    // Slide 0: Daily Spending excludes Fixed Bill tag -> shows ₱250.00
    expect(find.text('DAILY SPENDING'), findsOneWidget);
    expect(find.text('₱250.00'), findsWidgets);
    expect(find.text('₱1,750.00'), findsNothing);

    // Slide 1: By Category defaults to Daily (budget-filtered: ₱250.00, Food only)
    await tester.tap(find.text('By Category'));
    await tester.pumpAndSettle();
    expect(find.text('SPENDING BY CATEGORY'), findsOneWidget);
    expect(find.text('Daily budget only'), findsOneWidget);
    expect(find.text('Food & Dining'), findsWidgets);
    expect(find.text('Bills & Utilities'), findsNothing);
    expect(find.text('₱1,750.00'), findsNothing);

    // Toggle to Actual -> shows all unfiltered spending today (₱1,750.00 incl. Bills)
    await tester.tap(find.text('Actual'));
    await tester.pumpAndSettle();
    expect(find.text('₱1,750.00'), findsOneWidget);
    expect(find.text('Bills & Utilities'), findsWidgets);
    expect(find.text('+₱1,500.00 excl.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Finance shows only unpaid bills due within next 5 days (hides paid and >5d)',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final env = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
      'butterfly.pref.has_completed_onboarding': true,
    });
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      final ledger = DriftLedgerRepository(db);
      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final scheduleRepo = DriftScheduleRepository(db);

      final groups = await groupRepo.watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final wallet = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        currencyCode: 'PHP',
        name: 'GCash',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(wallet);

      final accounts = await accountRepo.watchAll().first;
      final billsAcc =
          accounts.firstWhere((a) => a.name == 'Bills & Utilities');

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final in3DaysIso = formatIsoDate(today.add(const Duration(days: 3)));
      final in2DaysIso = formatIsoDate(today.add(const Duration(days: 2)));
      final in8DaysIso = formatIsoDate(today.add(const Duration(days: 8)));

      Future<void> addCustomSchedule({
        required String name,
        required String dueDate,
        required bool paid,
      }) async {
        final schedId = newUuidV7();
        final tpl = ScheduleTemplate(
          amountMinor: 100000,
          currencyCode: 'PHP',
          expenseOrIncomeAccountUuid: billsAcc.uuid,
          paymentOrDepositAccountUuid: wallet.uuid,
        ).toJsonString();
        await scheduleRepo.upsertWithOccurrences(
          LedgerSchedule(
            uuid: schedId,
            name: name,
            kind: ScheduleKind.bill,
            timingMode: ScheduleTimingMode.manual,
            nextRunDate: dueDate,
            remainingCycles: 1,
            templateJson: tpl,
          ),
          [
            ScheduleOccurrenceDraft(
              sequence: 1,
              dueDate: dueDate,
              amountMinor: 100000,
              currencyCode: 'PHP',
            ),
          ],
        );
        if (paid) {
          final parsed = parseIsoDate(dueDate)!;
          final dues =
              await ledger.watchMonthlyDues(parsed.year, parsed.month).first;
          final occUuid =
              dues.firstWhere((d) => d.scheduleUuid == schedId).occurrenceUuid!;
          final entryUuid = await ledger.postExpense(
            date: dueDate,
            memo: name,
            expenseAccountUuid: billsAcc.uuid,
            paymentAccountUuid: wallet.uuid,
            amountMinor: 100000,
            currencyCode: 'PHP',
          );
          await scheduleRepo.markOccurrencePaid(
            occUuid,
            paidDate: dueDate,
            linkedEntryUuid: entryUuid,
          );
        }
      }

      await addCustomSchedule(
        name: 'Unpaid Water Bill',
        dueDate: in3DaysIso,
        paid: false,
      );
      await addCustomSchedule(
        name: 'Already Paid Electric',
        dueDate: in2DaysIso,
        paid: true,
      );
      await addCustomSchedule(
        name: 'Far Future Rent',
        dueDate: in8DaysIso,
        paid: false,
      );

      return (db: db, prefs: prefs);
    }))!;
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

    await tester.tap(find.text('Finance'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    final financeList = find
        .descendant(
          of: find.byType(CompactFinanceView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Unpaid Water Bill'),
      200,
      scrollable: financeList,
    );
    expect(find.text('BILLS & DUES'), findsOneWidget);
    expect(find.text('Bills & Dues'), findsOneWidget);
    expect(find.text('Unpaid Water Bill'), findsOneWidget);
    expect(find.text('Already Paid Electric'), findsNothing);
    expect(find.text('Far Future Rent'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Split Receipt: adding item and selecting all people closes sheet cleanly without controller/dependents errors',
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

    // Open New Split Receipt from Home app bar
    await tester.tap(find.byTooltip('New Split Receipt'));
    await tester.pumpAndSettle();
    expect(find.text('New Split Receipt'), findsOneWidget);

    // Open Add Receipt Item sheet
    await tester.tap(find.text('Add Item'));
    await tester.pumpAndSettle();
    expect(find.text('Add Receipt Item'), findsOneWidget);

    // Fill Item Name & Line Total while keyboard/focus is active
    await tester.enterText(
      find.widgetWithText(TextField, 'Item Name'),
      'Group Pizza',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Line Total (PHP)'),
      '400',
    );

    // Select all people chips individually (Alice, Bob, Carla; Me already selected)
    await tester.tap(find.widgetWithText(FilterChip, 'Alice'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Bob'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Carla'));
    await tester.pumpAndSettle();
    expect(find.text('Only Me'), findsOneWidget);

    // Save line item — pump intermediate animation frames (simulating IME/sheet pop)
    // to ensure TextEditingControllers are never disposed prematurely!
    await tester.tap(find.text('Save Line Item'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();

    // Item card renders with all 4 people split evenly (₱100 each)
    expect(find.text('Group Pizza'), findsOneWidget);
    expect(find.text('₱400.00'), findsWidgets);
    expect(find.text('₱100.00'), findsNWidgets(4));

    // Save the split receipt cleanly
    await tester.scrollUntilVisible(
      find.text('Save Split Receipt'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CompactReceiptDetailScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Save Split Receipt'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CompactDashboardView), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
