// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:intl/intl.dart';

/// Masterdata specification for a currency's formatting and minor-unit scaling.
class CurrencySpec {
  final String code;
  final String symbol;
  final int minorUnitFactor;

  const CurrencySpec({
    required this.code,
    required this.symbol,
    this.minorUnitFactor = 100,
  }) : assert(minorUnitFactor > 0, 'minorUnitFactor must be positive');

  /// Philippine Peso (2 decimal places, 100 centavos = ₱1.00).
  static const CurrencySpec php = CurrencySpec(
    code: 'PHP',
    symbol: '₱',
    minorUnitFactor: 100,
  );

  /// US Dollar (2 decimal places, 100 cents = $1.00).
  static const CurrencySpec usd = CurrencySpec(
    code: 'USD',
    symbol: r'$',
    minorUnitFactor: 100,
  );

  /// Japanese Yen (0 decimal places).
  static const CurrencySpec jpy = CurrencySpec(
    code: 'JPY',
    symbol: '¥',
    minorUnitFactor: 1,
  );

  /// Number of fractional decimal digits implied by [minorUnitFactor].
  ///
  /// For standard base-10 factors (1, 10, 100, 1000), returns 0, 1, 2, 3.
  int get decimalDigits {
    var factor = minorUnitFactor;
    var digits = 0;
    while (factor >= 10 && factor % 10 == 0) {
      factor ~/= 10;
      digits++;
    }
    return digits;
  }

  /// Whether [minorUnitFactor] is an exact power of 10 (e.g., 1, 10, 100, 1000).
  bool get isPowerOfTen {
    var factor = minorUnitFactor;
    while (factor >= 10 && factor % 10 == 0) {
      factor ~/= 10;
    }
    return factor == 1;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CurrencySpec &&
          code == other.code &&
          symbol == other.symbol &&
          minorUnitFactor == other.minorUnitFactor;

  @override
  int get hashCode => Object.hash(code, symbol, minorUnitFactor);

  @override
  String toString() =>
      'CurrencySpec(code: $code, symbol: $symbol, minorUnitFactor: $minorUnitFactor)';
}

/// Immutable integer minor-unit monetary amount with strict currency safety.
///
/// All monetary storage and arithmetic in Butterfly uses integer minor units
/// (e.g. centavos for PHP, where `150000` represents `₱1,500.00`).
class Money implements Comparable<Money> {
  final int minor;
  final String currencyCode;

  const Money(this.minor, this.currencyCode);

  factory Money.zero(String currencyCode) => Money(0, currencyCode);

  bool get isZero => minor == 0;
  bool get isPositive => minor > 0;
  bool get isNegative => minor < 0;

  Money abs() => minor < 0 ? Money(-minor, currencyCode) : this;

  Money operator -() => Money(-minor, currencyCode);

  Money operator +(Money other) {
    _assertSameCurrency(other);
    return Money(minor + other.minor, currencyCode);
  }

  Money operator -(Money other) {
    _assertSameCurrency(other);
    return Money(minor - other.minor, currencyCode);
  }

  Money operator *(int multiplier) => Money(minor * multiplier, currencyCode);

  void _assertSameCurrency(Money other) {
    if (currencyCode != other.currencyCode) {
      throw ArgumentError(
        'Currency mismatch: cannot combine $currencyCode and ${other.currencyCode}',
      );
    }
  }

  @override
  int compareTo(Money other) {
    _assertSameCurrency(other);
    return minor.compareTo(other.minor);
  }

  /// Parses a human-entered or notification currency string into exact integer
  /// minor units without using floating-point math.
  ///
  /// Accepts currency codes (`PHP1500.00`, `PHP 1,500.00`), symbols
  /// (`₱1,500.00`, `$42.5`), leading signs (`-42.50`, `+10`), accounting
  /// parentheses (`(120.50)`), and bare numbers (`1500`, `.50`).
  ///
  /// Throws [FormatException] if [input] cannot be parsed cleanly.
  static Money parse(String input, CurrencySpec currency) {
    final parsed = tryParse(input, currency);
    if (parsed == null) {
      throw FormatException(
        'Invalid ${currency.code} monetary amount: "$input"',
        input,
      );
    }
    return parsed;
  }

