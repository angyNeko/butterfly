import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/utils/money_format.dart';
import '../../finance/models/transaction_model.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../people/models/settlement_model.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../models/account_model.dart';

/// A single accounting line item in an account's ledger.
class AccountLedgerEntry {
  final String id;
  final String title;
  final String subtitle;
  final DateTime date;

  /// Signed impact on this account's balance (`+` increases cash / pays down CC;
  /// `-` deducts cash / increases CC owed).
  final double delta;
  final String currency;
  final bool isOpeningBalance;
  final bool isAdjustment;
  final FinanceTransaction? transaction;
  final Receipt? receipt;

  const AccountLedgerEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.date,
    required this.delta,
    required this.currency,
    this.isOpeningBalance = false,
    this.isAdjustment = false,
    this.transaction,
    this.receipt,
  });
}

class AccountsController extends AsyncNotifier<List<AccountBalance>> {
  static const String openingBalanceTitle = 'Opening Balance';
  static const String balanceAdjustmentTitle = 'Balance Adjustment';

  @override
  Future<List<AccountBalance>> build() async {
    ref.watch(dataRevisionProvider);
    final db = ref.watch(dbProvider);

    final results = await Future.wait([
      db.getActiveAccounts(),
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllSettlements(),
      db.getAllTransactions(),
      db.getAllInstallmentPlans(),
    ]);

    final accounts = List<Account>.from(results[0] as List<Account>);
    final receipts = results[1] as List<Receipt>;
    final items = results[2] as List<Item>;
    final settlements = results[3] as List<Settlement>;
    final transactions = List<FinanceTransaction>.from(
      results[4] as List<FinanceTransaction>,
    );
    final installmentPlans = results[5] as List<InstallmentPlan>;

    // Migrate any legacy non-zero static `openingBalance` fields into real
    // accounting "Opening Balance" ledger line items (idempotent).
    var migratedAny = false;
    for (final acc in accounts) {
      if (acc.openingBalance.abs() >= 0.005) {
        final legacyAmount = acc.openingBalance;
        final openingTx = FinanceTransaction(
          txId: 'opening_${acc.accountId}',
          type: TransactionType.adjustment,
          amount: legacyAmount,
          currency: acc.currency,
          accountId: acc.accountId,
          title: openingBalanceTitle,
          notes: 'Opening Balance Equity',
          date: DateTime.now(),
        );
        acc.openingBalance = 0.0;
        await db.saveTransaction(openingTx);
        await db.saveAccount(acc);
        transactions.add(openingTx);
        migratedAny = true;
      }
    }
    if (migratedAny) {
      // Keep downstream views (Finance feed, widgets) in sync on next microtask
      // without causing synchronous build recursion.
      Future.microtask(() {
        if (ref.mounted) ref.read(dataRevisionProvider.notifier).bump();
      });
    }

    return computeBalances(
      accounts: accounts,
      receipts: receipts,
      items: items,
      settlements: settlements,
      transactions: transactions,
      installmentPlans: installmentPlans,
    );
  }

  /// Pure computation of live balance per account:
  /// `openingBalance` (0 for accounts with Opening Balance ledger items)
  /// `+ confirmed adjustment line items (Opening Balance & Balance Adjustments)`
  /// `+ confirmed income transactions into account`
  /// `- confirmed expense transactions (without linkedReceiptId) from account`
  /// `- outgoing transfers + incoming transfers`
  /// `- full total of receipts paid from account`
  /// `+ settlements received into account`
  static List<AccountBalance> computeBalances({
    required List<Account> accounts,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<Settlement> settlements,
    List<FinanceTransaction> transactions = const [],
    List<InstallmentPlan> installmentPlans = const [],
  }) {
    final receiptTotals = <String, double>{};
    for (final item in items) {
      receiptTotals[item.receiptId] =
          (receiptTotals[item.receiptId] ?? 0.0) +
          (item.itemPrice * item.itemQty);
    }

    final deltaByAccount = <String, double>{};
    for (final receipt in receipts) {
      // Only receipts fronted by the user reduce the user's wallet balance.
      if (!receipt.isPaidBySelf) continue;
      final accId = receipt.accountId;
      if (accId == null || accId.isEmpty) continue;
      final total = receiptTotals[receipt.receiptId] ?? 0.0;
      deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) - total;
    }

    for (final settlement in settlements) {
      final accId = settlement.accountId;
      if (accId == null || accId.isEmpty) continue;
      deltaByAccount[accId] =
          (deltaByAccount[accId] ?? 0.0) + settlement.amount;
    }

