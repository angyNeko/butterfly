// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  final foodAcc = const LedgerAccount(
    uuid: 'acc-food',
    accountGroupUuid: 'grp-exp',
    currencyCode: 'PHP',
    name: 'Food & Dining',
    nature: AccountNature.expense,
    colorHex: '#F97316',
  );
  final billsAcc = const LedgerAccount(
    uuid: 'acc-bills',
    accountGroupUuid: 'grp-bills',
    currencyCode: 'PHP',
    name: 'Bills & Utilities',
    nature: AccountNature.expense,
    colorHex: '#6366F1',
  );
  final salaryAcc = const LedgerAccount(
    uuid: 'acc-salary',
    accountGroupUuid: 'grp-inc',
    currencyCode: 'PHP',
    name: 'Gross Salary',
    nature: AccountNature.income,
    taxTag: TaxTag.taxableIncome,
  );
  final gcashAcc = const LedgerAccount(
    uuid: 'acc-gcash',
    accountGroupUuid: 'grp-ewallet',
    currencyCode: 'PHP',
    name: 'GCash',
    nature: AccountNature.asset,
  );
  final accounts = [foodAcc, billsAcc, salaryAcc, gcashAcc];

  final merchants = const [
    Merchant(uuid: 'm-jollibee', name: 'Jollibee'),
  ];

  final monthlyCadence = const ScheduleCadence(
    uuid: 'cad-monthly',
    name: 'Monthly',
    intervalUnit: CadenceIntervalUnit.month,
    intervalCount: 1,
  );
  final semiMonthlyCadence = const ScheduleCadence(
    uuid: 'cad-semi',
    name: '15th & 30th',
    intervalUnit: CadenceIntervalUnit.month,
    intervalCount: 1,
    dayOfMonthSpec: '15,30',
  );
  final cadences = [monthlyCadence, semiMonthlyCadence];

  final internetBill = LedgerSchedule(
    uuid: 'sched-net',
    name: 'Fiber Internet',
    kind: ScheduleKind.bill,
    timingMode: ScheduleTimingMode.staticTiming,
    cadenceUuid: monthlyCadence.uuid,
    accountUuid: billsAcc.uuid,
    nextRunDate: '2026-12-10',
    templateJson: const ScheduleTemplate(
      amountMinor: 169900,
      currencyCode: 'PHP',
    ).toJsonString(),
  );

  final salarySchedule = LedgerSchedule(
    uuid: 'sched-sal',
    name: 'Payroll',
    kind: ScheduleKind.income,
    timingMode: ScheduleTimingMode.staticTiming,
    cadenceUuid: semiMonthlyCadence.uuid,
    accountUuid: salaryAcc.uuid,
    nextRunDate: '2026-12-15',
    templateJson: const ScheduleTemplate(
      amountMinor: 2500000,
      currencyCode: 'PHP',
    ).toJsonString(),
  );

  group('ReportCalculator Weekly Reports', () {
    test('past week computes actuals and WoW comparison without projections', () {
      // Today is Wed Dec 9, 2026; inspect previous week Mon Nov 30 - Sun Dec 6.
      final today = DateTime(2026, 12, 9);
      final weekStart = DateTime(2026, 11, 30);

      final rollups = [
        // Prior week (Nov 23 - Nov 29): ₱1,000.00
        const DailyRollupBucket(
          date: '2026-11-25',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          merchantUuid: 'm-jollibee',
          paymentAccountUuid: 'acc-gcash',
          expenseMinor: 100000,
          entryCount: 2,
        ),
        // Target week: ₱500.00 discretionary + ₱1,000.00 fixed bill
        const DailyRollupBucket(
          date: '2026-12-01',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          merchantUuid: 'm-jollibee',
          paymentAccountUuid: 'acc-gcash',
          expenseMinor: 50000,
          entryCount: 1,
        ),
        const DailyRollupBucket(
          date: '2026-12-03',
          currencyCode: 'PHP',
          accountUuid: 'acc-bills',
          paymentAccountUuid: 'acc-gcash',
          excludedFromDaily: true,
          expenseMinor: 100000,
          entryCount: 1,
        ),
      ];

      final report = ReportCalculator.buildWeeklyReport(
        weekStart: weekStart,
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: rollups,
        baselineRollups: rollups,
        accounts: accounts,
        merchants: merchants,
        schedules: [internetBill, salarySchedule],
        occurrences: const [],
        cadences: cadences,
      );

      expect(report.periodState, ReportPeriodState.past);
      expect(report.actualDiscretionaryMinor, 50000);
      expect(report.actualBillsMinor, 100000);
      expect(report.projectedTotalSpendMinor, 0);
      expect(report.previousWeekSpendMinor, 100000);
      expect(report.wowDeltaMinor, 50000);
      expect(report.wowDeltaPercent, closeTo(50.0, 0.01));
      expect(report.elapsedDays, 7);
      expect(report.futureDays, 0);
      expect(report.topMerchants.first.name, 'Jollibee');
      expect(report.paymentSources.first.name, 'GCash');
    });

    test('current & future weeks project daily average plus scheduled bills & income', () {
      // Today is Mon Dec 7, 2026.
      final today = DateTime(2026, 12, 7);
      final baseline = [
        const DailyRollupBucket(
          date: '2026-12-04',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 40000,
          entryCount: 1,
        ),
        const DailyRollupBucket(
          date: '2026-12-05',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 40000,
          entryCount: 1,
        ),
        const DailyRollupBucket(
          date: '2026-12-06',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 40000,
          entryCount: 1,
        ),
        const DailyRollupBucket(
          date: '2026-12-07',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 40000,
          entryCount: 1,
        ),
      ];
      // 4 days spanning Dec 4..Dec 7 -> ₱400/day baseline.

      final currentWeek = ReportCalculator.buildWeeklyReport(
        weekStart: DateTime(2026, 12, 7),
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: baseline,
        baselineRollups: baseline,
        accounts: accounts,
        merchants: merchants,
        schedules: [internetBill, salarySchedule],
        occurrences: const [],
        cadences: cadences,
      );

      expect(currentWeek.periodState, ReportPeriodState.current);
      expect(currentWeek.historicalDailyAvgMinor, 40000);
      expect(currentWeek.elapsedDays, 1);
      expect(currentWeek.futureDays, 6);
      // 6 future days * 40000 = 240000 discretionary + 169900 Fiber Internet on Dec 10
      expect(currentWeek.projectedDiscretionaryMinor, 240000);
      expect(currentWeek.projectedBillsMinor, 169900);
      expect(currentWeek.actualDiscretionaryMinor, 40000);

      // Next week (Mon Dec 14 - Sun Dec 20): future week with Dec 15 Payroll!
      final futureWeek = ReportCalculator.buildWeeklyReport(
        weekStart: DateTime(2026, 12, 14),
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: const [],
        baselineRollups: baseline,
        accounts: accounts,
        merchants: merchants,
        schedules: [internetBill, salarySchedule],
        occurrences: const [],
        cadences: cadences,
      );

      expect(futureWeek.periodState, ReportPeriodState.future);
      expect(futureWeek.futureDays, 7);
      expect(futureWeek.projectedDiscretionaryMinor, 7 * 40000);
      expect(futureWeek.projectedIncomeMinor, 2500000);
      expect(futureWeek.forecastNetCashflowMinor, 2500000 - (7 * 40000));
    });
  });

  group('ReportCalculator Monthly Reports (3M/6M/9M/12M)', () {
    test('supports 3, 6, 9, and 12 month windows including future projections', () {
      final today = DateTime(2026, 12, 7);
      final baseline = [
        const DailyRollupBucket(
          date: '2026-12-06',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 30000,
          entryCount: 1,
        ),
        const DailyRollupBucket(
          date: '2026-12-07',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 30000,
          entryCount: 1,
        ),
      ];

      for (final window in const [3, 6, 9, 12]) {
        // End in Jan 2027 (1 future month + Dec 2026 current month + past months)
        final report = ReportCalculator.buildMonthlyReport(
          windowEndMonth: DateTime(2027, 1, 1),
          windowMonths: window,
          today: today,
          currencyCode: 'PHP',
          dailyLimitMinor: 50000,
          rollups: baseline,
          baselineRollups: baseline,
          accounts: accounts,
          merchants: merchants,
          schedules: [internetBill, salarySchedule],
          occurrences: const [],
          cadences: cadences,
        );

        expect(report.windowMonths, window);
        expect(report.months.length, window);

        final decPoint = report.months
            .firstWhere((m) => m.year == 2026 && m.month == 12);
        expect(decPoint.isCurrentMonth, isTrue);
        expect(decPoint.remainingFutureDays, 24);
        // 31 - 7 = 24 remaining days * 30000 = 720000
        expect(decPoint.projectedDiscretionaryMinor, 24 * 30000);
        // Fiber Internet (Dec 10)
        expect(decPoint.projectedBillsMinor, 169900);
        // Semi-monthly salary (Dec 15 + Dec 30)
        expect(decPoint.projectedIncomeMinor, 5000000);

        final janPoint = report.months
            .firstWhere((m) => m.year == 2027 && m.month == 1);
        expect(janPoint.isFutureMonth, isTrue);
        expect(janPoint.remainingFutureDays, 31);
        // Full 31 days * 30000
        expect(janPoint.projectedDiscretionaryMinor, 31 * 30000);
        expect(janPoint.projectedBillsMinor, 169900);
        expect(janPoint.projectedIncomeMinor, 5000000);

        expect(report.windowRemainingFutureDays, 55);
        expect(report.activeMonthCount, 2);
        expect(report.projectedMonths.length, 2);
        expect(report.windowScheduledItems.length, greaterThanOrEqualTo(6));
        expect(decPoint.billsShareFraction, greaterThan(0));

        // Sparse-history weekday pattern clamps start to first recorded date
        // (Sun Dec 6 -> Mon Dec 7), so Sunday and Monday each have 1 active day
        // averaging 30000 rather than being diluted across 12 months of empty weeks.
        final sun = report.weekdayPattern
            .firstWhere((w) => w.weekday == DateTime.sunday);
        final mon = report.weekdayPattern
            .firstWhere((w) => w.weekday == DateTime.monday);
        expect(sun.dayCount, 1);
        expect(sun.averageSpendMinor, 30000);
        expect(mon.dayCount, 1);
        expect(mon.averageSpendMinor, 30000);
      }
    });

    test('activeMonthlyAverageSpendMinor avoids sparse dilution and displayDeltaPercent suppresses extreme spikes', () {
      final today = DateTime(2026, 12, 8);
      final rollups = [
        // Tiny stray entry in prior 6M window -> would cause +18000% spike
        const DailyRollupBucket(
          date: '2026-05-10',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 10000,
          entryCount: 1,
        ),
        // Two active months in current 6M window: Nov (₱6,000) & Dec (₱4,000 bills + ₱2,000 daily)
        const DailyRollupBucket(
          date: '2026-11-20',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 600000,
          entryCount: 3,
        ),
        const DailyRollupBucket(
          date: '2026-12-05',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          expenseMinor: 200000,
          entryCount: 2,
        ),
        const DailyRollupBucket(
          date: '2026-12-06',
          currencyCode: 'PHP',
          accountUuid: 'acc-bills',
          excludedFromDaily: true,
          expenseMinor: 400000,
          entryCount: 1,
        ),
      ];

      final report = ReportCalculator.buildMonthlyReport(
        windowEndMonth: DateTime(2026, 12, 1),
        windowMonths: 6,
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: rollups,
        baselineRollups: rollups,
        accounts: accounts,
        merchants: merchants,
        schedules: [internetBill],
        occurrences: const [],
        cadences: cadences,
      );

      expect(report.activeMonthCount, 2);
      expect(
        report.activeMonthlyAverageSpendMinor,
        (report.windowForecastSpendMinor / 2).round(),
      );
      expect(report.windowDeltaPercent, greaterThan(1000));
      expect(report.displayDeltaPercent, isNull);
      expect(report.windowTotalBillsMinor, 400000 + 169900);
      expect(report.windowBillsShareFraction, greaterThan(0));
    });
  });

  group('ReportCalculator.buildDailyReport', () {
    test('computes today actuals, daily limit remaining, DoD delta, and scheduled bill due today', () {
      final today = DateTime(2026, 12, 10);
      final rollups = [
        // Yesterday: ₱400.00
        const DailyRollupBucket(
          date: '2026-12-09',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          paymentAccountUuid: 'acc-gcash',
          merchantUuid: 'm-jollibee',
          expenseMinor: 40000,
          entryCount: 1,
        ),
        // Today: ₱250.00 discretionary
        const DailyRollupBucket(
          date: '2026-12-10',
          currencyCode: 'PHP',
          accountUuid: 'acc-food',
          paymentAccountUuid: 'acc-gcash',
          merchantUuid: 'm-jollibee',
          expenseMinor: 25000,
          entryCount: 2,
        ),
      ];

      final report = ReportCalculator.buildDailyReport(
        date: today,
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: rollups,
        baselineRollups: rollups,
        accounts: accounts,
        merchants: merchants,
        schedules: [internetBill], // due 2026-12-10: ₱1,699.00
        occurrences: const [],
        cadences: cadences,
      );

      expect(report.periodState, ReportPeriodState.current);
      expect(report.contextDays, hasLength(7));
      expect(report.contextDays.last.isoDate, '2026-12-10');
      expect(report.actualDiscretionaryMinor, 25000);
      expect(report.projectedBillsMinor, 169900);
      expect(report.forecastTotalSpendMinor, 25000 + 169900);
      expect(report.dailyBudgetRemainingMinor, 25000);
      expect(report.isOverDailyLimit, isFalse);
      expect(report.previousDaySpendMinor, 40000);
      expect(report.categories.single.name, 'Food & Dining');
      expect(report.paymentSources.single.name, 'GCash');
      expect(report.topMerchants.single.name, 'Jollibee');
      expect(report.scheduledItems, hasLength(1));
    });

    test('projects future day using Daily Limit or 30d Avg + scheduled bills', () {
      final today = DateTime(2026, 12, 5);
      final futureDay = DateTime(2026, 12, 10);
      final report = ReportCalculator.buildDailyReport(
        date: futureDay,
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: const [],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: [internetBill], // due 2026-12-10: ₱1,699.00
        occurrences: const [],
        cadences: cadences,
        projectionBasis: ReportProjectionBasis.dailyLimit,
      );

      expect(report.periodState, ReportPeriodState.future);
      expect(report.actualTotalSpendMinor, 0);
      expect(report.projectedDiscretionaryMinor, 50000);
      expect(report.projectedBillsMinor, 169900);
      expect(report.forecastTotalSpendMinor, 50000 + 169900);
      expect(report.hasProjection, isTrue);
    });

    test('excludes cardPayment schedules from projected expense bills to avoid double-counting', () {
      final ccPaySchedule = LedgerSchedule(
        uuid: 'sched-cc-pay',
        name: 'Maya Landers Card Due',
        kind: ScheduleKind.cardPayment,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: monthlyCadence.uuid,
        accountUuid: gcashAcc.uuid,
        nextRunDate: '2026-12-10',
        templateJson: const ScheduleTemplate(
          amountMinor: 500000,
          currencyCode: 'PHP',
        ).toJsonString(),
      );

      final report = ReportCalculator.buildDailyReport(
        date: DateTime(2026, 12, 10),
        today: DateTime(2026, 12, 10),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: const [],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: [internetBill, ccPaySchedule],
        occurrences: const [],
        cadences: cadences,
      );

      // Only Fiber Internet (₱1,699.00) is counted as a projected bill expense;
      // Maya Landers Card Due (cardPayment) is excluded so card swipes aren't double-counted.
      expect(report.projectedBillsMinor, 169900);
      expect(report.scheduledItems, hasLength(1));
      expect(report.scheduledItems.single.title, 'Fiber Internet');
    });
  });
}