  /// Non-throwing variant of [parse]. Returns `null` on invalid input.
  static Money? tryParse(String input, CurrencySpec currency) {
    var trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    var negative = false;
    if (trimmed.startsWith('(') && trimmed.endsWith(')')) {
      negative = true;
      trimmed = trimmed.substring(1, trimmed.length - 1).trim();
    }

    // Strip leading sign before currency code/symbol (e.g. "-₱1,500.00").
    if (trimmed.startsWith('-')) {
      negative = !negative;
      trimmed = trimmed.substring(1).trimLeft();
    } else if (trimmed.startsWith('+')) {
      trimmed = trimmed.substring(1).trimLeft();
    }

    // Strip leading or trailing currency code/symbol (case-insensitive code).
    trimmed = _stripCurrencyAffix(trimmed, currency);

    // Also allow sign immediately after currency prefix (e.g. "PHP -150.00").
    if (trimmed.startsWith('-')) {
      negative = !negative;
      trimmed = trimmed.substring(1).trimLeft();
    } else if (trimmed.startsWith('+')) {
      trimmed = trimmed.substring(1).trimLeft();
    }

    // Remove thousands commas and non-breaking/regular spaces between digits.
    trimmed = trimmed.replaceAll(',', '').replaceAll('\u00A0', '').trim();
    if (trimmed.isEmpty) return null;

    // Validate strict decimal grammar: digits, optional single decimal point.
    final match = RegExp(r'^(\d*)(?:\.(\d*))?$').firstMatch(trimmed);
    if (match == null) return null;

    final wholeStr = match.group(1) ?? '';
    final fracStr = match.group(2) ?? '';
    if (wholeStr.isEmpty && fracStr.isEmpty) return null;

    final wholeBig = wholeStr.isEmpty ? BigInt.zero : BigInt.parse(wholeStr);
    final factor = BigInt.from(currency.minorUnitFactor);

    BigInt totalMinor;
    if (currency.isPowerOfTen) {
      final decimals = currency.decimalDigits;
      if (decimals == 0) {
        var roundedWhole = wholeBig;
        if (fracStr.isNotEmpty && fracStr.codeUnitAt(0) >= 0x35 /* '5' */ ) {
          roundedWhole += BigInt.one;
        }
        totalMinor = roundedWhole;
      } else {
        final paddedFrac = fracStr.length >= decimals
            ? fracStr.substring(0, decimals)
            : fracStr.padRight(decimals, '0');
        var fracBig = BigInt.parse(paddedFrac);
        // Half-away-from-zero rounding if extra fractional digits were given.
        if (fracStr.length > decimals &&
            fracStr.codeUnitAt(decimals) >= 0x35 /* '5' */ ) {
          fracBig += BigInt.one;
        }
        totalMinor = wholeBig * factor + fracBig;
      }
    } else {
      // Non-power-of-10 fallback using exact rational arithmetic.
      final scale = BigInt.from(10).pow(fracStr.length);
      final fracNumerator = fracStr.isEmpty ? BigInt.zero : BigInt.parse(fracStr);
      final scaled = fracNumerator * factor;
      final halfScale = scale ~/ BigInt.two;
      final fracMinor = (scaled + halfScale) ~/ scale;
      totalMinor = wholeBig * factor + fracMinor;
    }

    final signed = negative ? -totalMinor : totalMinor;
    if (!signed.isValidInt) return null;
    return Money(signed.toInt(), currency.code);
  }

  static String _stripCurrencyAffix(String value, CurrencySpec currency) {
    var result = value.trim();
    final upperCode = currency.code.toUpperCase();
    final symbol = currency.symbol;

    // Repeat up to twice to handle inputs like "PHP ₱1,500.00" or "₱1,500.00 PHP".
    for (var i = 0; i < 2; i++) {
      final upper = result.toUpperCase();
      if (symbol.isNotEmpty && result.startsWith(symbol)) {
        result = result.substring(symbol.length).trimLeft();
      } else if (upperCode.isNotEmpty && upper.startsWith(upperCode)) {
        result = result.substring(upperCode.length).trimLeft();
      } else if (symbol.isNotEmpty && result.endsWith(symbol)) {
        result = result.substring(0, result.length - symbol.length).trimRight();
      } else if (upperCode.isNotEmpty && upper.endsWith(upperCode)) {
        result = result.substring(0, result.length - upperCode.length).trimRight();
      } else {
        break;
      }
    }
    return result;
  }

