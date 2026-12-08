// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('CurrencyConverter.convertMinor', () {
    test('converts USD to PHP in exact integer minor units', () {
      // $5.00 USD @ 58.50 PHP = ₱292.50 (29250 centavos)
      final phpMinor = CurrencyConverter.convertMinor(
        sourceMinor: 500,
        sourceSpec: CurrencySpec.usd,
        targetSpec: CurrencySpec.php,
        rate: 58.50,
      );
      expect(phpMinor, 29250);
    });

    test('handles half-away-from-zero rounding cleanly', () {
      // $1.00 USD @ 58.555 PHP -> 5855.5 centavos -> 5856 centavos
      final phpMinor = CurrencyConverter.convertMinor(
        sourceMinor: 100,
        sourceSpec: CurrencySpec.usd,
        targetSpec: CurrencySpec.php,
        rate: 58.555,
      );
      expect(phpMinor, 5856);
    });

    test('converts 0-decimal JPY to 2-decimal PHP and back', () {
      final phpMinor = CurrencyConverter.convertMinor(
        sourceMinor: 1000, // ¥1,000
        sourceSpec: CurrencySpec.jpy,
        targetSpec: CurrencySpec.php,
        rate: 0.39,
      );
      expect(phpMinor, 39000); // ₱390.00

      final jpyMinor = CurrencyConverter.convertMinor(
        sourceMinor: 39000,
        sourceSpec: CurrencySpec.php,
        targetSpec: CurrencySpec.jpy,
        rate: 1 / 0.39,
      );
      expect(jpyMinor, 1000);
    });

    test('preserves sign and returns 0 for zero input', () {
      expect(
        CurrencyConverter.convertMinor(
          sourceMinor: 0,
          sourceSpec: CurrencySpec.usd,
          targetSpec: CurrencySpec.php,
          rate: 58.5,
        ),
        0,
      );
      expect(
        CurrencyConverter.convertMinor(
          sourceMinor: -500,
          sourceSpec: CurrencySpec.usd,
          targetSpec: CurrencySpec.php,
          rate: 58.5,
        ),
        -29250,
      );
    });

    test('rejects non-positive or non-finite rates', () {
      expect(
        () => CurrencyConverter.convertMinor(
          sourceMinor: 500,
          sourceSpec: CurrencySpec.usd,
          targetSpec: CurrencySpec.php,
          rate: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => CurrencyConverter.convertMinor(
          sourceMinor: 500,
          sourceSpec: CurrencySpec.usd,
          targetSpec: CurrencySpec.php,
          rate: double.nan,
        ),
        throwsArgumentError,
      );
    });
  });

  group('CurrencyConverter.impliedRate', () {
    test('computes implied rate when card FX fee is included in billed PHP', () {
      // $5.00 USD billed as ₱298.50 PHP -> 59.70 PHP/USD
      final rate = CurrencyConverter.impliedRate(
        sourceMinor: 500,
        sourceSpec: CurrencySpec.usd,
        targetMinor: 29850,
        targetSpec: CurrencySpec.php,
      );
      expect(rate, closeTo(59.70, 1e-9));
    });

    test('handles different decimal scales (JPY -> PHP)', () {
      final rate = CurrencyConverter.impliedRate(
        sourceMinor: 1000, // ¥1,000
        sourceSpec: CurrencySpec.jpy,
        targetMinor: 40000, // ₱400.00
        targetSpec: CurrencySpec.php,
      );
      expect(rate, closeTo(0.40, 1e-9));
    });
  });

  group('CurrencyConverter.resolveRate', () {
    test('returns 1.0 for identical currencies', () {
      expect(CurrencyConverter.resolveRate('PHP', 'php', const {}), 1.0);
    });

    test('prefers direct stored pair, then inverse, then pivot, then default', () {
      const stored = {'USD->PHP': 59.25, 'EUR->PHP': 64.0};
      expect(CurrencyConverter.resolveRate('USD', 'PHP', stored), 59.25);
      expect(
        CurrencyConverter.resolveRate('PHP', 'USD', stored),
        closeTo(1 / 59.25, 1e-9),
      );
      // Pivot via PHP: EUR->USD = (EUR->PHP) / (USD->PHP)
      expect(
        CurrencyConverter.resolveRate('EUR', 'USD', stored),
        closeTo(64.0 / 59.25, 1e-9),
      );
      // Fallback offline default when not stored
      expect(
        CurrencyConverter.resolveRate('USD', 'PHP', const {}),
        CurrencyConverter.defaultRatesPerUsd['PHP'],
      );
    });
  });

  group('CurrencyConverter.appendForeignNote', () {
    test('appends original foreign amount & rate cleanly without duplicating', () {
      final memo = CurrencyConverter.appendForeignNote(
        'Google CLOUD JMVBSD',
        sourceMinor: 500,
        sourceSpec: CurrencySpec.usd,
        rate: 58.50,
        targetSpec: CurrencySpec.php,
      );
      expect(memo, r'Google CLOUD JMVBSD ($5.00 @ ₱58.50)');

      final idempotent = CurrencyConverter.appendForeignNote(
        memo,
        sourceMinor: 500,
        sourceSpec: CurrencySpec.usd,
        rate: 58.50,
        targetSpec: CurrencySpec.php,
      );
      expect(idempotent, memo);
    });
  });
}
