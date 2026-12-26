// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../models/masterdata_models.dart';
import 'money.dart';

/// Pure-Dart foreign-exchange conversion utilities with exact integer
/// minor-unit rounding and built-in offline fallback rates.
class CurrencyConverter {
  const CurrencyConverter._();

  /// Common currency specs recognized when converting foreign alerts or
  /// entering foreign-currency expenses, even if not yet added to `currencies`.
  static const Map<String, CurrencySpec> knownSpecs = {
    'PHP': CurrencySpec.php,
    'USD': CurrencySpec.usd,
    'EUR': CurrencySpec(code: 'EUR', symbol: '€', minorUnitFactor: 100),
    'GBP': CurrencySpec(code: 'GBP', symbol: '£', minorUnitFactor: 100),
    'JPY': CurrencySpec.jpy,
    'SGD': CurrencySpec(code: 'SGD', symbol: r'S$', minorUnitFactor: 100),
    'AUD': CurrencySpec(code: 'AUD', symbol: r'A$', minorUnitFactor: 100),
    'CAD': CurrencySpec(code: 'CAD', symbol: r'C$', minorUnitFactor: 100),
    'KRW': CurrencySpec(code: 'KRW', symbol: '₩', minorUnitFactor: 1),
    'HKD': CurrencySpec(code: 'HKD', symbol: r'HK$', minorUnitFactor: 100),
    'TWD': CurrencySpec(code: 'TWD', symbol: r'NT$', minorUnitFactor: 100),
    'THB': CurrencySpec(code: 'THB', symbol: '฿', minorUnitFactor: 100),
    'MYR': CurrencySpec(code: 'MYR', symbol: 'RM', minorUnitFactor: 100),
    'CNY': CurrencySpec(code: 'CNY', symbol: '¥', minorUnitFactor: 100),
    'AED': CurrencySpec(code: 'AED', symbol: 'AED ', minorUnitFactor: 100),
    'CHF': CurrencySpec(code: 'CHF', symbol: 'CHF ', minorUnitFactor: 100),
    'NZD': CurrencySpec(code: 'NZD', symbol: r'NZ$', minorUnitFactor: 100),
  };

  /// Currencies displayed in the FX Rates settings panel and foreign-currency
  /// selector dropdowns (in practical order for PH/international usage).
  static const List<String> commonForeignCodes = [
    'USD',
    'EUR',
    'GBP',
    'JPY',
    'SGD',
    'AUD',
    'CAD',
    'KRW',
    'HKD',
    'TWD',
    'THB',
    'MYR',
    'CNY',
    'PHP',
  ];

  /// Approximate offline fallback rates expressed as **units per 1 USD**.
  ///
  /// Used only when neither a user override nor a cached live rate exists yet.
  static const Map<String, double> defaultRatesPerUsd = {
    'USD': 1.0,
    'PHP': 58.50,
    'EUR': 0.92,
    'GBP': 0.79,
    'JPY': 152.0,
    'SGD': 1.34,
    'AUD': 1.54,
    'CAD': 1.39,
    'KRW': 1390.0,
    'HKD': 7.78,
    'TWD': 32.30,
    'THB': 34.50,
    'MYR': 4.45,
    'CNY': 7.25,
    'AED': 3.6725,
    'CHF': 0.88,
    'NZD': 1.68,
  };

  /// Canonical storage key for a directed FX pair (`FROM->TO`), e.g. `USD->PHP`.
  static String pairKey(String fromCode, String toCode) =>
      '${fromCode.trim().toUpperCase()}->${toCode.trim().toUpperCase()}';

  /// Resolves a [CurrencySpec] by checking database [currencies] first, then
  /// [knownSpecs], and finally falling back to a generic 2-decimal spec.
  static CurrencySpec specForCode(
    String? code, [
    List<CurrencyRecord> currencies = const [],
  ]) {
    final upper = (code ?? 'PHP').trim().toUpperCase();
    for (final c in currencies) {
      if (c.code.toUpperCase() == upper) {
        return c.toSpec();
      }
    }
    final known = knownSpecs[upper];
    if (known != null) return known;
    return CurrencySpec(code: upper, symbol: '$upper ', minorUnitFactor: 100);
  }

  /// Resolves the best available exchange rate (`target` major units per 1
  /// `source` major unit) using [storedRates] first, then inverse/pivot pairs,
  /// and finally [defaultRatesPerUsd].
  static double? resolveRate(
    String fromCode,
    String toCode,
    Map<String, double> storedRates,
  ) {
    final from = fromCode.trim().toUpperCase();
    final to = toCode.trim().toUpperCase();
    if (from.isEmpty || to.isEmpty) return null;
    if (from == to) return 1.0;

    // 1. Direct stored pair (e.g. USD->PHP).
    final direct = storedRates[pairKey(from, to)];
    if (direct != null && direct.isFinite && direct > 0) {
      return direct;
    }

    // 2. Inverse stored pair (e.g. PHP->USD -> 1 / rate).
    final inverse = storedRates[pairKey(to, from)];
    if (inverse != null && inverse.isFinite && inverse > 0) {
      return 1.0 / inverse;
    }

    // 3. Pivot through PHP or USD (supporting stored-to-stored and
    //    stored-to-default cross rates for custom currencies).
    for (final pivot in const ['PHP', 'USD']) {
      if (pivot == from || pivot == to) continue;
      final fromToPivot = _directOrInverse(from, pivot, storedRates) ??
          _defaultCrossRate(from, pivot);
      final toToPivot = _directOrInverse(to, pivot, storedRates) ??
          _defaultCrossRate(to, pivot);
      if (fromToPivot != null && toToPivot != null && toToPivot > 0) {
        return fromToPivot / toToPivot;
      }
    }

    // 4. Built-in offline fallback cross-rate via USD.
    return _defaultCrossRate(from, to);
  }

