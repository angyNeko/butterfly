import '../../../core/utils/currency_totals.dart';
import '../../people/models/person_model.dart';
import '../../receipts/models/receipt_model.dart';

class DashboardSummary {
  final List<Person> people;
  final Map<String, CurrencyTotals> balancesByPerson;
  final Map<String, int> unpaidItemCountsByPerson;
  final CurrencyTotals grandTotal;
  final CurrencyTotals myShare;
  final CurrencyTotals thisMonthSpending;
  final List<Receipt> recentReceipts;
  final Map<String, double> receiptTotals;
  final Map<String, int> receiptItemCounts;
  final Map<String, int> receiptUntaggedCounts;
  final int untaggedCount;

  const DashboardSummary({
    required this.people,
    required this.balancesByPerson,
    required this.unpaidItemCountsByPerson,
    required this.grandTotal,
    required this.myShare,
    this.thisMonthSpending = const CurrencyTotals.empty(),
    required this.recentReceipts,
    required this.receiptTotals,
    required this.receiptItemCounts,
    required this.receiptUntaggedCounts,
    required this.untaggedCount,
  });

  CurrencyTotals balanceFor(String personId) =>
      balancesByPerson[personId] ?? const CurrencyTotals.empty();

  int unpaidItemCountFor(String personId) =>
      unpaidItemCountsByPerson[personId] ?? 0;

  double totalForReceipt(String receiptId) => receiptTotals[receiptId] ?? 0.0;

  int itemCountForReceipt(String receiptId) =>
      receiptItemCounts[receiptId] ?? 0;

  int untaggedCountForReceipt(String receiptId) =>
      receiptUntaggedCounts[receiptId] ?? 0;
}

class ReceiptScanOutcome {
  final Receipt receipt;
  final String? parseNote;

  const ReceiptScanOutcome({required this.receipt, this.parseNote});
}