    for (final tx in transactions) {
      if (!tx.isConfirmed) continue;
      final accId = tx.accountId;
      switch (tx.type) {
        case TransactionType.income:
          if (accId != null && accId.isNotEmpty) {
            deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) + tx.amount;
          }
          break;
        case TransactionType.expense:
          // Skip receipt-linked expenses so they are not double-counted with
          // the receipt total already deducted above.
          if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
            continue;
          }
          if (accId != null && accId.isNotEmpty) {
            deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) - tx.amount;
          }
          break;
        case TransactionType.transfer:
          if (accId != null && accId.isNotEmpty) {
            deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) - tx.amount;
          }
          final destId = tx.toAccountId;
          if (destId != null && destId.isNotEmpty) {
            deltaByAccount[destId] =
                (deltaByAccount[destId] ?? 0.0) + tx.amount;
          }
          break;
        case TransactionType.adjustment:
          if (accId != null && accId.isNotEmpty) {
            deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) + tx.amount;
          }
          break;
      }
    }

    final excludedInterestByAccount = <String, double>{};
    for (final plan in installmentPlans) {
      if (plan.isCompleted || !plan.hasExcludedInterest) continue;
      excludedInterestByAccount[plan.accountId] =
          (excludedInterestByAccount[plan.accountId] ?? 0.0) +
          plan.unpaidInterestExcludedFromLimit;
    }

    return [
      for (final account in accounts)
        AccountBalance(
          account: account,
          currentBalance:
              account.openingBalance +
              (deltaByAccount[account.accountId] ?? 0.0),
          interestExcludedFromLimit:
              excludedInterestByAccount[account.accountId] ?? 0.0,
        ),
    ];
  }

  /// Creates a new account. When [openingBalance] is non-zero, it is recorded
  /// as an explicit accounting `"Opening Balance"` ledger line item instead of
  /// a hidden static number.
  Future<Account> addAccount({
    required String name,
    required AccountType type,
    required String currency,
    double openingBalance = 0.0,
    double? creditLimit,
    String? lastFourDigits,
    List<String> matchKeywords = const [],
    int colorValue = 0xFF00796B,
    String? sourceName,
    bool showOnHome = true,
  }) async {
    final cleanDigits = lastFourDigits?.trim();
    final cleanSource = sourceName?.trim();
    final cleanKeywords = matchKeywords
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList();
    final resolvedCurrency = currency.trim().isEmpty ? '₱' : currency.trim();
    final accountId = const Uuid().v4();

    final db = ref.read(dbProvider);
    final existingActive = await db.getActiveAccounts();
    final hasCustomOrder = existingActive.any((a) => a.sortOrder != null);
    int? nextOrder;
    if (hasCustomOrder) {
      var maxOrder = -1;
      for (final a in existingActive) {
        if (a.sortOrder != null && a.sortOrder! > maxOrder) {
          maxOrder = a.sortOrder!;
        }
      }
      nextOrder = maxOrder + 1;
    }

    final account = Account(
      accountId: accountId,
      name: name.trim(),
      type: type,
      currency: resolvedCurrency,
      openingBalance: 0.0,
      creditLimit:
          type == AccountType.creditCard &&
              creditLimit != null &&
              creditLimit > 0
          ? creditLimit
          : null,
      lastFourDigits: (cleanDigits != null && cleanDigits.isNotEmpty)
          ? cleanDigits
          : null,
      matchKeywords: cleanKeywords,
      colorValue: colorValue,
      sourceName: (cleanSource != null && cleanSource.isNotEmpty)
          ? cleanSource
          : null,
      showOnHome: showOnHome,
      sortOrder: nextOrder,
    );
    await db.saveAccount(account);

    if (openingBalance.abs() >= 0.005) {
      final openingTx = FinanceTransaction(
        txId: const Uuid().v4(),
        type: TransactionType.adjustment,
        amount: openingBalance,
        currency: resolvedCurrency,
        accountId: accountId,
        title: openingBalanceTitle,
        notes: type == AccountType.creditCard
            ? 'Starting credit card balance owed'
            : 'Opening Balance Equity',
        date: DateTime.now(),
      );
      await db.saveTransaction(openingTx);
    }

    ref.read(dataRevisionProvider.notifier).bump();
    return account;
  }

  /// Accounting-style reconciliation: compares [actualTargetBalance] against
  /// [current.currentBalance] and posts a `"Balance Adjustment"` line item for
  /// the exact discrepancy (`actualTargetBalance - current.currentBalance`).
  ///
  /// For Credit Cards, pass a negative [actualTargetBalance] for amount owed
  /// (e.g. `-2500.0` when `₱2,500` is owed). Returns `null` if already balanced.
  Future<FinanceTransaction?> reconcileAccountBalance({
    required AccountBalance current,
    required double actualTargetBalance,
    String? notes,
  }) async {
    final delta = actualTargetBalance - current.currentBalance;
    if (delta.abs() < 0.005) return null;

    final acc = current.account;
    final cleanNotes = notes?.trim();
    final defaultNote = acc.isCreditCard
        ? 'Reconciled owed from ${formatMoney(current.amountOwed, acc.currency)} to ${formatMoney(actualTargetBalance < 0 ? -actualTargetBalance : 0, acc.currency)}'
        : 'Reconciled from ${formatMoney(current.currentBalance, acc.currency)} to ${formatMoney(actualTargetBalance, acc.currency)}';

    final tx = FinanceTransaction(
      txId: const Uuid().v4(),
      type: TransactionType.adjustment,
      amount: delta,
      currency: acc.currency,
      accountId: acc.accountId,
      title: balanceAdjustmentTitle,
      notes: (cleanNotes != null && cleanNotes.isNotEmpty)
          ? cleanNotes
          : defaultNote,
      date: DateTime.now(),
    );
    await ref.read(dbProvider).saveTransaction(tx);
    ref.read(dataRevisionProvider.notifier).bump();
    return tx;
  }

  Future<void> updateAccount(Account account) async {
    await ref.read(dbProvider).saveAccount(account);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> reorderAccounts(List<Account> orderedAccounts) async {
    for (var i = 0; i < orderedAccounts.length; i++) {
      orderedAccounts[i].sortOrder = i;
    }
    await ref.read(dbProvider).saveAccountsBatch(orderedAccounts);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  /// Reorders accounts belonging to a single source in-place without disturbing
  /// the relative positions of accounts from other sources.
  Future<void> reorderWithinSource({
    required List<Account> allActiveAccounts,
    required List<Account> reorderedSubset,
  }) async {
    final subsetIds = reorderedSubset.map((a) => a.accountId).toSet();
    final merged = List<Account>.from(allActiveAccounts);
    var subsetCursor = 0;
    for (var i = 0; i < merged.length; i++) {
      if (subsetIds.contains(merged[i].accountId) &&
          subsetCursor < reorderedSubset.length) {
        merged[i] = reorderedSubset[subsetCursor++];
      }
    }
    await reorderAccounts(merged);
  }

  /// Reorders whole source groups by flattening each source's accounts in order.
  Future<void> reorderSourceGroups(List<List<Account>> orderedGroups) async {
    final flattened = <Account>[for (final group in orderedGroups) ...group];
    await reorderAccounts(flattened);
  }

  Future<void> setShowOnHome(Account account, bool showOnHome) async {
    account.showOnHome = showOnHome;
    await ref.read(dbProvider).saveAccount(account);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> setSourceShowOnHome(
    List<Account> sourceAccounts,
    bool showOnHome,
  ) async {
    for (final a in sourceAccounts) {
      a.showOnHome = showOnHome;
    }
    await ref.read(dbProvider).saveAccountsBatch(sourceAccounts);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> setAllShowOnHome(bool showOnHome) async {
    final db = ref.read(dbProvider);
    final active = await db.getActiveAccounts();
    for (final a in active) {
      a.showOnHome = showOnHome;
    }
    await db.saveAccountsBatch(active);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> archiveAccount(Account account) async {
    await ref.read(dbProvider).archiveAccount(account);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> unarchiveAccount(Account account) async {
    await ref.read(dbProvider).unarchiveAccount(account);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }

  /// Builds the full chronological ledger of line items touching [accountId].
  static List<AccountLedgerEntry> buildLedgerForAccount({
    required Account account,
    required List<Account> allAccounts,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<Settlement> settlements,
    required List<FinanceTransaction> transactions,
  }) {
    final accountsMap = {for (final a in allAccounts) a.accountId: a};
    final receiptTotals = <String, double>{};
    for (final item in items) {
      receiptTotals[item.receiptId] =
          (receiptTotals[item.receiptId] ?? 0.0) +
          (item.itemPrice * item.itemQty);
    }

    final entries = <AccountLedgerEntry>[];

    for (final tx in transactions) {
      if (!tx.isConfirmed) continue;
      final cur = tx.currency.trim().isEmpty ? account.currency : tx.currency;
      switch (tx.type) {
        case TransactionType.adjustment:
          if (tx.accountId != account.accountId) continue;
          final isOpening = tx.title.toLowerCase().contains('opening');
          entries.add(
            AccountLedgerEntry(
              id: 'tx_${tx.txId}',
              title: tx.title,
              subtitle:
                  tx.notes ??
                  (isOpening ? 'Opening Balance Equity' : 'Reconciliation'),
              date: tx.date,
              delta: tx.amount,
              currency: cur,
              isOpeningBalance: isOpening,
              isAdjustment: true,
              transaction: tx,
            ),
          );
          break;
        case TransactionType.income:
          if (tx.accountId != account.accountId) continue;
          entries.add(
            AccountLedgerEntry(
              id: 'tx_${tx.txId}',
              title: tx.title,
              subtitle: 'Income',
              date: tx.date,
              delta: tx.amount,
              currency: cur,
              transaction: tx,
            ),
          );
          break;
        case TransactionType.expense:
          if (tx.accountId != account.accountId) continue;
          if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
            continue;
          }
          entries.add(
            AccountLedgerEntry(
              id: 'tx_${tx.txId}',
              title: tx.title,
              subtitle: 'Expense',
              date: tx.date,
              delta: -tx.amount,
              currency: cur,
              transaction: tx,
            ),
          );
          break;
        case TransactionType.transfer:
          if (tx.accountId == account.accountId) {
            final toName = accountsMap[tx.toAccountId ?? '']?.name ?? 'Account';
            entries.add(
              AccountLedgerEntry(
                id: 'tx_out_${tx.txId}',
                title: tx.title.trim().isNotEmpty ? tx.title : 'Transfer Out',
                subtitle: 'Transfer to $toName',
                date: tx.date,
                delta: -tx.amount,
                currency: cur,
                transaction: tx,
              ),
            );
          } else if (tx.toAccountId == account.accountId) {
            final fromName = accountsMap[tx.accountId ?? '']?.name ?? 'Account';
            entries.add(
              AccountLedgerEntry(
                id: 'tx_in_${tx.txId}',
                title: tx.title.trim().isNotEmpty ? tx.title : 'Transfer In',
                subtitle: account.isCreditCard
                    ? 'Card payment from $fromName'
                    : 'Transfer from $fromName',
                date: tx.date,
                delta: tx.amount,
                currency: cur,
                transaction: tx,
              ),
            );
          }
          break;
      }
    }

    for (final receipt in receipts) {
      if (!receipt.isPaidBySelf || receipt.accountId != account.accountId) {
        continue;
      }
      final total = receiptTotals[receipt.receiptId] ?? 0.0;
      if (total.abs() < 0.005) continue;
      entries.add(
        AccountLedgerEntry(
          id: 'receipt_${receipt.receiptId}',
          title: receipt.store,
          subtitle: 'Receipt paid',
          date: receipt.date,
          delta: -total,
          currency: receipt.currency ?? account.currency,
          receipt: receipt,
        ),
      );
    }

    for (final settlement in settlements) {
      if (settlement.accountId != account.accountId) continue;
      entries.add(
        AccountLedgerEntry(
          id: 'settlement_${settlement.settlementId}',
          title: 'Split Payback',
          subtitle: 'Settlement received',
          date: settlement.date,
          delta: settlement.amount,
          currency: settlement.currency ?? account.currency,
        ),
      );
    }

    entries.sort((a, b) => b.date.compareTo(a.date));
    return entries;
  }
}

final accountsControllerProvider =
    AsyncNotifierProvider<AccountsController, List<AccountBalance>>(
      AccountsController.new,
    );

/// Map of all accounts (including archived) by `accountId` for fast lookup.
final accountsMapProvider = FutureProvider<Map<String, Account>>((ref) async {
  ref.watch(dataRevisionProvider);
  final all = await ref.watch(dbProvider).getAllAccounts();
  return {for (final a in all) a.accountId: a};
});

/// Archived accounts (shown in Manage Wallets & Cards for 1-tap restore).
final archivedAccountsProvider = FutureProvider<List<Account>>((ref) async {
  ref.watch(dataRevisionProvider);
  final all = await ref.watch(dbProvider).getAllAccounts();
  return all.where((a) => a.archived).toList();
});

/// Chronological accounting ledger entries for a specific `accountId`.
final accountLedgerProvider =
    FutureProvider.family<List<AccountLedgerEntry>, String>((
      ref,
      accountId,
    ) async {
      ref.watch(dataRevisionProvider);
      final db = ref.watch(dbProvider);
      final results = await Future.wait([
        db.getAllAccounts(),
        db.getAllReceipts(),
        db.getAllItems(),
        db.getAllSettlements(),
        db.getAllTransactions(),
      ]);
      final allAccounts = results[0] as List<Account>;
      final account = allAccounts
          .where((a) => a.accountId == accountId)
          .firstOrNull;
      if (account == null) return const [];
      return AccountsController.buildLedgerForAccount(
        account: account,
        allAccounts: allAccounts,
        receipts: results[1] as List<Receipt>,
        items: results[2] as List<Item>,
        settlements: results[3] as List<Settlement>,
        transactions: results[4] as List<FinanceTransaction>,
      );
    });
