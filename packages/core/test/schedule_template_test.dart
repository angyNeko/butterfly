// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('ScheduleTemplate JSON codec', () {
    test('round-trips structured template fields', () {
      const tpl = ScheduleTemplate(
        amountMinor: 150000,
        currencyCode: 'PHP',
        expenseOrIncomeAccountUuid: 'acc-bills',
        paymentOrDepositAccountUuid: 'acc-gotyme',
        tagUuids: ['tag-fixed'],
        memo: 'Converge Fiber 1500',
      );
      final decoded = ScheduleTemplate.fromJsonString(tpl.toJsonString());
      expect(decoded.amountMinor, 150000);
      expect(decoded.currencyCode, 'PHP');
      expect(decoded.expenseOrIncomeAccountUuid, 'acc-bills');
      expect(decoded.paymentOrDepositAccountUuid, 'acc-gotyme');
      expect(decoded.tagUuids, ['tag-fixed']);
      expect(decoded.memo, 'Converge Fiber 1500');
    });

    test('parses legacy snake_case JSON and malformed JSON safely', () {
      final legacy = ScheduleTemplate.fromJsonString(
        '{"amount_minor": 49900, "currency_code": "usd"}',
      );
      expect(legacy.amountMinor, 49900);
      expect(legacy.currencyCode, 'USD');

      final fallback = ScheduleTemplate.fromJsonString('not-json');
      expect(fallback.amountMinor, 0);
      expect(fallback.currencyCode, 'PHP');
    });
  });

  group('Schedule calendar date math', () {
    test('clamps month-end dates across leap and non-leap February', () {
      expect(formatIsoDate(clampCalendarDate(2026, 2, 31)), '2026-02-28');
      expect(formatIsoDate(clampCalendarDate(2024, 2, 31)), '2024-02-29');
    });

    test('advances monthly, semi-monthly (15,30), and weekly cadences', () {
      const monthly = ScheduleCadence(
        uuid: 'c-mon',
        name: 'Monthly',
        intervalUnit: CadenceIntervalUnit.month,
        intervalCount: 1,
      );
      expect(advanceScheduleNextRunDate('2026-01-31', monthly), '2026-02-28');

      const semiMonthly = ScheduleCadence(
        uuid: 'c-semi',
        name: 'Semi-Monthly (15,30)',
        intervalUnit: CadenceIntervalUnit.month,
        intervalCount: 1,
        dayOfMonthSpec: '15,30',
      );
      expect(
        advanceScheduleNextRunDate('2026-02-15', semiMonthly),
        '2026-02-28',
      );
      expect(
        advanceScheduleNextRunDate('2026-02-28', semiMonthly),
        '2026-03-15',
      );

      const biWeekly = ScheduleCadence(
        uuid: 'c-biwk',
        name: 'Bi-Weekly',
        intervalUnit: CadenceIntervalUnit.week,
        intervalCount: 2,
      );
      expect(advanceScheduleNextRunDate('2026-03-01', biWeekly), '2026-03-15');
    });

    test('projects semi-monthly occurrences and honors remainingCycles', () {
      const semiMonthly = ScheduleCadence(
        uuid: 'c-semi',
        name: 'Semi-Monthly (15,30)',
        intervalUnit: CadenceIntervalUnit.month,
        intervalCount: 1,
        dayOfMonthSpec: '15,30',
      );
      final allTwo = projectScheduleOccurrencesInMonth(
        anchor: DateTime(2026, 3, 15),
        targetYear: 2026,
        targetMonth: 3,
        cadence: semiMonthly,
      );
      expect(allTwo.map(formatIsoDate).toList(), ['2026-03-15', '2026-03-30']);

      final capped = projectScheduleOccurrencesInMonth(
        anchor: DateTime(2026, 3, 15),
        targetYear: 2026,
        targetMonth: 3,
        cadence: semiMonthly,
        remainingCycles: 1,
      );
      expect(capped.map(formatIsoDate).toList(), ['2026-03-15']);
    });

    test('detects weekends and shifts Saturday/Sunday to Monday without anchor drift', () {
      // 2026-05-16 is Saturday -> Monday 2026-05-18
      // 2026-05-17 is Sunday -> Monday 2026-05-18
      expect(isWeekendIso('2026-05-16'), isTrue);
      expect(isWeekendIso('2026-05-17'), isTrue);
      expect(isWeekendIso('2026-05-18'), isFalse);

      expect(shiftWeekendToMonday('2026-05-16'), '2026-05-18');
      expect(shiftWeekendToMonday('2026-05-17'), '2026-05-18');
      expect(shiftWeekendToMonday('2026-05-15'), '2026-05-15');

      // 2x/month starting 2026-05-15 with 2nd day 30:
      // 2026-05-15 (Fri), 2026-05-30 (Sat -> Mon 2026-06-01),
      // 2026-06-15 (Mon), 2026-06-30 (Tue).
      final dodged = generateManualDueDates(
        startDate: '2026-05-15',
        pattern: ManualSchedulePattern.twiceMonthly,
        count: 4,
        dodgeWeekends: true,
        secondDayOfMonth: 30,
      );
      expect(
        dodged,
        ['2026-05-15', '2026-06-01', '2026-06-15', '2026-06-30'],
      );
    });
  });
}
