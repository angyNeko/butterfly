// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/native/widgets/home_widget_bridge.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'buildSnapshotJson computes liquid total, collect/repay, 5-day unpaid dues, and 7d avg',
    () {
      const cash = LedgerAccount(
        uuid: 'acc-cash',
        accountGroupUuid: 'grp-wallet',
        name: 'GoTyme',
        nature: AccountNature.asset,
        currencyCode: 'PHP',
        colorHex: '#14B8A6',
        showOnHome: true,
        sortOrder: 0,
      );
      const cc = LedgerAccount(
        uuid: 'acc-cc',
        accountGroupUuid: 'grp-cc',
        name: 'Maya Card',
        nature: AccountNature.liability,
        currencyCode: 'PHP',
        colorHex: '#22C55E',
        creditLimitMinor: 2000000, // ₱20,000
        showOnHome: true,
        sortOrder: 1,
      );
      const archived = LedgerAccount(
        uuid: 'acc-old',
        accountGroupUuid: 'grp-wallet',
        name: 'Old Bank',
        nature: AccountNature.asset,
        currencyCode: 'PHP',
        archived: true,
      );

      final balances = [
        const AccountBalance(account: cash, balanceMinor: 840000), // ₱8,400
        const AccountBalance(account: cc, balanceMinor: 400000), // ₱4,000 owed
        const AccountBalance(account: archived, balanceMinor: 999900),
      ];

      const last7 = DailySpendSummary(
        startDate: '2026-12-23',
        endDate: '2026-12-29',
        totalMinor: 280000, // ₱2,800 over 7 days -> ₱400 avg
        byDateMinor: {
          '2026-12-29': 42000, // ₱420 today
          '2026-12-28': 50000,
          '2026-12-27': 60000,
          '2026-12-26': 40000,
          '2026-12-25': 30000,
          '2026-12-24': 28000,
          '2026-12-23': 30000,
        },
        byAccountUuidMinor: {},
        currencyCode: 'PHP',
      );
      const month = DailySpendSummary(
        startDate: '2026-12-01',
        endDate: '2026-12-31',
        totalMinor: 640000, // ₱6,400
        currencyCode: 'PHP',
      );

      final people = [
        const PersonBalance(
          person: Person(uuid: 'p1', name: 'Lance'),
          receivableMinor: 12900, // owes user ₱129
          payableMinor: 0,
          currencyCode: 'PHP',
        ),
        const PersonBalance(
          person: Person(uuid: 'p2', name: 'Sam'),
          receivableMinor: 0,
          payableMinor: 5000, // user owes ₱50
          currencyCode: 'PHP',
        ),
      ];

      // Reference date: 2026-12-29 -> 5-day window covers 2026-12-29..2027-01-03.
      final decDues = [
        const MonthlyDueItem(
          id: 'd1',
          title: 'Paid Internet',
          dueDate: '2026-12-30',
          amountMinor: 150000,
          currencyCode: 'PHP',
          source: MonthlyDueSource.schedule,
          isPaid: true,
        ),
        const MonthlyDueItem(
          id: 'd2',
          title: 'Electric Bill',
          dueDate: '2026-12-31',
          amountMinor: 200000,
          currencyCode: 'PHP',
          source: MonthlyDueSource.schedule,
        ),
        const MonthlyDueItem(
          id: 'd3',
          title: 'Skipped Sub',
          dueDate: '2026-12-30',
          amountMinor: 50000,
          currencyCode: 'PHP',
          source: MonthlyDueSource.schedule,
          isSkipped: true,
        ),
      ];
      final janDues = [
        const MonthlyDueItem(
          id: 'd4',
          title: 'Phone Plan',
          dueDate: '2027-01-02',
          amountMinor: 99900,
          currencyCode: 'PHP',
          source: MonthlyDueSource.schedule,
        ),
        const MonthlyDueItem(
          id: 'd5',
          title: 'Far Rent',
          dueDate: '2027-01-10',
          amountMinor: 1000000,
          currencyCode: 'PHP',
          source: MonthlyDueSource.schedule,
        ),
      ];

      final raw = MobileHomeWidgetBridge.buildSnapshotJson(
        accountBalances: balances,
        last7DaysSummary: last7,
        monthSummary: month,
        peopleBalances: people,
        monthlyDues: decDues,
        nextMonthDues: janDues,
        prefs: const AppPreferences(dailySpendLimitMinor: 100000), // ₱1,000
        currencySpec: CurrencySpec.php,
        now: DateTime(2026, 12, 29, 10, 0),
      );

      final data = jsonDecode(raw) as Map<String, dynamic>;
      expect(data['snapshotDate'], '2026-12-29');
      expect(data['snapshotMonth'], '2026-12');
      expect(data['currencySymbol'], '₱');
      expect(data['todayCompact'], '₱420');
      expect(data['dailyPercent'], 42);
      expect(data['dailyStatusText'], '₱580 left');
      expect(data['avgCompact'], '₱400');
      expect(data['monthCompact'], '₱6.4k');
      expect(data['liquidTotal'], 8400.0);
      expect(data['liquidTotalCompact'], '₱8.4k');
      expect(data['assetWalletCount'], 1);
      expect(data['cardCount'], 1);
      expect(data['toCollectMinor'], 12900);
      expect(data['toCollectCount'], 1);
      expect(data['youOweMinor'], 5000);
      expect(data['toRepayCount'], 1);
      // Only Electric Bill (₱2,000) + Phone Plan (₱999) are unpaid & within 5 days.
      expect(data['dueSoonCount'], 2);
      expect(data['dueSoonMinor'], 299900);
      expect(data['dueSoonCompact'], '₱3k');
      // Accounts array keeps CC availability & utilization intact.
      final accounts = data['accounts'] as List<dynamic>;
      expect(accounts, hasLength(2));
      expect((accounts[1] as Map<String, dynamic>)['amountText'], 'Avail ₱16k');
      expect((accounts[1] as Map<String, dynamic>)['utilizationPercent'], 20);
    },
  );

  test(
    'currentLocalDateProvider updates when calendar day rolls over',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(currentLocalDateProvider.notifier);
      final initial = container.read(currentLocalDateProvider);
      expect(initial, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));

      // Same date does not emit a change.
      expect(notifier.refreshIfChanged(DateTime.now()), isFalse);

      // Next calendar day emits a change and updates state.
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      expect(notifier.refreshIfChanged(tomorrow), isTrue);
      expect(
        container.read(currentLocalDateProvider),
        CurrentLocalDateNotifier.formatDate(tomorrow),
      );
    },
  );

  test(
    'buildSnapshotJson counts only Cash, E-Wallet, and Bank in liquidTotal when accountGroups provided',
    () {
      const cashGrp = AccountGroup(uuid: 'g-cash', name: 'Cash', nature: AccountNature.asset);
      const walletGrp = AccountGroup(uuid: 'g-ewallet', name: 'E-Wallet', nature: AccountNature.asset);
      const bankGrp = AccountGroup(uuid: 'g-bank', name: 'Bank', nature: AccountNature.asset);
      const recGrp = AccountGroup(uuid: 'g-rec', name: 'Receivable', nature: AccountNature.asset);
      const ccGrp = AccountGroup(uuid: 'g-cc', name: 'Credit Card', nature: AccountNature.liability);

      final balances = [
        const AccountBalance(
          account: LedgerAccount(uuid: 'a1', accountGroupUuid: 'g-cash', name: 'Cash', nature: AccountNature.asset, currencyCode: 'PHP'),
          balanceMinor: 100000, // ₱1,000
        ),
        const AccountBalance(
          account: LedgerAccount(uuid: 'a2', accountGroupUuid: 'g-ewallet', name: 'Maya', nature: AccountNature.asset, currencyCode: 'PHP'),
          balanceMinor: 250000, // ₱2,500
        ),
        const AccountBalance(
          account: LedgerAccount(uuid: 'a3', accountGroupUuid: 'g-bank', name: 'BPI', nature: AccountNature.asset, currencyCode: 'PHP'),
          balanceMinor: 500000, // ₱5,000
        ),
        const AccountBalance(
          account: LedgerAccount(uuid: 'a4', accountGroupUuid: 'g-rec', name: 'Loaned Asset', nature: AccountNature.asset, currencyCode: 'PHP'),
          balanceMinor: 900000, // ₱9,000 — must be excluded
        ),
        const AccountBalance(
          account: LedgerAccount(uuid: 'a5', accountGroupUuid: 'g-cc', name: 'Luvit', nature: AccountNature.liability, currencyCode: 'PHP', creditLimitMinor: 1000000),
          balanceMinor: 355286,
        ),
      ];

      final raw = MobileHomeWidgetBridge.buildSnapshotJson(
        accountBalances: balances,
        accountGroups: const [cashGrp, walletGrp, bankGrp, recGrp, ccGrp],
        last7DaysSummary: const DailySpendSummary(startDate: '2026-12-09', endDate: '2026-12-15', totalMinor: 0, currencyCode: 'PHP'),
        monthSummary: const DailySpendSummary(startDate: '2026-12-01', endDate: '2026-12-31', totalMinor: 0, currencyCode: 'PHP'),
        peopleBalances: const [],
        monthlyDues: const [],
        prefs: const AppPreferences(),
        currencySpec: CurrencySpec.php,
        now: DateTime(2026, 12, 15, 15, 0),
      );

      final data = jsonDecode(raw) as Map<String, dynamic>;
      // Only ₱1,000 + ₱2,500 + ₱5,000 = ₱8,500
      expect(data['liquidTotal'], 8500.0);
    },
  );

  test(
    'buildSnapshotJson does not clamp dailyRatio or dailyPercent at 200%',
    () {
      const last7 = DailySpendSummary(
        startDate: '2026-12-14',
        endDate: '2026-12-20',
        totalMinor: 245000,
        byDateMinor: {'2026-12-20': 245000}, // ₱2,450 vs ₱700 limit = 350%
        currencyCode: 'PHP',
      );
      const month = DailySpendSummary(
        startDate: '2026-12-01',
        endDate: '2026-12-31',
        totalMinor: 245000,
        currencyCode: 'PHP',
      );

      final raw = MobileHomeWidgetBridge.buildSnapshotJson(
        accountBalances: const [],
        last7DaysSummary: last7,
        monthSummary: month,
        peopleBalances: const [],
        monthlyDues: const [],
        prefs: const AppPreferences(dailySpendLimitMinor: 70000), // ₱700
        currencySpec: CurrencySpec.php,
        now: DateTime(2026, 12, 20, 10, 0),
      );

      final data = jsonDecode(raw) as Map<String, dynamic>;
      expect(data['dailyRatio'], 3.5);
      expect(data['dailyPercent'], 350);
      expect(data['isOverLimit'], isTrue);
      expect(data['dailyStatusText'], 'Over ₱1.8k');
    },
  );

  test(
    'buildSnapshotJson includes overdue unpaid bills this month and filters foreign currency dues',
    () {
      final decDues = [
        const MonthlyDueItem(
          id: 'overdue-php',
          title: 'Overdue Water',
          dueDate: '2026-12-15',
          amountMinor: 50000, // ₱500
          currencyCode: 'PHP',
          source: MonthlyDueSource.schedule,
        ),
        const MonthlyDueItem(
          id: 'upcoming-php',
          title: 'Upcoming Loan',
          dueDate: '2026-12-24',
          amountMinor: 150000, // ₱1,500
          currencyCode: 'PHP',
          source: MonthlyDueSource.schedule,
        ),
        const MonthlyDueItem(
          id: 'upcoming-usd',
          title: 'USD Sub',
          dueDate: '2026-12-22',
          amountMinor: 1000, // $10 — excluded from PHP total
          currencyCode: 'USD',
          source: MonthlyDueSource.schedule,
        ),
      ];

      final raw = MobileHomeWidgetBridge.buildSnapshotJson(
        accountBalances: const [],
        last7DaysSummary: const DailySpendSummary(
          startDate: '2026-12-14',
          endDate: '2026-12-20',
          totalMinor: 0,
          currencyCode: 'PHP',
        ),
        monthSummary: const DailySpendSummary(
          startDate: '2026-12-01',
          endDate: '2026-12-31',
          totalMinor: 0,
          currencyCode: 'PHP',
        ),
        peopleBalances: const [],
        monthlyDues: decDues,
        prefs: const AppPreferences(),
        currencySpec: CurrencySpec.php,
        now: DateTime(2026, 12, 20, 10, 0),
      );

      final data = jsonDecode(raw) as Map<String, dynamic>;
      expect(data['dueSoonCount'], 2);
      expect(data['dueSoonMinor'], 200000);
      expect(data['dueSoonCompact'], '₱2k');
    },
  );

  testWidgets(
    'DailySpendGaugeChart displays true percentage above 200%',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: DailySpendGaugeChart(
                spentTodayMinor: 245000, // ₱2,450.00
                dailyLimitMinor: 70000, // ₱700.00 -> 350%
                currency: CurrencySpec.php,
              ),
            ),
          ),
        ),
      );

      expect(find.text('₱2,450.00'), findsOneWidget);
      expect(find.text('350%'), findsOneWidget);
      expect(find.text('of ₱700.00 daily limit'), findsOneWidget);
      expect(find.text('Over by ₱1,750.00'), findsOneWidget);
    },
  );
}
