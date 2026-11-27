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
      if (!tx.isConfirmed) continue;
      if (tx.type != TransactionType.expense) continue;
      if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
        continue; // Zero double-counting with receipt items
      }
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
    final fallbackOther = categoriesMap[FinanceCategory.otherId] ??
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

      final catId = item.categoryId ?? receipt.categoryId ?? FinanceCategory.otherId;
      final catBucket = catTotalsMap.putIfAbsent(catId, () => <String, double>{});
      catBucket[cur] = (catBucket[cur] ?? 0.0) + share;
      catCountMap[catId] = (catCountMap[catId] ?? 0) + 1;

      final storeKey = receipt.store.trim().isEmpty ? 'Receipt' : receipt.store.trim();
      final storeBucket = storeTotalsMap.putIfAbsent(storeKey, () => <String, double>{});
      storeBucket[cur] = (storeBucket[cur] ?? 0.0) + share;
    }

    // Add one feed row per receipt that has "Me" items in this month
    for (final entry in myItemsByReceipt.entries) {
      final receipt = receiptsInMonth[entry.key]!;
      final myItems = entry.value;
      final myTotal = myItems.fold<double>(0.0, (s, i) => s + i.sharePerPerson);
      if (myTotal.abs() < 0.005) continue;

      final storeKey = receipt.store.trim().isEmpty ? 'Receipt' : receipt.store.trim();
      storeCountMap[storeKey] = (storeCountMap[storeKey] ?? 0) + 1;

      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final catId = receipt.categoryId ?? FinanceCategory.otherId;
      final cat = categoriesMap[catId] ?? fallbackOther;
      final account =
          receipt.accountId != null ? accountsMap[receipt.accountId!] : null;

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
      final toAccount =
          tx.toAccountId != null ? accountsMap[tx.toAccountId!] : null;

      switch (tx.type) {
        case TransactionType.income:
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
          break;
        case TransactionType.expense:
          final isReceiptLinked =
              tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty;
          if (!isReceiptLinked) {
            spendingMap[cur] = (spendingMap[cur] ?? 0.0) + tx.amount;

            final catId = tx.categoryId ?? FinanceCategory.otherId;
            final catBucket =
                catTotalsMap.putIfAbsent(catId, () => <String, double>{});
            catBucket[cur] = (catBucket[cur] ?? 0.0) + tx.amount;
            catCountMap[catId] = (catCountMap[catId] ?? 0) + 1;

            final storeKey = (tx.merchant != null && tx.merchant!.trim().isNotEmpty)
                ? tx.merchant!.trim()
                : tx.title.trim();
            if (storeKey.isNotEmpty) {
              final storeBucket =
                  storeTotalsMap.putIfAbsent(storeKey, () => <String, double>{});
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
          final fromName = account?.name ?? 'Wallet';
          final toName = toAccount?.name ?? 'Wallet';
          feedItems.add(
            FinanceFeedItem(
              id: 'tx_${tx.txId}',
              kind: FinanceFeedKind.transfer,
              title: tx.title.trim().isNotEmpty ? tx.title : 'Transfer',
              subtitle: '$fromName → $toName',
              date: tx.date,
              amount: tx.amount,
              currency: cur,
              account: account,
              toAccount: toAccount,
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
    final primarySpendCurrency = spendingTotals.byCurrency.containsKey(defaultCurrency)
        ? defaultCurrency
        : (spendingTotals.byCurrency.keys.isNotEmpty
            ? spendingTotals.byCurrency.keys.first
            : defaultCurrency);
    final primaryTotalSpend = spendingTotals.amountFor(primarySpendCurrency);

    final categoryBreakdown = <CategorySpend>[];
    for (final entry in catTotalsMap.entries) {
      final totals = CurrencyTotals.fromMap(entry.value);
      if (totals.isEmpty) continue;
      final cat = categoriesMap[entry.key] ?? fallbackOther;
      final fraction = primaryTotalSpend > 0.005
          ? (totals.amountFor(primarySpendCurrency) / primaryTotalSpend)
              .clamp(0.0, 1.0)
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

    return FinanceSummary(
      month: DateTime(month.year, month.month),
      incomeTotals: incomeTotals,
      spendingTotals: spendingTotals,
      netTotals: netTotals,
      categoryBreakdown: categoryBreakdown,
      topStores: topStores.take(5).toList(),
      feedItems: feedItems,
      pendingCount: pendingCount,
    );
  }

  static bool _isSameMonth(DateTime date, DateTime month) =>
      date.year == month.year && date.month == month.month;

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
  }) async {
    final cleanTitle = title.trim().isEmpty ? type.label : title.trim();
    final tx = FinanceTransaction(
      txId: const Uuid().v4(),
      type: type,
      amount: amount.abs(),
      currency: currency.trim().isEmpty ? '₱' : currency.trim(),
      categoryId: type == TransactionType.transfer ? null : categoryId,
      accountId: accountId,
      toAccountId: type == TransactionType.transfer ? toAccountId : null,
      title: cleanTitle,
      merchant: merchant?.trim().isNotEmpty == true ? merchant!.trim() : null,
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
      date: date ?? DateTime.now(),
      linkedReceiptId: linkedReceiptId,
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
