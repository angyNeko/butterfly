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

    test('round-trips variable & rolling-average flags and computes rolling average', () {
      const tpl = ScheduleTemplate(
        amountMinor: 0,
        currencyCode: 'PHP',
        isVariableAmount: true,
        useRollingAverage: true,
        memo: 'Weekly Laundry',
      );
      final parsed = ScheduleTemplate.fromJsonString(tpl.toJsonString());
      expect(parsed.amountMinor, 0);
      expect(parsed.isVariableAmount, isTrue);
      expect(parsed.useRollingAverage, isTrue);

      // Without paid history, resolves to template estimate (0 for TBD).
      final noHistory = resolveProjectedScheduleAmount(template: parsed);
      expect(noHistory.amountMinor, 0);
      expect(noHistory.rollingAverageSampleCount, isNull);

      // With paid, skipped, and unpaid occurrences, averages only recent paid > 0.
      final occs = [
        const ScheduleOccurrence(
          uuid: 'o1',
          scheduleUuid: 's1',
          sequence: 1,
          dueDate: '2026-03-01',
          amountMinor: 20000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.paid,
          paidDate: '2026-03-01',
        ),
        const ScheduleOccurrence(
          uuid: 'o2',
          scheduleUuid: 's1',
          sequence: 2,
          dueDate: '2026-03-08',
          amountMinor: 30000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.paid,
          paidDate: '2026-03-08',
        ),
        const ScheduleOccurrence(
          uuid: 'o3',
          scheduleUuid: 's1',
          sequence: 3,
          dueDate: '2026-03-15',
          amountMinor: 0,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.skipped,
        ),
        const ScheduleOccurrence(
          uuid: 'o4',
          scheduleUuid: 's1',
          sequence: 4,
          dueDate: '2026-03-22',
          amountMinor: 25000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.paid,
          paidDate: '2026-03-22',
        ),
      ];

      final resolved = resolveProjectedScheduleAmount(
        template: parsed,
        occurrences: occs,
      );
      expect(resolved.amountMinor, 25000);
      expect(resolved.rollingAverageSampleCount, 3);

      // Respects maxSamples (most recent 2: 25000 & 30000 -> 27500).
      final recentTwo = resolveProjectedScheduleAmount(
        template: parsed,
        occurrences: occs,
        maxSamples: 2,
      );
      expect(recentTwo.amountMinor, 27500);
      expect(recentTwo.rollingAverageSampleCount, 2);
    });

    test('ReportCalculator projects weekly variable schedules using rolling average', () {
      const weekly = ScheduleCadence(
        uuid: 'c-wk',
        name: 'Weekly',
        intervalUnit: CadenceIntervalUnit.week,
        intervalCount: 1,
      );
      final sched = LedgerSchedule(
        uuid: 's-laundry',
        name: 'Laundry',
        kind: ScheduleKind.bill,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: 'c-wk',
        nextRunDate: '2026-03-22',
        templateJson: const ScheduleTemplate(
          amountMinor: 0,
          currencyCode: 'PHP',
          isVariableAmount: true,
          useRollingAverage: true,
        ).toJsonString(),
      );
      final pastPaid = [
        const ScheduleOccurrence(
          uuid: 'o1',
          scheduleUuid: 's-laundry',
          sequence: 1,
          dueDate: '2026-03-08',
          amountMinor: 22000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.paid,
          paidDate: '2026-03-08',
        ),
        const ScheduleOccurrence(
          uuid: 'o2',
          scheduleUuid: 's-laundry',
          sequence: 2,
          dueDate: '2026-03-15',
          amountMinor: 28000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.paid,
          paidDate: '2026-03-15',
        ),
      ];

      final projected = ReportCalculator.projectScheduledItemsInRange(
        range: const DateRange(startDate: '2026-03-22', endDate: '2026-03-31'),
        schedules: [sched],
        occurrences: pastPaid,
        cadences: const [weekly],
        currencyCode: 'PHP',
      );
      expect(projected.length, 2);
      expect(projected[0].date, '2026-03-22');
      expect(projected[0].amountMinor, 25000);
      expect(projected[0].isVariableAmount, isTrue);
      expect(projected[1].date, '2026-03-29');
      expect(projected[1].amountMinor, 25000);
    });
  });
}