  static double? _defaultCrossRate(String from, String to) {
    final fromPerUsd = defaultRatesPerUsd[from];
    final toPerUsd = defaultRatesPerUsd[to];
    if (fromPerUsd != null &&
        toPerUsd != null &&
        fromPerUsd > 0 &&
        toPerUsd > 0) {
      return toPerUsd / fromPerUsd;
    }
    return null;
  }

  static double? _directOrInverse(
    String from,
    String to,
    Map<String, double> storedRates,
  ) {
    final direct = storedRates[pairKey(from, to)];
    if (direct != null && direct.isFinite && direct > 0) return direct;
    final inverse = storedRates[pairKey(to, from)];
    if (inverse != null && inverse.isFinite && inverse > 0) {
      return 1.0 / inverse;
    }
    return null;
  }

  /// Whether [storedRates] contains an explicit (fetched or user-edited) rate
  /// for [fromCode] -> [toCode] (direct or inverse).
  static bool hasStoredRate(
    String fromCode,
    String toCode,
    Map<String, double> storedRates,
  ) {
    final from = fromCode.trim().toUpperCase();
    final to = toCode.trim().toUpperCase();
    if (from == to) return true;
    return _directOrInverse(from, to, storedRates) != null;
  }

  /// Converts [sourceMinor] from [sourceSpec] into [targetSpec] minor units at
  /// [rate] (`target` major units per 1 `source` major unit) using exact BigInt
  /// arithmetic and half-away-from-zero rounding.
  static int convertMinor({
    required int sourceMinor,
    required CurrencySpec sourceSpec,
    required CurrencySpec targetSpec,
    required double rate,
  }) {
    if (!rate.isFinite || rate <= 0) {
      throw ArgumentError.value(
        rate,
        'rate',
        'Exchange rate must be a finite positive number',
      );
    }
    if (sourceMinor == 0) return 0;

    const scale = 100000000; // 1e8 precision for sub-unit rates like KRW->USD
    final sign = sourceMinor < 0 ? -1 : 1;
    final absSource = BigInt.from(sourceMinor.abs());
    final rateScaled = BigInt.from((rate * scale).round());
    if (rateScaled <= BigInt.zero) return 0;

    final safeTargetFactor =
        targetSpec.minorUnitFactor <= 0 ? 1 : targetSpec.minorUnitFactor;
    final safeSourceFactor =
        sourceSpec.minorUnitFactor <= 0 ? 1 : sourceSpec.minorUnitFactor;
    final numerator =
        absSource * BigInt.from(safeTargetFactor) * rateScaled;
    final denominator =
        BigInt.from(safeSourceFactor) * BigInt.from(scale);
    final rounded = (numerator + (denominator ~/ BigInt.two)) ~/ denominator;
    return sign * rounded.toInt();
  }

  /// Computes the implied exchange rate (`target` major units per 1 `source`
  /// major unit) when the user enters the exact billed target amount.
  static double? impliedRate({
    required int sourceMinor,
    required CurrencySpec sourceSpec,
    required int targetMinor,
    required CurrencySpec targetSpec,
  }) {
    if (sourceMinor == 0 || targetMinor == 0) return null;
    final sourceMajor = sourceMinor.abs() / sourceSpec.minorUnitFactor;
    final targetMajor = targetMinor.abs() / targetSpec.minorUnitFactor;
    if (sourceMajor <= 0) return null;
    return targetMajor / sourceMajor;
  }

  /// Parses a user-entered positive exchange rate string (strips commas/spaces).
  static double? parseRate(String raw) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll(' ', '');
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
    return parsed;
  }

  /// Formats an exchange rate cleanly for display & editing (2 decimals for
  /// rates >= 1, up to 4 significant decimals for small rates like JPY->PHP).
  static String formatRate(double rate) {
    if (!rate.isFinite || rate <= 0) return '';
    if (rate >= 100) return rate.toStringAsFixed(2);
    if (rate >= 1) {
      final s4 = rate.toStringAsFixed(4);
      final trimmed = s4.replaceFirst(RegExp(r'0+$'), '');
      final dotIdx = trimmed.indexOf('.');
      final fracLen = dotIdx < 0 ? 0 : trimmed.length - dotIdx - 1;
      return fracLen < 2 ? rate.toStringAsFixed(2) : trimmed;
    }
    return rate
        .toStringAsFixed(4)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  /// Appends a compact original-currency audit note to [baseMemo], e.g.
  /// `Google CLOUD JMVBSD ($5.00 @ ₱58.50)`.
  static String appendForeignNote(
    String? baseMemo, {
    required int sourceMinor,
    required CurrencySpec sourceSpec,
    required double rate,
    required CurrencySpec targetSpec,
  }) {
    final formattedSource = Money(sourceMinor, sourceSpec.code).format(sourceSpec);
    final note = '$formattedSource @ ${targetSpec.symbol}${formatRate(rate)}';
    final clean = (baseMemo ?? '').trim();
    if (clean.isEmpty) return note;
    if (clean.contains(formattedSource) && clean.contains('@')) {
      return clean;
    }
    return '$clean ($note)';
  }
}
