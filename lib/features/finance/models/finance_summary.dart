import '../../../core/utils/currency_totals.dart';
import '../../accounts/models/account_model.dart';
import '../../categories/models/category_model.dart';
import '../../receipts/models/receipt_model.dart';
import 'transaction_model.dart';

class CategorySpend {
  final FinanceCategory category;
  final CurrencyTotals totals;
  final int entryCount;

  /// Share of total monthly spending in the primary currency (0.0 to 1.0).
  final double shareFraction;

  const CategorySpend({
    required this.category,
    required this.totals,
    required this.entryCount,
    required this.shareFraction,
  });
}

class StoreSpend {
  final String storeName;
  final CurrencyTotals totals;
  final int entryCount;

  const StoreSpend({
    required this.storeName,
    required this.totals,
    required this.entryCount,
  });
}

enum FinanceFeedKind {
  expense,
  income,
  transfer,
  receipt,
}

/// Unified activity row shown in the Finance tab's monthly feed.
class FinanceFeedItem {
  final String id;
  final FinanceFeedKind kind;
  final String title;
  final String subtitle;
  final DateTime date;
  final double amount;
  final String currency;
  final FinanceCategory? category;
  final Account? account;
  final Account? toAccount;
  final FinanceTransaction? transaction;
  final Receipt? receipt;

  const FinanceFeedItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.date,
    required this.amount,
    required this.currency,
    this.category,
    this.account,
    this.toAccount,
    this.transaction,
    this.receipt,
  });
}

/// Monthly personal finance overview for [FinanceView].
class FinanceSummary {
  final DateTime month;
  final CurrencyTotals incomeTotals;
  final CurrencyTotals spendingTotals;
  final CurrencyTotals netTotals;
  final List<CategorySpend> categoryBreakdown;
  final List<StoreSpend> topStores;
  final List<FinanceFeedItem> feedItems;
  final int pendingCount;

  const FinanceSummary({
    required this.month,
    required this.incomeTotals,
    required this.spendingTotals,
    required this.netTotals,
    required this.categoryBreakdown,
    required this.topStores,
    required this.feedItems,
    required this.pendingCount,
  });
}
