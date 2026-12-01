// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/database/sembast_service.dart';
import '../../../core/utils/currency_totals.dart';
import '../../finance/controllers/finance_controller.dart';
import '../../finance/models/transaction_model.dart';
import '../../people/models/person_model.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../../settings/controllers/settings_controller.dart';
import '../models/dashboard_summary.dart';

class DashboardController extends AsyncNotifier<DashboardSummary> {
  @override
  Future<DashboardSummary> build() async {
    ref.watch(dataRevisionProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final db = ref.watch(dbProvider);

    final results = await Future.wait([
      db.getOtherActivePeople(),
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllTransactions(),
    ]);

    final people = List<Person>.from(results[0] as List<Person>);
    final receipts = results[1] as List<Receipt>;
    final allItems = results[2] as List<Item>;
    final allTransactions = results[3] as List<FinanceTransaction>;
    final receiptsMap = {for (final r in receipts) r.receiptId: r};

    final rawBalancesByCurrency =
        SembastService.computePersonBalancesByCurrency(
          allItems,
          receiptsMap,
          defaultCurrency,
        );
    final balancesByPerson = {
      for (final entry in rawBalancesByCurrency.entries)
        entry.key: CurrencyTotals.fromMap(entry.value),
    };
    final grandTotal = CurrencyTotals.fromMap(
      SembastService.collectionPoolByCurrency(rawBalancesByCurrency),
    );
    final youOweTotal = CurrencyTotals.fromMap(
      SembastService.youOwePoolByCurrency(rawBalancesByCurrency),
    );
    final myShare =
        balancesByPerson[Person.selfId] ?? const CurrencyTotals.empty();

    final outstandingByPerson = SembastService.outstandingItemsByPerson(
      allItems,
      receiptsMap: receiptsMap,
    );
    final unpaidItemCountsByPerson = {
      for (final entry in outstandingByPerson.entries)
        entry.key: entry.value.length,
    };

    // Show people who owe the most first, then alphabetically.
    people.sort((a, b) {
      final aBal = balancesByPerson[a.personId] ?? const CurrencyTotals.empty();
      final bBal = balancesByPerson[b.personId] ?? const CurrencyTotals.empty();
      final balCompare = aBal.compareDescending(bBal, defaultCurrency);
      if (balCompare != 0) return balCompare;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    final receiptTotals = <String, double>{};
    final receiptItemCounts = <String, int>{};
    final receiptUntaggedCounts = <String, int>{};
    var untaggedCount = 0;

    for (final item in allItems) {
      receiptTotals[item.receiptId] =
          (receiptTotals[item.receiptId] ?? 0.0) +
          (item.itemPrice * item.itemQty);
      receiptItemCounts[item.receiptId] =
          (receiptItemCounts[item.receiptId] ?? 0) + 1;
      if (item.assignedPersonIds.isEmpty) {
        untaggedCount++;
        receiptUntaggedCounts[item.receiptId] =
            (receiptUntaggedCounts[item.receiptId] ?? 0) + 1;
      }
    }

    final recentReceipts = List<Receipt>.from(receipts)
      ..sort((a, b) => b.date.compareTo(a.date));

    final now = DateTime.now();
    final todaySpending = FinanceController.computeSpendingForDay(
      day: now,
      defaultCurrency: defaultCurrency,
      receipts: receipts,
      items: allItems,
      transactions: allTransactions,
    );
    final thisMonthSpending = FinanceController.computeSpendingForMonth(
      month: now,
      defaultCurrency: defaultCurrency,
      receipts: receipts,
      items: allItems,
      transactions: allTransactions,
    );
    final primaryCurrency =
        thisMonthSpending.byCurrency.containsKey(defaultCurrency)
        ? defaultCurrency
        : (thisMonthSpending.byCurrency.keys.isNotEmpty
              ? thisMonthSpending.byCurrency.keys.first
              : defaultCurrency);
    final last7Days = FinanceController.computeDailySpendingSeries(
      endDate: now,
      days: 7,
      primaryCurrency: primaryCurrency,
      defaultCurrency: defaultCurrency,
      receipts: receipts,
      items: allItems,
      transactions: allTransactions,
      now: now,
    );
    final sevenDayTotal = last7Days.fold<double>(
      0.0,
      (sum, p) => sum + p.amount,
    );
    final sevenDayAverage = last7Days.isEmpty
        ? 0.0
        : sevenDayTotal / last7Days.length;

    return DashboardSummary(
      people: people,
      balancesByPerson: balancesByPerson,
      unpaidItemCountsByPerson: unpaidItemCountsByPerson,
      grandTotal: grandTotal,
      youOweTotal: youOweTotal,
      myShare: myShare,
      todaySpending: todaySpending,
      thisMonthSpending: thisMonthSpending,
      last7Days: last7Days,
      sevenDayAverage: sevenDayAverage,
      primaryCurrency: primaryCurrency,
      recentReceipts: recentReceipts,
      receiptTotals: receiptTotals,
      receiptItemCounts: receiptItemCounts,
      receiptUntaggedCounts: receiptUntaggedCounts,
      untaggedCount: untaggedCount,
    );
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }
}

final dashboardControllerProvider =
    AsyncNotifierProvider<DashboardController, DashboardSummary>(
      DashboardController.new,
    );
