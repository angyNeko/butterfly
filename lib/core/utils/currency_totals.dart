import '../../features/receipts/models/receipt_model.dart';
import 'money_format.dart';

/// Resolves the effective currency symbol for [receipt], falling back to
/// [defaultCurrency] when the receipt has no override.
String resolveReceiptCurrency(Receipt? receipt, String defaultCurrency) {
  final override = receipt?.currency?.trim();
  if (override != null && override.isNotEmpty) return override;
  return defaultCurrency;
}

/// Immutable per-currency totals so amounts in different currencies (e.g. `₱`
/// and `$`) are never falsely summed together into a single number.
class CurrencyTotals {
  final Map<String, double> byCurrency;

  const CurrencyTotals._(this.byCurrency);

  const CurrencyTotals.empty() : byCurrency = const {};

  factory CurrencyTotals.fromMap(Map<String, double> raw) {
    final cleaned = <String, double>{};
    for (final entry in raw.entries) {
      if (entry.value.abs() >= 0.005) {
        cleaned[entry.key] = entry.value;
      }
    }
    return CurrencyTotals._(Map.unmodifiable(cleaned));
  }

  bool get isEmpty => byCurrency.isEmpty;

  bool get isNotEmpty => byCurrency.isNotEmpty;

  bool get isMultiCurrency => byCurrency.length > 1;

  bool get hasPositiveBalance => byCurrency.values.any((v) => v > 0.005);

  double amountFor(String currency) => byCurrency[currency] ?? 0.0;

  double get _fallbackSum =>
      byCurrency.values.fold<double>(0.0, (sum, v) => sum + v);

  /// Sorts higher balances first (preferring [defaultCurrency] when present).
  int compareDescending(CurrencyTotals other, String defaultCurrency) {
    final thisOwes = hasPositiveBalance ? 1 : 0;
    final otherOwes = other.hasPositiveBalance ? 1 : 0;
    if (thisOwes != otherOwes) return otherOwes.compareTo(thisOwes);

    final primaryCmp =
        other.amountFor(defaultCurrency).compareTo(amountFor(defaultCurrency));
    if (primaryCmp != 0) return primaryCmp;

    return other._fallbackSum.compareTo(_fallbackSum);
  }

  /// Formats all non-zero currency buckets, placing [defaultCurrency] first.
  /// Returns `formatMoney(0, defaultCurrency)` when empty.
  String format(String defaultCurrency, {String separator = ' + '}) {
    if (byCurrency.isEmpty) return formatMoney(0.0, defaultCurrency);

    final keys = byCurrency.keys.toList()
      ..sort((a, b) {
        if (a == defaultCurrency) return -1;
        if (b == defaultCurrency) return 1;
        return a.compareTo(b);
      });

    return keys.map((c) => formatMoney(byCurrency[c]!, c)).join(separator);
  }
}
