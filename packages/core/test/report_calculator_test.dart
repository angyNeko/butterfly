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

  group('ReportGlance', () {
    test('forDaily returns overBudget when discretionary spend exceeds dailyLimitMinor', () {
      final report = ReportCalculator.buildDailyReport(
        date: DateTime(2026, 12, 10),
        today: DateTime(2026, 12, 10),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000, // ₱500
        rollups: [
          DailyRollupBucket(
            date: '2026-12-10',
            currencyCode: 'PHP',
            accountUuid: foodAcc.uuid,
            paymentAccountUuid: gcashAcc.uuid,
            expenseMinor: 75000, // ₱750
            entryCount: 1,
          ),
        ],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: const [],
        occurrences: const [],
        cadences: cadences,
      );

      final verdict = ReportGlance.forDaily(report, CurrencySpec.php);
      expect(verdict.status, ReportHealthStatus.overBudget);
      expect(verdict.badge, 'Over budget');
      expect(verdict.headline, contains('₱250.00'));
      expect(verdict.detail, contains('Food'));
    });

    test('forWeekly & safeToSpendPerDayForWeekly compute remaining daily budget from income', () {
      // Monday Dec 7, 2026; today = Wednesday Dec 9, 2026 -> 4 future days left (Thu-Sun).
      final report = ReportCalculator.buildWeeklyReport(
        weekStart: DateTime(2026, 12, 7),
        today: DateTime(2026, 12, 9),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: [
          DailyRollupBucket(
            date: '2026-12-07',
            currencyCode: 'PHP',
            accountUuid: salaryAcc.uuid,
            incomeMinor: 1000000, // ₱10,000 income
            entryCount: 1,
          ),
          DailyRollupBucket(
            date: '2026-12-08',
            currencyCode: 'PHP',
            accountUuid: foodAcc.uuid,
            paymentAccountUuid: gcashAcc.uuid,
            expenseMinor: 200000, // ₱2,000 spent
            entryCount: 1,
          ),
        ],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: const [],
        occurrences: const [],
        cadences: cadences,
      );

      // Remaining = 10,000 - 2,000 = 8,000 across 4 future days => 2,000/day (200000 minor).
      expect(ReportGlance.safeToSpendPerDayForWeekly(report), 200000);
      final verdict = ReportGlance.forWeekly(report, CurrencySpec.php);
      expect(verdict.status, ReportHealthStatus.onTrack);
      expect(verdict.badge, 'On track');
      expect(verdict.detail, contains('Safe to spend'));
    });

    test('forMonthly returns overBudget when outflows exceed income', () {
      final report = ReportCalculator.buildMonthlyReport(
        windowEndMonth: DateTime(2026, 12, 1),
        windowMonths: 3,
        focusedMonth: DateTime(2026, 12, 1),
        today: DateTime(2026, 12, 10),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: [
          DailyRollupBucket(
            date: '2026-12-01',
            currencyCode: 'PHP',
            accountUuid: salaryAcc.uuid,
            incomeMinor: 500000, // ₱5,000
            entryCount: 1,
          ),
          DailyRollupBucket(
            date: '2026-12-05',
            currencyCode: 'PHP',
            accountUuid: foodAcc.uuid,
            paymentAccountUuid: gcashAcc.uuid,
            expenseMinor: 800000, // ₱8,000
            entryCount: 1,
          ),
        ],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: const [],
        occurrences: const [],
        cadences: cadences,
      );

      final verdict = ReportGlance.forMonthly(report, CurrencySpec.php);
      expect(verdict.status, ReportHealthStatus.overBudget);
      expect(verdict.badge, 'Over budget');
      expect(verdict.headline, contains('more is going out than coming in'));
    });

    test('groupFocusedMonthByWeek splits Dec 2026 into 5 Mon–Sun week buckets clipped to the month', () {
      // Dec 1, 2026 is Tuesday -> Week 1: Dec 1–6, Week 2: Dec 7–13, Week 3: Dec 14–20,
      // Week 4: Dec 21–27, Week 5: Dec 28–31.
      final report = ReportCalculator.buildMonthlyReport(
        windowEndMonth: DateTime(2026, 12, 1),
        windowMonths: 3,
        focusedMonth: DateTime(2026, 12, 1),
        today: DateTime(2026, 12, 14),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: [
          DailyRollupBucket(
            date: '2026-12-03',
            currencyCode: 'PHP',
            accountUuid: foodAcc.uuid,
            paymentAccountUuid: gcashAcc.uuid,
            expenseMinor: 120000,
            entryCount: 1,
          ),
          DailyRollupBucket(
            date: '2026-12-14',
            currencyCode: 'PHP',
            accountUuid: salaryAcc.uuid,
            incomeMinor: 2500000,
            entryCount: 1,
          ),
        ],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: const [],
        occurrences: const [],
        cadences: cadences,
      );

      final weeks = ReportGlance.groupFocusedMonthByWeek(report);
      expect(weeks, hasLength(5));
      expect(weeks[0].startDate, DateTime(2026, 12, 1));
      expect(weeks[0].endDate, DateTime(2026, 12, 6));
      expect(weeks[0].actualSpendMinor, 120000);
      expect(weeks[0].containsToday, isFalse);

      expect(weeks[2].startDate, DateTime(2026, 12, 14));
      expect(weeks[2].endDate, DateTime(2026, 12, 20));
      expect(weeks[2].containsToday, isTrue);
      expect(weeks[2].incomeMinor, 2500000);

      expect(weeks[4].startDate, DateTime(2026, 12, 28));
      expect(weeks[4].endDate, DateTime(2026, 12, 31));
      expect(weeks[4].isAllFuture, isTrue);
    });

    test('DailyReportData.last30Days returns 30 ordered points ending on target date and matches contextDays', () {
      // Target date = Dec 14, 2026 -> 30-day window is Nov 15 .. Dec 14, 2026.
      final report = ReportCalculator.buildDailyReport(
        date: DateTime(2026, 12, 14),
        today: DateTime(2026, 12, 14),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: [
          DailyRollupBucket(
            date: '2026-11-18', // 26 days prior
            currencyCode: 'PHP',
            accountUuid: foodAcc.uuid,
            paymentAccountUuid: gcashAcc.uuid,
            expenseMinor: 75000,
            entryCount: 1,
          ),
          DailyRollupBucket(
            date: '2026-12-12', // within last 7 days
            currencyCode: 'PHP',
            accountUuid: foodAcc.uuid,
            paymentAccountUuid: gcashAcc.uuid,
            expenseMinor: 30000,
            entryCount: 1,
          ),
        ],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: const [],
        occurrences: const [],
        cadences: cadences,
      );

      expect(report.last30Days, hasLength(30));
      expect(report.last30Days.first.isoDate, '2026-11-15');
      expect(report.last30Days.last.isoDate, '2026-12-14');
      expect(report.last30Days[3].isoDate, '2026-11-18');
      expect(report.last30Days[3].actualDiscretionaryMinor, 75000);
      expect(report.contextDays, hasLength(7));
      for (var i = 0; i < 7; i++) {
        expect(
          report.contextDays[i].isoDate,
          report.last30Days[23 + i].isoDate,
        );
        expect(
          report.contextDays[i].actualDiscretionaryMinor,
          report.last30Days[23 + i].actualDiscretionaryMinor,
        );
      }
    });

    test('startOfWeek & buildWeeklyReport support Sunday week start', () {
      // Monday Dec 14, 2026 -> when week starts Sunday, week is Sun Dec 13 .. Sat Dec 19.
      final start = ReportCalculator.startOfWeek(
        DateTime(2026, 12, 14),
        weekStartDay: DateTime.sunday,
      );
      expect(start, DateTime(2026, 12, 13));

      final weekly = ReportCalculator.buildWeeklyReport(
        weekStart: DateTime(2026, 12, 14),
        today: DateTime(2026, 12, 14),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: const [],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: const [],
        occurrences: const [],
        cadences: cadences,
        weekStartDay: DateTime.sunday,
      );
      expect(weekly.weekStart, DateTime(2026, 12, 13));
      expect(weekly.weekEnd, DateTime(2026, 12, 19));
      expect(weekly.days.first.isoDate, '2026-12-13');
      expect(weekly.days.last.isoDate, '2026-12-19');
    });

    test('groupFocusedMonthByWeek splits Dec 2026 on Sundays when weekStartDay is Sunday', () {
      final report = ReportCalculator.buildMonthlyReport(
        windowEndMonth: DateTime(2026, 12, 1),
        windowMonths: 3,
        focusedMonth: DateTime(2026, 12, 1),
        today: DateTime(2026, 12, 14),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: const [],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: const [],
        occurrences: const [],
        cadences: cadences,
      );

      final weeks = ReportGlance.groupFocusedMonthByWeek(
        report,
        weekStartDay: DateTime.sunday,
      );
      expect(weeks, hasLength(5));
      expect(weeks[0].startDate, DateTime(2026, 12, 1));
      expect(weeks[0].endDate, DateTime(2026, 12, 5));
      expect(weeks[1].startDate, DateTime(2026, 12, 6));
      expect(weeks[1].endDate, DateTime(2026, 12, 12));
      expect(weeks[2].startDate, DateTime(2026, 12, 13));
      expect(weeks[2].endDate, DateTime(2026, 12, 19));
      expect(weeks[4].startDate, DateTime(2026, 12, 27));
      expect(weeks[4].endDate, DateTime(2026, 12, 31));
    });

    test('buildMonthlyDuesSeries separates Fixed Bills vs Installments and ignores skipped', () {
      final report = ReportCalculator.buildMonthlyReport(
        windowEndMonth: DateTime(2027, 2, 1),
        windowMonths: 3,
        focusedMonth: DateTime(2027, 1, 1),
        today: DateTime(2026, 12, 14),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: const [],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: [
          LedgerSchedule(
            uuid: 'sch-rent',
            name: 'Rent',
            kind: ScheduleKind.bill,
            timingMode: ScheduleTimingMode.staticTiming,
            cadenceUuid: monthlyCadence.uuid,
            accountUuid: billsAcc.uuid,
            nextRunDate: '2026-12-05',
            templateJson: const ScheduleTemplate(
              amountMinor: 1200000,
              currencyCode: 'PHP',
            ).toJsonString(),
          ),
          LedgerSchedule(
            uuid: 'sch-phone',
            name: 'Phone Installment',
            kind: ScheduleKind.installment,
            timingMode: ScheduleTimingMode.staticTiming,
            cadenceUuid: monthlyCadence.uuid,
            accountUuid: billsAcc.uuid,
            nextRunDate: '2026-12-15',
            templateJson: const ScheduleTemplate(
              amountMinor: 250000,
              currencyCode: 'PHP',
            ).toJsonString(),
          ),
        ],
        occurrences: const [
          ScheduleOccurrence(
            uuid: 'occ-skip',
            scheduleUuid: 'sch-phone',
            sequence: 3,
            dueDate: '2027-02-15',
            amountMinor: 250000,
            currencyCode: 'PHP',
            status: ScheduleOccurrenceStatus.skipped,
          ),
        ],
        cadences: cadences,
      );

      final dues = ReportGlance.buildMonthlyDuesSeries(report);
      expect(dues, hasLength(3)); // Dec 2026, Jan 2027, Feb 2027
      expect(dues[0].billsMinor, 1200000);
      expect(dues[0].installmentsMinor, 250000);
      expect(dues[0].totalDuesMinor, 1450000);

      expect(dues[1].billsMinor, 1200000);
      expect(dues[1].installmentsMinor, 250000);

      // Feb phone installment was skipped.
      expect(dues[2].billsMinor, 1200000);
      expect(dues[2].installmentsMinor, 0);
    });

    test('buildDailyLimitPlan computes available funds, safe daily limit, and status', () {
      // Cash 10,000 + Income 5,000 - Dues 6,000 = 9,000 over 15 days => 600/day safe limit.
      final onTrack = ReportGlance.buildDailyLimitPlan(
        periodLabel: 'Rest of Dec',
        remainingDays: 15,
        liquidCashMinor: 1000000,
        upcomingIncomeMinor: 500000,
        upcomingDuesMinor: 600000,
        currentDailyLimitMinor: 50000, // ₱500
        dailyAvgSpendMinor: 45000, // ₱450
        spec: CurrencySpec.php,
      );
      expect(onTrack.availableForEverydayMinor, 900000);
      expect(onTrack.safeDailyLimitMinor, 60000);
      expect(onTrack.status, ReportHealthStatus.onTrack);

      // Current limit 800 > safe 600 -> watchOut
      final tooHigh = ReportGlance.buildDailyLimitPlan(
        periodLabel: 'Rest of Dec',
        remainingDays: 15,
        liquidCashMinor: 1000000,
        upcomingIncomeMinor: 500000,
        upcomingDuesMinor: 600000,
        currentDailyLimitMinor: 80000,
        dailyAvgSpendMinor: 45000,
        spec: CurrencySpec.php,
      );
      expect(tooHigh.status, ReportHealthStatus.watchOut);
      expect(tooHigh.headline, contains('₱600.00'));

      // Dues exceed money -> overBudget
      final over = ReportGlance.buildDailyLimitPlan(
        periodLabel: 'Rest of Dec',
        remainingDays: 10,
        liquidCashMinor: 200000,
        upcomingIncomeMinor: 0,
        upcomingDuesMinor: 500000,
        currentDailyLimitMinor: 50000,
        dailyAvgSpendMinor: 40000,
        spec: CurrencySpec.php,
      );
      expect(over.status, ReportHealthStatus.overBudget);
      expect(over.safeDailyLimitMinor, 0);
    });

    test('buildMonthlyLimitPlan computes rest-of-month with optional owesMe and future month', () {
      // Today = Dec 14, 2026 -> 18 days remaining in Dec (Dec 14..31).
      final report = ReportCalculator.buildMonthlyReport(
        windowEndMonth: DateTime(2027, 1, 1),
        windowMonths: 3,
        focusedMonth: DateTime(2026, 12, 1),
        today: DateTime(2026, 12, 14),
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: const [],
        baselineRollups: const [],
        accounts: accounts,
        merchants: merchants,
        schedules: [internetBill], // 169,900 on 10th -> Jan 10 in future
        occurrences: const [],
        cadences: cadences,
      );

      final balances = [
        AccountBalance(
          account: gcashAcc,
          balanceMinor: 900000, // ₱9,000
        ),
      ];
      final people = [
        const PersonBalance(
          person: Person(
            uuid: 'p-1',
            name: 'Lance',
            isSelf: false,
            sync: SyncMeta(updatedAt: 1),
          ),
          currencyCode: 'PHP',
          receivableMinor: 180000, // ₱1,800 owed to me
          payableMinor: 0,
        ),
      ];

      final withoutOwesMe = ReportGlance.buildMonthlyLimitPlan(
        report: report,
        today: DateTime(2026, 12, 14),
        balances: balances,
        peopleBalances: people,
        includeOwesMe: false,
        currentDailyLimitMinor: 50000,
        spec: CurrencySpec.php,
      );
      expect(withoutOwesMe.liquidCashMinor, 900000);
      expect(withoutOwesMe.owesMeMinor, 180000);
      expect(withoutOwesMe.plan.remainingDays, 18);
      expect(withoutOwesMe.plan.availableForEverydayMinor, 900000);
      expect(withoutOwesMe.plan.safeDailyLimitMinor, 50000);

      final withOwesMe = ReportGlance.buildMonthlyLimitPlan(
        report: report,
        today: DateTime(2026, 12, 14),
        balances: balances,
        peopleBalances: people,
        includeOwesMe: true,
        currentDailyLimitMinor: 50000,
        spec: CurrencySpec.php,
      );
      expect(withOwesMe.plan.availableForEverydayMinor, 1080000);
      expect(withOwesMe.plan.safeDailyLimitMinor, 60000);
    });

    test('buildCutoffDuesSeries buckets 1-15 vs 16-end per month and excludes income/skipped', () {
      const monthlyCadence = ScheduleCadence(
        uuid: 'cad-m',
        name: 'Monthly',
        intervalUnit: CadenceIntervalUnit.month,
        intervalCount: 1,
      );

      final schedules = [
        LedgerSchedule(
          uuid: 's-bill-15',
          name: 'Internet',
          kind: ScheduleKind.bill,
          timingMode: ScheduleTimingMode.staticTiming,
          cadenceUuid: 'cad-m',
          nextRunDate: '2026-12-15',
          templateJson: const ScheduleTemplate(
            amountMinor: 150000,
            currencyCode: 'PHP',
          ).toJsonString(),
        ),
        LedgerSchedule(
          uuid: 's-cc-28',
          name: 'Card Due',
          kind: ScheduleKind.cardPayment,
          timingMode: ScheduleTimingMode.staticTiming,
          cadenceUuid: 'cad-m',
          nextRunDate: '2026-12-28',
          templateJson: const ScheduleTemplate(
            amountMinor: 350000,
            currencyCode: 'PHP',
          ).toJsonString(),
        ),
        LedgerSchedule(
          uuid: 's-inc',
          name: 'Payday',
          kind: ScheduleKind.income,
          timingMode: ScheduleTimingMode.staticTiming,
          cadenceUuid: 'cad-m',
          nextRunDate: '2026-12-15',
          templateJson: const ScheduleTemplate(
            amountMinor: 5000000,
            currencyCode: 'PHP',
          ).toJsonString(),
        ),
        LedgerSchedule(
          uuid: 's-inst',
          name: 'Installment',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          nextRunDate: '2026-12-10',
          templateJson: const ScheduleTemplate(
            amountMinor: 100000,
            currencyCode: 'PHP',
          ).toJsonString(),
        ),
      ];

      final occurrences = [
        const ScheduleOccurrence(
          uuid: 'o-1',
          scheduleUuid: 's-inst',
          sequence: 1,
          dueDate: '2026-12-10',
          amountMinor: 100000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        ),
        const ScheduleOccurrence(
          uuid: 'o-2',
          scheduleUuid: 's-inst',
          sequence: 2,
          dueDate: '2027-01-20',
          amountMinor: 100000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.skipped,
        ),
      ];

      final series = ReportGlance.buildCutoffDuesSeries(
        startYear: 2026,
        startMonth: 12,
        monthCount: 3,
        schedules: schedules,
        occurrences: occurrences,
        cadences: const [monthlyCadence],
        currencyCode: 'PHP',
        includeCardPayments: true,
      );

      expect(series, hasLength(3));

      // Dec 2026: Internet (150k, day 15) + Installment (100k, day 10) in 1st half; Card Due (350k, day 28) in 2nd half. Income excluded.
      expect(series[0].year, 2026);
      expect(series[0].month, 12);
      expect(series[0].firstHalfMinor, 250000);
      expect(series[0].firstHalfCount, 2);
      expect(series[0].secondHalfMinor, 350000);
      expect(series[0].secondHalfCount, 1);

      // Jan 2027: Internet (150k, day 15) in 1st half; Card Due (350k, day 28) in 2nd half; skipped Installment excluded.
      expect(series[1].year, 2027);
      expect(series[1].month, 1);
      expect(series[1].firstHalfMinor, 150000);
      expect(series[1].secondHalfMinor, 350000);

      // Feb 2027: Internet (150k, day 15) in 1st half; Card Due (350k, day 28) in 2nd half.
      expect(series[2].year, 2027);
      expect(series[2].month, 2);
      expect(series[2].firstHalfMinor, 150000);
      expect(series[2].secondHalfMinor, 350000);
    });

    test('oneTime schedule projects in its due month only and clears when paid', () {
      final oneTimeSched = LedgerSchedule(
        uuid: 's-onetime',
        name: 'Car Registration',
        kind: ScheduleKind.bill,
        timingMode: ScheduleTimingMode.oneTime,
        nextRunDate: '2026-12-20',
        remainingCycles: 1,
        templateJson: const ScheduleTemplate(
          amountMinor: 250000,
          currencyCode: 'PHP',
        ).toJsonString(),
      );

      const unpaidOcc = ScheduleOccurrence(
        uuid: 'o-onetime',
        scheduleUuid: 's-onetime',
        sequence: 1,
        dueDate: '2026-12-20',
        amountMinor: 250000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.unpaid,
      );

      final unpaidSeries = ReportGlance.buildCutoffDuesSeries(
        startYear: 2026,
        startMonth: 12,
        monthCount: 2,
        schedules: [oneTimeSched],
        occurrences: const [unpaidOcc],
        cadences: const [],
        currencyCode: 'PHP',
      );

      expect(unpaidSeries, hasLength(2));
      expect(unpaidSeries[0].secondHalfMinor, 250000);
      expect(unpaidSeries[0].secondHalfPaidMinor, 0);
      expect(unpaidSeries[0].secondHalfCount, 1);
      expect(unpaidSeries[1].firstHalfMinor, 0);
      expect(unpaidSeries[1].secondHalfMinor, 0);

      final paidSched = oneTimeSched.copyWith(remainingCycles: 0, active: false);
      const paidOcc = ScheduleOccurrence(
        uuid: 'o-onetime',
        scheduleUuid: 's-onetime',
        sequence: 1,
        dueDate: '2026-12-20',
        amountMinor: 250000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.paid,
        paidDate: '2026-12-20',
      );

      final paidSeries = ReportGlance.buildCutoffDuesSeries(
        startYear: 2026,
        startMonth: 12,
        monthCount: 2,
        schedules: [paidSched],
        occurrences: const [paidOcc],
        cadences: const [],
        currencyCode: 'PHP',
      );

      expect(paidSeries[0].secondHalfMinor, 250000);
      expect(paidSeries[0].secondHalfPaidMinor, 250000);
      expect(paidSeries[1].secondHalfMinor, 0);
    });

    test('daily limit history resolves effective limit per past date and builds adherence report', () {
      const initial = AppPreferences(dailySpendLimitMinor: 50000);
      final updated = initial.withDailySpendLimit(
        80000,
        effectiveDate: DateTime(2026, 12, 20),
      );

      // Days before Dec 20 retain ₱500; Dec 20 onward use ₱800.
      expect(updated.dailyLimitForDate('2026-12-18'), 50000);
      expect(updated.dailyLimitForDate('2026-12-19'), 50000);
      expect(updated.dailyLimitForDate('2026-12-20'), 80000);
      expect(updated.dailyLimitForDate('2026-12-21'), 80000);

      final rollups = [
        // Dec 19: spent ₱600 against ₱500 limit -> +₱100 overspend
        const DailyRollupBucket(
          date: '2026-12-19',
          currencyCode: 'PHP',
          accountUuid: 'exp-food',
          expenseMinor: 60000,
          entryCount: 1,
        ),
        // Dec 20: spent ₱700 against ₱800 limit -> on track (₱100 saved)
        const DailyRollupBucket(
          date: '2026-12-20',
          currencyCode: 'PHP',
          accountUuid: 'exp-food',
          expenseMinor: 70000,
          entryCount: 1,
        ),
        // Dec 21: spent ₱0 against ₱800 limit -> no-spend (₱800 saved)
      ];

      final adherence = ReportCalculator.buildDailyLimitAdherenceReport(
        today: DateTime(2026, 12, 21),
        windowDays: 3,
        currencyCode: 'PHP',
        currentDailyLimitMinor: updated.dailySpendLimitMinor,
        dailyLimitHistory: updated.dailyLimitHistory,
        rollups: rollups,
      );

      expect(adherence.days, hasLength(3));
      expect(adherence.days[0].isoDate, '2026-12-19');
      expect(adherence.days[0].limitMinor, 50000);
      expect(adherence.days[0].isOverLimit, isTrue);
      expect(adherence.days[0].overspendMinor, 10000);

      expect(adherence.days[1].isoDate, '2026-12-20');
      expect(adherence.days[1].limitMinor, 80000);
      expect(adherence.days[1].isOverLimit, isFalse);
      expect(adherence.days[1].savedMinor, 10000);

      expect(adherence.days[2].isoDate, '2026-12-21');
      expect(adherence.days[2].isNoSpend, isTrue);
      expect(adherence.daysOnTrack, 2);
      expect(adherence.daysOverLimit, 1);
      expect(adherence.totalOverspendMinor, 10000);
      expect(adherence.totalSavedMinor, 90000);
      expect(adherence.worstOverspendDay?.isoDate, '2026-12-19');
      expect(adherence.limitChanges, hasLength(2));
    });

    test('Cash Flow lens counts debt repayments + net take-home cash and excludes credit swipes', () {
      const cash = LedgerAccount(
        uuid: 'asset-cash',
        accountGroupUuid: 'g-asset',
        currencyCode: 'PHP',
        name: 'Cash',
        nature: AccountNature.asset,
        colorHex: '#10B981',
      );
      const wallet = LedgerAccount(
        uuid: 'asset-maya',
        accountGroupUuid: 'g-asset',
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
        colorHex: '#0EA5E9',
      );
      const card = LedgerAccount(
        uuid: 'liab-landers',
        accountGroupUuid: 'g-liab',
        currencyCode: 'PHP',
        name: 'Maya Landers',
        nature: AccountNature.liability,
        colorHex: '#F59E0B',
        creditLimitMinor: 1200000,
      );
      const food = LedgerAccount(
        uuid: 'exp-food',
        accountGroupUuid: 'g-exp',
        currencyCode: 'PHP',
        name: 'Food & Dining',
        nature: AccountNature.expense,
        colorHex: '#F97316',
      );
      const groceries = LedgerAccount(
        uuid: 'exp-groceries',
        accountGroupUuid: 'g-exp',
        currencyCode: 'PHP',
        name: 'Groceries',
        nature: AccountNature.expense,
        colorHex: '#22C55E',
      );
      const fee = LedgerAccount(
        uuid: 'exp-fee',
        accountGroupUuid: 'g-exp',
        currencyCode: 'PHP',
        name: 'Interest & Finance Charges',
        nature: AccountNature.expense,
        colorHex: '#EF4444',
      );
      const salary = LedgerAccount(
        uuid: 'inc-salary',
        accountGroupUuid: 'g-inc',
        currencyCode: 'PHP',
        name: 'Gross Salary',
        nature: AccountNature.income,
        taxTag: TaxTag.taxableIncome,
        colorHex: '#10B981',
      );
      const wtax = LedgerAccount(
        uuid: 'exp-wtax',
        accountGroupUuid: 'g-exp',
        currencyCode: 'PHP',
        name: 'Withholding Tax',
        nature: AccountNature.expense,
        taxTag: TaxTag.withholdingTax,
        colorHex: '#EF4444',
      );

      final accounts = [cash, wallet, card, food, groceries, fee, salary, wtax];
      final rollups = [
        // Gross salary ₱100,000 - ₱20,000 tax = ₱80,000 net take-home cash
        const DailyRollupBucket(
          date: '2026-12-24',
          currencyCode: 'PHP',
          accountUuid: 'inc-salary',
          incomeMinor: 10000000,
          entryCount: 1,
        ),
        const DailyRollupBucket(
          date: '2026-12-24',
          currencyCode: 'PHP',
          accountUuid: 'exp-wtax',
          taxWithholdingMinor: 2000000,
          excludedFromDaily: true,
          entryCount: 1,
        ),
        // Cash lunch ₱250
        const DailyRollupBucket(
          date: '2026-12-24',
          currencyCode: 'PHP',
          accountUuid: 'exp-food',
          paymentAccountUuid: 'asset-cash',
          expenseMinor: 25000,
          entryCount: 1,
        ),
        // Credit card groceries ₱1,500 (excluded from Cash Flow, included in Credit & Combined)
        const DailyRollupBucket(
          date: '2026-12-24',
          currencyCode: 'PHP',
          accountUuid: 'exp-groceries',
          paymentAccountUuid: 'liab-landers',
          expenseMinor: 150000,
          entryCount: 1,
        ),
        // Credit card finance charge ₱100
        const DailyRollupBucket(
          date: '2026-12-24',
          currencyCode: 'PHP',
          accountUuid: 'exp-fee',
          paymentAccountUuid: 'liab-landers',
          expenseMinor: 10000,
          entryCount: 1,
        ),
        // Maya Landers payment ₱9,843.80 from Maya Wallet
        const DailyRollupBucket(
          date: '2026-12-24',
          currencyCode: 'PHP',
          accountUuid: 'liab-landers',
          paymentAccountUuid: 'asset-maya',
          debtPaymentMinor: 984380,
          excludedFromDaily: true,
          entryCount: 1,
        ),
      ];

      final today = DateTime(2026, 12, 24);
      final cashFlowDaily = ReportCalculator.buildDailyReport(
        date: today,
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: rollups,
        baselineRollups: rollups,
        accounts: accounts,
        merchants: const [],
        schedules: const [],
        occurrences: const [],
        cadences: const [],
        lens: ReportLedgerLens.cashFlow,
      );

      // Net take-home = ₱80,000.00
      expect(cashFlowDaily.actualIncomeMinor, 8000000);
      // Outflows = ₱250 cash lunch + ₱9,843.80 card payment = ₱10,093.80 (credit swipes excluded!)
      expect(cashFlowDaily.actualDiscretionaryMinor, 25000);
      expect(cashFlowDaily.actualDebtPaymentsMinor, 984380);
      expect(cashFlowDaily.actualTotalSpendMinor, 1009380);
      expect(
        cashFlowDaily.forecastNetCashflowMinor,
        8000000 - 1009380,
      );
      expect(
        cashFlowDaily.categories
            .any((c) => c.accountUuid == creditCardPaymentsCategoryUuid),
        isTrue,
      );
      expect(cashFlowDaily.debtPaymentsByAccount.single.name, 'Maya Landers');
      expect(cashFlowDaily.debtPaymentsByAccount.single.amountMinor, 984380);

      // Verify Credit Card Payments vs Loans & BNPL split with explicit accountGroups.
      final ccAccGroupUuid = accounts
          .firstWhere((a) => a.uuid == 'liab-landers')
          .accountGroupUuid;
      final grpCc = AccountGroup(
        uuid: ccAccGroupUuid,
        name: 'Credit Card',
        nature: AccountNature.liability,
      );
      const grpBnpl = AccountGroup(
        uuid: 'g-bnpl',
        name: 'BNPL & Loans',
        nature: AccountNature.liability,
      );
      const bnplAcc = LedgerAccount(
        uuid: 'liab-atome',
        accountGroupUuid: 'g-bnpl',
        currencyCode: 'PHP',
        name: 'Atome',
        nature: AccountNature.liability,
      );
      final splitRollups = [
        ...rollups,
        const DailyRollupBucket(
          date: '2026-12-24',
          currencyCode: 'PHP',
          accountUuid: 'liab-atome',
          paymentAccountUuid: 'asset-maya',
          debtPaymentMinor: 150000,
          excludedFromDaily: true,
          entryCount: 1,
        ),
      ];
      final splitDaily = ReportCalculator.buildDailyReport(
        date: today,
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: splitRollups,
        baselineRollups: splitRollups,
        accounts: [...accounts, bnplAcc],
        accountGroups: [grpCc, grpBnpl],
        merchants: const [],
        schedules: const [],
        occurrences: const [],
        cadences: const [],
        lens: ReportLedgerLens.cashFlow,
      );
      expect(splitDaily.actualDebtPaymentsMinor, 984380 + 150000);
      final ccSlice = splitDaily.categories
          .firstWhere((c) => c.accountUuid == creditCardPaymentsCategoryUuid);
      final bnplSlice = splitDaily.categories
          .firstWhere((c) => c.accountUuid == loansAndBnplPaymentsCategoryUuid);
      expect(ccSlice.name, 'Credit Card Payments');
      expect(ccSlice.amountMinor, 984380);
      expect(bnplSlice.name, 'Loans & BNPL');
      expect(bnplSlice.amountMinor, 150000);

      // Combined lens never double-counts the card payment with credit swipes!
      final combinedDaily = ReportCalculator.buildDailyReport(
        date: today,
        today: today,
        currencyCode: 'PHP',
        dailyLimitMinor: 50000,
        rollups: rollups,
        baselineRollups: rollups,
        accounts: accounts,
        merchants: const [],
        schedules: const [],
        occurrences: const [],
        cadences: const [],
        lens: ReportLedgerLens.combined,
      );
      expect(combinedDaily.actualDebtPaymentsMinor, 0);
      expect(combinedDaily.actualTotalSpendMinor, 25000 + 150000 + 10000);
      expect(combinedDaily.actualIncomeMinor, 10000000);

      // Credit & BNPL lens (System 2)
      final credit = ReportCalculator.buildCreditActivityReport(
        startDate: '2026-12-01',
        endDate: '2026-12-31',
        currencyCode: 'PHP',
        rollups: rollups,
        accounts: accounts,
        balances: const [
          AccountBalance(account: card, balanceMinor: 480),
        ],
      );
      expect(credit.totalChargedMinor, 160000);
      expect(credit.totalRepaidMinor, 984380);
      expect(credit.totalInterestFeesMinor, 10000);
      expect(credit.netDebtChangeMinor, 160000 - 984380);
      expect(credit.byAccount.single.name, 'Maya Landers');
      expect(credit.byAccount.single.currentOwedMinor, 480);
      expect(credit.byAccount.single.availableCreditMinor, 1199520);
      expect(credit.categories.map((c) => c.name), contains('Groceries'));
    });

    test(
      'reports pull per-day budgetMinor and snapshotted projections from dailyBudgetDays while keeping rollups for actuals',
      () {
        final targetDay = DateTime(2026, 12, 27);
        final today = DateTime(2026, 12, 28);
        const food = LedgerAccount(
          uuid: 'exp-food',
          accountGroupUuid: 'grp-exp',
          name: 'Food',
          nature: AccountNature.expense,
          currencyCode: 'PHP',
        );
        const cash = LedgerAccount(
          uuid: 'acc-cash',
          accountGroupUuid: 'grp-cash',
          name: 'Cash',
          nature: AccountNature.asset,
          currencyCode: 'PHP',
        );
        final rollups = [
          const DailyRollupBucket(
            date: '2026-12-27',
            currencyCode: 'PHP',
            accountUuid: 'exp-food',
            paymentAccountUuid: 'acc-cash',
            expenseMinor: 35000,
            entryCount: 1,
          ),
        ];
        final dailyBudgetDays = {
          '2026-12-27': DailyBudgetDay(
            uuid: '2026-12-27_PHP',
            date: '2026-12-27',
            currencyCode: 'PHP',
            budgetMinor: 30000,
            userLimitMinor: 50000,
            budgetSource: DailyBudgetSource.manualOverride,
            actualSpendMinor: 35000,
            projectedSpendMinor: 42000,
            projectedEndingCashMinor: 950000,
          ),
        };

        final daily = ReportCalculator.buildDailyReport(
          date: targetDay,
          today: today,
          currencyCode: 'PHP',
          dailyLimitMinor: 90000, // Must NOT override dailyBudgetDays['2026-12-27']
          dailyBudgetDays: dailyBudgetDays,
          rollups: rollups,
          baselineRollups: rollups,
          accounts: const [food, cash],
          merchants: const [],
          schedules: const [],
          occurrences: const [],
          cadences: const [],
        );
        expect(daily.dailyLimitMinor, 30000);
        expect(daily.actualDiscretionaryMinor, 35000);
        expect(daily.isOverDailyLimit, isTrue);
        expect(daily.snapshottedProjectedSpendMinor, 42000);
        expect(daily.snapshottedProjectedEndingCashMinor, 950000);

        final adherence = ReportCalculator.buildDailyLimitAdherenceReport(
          today: today,
          endDate: targetDay,
          windowDays: 1,
          currencyCode: 'PHP',
          currentDailyLimitMinor: 90000,
          dailyBudgetDays: dailyBudgetDays,
          rollups: rollups,
        );
        expect(adherence.days.single.limitMinor, 30000);
        expect(adherence.days.single.spentMinor, 35000);
        expect(adherence.days.single.isOverLimit, isTrue);
      },
    );
  });
}
