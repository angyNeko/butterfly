// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/utils/currency_totals.dart';
import '../../accounts/models/account_model.dart';
import '../../categories/models/category_model.dart';
import '../../people/models/person_model.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../../settings/controllers/settings_controller.dart';
import '../models/finance_summary.dart';
import '../models/transaction_model.dart';

/// Holds the active `year/month` shown on the Finance tab.
class SelectedMonthController extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void previousMonth() {
    state = DateTime(state.year, state.month - 1);
  }

  void nextMonth() {
    state = DateTime(state.year, state.month + 1);
  }

  void setMonth(DateTime date) {
    state = DateTime(date.year, date.month);
  }

  void resetToCurrent() {
    final now = DateTime.now();
    state = DateTime(now.year, now.month);
  }
}

final selectedMonthProvider =
    NotifierProvider<SelectedMonthController, DateTime>(
      SelectedMonthController.new,
    );

class FinanceController extends AsyncNotifier<FinanceSummary> {
  @override
  Future<FinanceSummary> build() async {
    ref.watch(dataRevisionProvider);
    final month = ref.watch(selectedMonthProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final db = ref.watch(dbProvider);

    final results = await Future.wait([
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllTransactions(),
      db.getAllCategories(),
      db.getAllAccounts(),
    ]);

    return computeMonthlySummary(
      month: month,
      defaultCurrency: defaultCurrency,
      receipts: results[0] as List<Receipt>,
      items: results[1] as List<Item>,
      transactions: results[2] as List<FinanceTransaction>,
      categories: results[3] as List<FinanceCategory>,
      accounts: results[4] as List<Account>,
    );
  }

  /// Pure computation of a single day's personal spending (combining "Me"
  /// receipt item shares + confirmed non-receipt-linked expenses).
  ///
  /// By default ([includeFixedBills] = `false`), transactions marked
  /// `excludeFromDailySpend` (e.g. recurring bills, loan auto-debits, advance
  /// bill payments) are excluded so they don't spike the Home Daily Spend
  /// Gauge.
  static CurrencyTotals computeSpendingForDay({
    required DateTime day,
    required String defaultCurrency,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<FinanceTransaction> transactions,
    bool includeFixedBills = false,
  }) {
    final receiptsOnDay = <String, Receipt>{};
    for (final r in receipts) {
      if (_isSameDay(r.date, day)) {
        receiptsOnDay[r.receiptId] = r;
      }
    }

    final spendingMap = <String, double>{};
    for (final item in items) {
      if (!item.assignedPersonIds.contains(Person.selfId)) continue;
      final receipt = receiptsOnDay[item.receiptId];
      if (receipt == null) continue;
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      spendingMap[cur] = (spendingMap[cur] ?? 0.0) + item.sharePerPerson;
    }

    for (final tx in transactions) {
      if (!_txCountsAsSpending(tx)) continue;
      if (!includeFixedBills && tx.excludeFromDailySpend) continue;
      if (!_isSameDay(tx.date, day)) continue;
      final cur = tx.currency.trim().isEmpty ? defaultCurrency : tx.currency;
      spendingMap[cur] = (spendingMap[cur] ?? 0.0) + tx.amount;
    }

    return CurrencyTotals.fromMap(spendingMap);
  }

  /// True for confirmed non-receipt-linked, non-settlement-linked expenses AND
  /// Option 1 installment mini repayments (`countsAsInstallmentSpending == true`).
  static bool _txCountsAsSpending(FinanceTransaction tx) {
    if (!tx.isConfirmed) return false;
    if (tx.type == TransactionType.expense) {
      final hasReceipt =
          tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty;
      final hasSettlement =
          tx.linkedSettlementId != null && tx.linkedSettlementId!.isNotEmpty;
      return !hasReceipt && !hasSettlement;
    }
    if (tx.type == TransactionType.transfer && tx.countsAsInstallmentSpending) {
      return true;
    }
    return false;
  }

  /// True when a spending transaction represents a fixed bill, debt deduction,
  /// utility, recurring bill, or paid installment mini (for the **Bills & Debt
  /// Paid** chart).
  static bool _txCountsAsBillOrDebt(FinanceTransaction tx) {
    return tx.excludeFromDailySpend ||
        tx.source == TransactionSource.recurring ||
        tx.categoryId == FinanceCategory.billsUtilitiesId ||
        tx.countsAsInstallmentSpending;
  }

  /// Strips trailing `(Advance)` or `(2/3)` suffixes so multiple partial or
  /// installment payments for the same bill group neatly in the chart.
  static String _normalizeBillGroupTitle(String rawTitle) {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) return 'Bill Payment';
    final stripped = trimmed
        .replaceAll(
          RegExp(
            r'\s*\((?:Advance|\d+/\d+(?:\s*·\s*Advance)?)\)\s*$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    return stripped.isEmpty ? trimmed : stripped;
  }

  /// Pure computation of a contiguous daily spending series ending on [endDate]
  /// (inclusive) for [days] days in [primaryCurrency].
  static List<DailySpendPoint> computeDailySpendingSeries({
    required DateTime endDate,
    int days = 7,
    required String primaryCurrency,
    required String defaultCurrency,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<FinanceTransaction> transactions,
    DateTime? now,
    bool includeFixedBills = false,
  }) {
    final referenceNow = now ?? DateTime.now();
    final endDay = DateTime(endDate.year, endDate.month, endDate.day);
    final startDay = endDay.subtract(Duration(days: days - 1));

    final receiptsById = {for (final r in receipts) r.receiptId: r};
    final totalsByDayKey = <int, double>{};

    for (final item in items) {
      if (!item.assignedPersonIds.contains(Person.selfId)) continue;
      final receipt = receiptsById[item.receiptId];
      if (receipt == null) continue;
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      if (cur != primaryCurrency) continue;
      final d = DateTime(
        receipt.date.year,
        receipt.date.month,
        receipt.date.day,
      );
      if (d.isBefore(startDay) || d.isAfter(endDay)) continue;
      final key = d.year * 10000 + d.month * 100 + d.day;
      totalsByDayKey[key] = (totalsByDayKey[key] ?? 0.0) + item.sharePerPerson;
    }

    for (final tx in transactions) {
      if (!_txCountsAsSpending(tx)) continue;
      if (!includeFixedBills && tx.excludeFromDailySpend) continue;
      final cur = tx.currency.trim().isEmpty ? defaultCurrency : tx.currency;
      if (cur != primaryCurrency) continue;
      final d = DateTime(tx.date.year, tx.date.month, tx.date.day);
      if (d.isBefore(startDay) || d.isAfter(endDay)) continue;
      final key = d.year * 10000 + d.month * 100 + d.day;
      totalsByDayKey[key] = (totalsByDayKey[key] ?? 0.0) + tx.amount;
    }

    return [
      for (var i = 0; i < days; i++)
        () {
          final day = startDay.add(Duration(days: i));
          final key = day.year * 10000 + day.month * 100 + day.day;
          return DailySpendPoint(
            date: day,
            amount: totalsByDayKey[key] ?? 0.0,
            isToday: _isSameDay(day, referenceNow),
          );
        }(),
    ];
  }

  /// Pure computation of a 6-month Spending vs. Income trend ending at [endMonth].
  static List<MonthlyTrendPoint> computeSixMonthTrend({
    required DateTime endMonth,
    required String primaryCurrency,
    required String defaultCurrency,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<FinanceTransaction> transactions,
  }) {
    final months = <DateTime>[
      for (var i = 5; i >= 0; i--) DateTime(endMonth.year, endMonth.month - i),
    ];
    final monthKeys = {for (final m in months) m.year * 100 + m.month};

    final receiptsById = {for (final r in receipts) r.receiptId: r};
    final spendByMonth = <int, double>{};
    final incomeByMonth = <int, double>{};

    for (final item in items) {
      if (!item.assignedPersonIds.contains(Person.selfId)) continue;
      final receipt = receiptsById[item.receiptId];
      if (receipt == null) continue;
      final key = receipt.date.year * 100 + receipt.date.month;
      if (!monthKeys.contains(key)) continue;
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      if (cur != primaryCurrency) continue;
      spendByMonth[key] = (spendByMonth[key] ?? 0.0) + item.sharePerPerson;
    }

    for (final tx in transactions) {
      if (!tx.isConfirmed) continue;
      final key = tx.date.year * 100 + tx.date.month;
      if (!monthKeys.contains(key)) continue;
      final cur = tx.currency.trim().isEmpty ? defaultCurrency : tx.currency;
      if (cur != primaryCurrency) continue;
      if (tx.type == TransactionType.income) {
        if (tx.linkedSettlementId == null || tx.linkedSettlementId!.isEmpty) {
          incomeByMonth[key] = (incomeByMonth[key] ?? 0.0) + tx.amount;
        }
      } else if (_txCountsAsSpending(tx)) {
        spendByMonth[key] = (spendByMonth[key] ?? 0.0) + tx.amount;
      }
    }

    return [
      for (final m in months)
        MonthlyTrendPoint(
          month: m,
          spending: spendByMonth[m.year * 100 + m.month] ?? 0.0,
          income: incomeByMonth[m.year * 100 + m.month] ?? 0.0,
          isSelected: m.year == endMonth.year && m.month == endMonth.month,
        ),
    ];
  }

  /// Pure computation of a single month's personal spending (combining "Me"
  /// receipt item shares + confirmed non-receipt-linked expenses).
  /// Shared by [FinanceController] and Dashboard's "This Month" glance.
  static CurrencyTotals computeSpendingForMonth({
    required DateTime month,
    required String defaultCurrency,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<FinanceTransaction> transactions,
  }) {
    final receiptsInMonth = <String, Receipt>{};
    for (final r in receipts) {
      if (_isSameMonth(r.date, month)) {
        receiptsInMonth[r.receiptId] = r;
      }
    }

    final spendingMap = <String, double>{};

    for (final item in items) {
      if (!item.assignedPersonIds.contains(Person.selfId)) continue;
      final receipt = receiptsInMonth[item.receiptId];
      if (receipt == null) continue;
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      spendingMap[cur] = (spendingMap[cur] ?? 0.0) + item.sharePerPerson;
    }

    for (final tx in transactions) {
      if (!_txCountsAsSpending(tx)) continue;
      if (!_isSameMonth(tx.date, month)) continue;
      final cur = tx.currency.trim().isEmpty ? defaultCurrency : tx.currency;
      spendingMap[cur] = (spendingMap[cur] ?? 0.0) + tx.amount;
    }

    return CurrencyTotals.fromMap(spendingMap);
  }

  /// Pure monthly aggregation for [FinanceView].
  static FinanceSummary computeMonthlySummary({
    required DateTime month,
    required String defaultCurrency,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<FinanceTransaction> transactions,
    required List<FinanceCategory> categories,
    required List<Account> accounts,
  }) {
    final categoriesMap = {for (final c in categories) c.categoryId: c};
    final accountsMap = {for (final a in accounts) a.accountId: a};
    final fallbackOther =
        categoriesMap[FinanceCategory.otherId] ??
        FinanceCategory(
          categoryId: FinanceCategory.otherId,
          name: 'Other',
          iconKey: 'category',
          colorValue: 0xFF546E7A,
          type: CategoryType.both,
          isBuiltIn: true,
        );

    final receiptsInMonth = <String, Receipt>{};
    for (final r in receipts) {
      if (_isSameMonth(r.date, month)) {
        receiptsInMonth[r.receiptId] = r;
      }
    }

    final incomeMap = <String, double>{};
    final spendingMap = <String, double>{};
    final catTotalsMap = <String, Map<String, double>>{};
    final catCountMap = <String, int>{};
    final storeTotalsMap = <String, Map<String, double>>{};
    final storeCountMap = <String, int>{};
    final feedItems = <FinanceFeedItem>[];

    // 1. "Me" items from receipts in the selected month
    final myItemsByReceipt = <String, List<Item>>{};
    for (final item in items) {
      if (!item.assignedPersonIds.contains(Person.selfId)) continue;
      final receipt = receiptsInMonth[item.receiptId];
      if (receipt == null) continue;

      myItemsByReceipt.putIfAbsent(receipt.receiptId, () => []).add(item);

      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final share = item.sharePerPerson;
      spendingMap[cur] = (spendingMap[cur] ?? 0.0) + share;

      final catId =
          item.categoryId ?? receipt.categoryId ?? FinanceCategory.otherId;
      final catBucket = catTotalsMap.putIfAbsent(
        catId,
        () => <String, double>{},
      );
      catBucket[cur] = (catBucket[cur] ?? 0.0) + share;
      catCountMap[catId] = (catCountMap[catId] ?? 0) + 1;

      final storeKey = receipt.store.trim().isEmpty
          ? 'Receipt'
          : receipt.store.trim();
      final storeBucket = storeTotalsMap.putIfAbsent(
        storeKey,
        () => <String, double>{},
      );
      storeBucket[cur] = (storeBucket[cur] ?? 0.0) + share;
    }

    // Add one feed row per receipt that has "Me" items in this month
    for (final entry in myItemsByReceipt.entries) {
      final receipt = receiptsInMonth[entry.key]!;
      final myItems = entry.value;
      final myTotal = myItems.fold<double>(0.0, (s, i) => s + i.sharePerPerson);
      if (myTotal.abs() < 0.005) continue;

      final storeKey = receipt.store.trim().isEmpty
          ? 'Receipt'
          : receipt.store.trim();
      storeCountMap[storeKey] = (storeCountMap[storeKey] ?? 0) + 1;

      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final catId = receipt.categoryId ?? FinanceCategory.otherId;
      final cat = categoriesMap[catId] ?? fallbackOther;
      final account = receipt.accountId != null
          ? accountsMap[receipt.accountId!]
          : null;

      feedItems.add(
        FinanceFeedItem(
          id: 'receipt_${receipt.receiptId}',
          kind: FinanceFeedKind.receipt,
          title: receipt.store,
          subtitle:
              'Receipt · ${myItems.length} ${myItems.length == 1 ? "item" : "items"} (My share)',
          date: receipt.date,
          amount: myTotal,
          currency: cur,
          category: cat,
          account: account,
          receipt: receipt,
        ),
      );
    }

    // 2. Transactions in the selected month
    var pendingCount = 0;
    for (final tx in transactions) {
      if (tx.isPending) pendingCount++;
      if (!tx.isConfirmed) continue;
      if (!_isSameMonth(tx.date, month)) continue;

      final cur = tx.currency.trim().isEmpty ? defaultCurrency : tx.currency;
      final cat = tx.categoryId != null
          ? (categoriesMap[tx.categoryId!] ?? fallbackOther)
          : fallbackOther;
      final account = tx.accountId != null ? accountsMap[tx.accountId!] : null;
      final toAccount = tx.toAccountId != null
          ? accountsMap[tx.toAccountId!]
          : null;

      switch (tx.type) {
        case TransactionType.income:
          final isSettlementLinked =
              tx.linkedSettlementId != null &&
              tx.linkedSettlementId!.isNotEmpty;
          if (!isSettlementLinked) {
            incomeMap[cur] = (incomeMap[cur] ?? 0.0) + tx.amount;
            feedItems.add(
              FinanceFeedItem(
                id: 'tx_${tx.txId}',
                kind: FinanceFeedKind.income,
                title: tx.title,
                subtitle: account != null ? 'To ${account.name}' : cat.name,
                date: tx.date,
                amount: tx.amount,
                currency: cur,
                category: cat,
                account: account,
                transaction: tx,
              ),
            );
          }
          break;
        case TransactionType.expense:
          final isReceiptLinked =
              tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty;
          final isSettlementLinked =
              tx.linkedSettlementId != null &&
              tx.linkedSettlementId!.isNotEmpty;
          if (!isReceiptLinked && !isSettlementLinked) {
            spendingMap[cur] = (spendingMap[cur] ?? 0.0) + tx.amount;

            final catId = tx.categoryId ?? FinanceCategory.otherId;
            final catBucket = catTotalsMap.putIfAbsent(
              catId,
              () => <String, double>{},
            );
            catBucket[cur] = (catBucket[cur] ?? 0.0) + tx.amount;
            catCountMap[catId] = (catCountMap[catId] ?? 0) + 1;

            final storeKey =
                (tx.merchant != null && tx.merchant!.trim().isNotEmpty)
                ? tx.merchant!.trim()
                : tx.title.trim();
            if (storeKey.isNotEmpty) {
              final storeBucket = storeTotalsMap.putIfAbsent(
                storeKey,
                () => <String, double>{},
              );
              storeBucket[cur] = (storeBucket[cur] ?? 0.0) + tx.amount;
              storeCountMap[storeKey] = (storeCountMap[storeKey] ?? 0) + 1;
            }

            feedItems.add(
              FinanceFeedItem(
                id: 'tx_${tx.txId}',
                kind: FinanceFeedKind.expense,
                title: tx.title,
                subtitle: account != null
                    ? '${cat.name} · ${account.name}'
                    : cat.name,
                date: tx.date,
                amount: tx.amount,
                currency: cur,
                category: cat,
                account: account,
                transaction: tx,
              ),
            );
          }
          break;
        case TransactionType.transfer:
          if (tx.countsAsInstallmentSpending) {
            spendingMap[cur] = (spendingMap[cur] ?? 0.0) + tx.amount;
            final catId = tx.categoryId ?? FinanceCategory.otherId;
            final catBucket = catTotalsMap.putIfAbsent(
              catId,
              () => <String, double>{},
            );
            catBucket[cur] = (catBucket[cur] ?? 0.0) + tx.amount;
            catCountMap[catId] = (catCountMap[catId] ?? 0) + 1;
          }
          final fromName = account?.name ?? 'External';
          final toName = toAccount?.name ?? 'Card';
          feedItems.add(
            FinanceFeedItem(
              id: 'tx_${tx.txId}',
              kind: FinanceFeedKind.transfer,
              title: tx.title.trim().isNotEmpty ? tx.title : 'Transfer',
              subtitle: tx.countsAsInstallmentSpending
                  ? 'Installment · $fromName → $toName'
                  : '$fromName → $toName',
              date: tx.date,
              amount: tx.amount,
              currency: cur,
              category: tx.countsAsInstallmentSpending ? cat : null,
              account: account,
              toAccount: toAccount,
              transaction: tx,
            ),
          );
          break;
        case TransactionType.adjustment:
          feedItems.add(
            FinanceFeedItem(
              id: 'tx_${tx.txId}',
              kind: FinanceFeedKind.adjustment,
              title: tx.title.trim().isNotEmpty
                  ? tx.title
                  : 'Balance Adjustment',
              subtitle: account != null
                  ? 'Ledger · ${account.name}'
                  : 'Ledger Adjustment',
              date: tx.date,
              amount: tx.amount,
              currency: cur,
              account: account,
              transaction: tx,
            ),
          );
          break;
        case TransactionType.collection:
          // Split-bill collections are reimbursements, not personal income or
          // spending. Show them in the activity feed as a Collection movement
          // without inflating monthly income totals.
          feedItems.add(
            FinanceFeedItem(
              id: 'tx_${tx.txId}',
              kind: FinanceFeedKind.collection,
              title: tx.title.trim().isNotEmpty ? tx.title : 'Split Collection',
              subtitle: account != null
                  ? 'Collection · ${account.name}'
                  : 'Collection',
              date: tx.date,
              amount: tx.amount,
              currency: cur,
              category: cat,
              account: account,
              transaction: tx,
            ),
          );
          break;
      }
    }

    // 3. Net cashflow (income - spending) per currency
    final allCurrencies = <String>{...incomeMap.keys, ...spendingMap.keys};
    final netMap = <String, double>{
      for (final c in allCurrencies)
        c: (incomeMap[c] ?? 0.0) - (spendingMap[c] ?? 0.0),
    };

    final incomeTotals = CurrencyTotals.fromMap(incomeMap);
    final spendingTotals = CurrencyTotals.fromMap(spendingMap);
    final netTotals = CurrencyTotals.fromMap(netMap);

    // 4. Category breakdown sorted highest spend first
    final primarySpendCurrency =
        spendingTotals.byCurrency.containsKey(defaultCurrency)
        ? defaultCurrency
        : (spendingTotals.byCurrency.keys.isNotEmpty
              ? spendingTotals.byCurrency.keys.first
              : defaultCurrency);
    final primaryTotalSpend = spendingTotals.amountFor(primarySpendCurrency);

    // 4b. Bills & Debt Paid vs. Daily Spending split in primarySpendCurrency
    var billsTotal = 0.0;
    var dailyDiscretionaryTotal = 0.0;
    final billGroupAmount = <String, double>{};
    final billGroupCount = <String, int>{};
    final billGroupIsInstallment = <String, bool>{};

    for (final entry in myItemsByReceipt.entries) {
      final receipt = receiptsInMonth[entry.key]!;
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      if (cur != primarySpendCurrency) continue;
      final myTotal = entry.value.fold<double>(
        0.0,
        (s, i) => s + i.sharePerPerson,
      );
      if (myTotal.abs() < 0.005) continue;
      if (receipt.categoryId == FinanceCategory.billsUtilitiesId) {
        billsTotal += myTotal;
        final label = _normalizeBillGroupTitle(
          receipt.store.trim().isEmpty ? 'Bill Receipt' : receipt.store,
        );
        billGroupAmount[label] = (billGroupAmount[label] ?? 0.0) + myTotal;
        billGroupCount[label] = (billGroupCount[label] ?? 0) + 1;
      } else {
        dailyDiscretionaryTotal += myTotal;
      }
    }

    for (final tx in transactions) {
      if (!_txCountsAsSpending(tx)) continue;
      if (!_isSameMonth(tx.date, month)) continue;
      final cur = tx.currency.trim().isEmpty ? defaultCurrency : tx.currency;
      if (cur != primarySpendCurrency) continue;

      if (_txCountsAsBillOrDebt(tx)) {
        billsTotal += tx.amount;
        final label = _normalizeBillGroupTitle(tx.title);
        billGroupAmount[label] = (billGroupAmount[label] ?? 0.0) + tx.amount;
        billGroupCount[label] = (billGroupCount[label] ?? 0) + 1;
        if (tx.countsAsInstallmentSpending) {
          billGroupIsInstallment[label] = true;
        }
      } else {
        dailyDiscretionaryTotal += tx.amount;
      }
    }

    final billItems = <BillSpendItem>[
      for (final entry in billGroupAmount.entries)
        if (entry.value > 0.005)
          BillSpendItem(
            title: entry.key,
            amount: double.parse(entry.value.toStringAsFixed(2)),
            count: billGroupCount[entry.key] ?? 1,
            shareOfBills: billsTotal > 0.005
                ? (entry.value / billsTotal).clamp(0.0, 1.0)
                : 0.0,
            isInstallment: billGroupIsInstallment[entry.key] ?? false,
          ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    final billsVsDaily = BillsVsDailySummary(
      billsTotal: double.parse(billsTotal.toStringAsFixed(2)),
      dailyTotal: double.parse(dailyDiscretionaryTotal.toStringAsFixed(2)),
      items: billItems,
    );

    final categoryBreakdown = <CategorySpend>[];
    for (final entry in catTotalsMap.entries) {
      final totals = CurrencyTotals.fromMap(entry.value);
      if (totals.isEmpty) continue;
      final cat = categoriesMap[entry.key] ?? fallbackOther;
      final fraction = primaryTotalSpend > 0.005
          ? (totals.amountFor(primarySpendCurrency) / primaryTotalSpend).clamp(
              0.0,
              1.0,
            )
          : 0.0;
      categoryBreakdown.add(
        CategorySpend(
          category: cat,
          totals: totals,
          entryCount: catCountMap[entry.key] ?? 1,
          shareFraction: fraction,
        ),
      );
    }
    categoryBreakdown.sort(
      (a, b) => a.totals.compareDescending(b.totals, primarySpendCurrency),
    );

    // 5. Top stores sorted highest spend first
    final topStores = <StoreSpend>[];
    for (final entry in storeTotalsMap.entries) {
      final totals = CurrencyTotals.fromMap(entry.value);
      if (totals.isEmpty) continue;
      topStores.add(
        StoreSpend(
          storeName: entry.key,
          totals: totals,
          entryCount: storeCountMap[entry.key] ?? 1,
        ),
      );
    }
    topStores.sort(
      (a, b) => a.totals.compareDescending(b.totals, primarySpendCurrency),
    );

    // 6. Sort feed newest first
    feedItems.sort((a, b) => b.date.compareTo(a.date));

    // 7. Daily spending & 6-month cashflow series
    final now = DateTime.now();
    final todaySpending = computeSpendingForDay(
      day: now,
      defaultCurrency: defaultCurrency,
      receipts: receipts,
      items: items,
      transactions: transactions,
    );
    final isCurrentMonth = _isSameMonth(now, month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final elapsedDays = isCurrentMonth ? now.day : daysInMonth;
    final dailyAverage = elapsedDays > 0
        ? dailyDiscretionaryTotal / elapsedDays
        : 0.0;
    final seriesEndDate = isCurrentMonth
        ? now
        : DateTime(month.year, month.month, daysInMonth);
    final last7Days = computeDailySpendingSeries(
      endDate: seriesEndDate,
      days: 7,
      primaryCurrency: primarySpendCurrency,
      defaultCurrency: defaultCurrency,
      receipts: receipts,
      items: items,
      transactions: transactions,
      now: now,
    );
    final sixMonthTrend = computeSixMonthTrend(
      endMonth: month,
      primaryCurrency: primarySpendCurrency,
      defaultCurrency: defaultCurrency,
      receipts: receipts,
      items: items,
      transactions: transactions,
    );

    return FinanceSummary(
      month: DateTime(month.year, month.month),
      primaryCurrency: primarySpendCurrency,
      todaySpending: todaySpending,
      dailyAverage: dailyAverage,
      incomeTotals: incomeTotals,
      spendingTotals: spendingTotals,
      netTotals: netTotals,
      last7Days: last7Days,
      sixMonthTrend: sixMonthTrend,
      billsVsDaily: billsVsDaily,
      categoryBreakdown: categoryBreakdown,
      topStores: topStores.take(5).toList(),
      feedItems: feedItems,
      pendingCount: pendingCount,
    );
  }

  static bool _isSameMonth(DateTime date, DateTime month) =>
      date.year == month.year && date.month == month.month;

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<FinanceTransaction> addTransaction({
    required TransactionType type,
    required double amount,
    required String currency,
    required String title,
    String? categoryId,
    String? accountId,
    String? toAccountId,
    String? merchant,
    String? notes,
    DateTime? date,
    String? linkedReceiptId,
    bool excludeFromDailySpend = false,
  }) async {
    final cleanTitle = title.trim().isEmpty ? type.label : title.trim();
    final tx = FinanceTransaction(
      txId: const Uuid().v4(),
      type: type,
      amount: type == TransactionType.adjustment ? amount : amount.abs(),
      currency: currency.trim().isEmpty ? '₱' : currency.trim(),
      categoryId:
          (type == TransactionType.transfer ||
              type == TransactionType.adjustment)
          ? null
          : categoryId,
      accountId: accountId,
      toAccountId: type == TransactionType.transfer ? toAccountId : null,
      title: cleanTitle,
      merchant: merchant?.trim().isNotEmpty == true ? merchant!.trim() : null,
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
      date: date ?? DateTime.now(),
      linkedReceiptId: linkedReceiptId,
      excludeFromDailySpend: type == TransactionType.expense
          ? excludeFromDailySpend
          : false,
    );
    await ref.read(dbProvider).saveTransaction(tx);
    ref.read(dataRevisionProvider.notifier).bump();
    return tx;
  }

  Future<void> updateTransaction(FinanceTransaction tx) async {
    await ref.read(dbProvider).saveTransaction(tx);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> deleteTransaction(String txId) async {
    await ref.read(dbProvider).deleteTransaction(txId);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }
}

final financeControllerProvider =
    AsyncNotifierProvider<FinanceController, FinanceSummary>(
      FinanceController.new,
    );