  /// Formats this amount using [currency] and `intl`'s [NumberFormat].
  ///
  /// Negative values always place the minus sign before the symbol
  /// (e.g. `-₱1,500.00`).
  String format(
    CurrencySpec currency, {
    bool showSign = false,
    bool includeSymbol = true,
    bool trimZeroFraction = false,
    String locale = 'en_US',
  }) {
    final isNeg = minor < 0;
    final absMinor = minor.abs();
    final factor = currency.minorUnitFactor <= 0 ? 1 : currency.minorUnitFactor;
    final whole = absMinor ~/ factor;
    final remainder = absMinor % factor;

    final intFormatter = NumberFormat.decimalPattern(locale);
    final wholeFormatted = intFormatter.format(whole);

    final decimals = currency.decimalDigits;
    String numberPart;
    if (decimals == 0 || (trimZeroFraction && remainder == 0)) {
      numberPart = wholeFormatted;
    } else if (currency.isPowerOfTen) {
      final fracFormatted = remainder.toString().padLeft(decimals, '0');
      numberPart = '$wholeFormatted.$fracFormatted';
    } else {
      final fracValue = (remainder * 100 + (factor ~/ 2)) ~/ factor;
      numberPart = '$wholeFormatted.${fracValue.toString().padLeft(2, '0')}';
    }

    final signPrefix = isNeg
        ? '-'
        : (showSign && minor > 0 ? '+' : '');
    final symbolPrefix = includeSymbol ? currency.symbol : '';
    return '$signPrefix$symbolPrefix$numberPart';
  }

  /// Splits [totalMinor] evenly into [parts] integer shares whose sum is
  /// guaranteed to equal [totalMinor].
  ///
  /// Remainder minor units are distributed one-by-one from index `0` onward,
  /// preserving sign for negative totals (e.g., `splitEvenly(-100, 3)` returns
  /// `[-34, -33, -33]`).
  static List<int> splitEvenly(int totalMinor, int parts) {
    if (parts <= 0) {
      throw ArgumentError.value(parts, 'parts', 'Must be greater than zero');
    }
    final sign = totalMinor < 0 ? -1 : 1;
    final absTotal = totalMinor.abs();
    final base = absTotal ~/ parts;
    final remainder = absTotal % parts;
    return List<int>.generate(parts, (index) {
      final share = base + (index < remainder ? 1 : 0);
      return sign * share;
    }, growable: false);
  }

  /// Splits [totalMinor] proportionally according to non-negative integer
  /// [weights] using the Largest Remainder (Hamilton) method in exact integer
  /// arithmetic. The returned shares always sum to [totalMinor].
  static List<int> splitWeighted(int totalMinor, List<int> weights) {
    if (weights.isEmpty) {
      throw ArgumentError.value(weights, 'weights', 'Must not be empty');
    }
    var weightSum = BigInt.zero;
    for (final w in weights) {
      if (w < 0) {
        throw ArgumentError.value(w, 'weights', 'Weights must be non-negative');
      }
      weightSum += BigInt.from(w);
    }
    if (weightSum == BigInt.zero) {
      throw ArgumentError.value(
        weights,
        'weights',
        'Sum of weights must be greater than zero',
      );
    }

    final sign = totalMinor < 0 ? -1 : 1;
    final absTotal = BigInt.from(totalMinor.abs());

    final floors = List<int>.filled(weights.length, 0);
    final remainders = <({int index, BigInt remainder})>[];
    var allocated = BigInt.zero;

    for (var i = 0; i < weights.length; i++) {
      final numerator = absTotal * BigInt.from(weights[i]);
      final quotient = numerator ~/ weightSum;
      final rem = numerator % weightSum;
      floors[i] = quotient.toInt();
      allocated += quotient;
      remainders.add((index: i, remainder: rem));
    }

    final leftover = (absTotal - allocated).toInt();
    remainders.sort((a, b) {
      final cmp = b.remainder.compareTo(a.remainder);
      if (cmp != 0) return cmp;
      return a.index.compareTo(b.index);
    });

    for (var i = 0; i < leftover; i++) {
      floors[remainders[i].index] += 1;
    }

    if (sign < 0) {
      for (var i = 0; i < floors.length; i++) {
        floors[i] = -floors[i];
      }
    }
    return List<int>.unmodifiable(floors);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Money &&
          minor == other.minor &&
          currencyCode == other.currencyCode;

  @override
  int get hashCode => Object.hash(minor, currencyCode);

  @override
  String toString() => 'Money($minor $currencyCode)';
}
