import '../../../core/utils/currency_totals.dart';
import '../../finance/models/finance_summary.dart';
import '../../people/models/person_model.dart';
import '../../receipts/models/receipt_model.dart';

class DashboardSummary {
  final List<Person> people;
  final Map<String, CurrencyTotals> balancesByPerson;
  final Map<String, int> unpaidItemCountsByPerson;
  final CurrencyTotals grandTotal;
  final CurrencyTotals youOweTotal;
  final CurrencyTotals myShare;
  final CurrencyTotals todaySpending;
  final CurrencyTotals thisMonthSpending;
  final List<DailySpendPoint> last7Days;
  final double sevenDayAverage;
  final String primaryCurrency;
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
    this.youOweTotal = const CurrencyTotals.empty(),
    required this.myShare,
    this.todaySpending = const CurrencyTotals.empty(),
    this.thisMonthSpending = const CurrencyTotals.empty(),
    this.last7Days = const [],
    this.sevenDayAverage = 0.0,
    this.primaryCurrency = '₱',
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
