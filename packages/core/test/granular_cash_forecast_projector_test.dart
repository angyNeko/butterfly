// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('GranularCashForecastProjector', () {
    const monthlyCadence = ScheduleCadence(
      uuid: 'cad-monthly',
      name: 'Monthly',
      intervalUnit: CadenceIntervalUnit.month,
      intervalCount: 1,
    );

    ForecastInputSnapshot buildSnapshot({
      DateTime? asOfDate,
      int liquidCashMinor = 4411321,
      int netPayPerCutoffMinor = 1789200,
      List<LedgerSchedule> schedules = const [],
      List<ScheduleCadence> cadences = const [monthlyCadence],
      List<ScheduleOccurrence> occurrences = const [],
      List<ExistingCardBalanceDue> cardBalances = const [],
      List<ProjectionAdjustment> adjustments = const [],
      VariableSpendRunRate runRate = const VariableSpendRunRate(
        totalExpenseMinor: 900000,
        elapsedDays: 30,
        lookbackDays: 30,
        weekdayAverageMinor: {
          1: 20000,
          2: 40000,
          3: 40000,
          4: 40000,
          5: 40000,
          6: 25000,
          7: 20000,
        },
        sampleCountsByWeekday: {1: 4, 2: 4, 3: 4, 4: 4, 5: 4, 6: 4, 7: 4},
      ),
      ProjectionScenario scenario = const ProjectionScenario(
        horizonMonths: 3,
        variableMode: VariableSpendMode.weekdaySplit,
        highDayCapMinor: 30000,
        lowDayCapMinor: 20000,
        firstPaydayDay: 10,
        secondPaydayDay: 25,
      ),
    }) {
      return ForecastInputSnapshot(
        asOfDate: asOfDate ?? DateTime(2026, 12, 25),
        ledgerLiquidCashMinor: liquidCashMinor,
        latestCompletedPayslipNetMinor: netPayPerCutoffMinor,
        activeSchedules: schedules,
        cadences: cadences,
        occurrences: occurrences,
        existingCardBalancesDue: cardBalances,
        runRate: runRate,
        scenario: scenario,
        adjustments: adjustments,
      );
    }

    test('reconciles month-end balances to exact centavo across all 5 modes', () {
      const bill = LedgerSchedule(
        uuid: 'sched-rent',
        name: 'Rent',
        kind: ScheduleKind.bill,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: 'cad-monthly',
        nextRunDate: '2027-01-15',
        templateJson:
            '{"kind":"expense","amount_minor":1200000,"currency_code":"PHP"}',
        active: true,
      );
      const cardDue = ExistingCardBalanceDue(
        accountUuid: 'cc-1',
        accountName: 'Visa',
        dueDate: '2026-12-25', // Due today -> carried into Day 1
        amountMinor: 250000,
      );

      for (final mode in VariableSpendMode.values) {
        final scenario = ProjectionScenario(
          horizonMonths: 3,
          variableMode: mode,
          flatDailyCapMinor: 35000,
          flatMonthlyCapMinor: 1000000,
          highDayCapMinor: 40000,
          lowDayCapMinor: 20000,
          firstPaydayDay: 10,
          secondPaydayDay: 25,
        );
        final monthly = CashFlowProjector.project(
          buildSnapshot(
            schedules: const [bill],
            cardBalances: const [cardDue],
            scenario: scenario,
          ),
        );
        final granular = GranularCashForecastProjector.projectFromMonthly(
          monthly: monthly,
          scenario: scenario,
          appDailyLimitMinor: 40000,
        );

        expect(granular.days, isNotEmpty, reason: 'mode=$mode');
        expect(granular.weeks, isNotEmpty, reason: 'mode=$mode');

        // Verify every month-end matches MonthlyForecastBucket identically.
        for (final bucket in monthly.buckets) {
          final monthDays = granular.days
              .where((d) => d.monthKey == bucket.monthKey)
              .toList();
          expect(monthDays.length, bucket.totalDays, reason: 'mode=$mode');
          if (monthDays.isEmpty) continue;

          final lastDay = monthDays.last;
          expect(
            lastDay.endingCashMinor,
            bucket.endingCashMinor,
            reason: 'endingCash mismatch for ${bucket.monthKey} in mode=$mode',
          );
          expect(
            lastDay.fixedOnlyEndingCashMinor,
            bucket.fixedOnlyEndingCashMinor,
            reason: 'fixedOnly mismatch for ${bucket.monthKey} in mode=$mode',
          );
          final sumVar = monthDays.fold<int>(
            0,
            (s, d) => s + d.plannedVariableSpendMinor,
          );
          expect(
            sumVar,
            bucket.variableSpendMinor,
            reason:
                'variableSpend mismatch for ${bucket.monthKey} in mode=$mode',
          );
        }

        // Verify weekly totals sum to daily totals.
        final totalDaysInWeeks =
            granular.weeks.fold<int>(0, (s, w) => s + w.totalDays);
        expect(totalDaysInWeeks, granular.days.length);
        expect(
          granular.weeks.last.endingCashMinor,
          granular.days.last.endingCashMinor,
        );
      }
    });

    test(
      'detects hidden mid-month dip under monthly safe limit and solves tighter true daily cap',
      () {
        // Opening cash = ₱10,000, semi-monthly payday 10th & 25th of ₱15,000 each
        // (₱30,000/mo). Heavy bills land on the 16th (₱22,000), BEFORE the 25th
        // payday! Month-end looks healthy (+₱8,000 surplus before daily spend),
        // yet on Jan 16–24 cash dips negative if spending follows the monthly safe cap!
        const bigMidMonthBill = LedgerSchedule(
          uuid: 'sched-big',
          name: 'Mid-month Bills',
          kind: ScheduleKind.bill,
          timingMode: ScheduleTimingMode.staticTiming,
          cadenceUuid: 'cad-monthly',
          nextRunDate: '2027-01-16',
          templateJson:
              '{"kind":"expense","amount_minor":2200000,"currency_code":"PHP"}',
          active: true,
        );

        const scenario = ProjectionScenario(
          horizonMonths: 3,
          variableMode: VariableSpendMode.flatDaily,
          flatDailyCapMinor: 30000, // ₱300/day
          firstPaydayDay: 10,
          secondPaydayDay: 25,
        );

        final monthly = CashFlowProjector.project(
          buildSnapshot(
            asOfDate: DateTime(2026, 12, 31),
            liquidCashMinor: 1000000, // ₱10,000
            netPayPerCutoffMinor: 1500000, // ₱15,000
            schedules: const [bigMidMonthBill],
            scenario: scenario,
          ),
        );

        final granular = GranularCashForecastProjector.projectFromMonthly(
          monthly: monthly,
          scenario: scenario,
          appDailyLimitMinor: 30000,
        );

        final adj = granular.limitAdjustment;

        // Monthly safe limit looks generous because month-end has the 25th payday!
        expect(adj.monthlySafe.isFeasible, isTrue);
        // Mid-month on Jan 16-24, even following the monthly safe limit dips < 0!
        expect(adj.monthlySafeHasHiddenMidMonthDip, isTrue);
        expect(adj.monthlySafeLowestDailyCashMinor, lessThan(0));

        // True Daily Safe Limit MUST be strictly tighter than Monthly Safe Limit.
        expect(adj.dailySafe.isFeasible, isTrue);
        expect(
          adj.dailySafe.dailyCapMinor,
          lessThan(adj.monthlySafe.dailyCapMinor),
        );
        expect(adj.dailyDeltaVsMonthlySafeMinor, lessThan(0));
        expect(adj.weeklyDeltaVsMonthlySafeMinor, lessThan(0));

        // Under the True Daily Safe Limit, EVERY SINGLE DAY stays >= 0!
        for (final day in granular.days) {
          expect(
            day.dailySafeEndingCashMinor,
            greaterThanOrEqualTo(0),
            reason: 'dailySafe dipped negative on ${day.isoDate}',
          );
        }

        // Under the Weekly Safe Limit, EVERY WEEK-END stays >= 0!
        for (final week in granular.weeks) {
          expect(
            week.weeklySafeEndingCashMinor,
            greaterThanOrEqualTo(0),
            reason: 'weeklySafe dipped negative at end of ${week.label}',
          );
        }

        // At least one week is flagged as breaking the monthly safe limit.
        expect(granular.monthlySafeNegativeWeekCount, greaterThan(0));
        expect(
          granular.weeks.any((w) => w.breaksMonthlySafeLimit),
          isTrue,
        );

        final verdict = ReportGlance.forGranularForecast(granular);
        expect(
          verdict.status,
          anyOf(ReportHealthStatus.overBudget, ReportHealthStatus.watchOut),
        );
      },
    );

    test(
      'computes uniform fallback cap when weekdaySplit quiet-day cap is infeasible',
      () {
        const bill = LedgerSchedule(
          uuid: 'sched-b',
          name: 'Rent',
          kind: ScheduleKind.bill,
          timingMode: ScheduleTimingMode.staticTiming,
          cadenceUuid: 'cad-monthly',
          nextRunDate: '2027-01-05',
          templateJson:
              '{"kind":"expense","amount_minor":450000,"currency_code":"PHP"}',
          active: true,
        );
        // Opening cash ₱5,000, bill ₱4,500 on Jan 5 -> only ₱500 left for 5 days
        // (₱100/day uniform works, but quiet-day cap = ₱300/day is infeasible!).
        const scenario = ProjectionScenario(
          horizonMonths: 3,
          variableMode: VariableSpendMode.weekdaySplit,
          highDayCapMinor: 50000,
          lowDayCapMinor: 30000, // ₱300 quiet days -> exceeds ₱500
          firstPaydayDay: 10,
          secondPaydayDay: 25,
        );

        final monthly = CashFlowProjector.project(
          buildSnapshot(
            asOfDate: DateTime(2026, 12, 31),
            liquidCashMinor: 500000,
            netPayPerCutoffMinor: 2000000,
            schedules: const [bill],
            scenario: scenario,
          ),
        );
        final granular = GranularCashForecastProjector.projectFromMonthly(
          monthly: monthly,
          scenario: scenario,
        );

        final adj = granular.limitAdjustment;
        expect(adj.dailySafe.isFeasible, isFalse);
        expect(adj.hasFeasibleUniformDailyCap, isTrue);
        expect(adj.needsUniformFallback, isTrue);
        // ₱500 left after Jan 5 bill must last 9 days through Jan 9 (before Jan 10 payday):
        // 50000 ~/ 9 = 5555 minor (₱55.55/day).
        expect(adj.dailyUniformFallbackCapMinor, 5555);
        expect(adj.recommendedDailyCapMinor, 5555);

        for (final d in granular.days) {
          expect(d.dailySafeEndingCashMinor, greaterThanOrEqualTo(0));
        }

        final verdict = ReportGlance.forGranularForecast(granular);
        expect(verdict.badge, 'Lower all days');
      },
    );

    test('reports unrecoverable fixed-only shortfall before payday', () {
      const hugeBill = LedgerSchedule(
        uuid: 'sched-huge',
        name: 'Huge Bill',
        kind: ScheduleKind.bill,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: 'cad-monthly',
        nextRunDate: '2027-01-03',
        templateJson:
            '{"kind":"expense","amount_minor":800000,"currency_code":"PHP"}',
        active: true,
      );

      const scenario = ProjectionScenario(
        horizonMonths: 3,
        variableMode: VariableSpendMode.flatDaily,
        flatDailyCapMinor: 20000,
        firstPaydayDay: 10,
        secondPaydayDay: 25,
      );

      final monthly = CashFlowProjector.project(
        buildSnapshot(
          asOfDate: DateTime(2026, 12, 31),
          liquidCashMinor: 300000, // ₱3,000 vs ₱8,000 bill on Jan 3 -> -₱5,000!
          netPayPerCutoffMinor: 2000000,
          schedules: const [hugeBill],
          scenario: scenario,
        ),
      );
      final granular = GranularCashForecastProjector.projectFromMonthly(
        monthly: monthly,
        scenario: scenario,
      );

      expect(granular.limitAdjustment.hasFeasibleUniformDailyCap, isFalse);
      expect(granular.limitAdjustment.lowestFixedOnlyCashMinor, -500000);
      expect(granular.limitAdjustment.lowestFixedOnlyIsoDate, '2027-01-03');

      final verdict = ReportGlance.forGranularForecast(granular);
      expect(verdict.status, ReportHealthStatus.overBudget);
      expect(verdict.badge, 'Mid-month shortfall');
    });

    test('respects configured weekStartDay (Monday vs Sunday)', () {
      const scenario = ProjectionScenario(
        horizonMonths: 3,
        variableMode: VariableSpendMode.flatDaily,
        flatDailyCapMinor: 20000,
      );
      final monthly = CashFlowProjector.project(
        buildSnapshot(asOfDate: DateTime(2026, 12, 25), scenario: scenario),
      );

      final monResult = GranularCashForecastProjector.projectFromMonthly(
        monthly: monthly,
        scenario: scenario,
        weekStartDay: DateTime.monday,
      );
      final sunResult = GranularCashForecastProjector.projectFromMonthly(
        monthly: monthly,
        scenario: scenario,
        weekStartDay: DateTime.sunday,
      );

      // Dec 26 2026 is Saturday:
      // - Monday-start week: Dec 26–27 (2 days: Sat, Sun), next starts Mon Dec 28
      // - Sunday-start week: Dec 26 only (1 day: Sat), next starts Sun Dec 27
      expect(monResult.weeks.first.totalDays, 2);
      expect(monResult.weeks[1].startDate.weekday, DateTime.monday);

      expect(sunResult.weeks.first.totalDays, 1);
      expect(sunResult.weeks[1].startDate.weekday, DateTime.sunday);
    });
  });
}
