// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  const kwd = CurrencySpec(code: 'KWD', symbol: 'KD', minorUnitFactor: 1000);

  group('CurrencySpec', () {
    test('computes decimalDigits for base-10 factors', () {
      expect(CurrencySpec.jpy.decimalDigits, 0);
      expect(CurrencySpec.php.decimalDigits, 2);
      expect(CurrencySpec.usd.decimalDigits, 2);
      expect(kwd.decimalDigits, 3);
      expect(CurrencySpec.php.isPowerOfTen, isTrue);
    });
  });

  group('Money arithmetic', () {
    test('supports add, subtract, negate, multiply, abs, compareTo', () {
      const a = Money(150000, 'PHP');
      const b = Money(4950, 'PHP');

      expect(a + b, const Money(154950, 'PHP'));
      expect(a - b, const Money(145050, 'PHP'));
      expect(-b, const Money(-4950, 'PHP'));
      expect((-b).abs(), b);
      expect(b * 3, const Money(14850, 'PHP'));
      expect(a.compareTo(b), greaterThan(0));
      expect(Money.zero('PHP').isZero, isTrue);
      expect(a.isPositive, isTrue);
      expect((-b).isNegative, isTrue);
    });

    test('throws ArgumentError on currency mismatch', () {
      const php = Money(1000, 'PHP');
      const usd = Money(1000, 'USD');

      expect(() => php + usd, throwsArgumentError);
      expect(() => php - usd, throwsArgumentError);
      expect(() => php.compareTo(usd), throwsArgumentError);
    });
  });

  group('Money.parse & tryParse', () {
    test('regression: PHP1500.00 parses as 150000 minor units (never 15000)', () {
      expect(
        Money.parse('PHP1500.00', CurrencySpec.php),
        const Money(150000, 'PHP'),
      );
      expect(
        Money.parse('PHP 1,500.00', CurrencySpec.php),
        const Money(150000, 'PHP'),
      );
      expect(
        Money.parse('₱1,500.00', CurrencySpec.php),
        const Money(150000, 'PHP'),
      );
      expect(
        Money.parse('php 1500.00', CurrencySpec.php),
        const Money(150000, 'PHP'),
      );
      expect(
        Money.parse('1,500.00 PHP', CurrencySpec.php),
        const Money(150000, 'PHP'),
      );
    });

    test('parses whole, short decimal, leading dot, trailing dot, and signs', () {
      expect(Money.parse('1500', CurrencySpec.php), const Money(150000, 'PHP'));
      expect(Money.parse('1500.', CurrencySpec.php), const Money(150000, 'PHP'));
      expect(Money.parse('.50', CurrencySpec.php), const Money(50, 'PHP'));
      expect(Money.parse('.5', CurrencySpec.php), const Money(50, 'PHP'));
      expect(Money.parse('0.05', CurrencySpec.php), const Money(5, 'PHP'));
      expect(Money.parse(r'$42.5', CurrencySpec.usd), const Money(4250, 'USD'));
      expect(Money.parse('-42.50', CurrencySpec.php), const Money(-4250, 'PHP'));
      expect(
        Money.parse('-₱1,250.75', CurrencySpec.php),
        const Money(-125075, 'PHP'),
      );
      expect(
        Money.parse('PHP -150.00', CurrencySpec.php),
        const Money(-15000, 'PHP'),
      );
      expect(
        Money.parse('(120.50)', CurrencySpec.php),
        const Money(-12050, 'PHP'),
      );
      expect(Money.parse('+99.99', CurrencySpec.php), const Money(9999, 'PHP'));
    });

    test('respects JPY (0 decimals) and KWD (3 decimals) with exact rounding', () {
      expect(Money.parse('¥1,500', CurrencySpec.jpy), const Money(1500, 'JPY'));
      expect(Money.parse('1500.5', CurrencySpec.jpy), const Money(1501, 'JPY'));
      expect(Money.parse('1500.4', CurrencySpec.jpy), const Money(1500, 'JPY'));
      expect(Money.parse('KD 1.250', kwd), const Money(1250, 'KWD'));
      expect(Money.parse('10.005', CurrencySpec.php), const Money(1001, 'PHP'));
      expect(Money.parse('10.004', CurrencySpec.php), const Money(1000, 'PHP'));
    });

    test('avoids IEEE-754 floating-point drift on notorious decimals', () {
      // 19.99 * 100 in float is 1998.9999999999998; integer parsing must be exact.
      expect(Money.parse('19.99', CurrencySpec.php), const Money(1999, 'PHP'));
      expect(
        Money.parse('999999999999.99', CurrencySpec.php),
        const Money(99999999999999, 'PHP'),
      );
    });

    test('rejects malformed inputs cleanly', () {
      for (final bad in ['', '   ', 'abc', '12.34.56', '₱', '.', '12a.34', 'PHP']) {
        expect(Money.tryParse(bad, CurrencySpec.php), isNull, reason: 'input="$bad"');
        expect(
          () => Money.parse(bad, CurrencySpec.php),
          throwsFormatException,
          reason: 'input="$bad"',
        );
      }
    });
  });

  group('Money.format', () {
    test('formats positive, negative, signed, symbol-free, and zero-decimal currencies', () {
      expect(
        const Money(150000, 'PHP').format(CurrencySpec.php),
        '₱1,500.00',
      );
      expect(
        const Money(-150000, 'PHP').format(CurrencySpec.php),
        '-₱1,500.00',
      );
      expect(
        const Money(150000, 'PHP').format(CurrencySpec.php, showSign: true),
        '+₱1,500.00',
      );
      expect(
        const Money(150000, 'PHP').format(
          CurrencySpec.php,
          includeSymbol: false,
          trimZeroFraction: true,
        ),
        '1,500',
      );
      expect(
        const Money(1500, 'JPY').format(CurrencySpec.jpy),
        '¥1,500',
      );
      expect(
        const Money(1250, 'KWD').format(kwd),
        'KD1.250',
      );
    });
  });

  group('Money.splitEvenly', () {
    test('splits evenly with remainder conservation', () {
      expect(Money.splitEvenly(48000, 4), [12000, 12000, 12000, 12000]);
      expect(Money.splitEvenly(10000, 3), [3334, 3333, 3333]);
      expect(Money.splitEvenly(1, 3), [1, 0, 0]);
      expect(Money.splitEvenly(0, 3), [0, 0, 0]);
      expect(Money.splitEvenly(-100, 3), [-34, -33, -33]);
    });

    test('sum of split parts always equals total across diverse totals/parts', () {
      for (final total in [-10001, -7, -1, 0, 1, 2, 7, 100, 9999, 123456]) {
        for (var parts = 1; parts <= 11; parts++) {
          final shares = Money.splitEvenly(total, parts);
          expect(shares.length, parts);
          expect(shares.fold(0, (a, b) => a + b), total);
        }
      }
    });

    test('throws on non-positive parts', () {
      expect(() => Money.splitEvenly(100, 0), throwsArgumentError);
      expect(() => Money.splitEvenly(100, -2), throwsArgumentError);
    });
  });

  group('Money.splitWeighted', () {
    test('splits proportionally with largest-remainder conservation', () {
      expect(Money.splitWeighted(10000, [1, 1, 1]), [3334, 3333, 3333]);
      expect(Money.splitWeighted(10000, [2, 1, 1]), [5000, 2500, 2500]);
      expect(Money.splitWeighted(100, [0, 1, 2]), [0, 33, 67]);
      expect(Money.splitWeighted(-100, [1, 2]), [-33, -67]);
    });

    test('rejects invalid weight lists', () {
      expect(() => Money.splitWeighted(100, []), throwsArgumentError);
      expect(() => Money.splitWeighted(100, [0, 0]), throwsArgumentError);
      expect(() => Money.splitWeighted(100, [1, -1]), throwsArgumentError);
    });
  });
}
