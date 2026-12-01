// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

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

  bool get hasNegativeBalance => byCurrency.values.any((v) => v < -0.005);

  bool get hasNonZeroBalance => byCurrency.values.any((v) => v.abs() >= 0.005);

  /// True when every non-zero currency bucket is negative (you owe them).
  bool get isNetYouOwe => hasNegativeBalance && !hasPositiveBalance;

  /// Returns a copy where every currency bucket is converted to its absolute value.
  CurrencyTotals abs() => CurrencyTotals._(
    Map.unmodifiable({
      for (final entry in byCurrency.entries) entry.key: entry.value.abs(),
    }),
  );

  double amountFor(String currency) => byCurrency[currency] ?? 0.0;

  double get _fallbackAbsSum =>
      byCurrency.values.fold<double>(0.0, (sum, v) => sum + v.abs());

  /// Sorts unsettled balances first (largest magnitude first in [defaultCurrency]),
  /// followed by settled people.
  int compareDescending(CurrencyTotals other, String defaultCurrency) {
    final thisActive = hasNonZeroBalance ? 1 : 0;
    final otherActive = other.hasNonZeroBalance ? 1 : 0;
    if (thisActive != otherActive) return otherActive.compareTo(thisActive);

    final primaryCmp = other
        .amountFor(defaultCurrency)
        .abs()
        .compareTo(amountFor(defaultCurrency).abs());
    if (primaryCmp != 0) return primaryCmp;

    return other._fallbackAbsSum.compareTo(_fallbackAbsSum);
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
