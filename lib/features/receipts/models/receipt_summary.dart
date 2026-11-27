import 'receipt_model.dart';

class ReceiptSummary {
  final Receipt receipt;
  final double total;
  final int itemCount;
  final int untaggedCount;

  const ReceiptSummary({
    required this.receipt,
    required this.total,
    required this.itemCount,
    required this.untaggedCount,
  });

  int get taggedCount => itemCount - untaggedCount;

  bool get isFullyTagged => itemCount > 0 && untaggedCount == 0;
}
