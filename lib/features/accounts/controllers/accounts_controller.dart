import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../finance/models/transaction_model.dart';
import '../../people/models/settlement_model.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../models/account_model.dart';

class AccountsController extends AsyncNotifier<List<AccountBalance>> {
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
    ]);

    final accounts = results[0] as List<Account>;
    final receipts = results[1] as List<Receipt>;
    final items = results[2] as List<Item>;
    final settlements = results[3] as List<Settlement>;
    final transactions = results[4] as List<FinanceTransaction>;

    return computeBalances(
      accounts: accounts,
      receipts: receipts,
      items: items,
      settlements: settlements,
      transactions: transactions,
    );
  }

  /// Pure computation of live balance per account:
  /// `openingBalance`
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
  }) {
    final receiptTotals = <String, double>{};
    for (final item in items) {
      receiptTotals[item.receiptId] =
          (receiptTotals[item.receiptId] ?? 0.0) +
              (item.itemPrice * item.itemQty);
    }

    final deltaByAccount = <String, double>{};
    for (final receipt in receipts) {
      final accId = receipt.accountId;
      if (accId == null || accId.isEmpty) continue;
      final total = receiptTotals[receipt.receiptId] ?? 0.0;
      deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) - total;
    }

    for (final settlement in settlements) {
      final accId = settlement.accountId;
      if (accId == null || accId.isEmpty) continue;
      deltaByAccount[accId] = (deltaByAccount[accId] ?? 0.0) + settlement.amount;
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
            deltaByAccount[destId] = (deltaByAccount[destId] ?? 0.0) + tx.amount;
          }
          break;
      }
    }

    return [
      for (final account in accounts)
        AccountBalance(
          account: account,
          currentBalance:
              account.openingBalance + (deltaByAccount[account.accountId] ?? 0.0),
        ),
    ];
  }

  Future<Account> addAccount({
    required String name,
    required AccountType type,
    required String currency,
    double openingBalance = 0.0,
    String? lastFourDigits,
    List<String> matchKeywords = const [],
    int colorValue = 0xFF00796B,
  }) async {
    final cleanDigits = lastFourDigits?.trim();
    final cleanKeywords = matchKeywords
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList();

    final account = Account(
      accountId: const Uuid().v4(),
      name: name.trim(),
      type: type,
      currency: currency.trim().isEmpty ? '₱' : currency.trim(),
      openingBalance: openingBalance,
      lastFourDigits:
          (cleanDigits != null && cleanDigits.isNotEmpty) ? cleanDigits : null,
      matchKeywords: cleanKeywords,
      colorValue: colorValue,
    );
    await ref.read(dbProvider).saveAccount(account);
    ref.read(dataRevisionProvider.notifier).bump();
    return account;
  }

  Future<void> updateAccount(Account account) async {
    await ref.read(dbProvider).saveAccount(account);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> archiveAccount(Account account) async {
    await ref.read(dbProvider).archiveAccount(account);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }
}

final accountsControllerProvider =
    AsyncNotifierProvider<AccountsController, List<AccountBalance>>(
  AccountsController.new,
);

/// Map of all accounts (including archived) by `accountId` for fast lookup.
final accountsMapProvider =
    FutureProvider<Map<String, Account>>((ref) async {
  ref.watch(dataRevisionProvider);
  final all = await ref.watch(dbProvider).getAllAccounts();
  return {for (final a in all) a.accountId: a};
});
