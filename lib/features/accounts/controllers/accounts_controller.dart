// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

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
  final bool isBeforeOpeningAnchor;
  final FinanceTransaction? transaction;
  final Receipt? receipt;
  final Settlement? settlement;

  const AccountLedgerEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.date,
    required this.delta,
    required this.currency,
    this.isOpeningBalance = false,
    this.isAdjustment = false,
    this.isBeforeOpeningAnchor = false,
    this.transaction,
    this.receipt,
    this.settlement,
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

  /// Returns `true` when [tx] is an explicit `"Opening Balance"` adjustment
  /// line item (not an unanchored legacy `opening_<id>` migration).
  static bool isOpeningBalanceTransaction(FinanceTransaction tx) {
    if (tx.type != TransactionType.adjustment) return false;
    return tx.title.trim().toLowerCase() == openingBalanceTitle.toLowerCase();
  }

  /// Resolves the effective opening-balance timestamp anchor for [account].
  ///
  /// Uses [Account.openingBalanceAt] as the single explicit source of truth so
  /// pre-anchor receipts, settlements, and transactions are excluded from this
  /// account's live balance without affecting Person Balances or Finance history.
  static DateTime? effectiveOpeningAnchor(
    Account account, [
    List<FinanceTransaction> transactions = const [],
  ]) {
    return account.openingBalanceAt;
  }

  /// Returns `true` if [entryDate] occurred strictly before [anchor].
  ///
  /// Date-only records (midnight `00:00:00`, such as OCR receipts and
  /// settlements) and date-only anchors compare by calendar day so same-day
  /// receipts/settlements are never dropped when an account is anchored later
  /// that same day. Timestamped entries against a timestamped anchor compare
  /// exact timestamps.
  static bool isBeforeOpeningAnchor(DateTime entryDate, DateTime anchor) {
    final entryIsDateOnly =
        entryDate.hour == 0 &&
        entryDate.minute == 0 &&
        entryDate.second == 0 &&
        entryDate.millisecond == 0 &&
        entryDate.microsecond == 0;
    final anchorIsDateOnly =
        anchor.hour == 0 &&
        anchor.minute == 0 &&
        anchor.second == 0 &&
        anchor.millisecond == 0 &&
        anchor.microsecond == 0;
    if (entryIsDateOnly || anchorIsDateOnly) {
      final eDay = DateTime(entryDate.year, entryDate.month, entryDate.day);
      final aDay = DateTime(anchor.year, anchor.month, anchor.day);
      return eDay.isBefore(aDay);
    }
    return entryDate.isBefore(anchor);
  }

  /// Pure computation of live balance per account:
  /// `openingBalance` (0 for accounts with Opening Balance ledger items)
  /// `+ confirmed adjustment line items (Opening Balance & Balance Adjustments)`
  /// `+ confirmed income transactions into account`
  /// `- confirmed expense transactions (without linkedReceiptId) from account`
  /// `- outgoing transfers + incoming transfers`
  /// `- full total of receipts paid from account`
  /// `+ settlements received into account`
  ///
  /// Any receipt, settlement, or transaction dated before an account's
  /// [effectiveOpeningAnchor] is excluded from that account's live balance
  /// without altering Person Balances or historical Finance reporting.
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

    final anchorByAccount = <String, DateTime>{};
    for (final acc in accounts) {
      final anchor = effectiveOpeningAnchor(acc, transactions);
      if (anchor != null) {
        anchorByAccount[acc.accountId] = anchor;
      }
    }

    bool excludedForAccount(String accId, DateTime entryDate) {
      final anchor = anchorByAccount[accId];
      if (anchor == null) return false;
      return isBeforeOpeningAnchor(entryDate, anchor);
    }

    final deltaByAccount = <String, double>{};
    for (final receipt in receipts) {
      // Only receipts fronted by the user reduce the user's wallet balance.
      if (!receipt.isPaidBySelf) continue;
      final accId = receipt.accountId;
      if (accId == null || accId.isEmpty) continue;
      if (excludedForAccount(accId, receipt.date)) continue;
      final total = receiptTotals[receipt.receiptId] ?? 0.0;
      deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) - total;
    }

    for (final settlement in settlements) {
      final accId = settlement.accountId;
      if (accId == null || accId.isEmpty) continue;
      if (excludedForAccount(accId, settlement.date)) continue;
      deltaByAccount[accId] =
          (deltaByAccount[accId] ?? 0.0) + settlement.amount;
    }

    for (final tx in transactions) {
      if (!tx.isConfirmed) continue;
      final accId = tx.accountId;
      switch (tx.type) {
        case TransactionType.income:
          // Skip settlement-linked income so split paybacks are not
          // double-counted with the settlement already credited above.
          if (tx.linkedSettlementId != null &&
              tx.linkedSettlementId!.isNotEmpty) {
            continue;
          }
          if (accId != null &&
              accId.isNotEmpty &&
              !excludedForAccount(accId, tx.date)) {
            deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) + tx.amount;
          }
          break;
        case TransactionType.collection:
          // Merged settlement-linked collections are already credited via
          // `settlement.amount` (plus any paired Collection Adjustment to match
          // the notification's truth amount). Standalone collections credit
          // the account directly.
          if (tx.linkedSettlementId != null &&
              tx.linkedSettlementId!.isNotEmpty) {
            continue;
          }
          if (accId != null &&
              accId.isNotEmpty &&
              !excludedForAccount(accId, tx.date)) {
            deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) + tx.amount;
          }
          break;
        case TransactionType.expense:
          // Skip receipt-linked and settlement-linked expenses so they are not
          // double-counted with the receipt total or outgoing settlement above.
          if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
            continue;
          }
          if (tx.linkedSettlementId != null &&
              tx.linkedSettlementId!.isNotEmpty) {
            continue;
          }
          if (accId != null &&
              accId.isNotEmpty &&
              !excludedForAccount(accId, tx.date)) {
            deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) - tx.amount;
          }
          break;
        case TransactionType.transfer:
          if (accId != null &&
              accId.isNotEmpty &&
              !excludedForAccount(accId, tx.date)) {
            deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) - tx.amount;
          }
          final destId = tx.toAccountId;
          if (destId != null &&
              destId.isNotEmpty &&
              !excludedForAccount(destId, tx.date)) {
            deltaByAccount[destId] =
                (deltaByAccount[destId] ?? 0.0) + tx.amount;
          }
          break;
        case TransactionType.adjustment:
          if (accId != null && accId.isNotEmpty) {
            final isOpening = isOpeningBalanceTransaction(tx);
            if (isOpening || !excludedForAccount(accId, tx.date)) {
              deltaByAccount[accId] =
                  (deltaByAccount[accId] ?? 0.0) + tx.amount;
            }
          }
          break;
      }
    }

    final excludedInterestByAccount = <String, double>{};
    for (final plan in installmentPlans) {
      final accId = plan.accountId;
      if (accId == null ||
          accId.isEmpty ||
          plan.isCompleted ||
          !plan.hasExcludedInterest) {
        continue;
      }
      excludedInterestByAccount[accId] =
          (excludedInterestByAccount[accId] ?? 0.0) +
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
  /// as an explicit accounting `"Opening Balance"` ledger line item anchored at
  /// [openingBalanceAt] (defaults to now) instead of a hidden static number.
  Future<Account> addAccount({
    required String name,
    required AccountType type,
    required String currency,
    double openingBalance = 0.0,
    DateTime? openingBalanceAt,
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
    final hasOpeningBalance = openingBalance.abs() >= 0.005;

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
      openingBalanceAt: openingBalanceAt,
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

    if (hasOpeningBalance) {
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
        date: openingBalanceAt ?? DateTime.now(),
      );
      await db.saveTransaction(openingTx);
    }

    ref.read(dataRevisionProvider.notifier).bump();
    return account;
  }

  /// Updates an account's opening balance timestamp anchor (and syncs the
  /// account's `"Opening Balance"` adjustment transaction date if one exists).
  Future<void> setOpeningBalanceAnchor(
    Account account,
    DateTime? anchorDate,
  ) async {
    final db = ref.read(dbProvider);
    account.openingBalanceAt = anchorDate;
    await db.saveAccount(account);
    if (anchorDate != null) {
      final txs = await db.getAllTransactions();
      for (final tx in txs) {
        if (tx.accountId == account.accountId &&
            tx.isConfirmed &&
            isOpeningBalanceTransaction(tx) &&
            !tx.txId.startsWith('opening_')) {
          tx.date = anchorDate;
          await db.saveTransaction(tx);
        }
      }
    }
    ref.read(dataRevisionProvider.notifier).bump();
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
    final openingAnchor = effectiveOpeningAnchor(account, transactions);
    bool isPreAnchor(DateTime d) =>
        openingAnchor != null && isBeforeOpeningAnchor(d, openingAnchor);

    final linkedTxBySettlementId = <String, FinanceTransaction>{};
    for (final tx in transactions) {
      if (!tx.isConfirmed) continue;
      if (tx.type == TransactionType.adjustment) continue;
      if (tx.linkedSettlementId != null && tx.linkedSettlementId!.isNotEmpty) {
        linkedTxBySettlementId[tx.linkedSettlementId!] = tx;
      }
    }

    for (final tx in transactions) {
      if (!tx.isConfirmed) continue;
      final cur = tx.currency.trim().isEmpty ? account.currency : tx.currency;
      switch (tx.type) {
        case TransactionType.adjustment:
          if (tx.accountId != account.accountId) continue;
          final isOpening = tx.title.toLowerCase().contains('opening');
          final isExactOpening = isOpeningBalanceTransaction(tx);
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
              isBeforeOpeningAnchor: !isExactOpening && isPreAnchor(tx.date),
              transaction: tx,
            ),
          );
          break;
        case TransactionType.income:
          if (tx.accountId != account.accountId) continue;
          if (tx.linkedSettlementId != null &&
              tx.linkedSettlementId!.isNotEmpty) {
            continue;
          }
          entries.add(
            AccountLedgerEntry(
              id: 'tx_${tx.txId}',
              title: tx.title,
              subtitle: 'Income',
              date: tx.date,
              delta: tx.amount,
              currency: cur,
              isBeforeOpeningAnchor: isPreAnchor(tx.date),
              transaction: tx,
            ),
          );
          break;
        case TransactionType.collection:
          if (tx.accountId != account.accountId) continue;
          if (tx.linkedSettlementId != null &&
              tx.linkedSettlementId!.isNotEmpty) {
            continue;
          }
          entries.add(
            AccountLedgerEntry(
              id: 'tx_${tx.txId}',
              title: tx.title,
              subtitle: 'Collection',
              date: tx.date,
              delta: tx.amount,
              currency: cur,
              isBeforeOpeningAnchor: isPreAnchor(tx.date),
              transaction: tx,
            ),
          );
          break;
        case TransactionType.expense:
          if (tx.accountId != account.accountId) continue;
          if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
            continue;
          }
          if (tx.linkedSettlementId != null &&
              tx.linkedSettlementId!.isNotEmpty) {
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
              isBeforeOpeningAnchor: isPreAnchor(tx.date),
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
                isBeforeOpeningAnchor: isPreAnchor(tx.date),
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
                isBeforeOpeningAnchor: isPreAnchor(tx.date),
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
          isBeforeOpeningAnchor: isPreAnchor(receipt.date),
          receipt: receipt,
        ),
      );
    }

    for (final settlement in settlements) {
      if (settlement.accountId != account.accountId) continue;
      final linkedTx = linkedTxBySettlementId[settlement.settlementId];
      final mergedTitle =
          (linkedTx != null && linkedTx.title.trim().isNotEmpty)
          ? linkedTx.title.trim()
          : 'Split Payback';
      final mergedSubtitle = linkedTx != null
          ? (settlement.isYouPaidThem
                ? 'Split Payback · Paid'
                : 'Collection · Split Payback')
          : (settlement.isYouPaidThem
                ? 'Settlement paid'
                : 'Settlement received');
      entries.add(
        AccountLedgerEntry(
          id: 'settlement_${settlement.settlementId}',
          title: mergedTitle,
          subtitle: mergedSubtitle,
          date: settlement.date,
          delta: settlement.amount,
          currency: settlement.currency ?? account.currency,
          isBeforeOpeningAnchor: isPreAnchor(settlement.date),
          settlement: settlement,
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

/// Resolved opening-balance timestamp anchor for a specific `accountId`.
final accountOpeningAnchorProvider = FutureProvider.family<DateTime?, String>((
  ref,
  accountId,
) async {
  ref.watch(dataRevisionProvider);
  final db = ref.watch(dbProvider);
  final results = await Future.wait([
    db.getAllAccounts(),
    db.getAllTransactions(),
  ]);
  final accounts = results[0] as List<Account>;
  final txs = results[1] as List<FinanceTransaction>;
  final account = accounts.where((a) => a.accountId == accountId).firstOrNull;
  if (account == null) return null;
  return AccountsController.effectiveOpeningAnchor(account, txs);
});

/// Pending notification transactions linked to (or unassigned matching currency
/// of) [accountId], shown in the digital-account Reconcile dialog before
/// creating a manual Balance Adjustment.
final pendingTransactionsForAccountProvider =
    FutureProvider.family<List<FinanceTransaction>, String>((
      ref,
      accountId,
    ) async {
      ref.watch(dataRevisionProvider);
      final db = ref.watch(dbProvider);
      final pending = await db.getPendingTransactions();
      return pending
          .where(
            (tx) =>
                tx.accountId == accountId ||
                tx.toAccountId == accountId ||
                tx.accountId == null ||
                tx.accountId!.isEmpty,
          )
          .toList();
    });

