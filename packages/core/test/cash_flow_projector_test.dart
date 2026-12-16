// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('CashFlowProjector', () {
    final asOf = DateTime(2026, 12, 16); // Wed Dec 16, 2026

    const monthlyCadence = ScheduleCadence(
      uuid: 'cad_monthly',
      name: 'Monthly',
      intervalUnit: CadenceIntervalUnit.month,
      intervalCount: 1,
    );

    const profile = PayrollProfile(
      uuid: 'prof_1',
      employerName: 'Acme Corp',
      firstPaydayDay: 10,
      secondPaydayDay: 25,
      basicPayPerCutoffMinor: 2500000, // ₱25,000/cutoff -> ₱50,000/mo base
    );

    test('partial first month counts remaining days & only future paydays', () {
      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 5000000, // ₱50,000
          latestCompletedPayslipNetMinor: 2200000, // ₱22,000/cutoff
          payrollProfile: profile,
          scenario: const ProjectionScenario(
            horizonMonths: 3,
            variableMode: VariableSpendMode.flatDaily,
            flatDailyCapMinor: 50000, // ₱500/day
          ),
        ),
      );

      expect(result.buckets.length, 3);

      // Dec 17..31 = 15 remaining days; only Dec 25 payday is after Dec 16.
      final dec = result.buckets[0];
      expect(dec.monthKey, '2026-12');
      expect(dec.isPartialFirstMonth, isTrue);
      expect(dec.totalDays, 15);
      expect(dec.regularIncomeMinor, 2200000);
      expect(dec.variableSpendMinor, 15 * 50000);
      expect(dec.endingCashMinor, 5000000 + 2200000 - (15 * 50000));

      // Jan 2027: 31 days, both 10th and 25th paydays.
      final jan = result.buckets[1];
      expect(jan.monthKey, '2027-01');
      expect(jan.isPartialFirstMonth, isFalse);
      expect(jan.totalDays, 31);
      expect(jan.regularIncomeMinor, 4400000);
      expect(jan.variableSpendMinor, 31 * 50000);
    });

    test('weekdaySplit counts exact high/low weekdays per month', () {
      // Dec 17..31, 2026:
      // 17 Thu (H), 18 Fri (H), 19 Sat (L), 20 Sun (L), 21 Mon (L),
      // 22 Tue (H), 23 Wed (H), 24 Thu (H), 25 Fri (H), 26 Sat (L),
      // 27 Sun (L), 28 Mon (L), 29 Tue (H), 30 Wed (H), 31 Thu (H)
      // Total = 15, High (Tue-Fri) = 9, Low (Sat-Mon) = 6
      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 1000000,
          scenario: const ProjectionScenario(
            horizonMonths: 3,
            variableMode: VariableSpendMode.weekdaySplit,
            highDayCapMinor: 70000, // ₱700
            lowDayCapMinor: 20000, // ₱200
          ),
        ),
      );

      final dec = result.buckets[0];
      expect(dec.totalDays, 15);
      expect(dec.highDays, 9);
      expect(dec.lowDays, 6);
      expect(dec.variableSpendMinor, (9 * 70000) + (6 * 20000));
    });

    test('historicalPace and flatMonthly modes compute expected spend', () {
      final paceResult = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 1000000,
          runRate: const VariableSpendRunRate(
            totalExpenseMinor: 900000, // ₱9,000 over 15 elapsed days = ₱600/day
            elapsedDays: 15,
            lookbackDays: 30,
          ),
          scenario: const ProjectionScenario(
            horizonMonths: 3,
            variableMode: VariableSpendMode.historicalPace,
          ),
        ),
      );
      expect(paceResult.dailyRunRateMinor, 60000);
      expect(paceResult.buckets[0].variableSpendMinor, 15 * 60000);

      final flatMonthlyResult = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 1000000,
          scenario: const ProjectionScenario(
            horizonMonths: 3,
            variableMode: VariableSpendMode.flatMonthly,
            flatMonthlyCapMinor: 3100000, // ₱31,000/month
          ),
        ),
      );
      // Prorated 15/31 of ₱31,000 = ₱15,000
      expect(flatMonthlyResult.buckets[0].variableSpendMinor, 1500000);
      expect(flatMonthlyResult.buckets[1].variableSpendMinor, 3100000);
    });

    test('expands static bills with FX conversion and flags final loan payment', () {
      final usdBill = LedgerSchedule(
        uuid: 'sched_usd',
        name: 'Cloud Hosting',
        kind: ScheduleKind.bill,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: 'cad_monthly',
        nextRunDate: '2026-12-20',
        templateJson: const ScheduleTemplate(
          amountMinor: 1000, // $10.00
          currencyCode: 'USD',
        ).toJsonString(),
      );

      final loan = LedgerSchedule(
        uuid: 'sched_loan',
        name: 'Laptop Installment',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        nextRunDate: '2026-12-28',
        templateJson: const ScheduleTemplate(amountMinor: 500000).toJsonString(),
      );

      final occs = [
        const ScheduleOccurrence(
          uuid: 'occ_1',
          scheduleUuid: 'sched_loan',
          sequence: 1,
          dueDate: '2026-12-28',
          amountMinor: 500000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        ),
        const ScheduleOccurrence(
          uuid: 'occ_2',
          scheduleUuid: 'sched_loan',
          sequence: 2,
          dueDate: '2027-01-28',
          amountMinor: 500000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        ),
      ];

      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          fxRates: const {'USD->PHP': 58.0},
          ledgerLiquidCashMinor: 2000000,
          activeSchedules: [usdBill, loan],
          cadences: const [monthlyCadence],
          occurrences: occs,
          scenario: const ProjectionScenario(
            horizonMonths: 3,
            variableMode: VariableSpendMode.flatDaily,
            flatDailyCapMinor: 0,
          ),
        ),
      );

      // Dec: $10 * 58 = ₱580 (58000 minor)
      expect(result.buckets[0].fixedBillsMinor, 58000);
      expect(result.buckets[0].loansInstallmentsMinor, 500000);
      final decLoanItem = result.buckets[0].lineItems
          .firstWhere((i) => i.kind == ForecastLineItemKind.loanInstallment);
      expect(decLoanItem.isFinalLoanPayment, isFalse);

      // Jan: occ_2 is final
      expect(result.buckets[1].fixedBillsMinor, 58000);
      expect(result.buckets[1].loansInstallmentsMinor, 500000);
      final janLoanItem = result.buckets[1].lineItems
          .firstWhere((i) => i.kind == ForecastLineItemKind.loanInstallment);
      expect(janLoanItem.isFinalLoanPayment, isTrue);
    });

    test('What-If percent of base salary and netPayPerCutoffOverrideMinor work', () {
      final bonus = ProjectionAdjustment(
        uuid: 'adj_bonus',
        title: 'Mid-Year Bonus',
        direction: AdjustmentDirection.inflow,
        targetDate: '2027-01-15',
        amountMode: AdjustmentAmountMode.percentOfBaseSalary,
        percentBps: 5000, // 50% of ₱50,000 = ₱25,000
      );

      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 1000000,
          latestCompletedPayslipNetMinor: 9999999, // inflated bonus payslip
          payrollProfile: profile, // base monthly = 50,000
          adjustments: [bonus],
          scenario: const ProjectionScenario(
            horizonMonths: 3,
            netPayPerCutoffOverrideMinor: 2000000, // overridden to ₱20,000
            variableMode: VariableSpendMode.flatDaily,
            flatDailyCapMinor: 0,
          ),
        ),
      );

      expect(result.isNetPayOverridden, isTrue);
      expect(result.effectiveNetPayPerCutoffMinor, 2000000);
      expect(result.effectiveBaseSalaryMonthlyMinor, 5000000);
      expect(result.buckets[1].regularIncomeMinor, 4000000);
      expect(result.buckets[1].whatIfInflowsMinor, 2500000);
    });

    test('Auto Break-Even Solver finds exact max cap for flatDaily and weekdaySplit', () {
      // Opening ₱10,000, no income, 3 months: 15 + 31 + 28 = 74 days
      // Max flat daily cap = 1,000,000 ~/ 74 = 13,513 minor
      final flatResult = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 1000000,
          scenario: const ProjectionScenario(
            horizonMonths: 3,
            variableMode: VariableSpendMode.flatDaily,
            flatDailyCapMinor: 50000,
          ),
        ),
      );

      expect(flatResult.breakEven.isFeasible, isTrue);
      expect(flatResult.breakEven.isWeekdaySplitHighCap, isFalse);
      expect(flatResult.breakEven.dailyCapMinor, 1000000 ~/ 74);
      expect(flatResult.buckets.last.breakEvenEndingCashMinor, greaterThanOrEqualTo(0));

      // Weekday split: hold lowDayCap = 5,000 minor, solve for highDayCap
      final splitResult = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 1000000,
          scenario: const ProjectionScenario(
            horizonMonths: 3,
            variableMode: VariableSpendMode.weekdaySplit,
            highDayCapMinor: 70000,
            lowDayCapMinor: 5000,
          ),
        ),
      );

      expect(splitResult.breakEven.isFeasible, isTrue);
      expect(splitResult.breakEven.isWeekdaySplitHighCap, isTrue);
      for (final b in splitResult.buckets) {
        expect(b.breakEvenEndingCashMinor, greaterThanOrEqualTo(0));
      }
    });

    test('Auto Break-Even Solver reports infeasible when fixed outflows exceed cash', () {
      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 100000, // ₱1,000
          activeSchedules: [
            LedgerSchedule(
              uuid: 'sched_big',
              name: 'Rent',
              kind: ScheduleKind.bill,
              timingMode: ScheduleTimingMode.staticTiming,
              cadenceUuid: 'cad_monthly',
              nextRunDate: '2026-12-20',
              templateJson: const ScheduleTemplate(amountMinor: 500000).toJsonString(),
            ),
          ],
          cadences: const [monthlyCadence],
          scenario: const ProjectionScenario(horizonMonths: 3),
        ),
      );

      expect(result.breakEven.isFeasible, isFalse);
      expect(result.breakEven.dailyCapMinor, 0);
      expect(result.hasNegativeTrough, isTrue);
    });
  });

  group('ReportGlance.forForecast', () {
    final asOf = DateTime(2026, 12, 16);

    const monthlyCadence = ScheduleCadence(
      uuid: 'cad_monthly',
      name: 'Monthly',
      intervalUnit: CadenceIntervalUnit.month,
      intervalCount: 1,
    );

    const profile = PayrollProfile(
      uuid: 'prof_1',
      employerName: 'Acme Corp',
      firstPaydayDay: 10,
      secondPaydayDay: 25,
      basicPayPerCutoffMinor: 2500000,
    );

    test('returns onTrack verdict when balance stays comfortably positive', () {
      const scenario = ProjectionScenario(
        horizonMonths: 3,
        variableMode: VariableSpendMode.flatDaily,
        flatDailyCapMinor: 30000, // ₱300/day
      );
      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 5000000, // ₱50,000
          latestCompletedPayslipNetMinor: 2500000, // ₱25,000/cutoff
          payrollProfile: profile,
          scenario: scenario,
        ),
      );

      final verdict = ReportGlance.forForecast(result, scenario);
      expect(verdict.status, ReportHealthStatus.onTrack);
      expect(verdict.badge, 'On track');
      expect(verdict.headline, contains('next 3 months'));
      expect(verdict.detail, contains('/day without running short'));
    });

    test('returns watchOut verdict when buffer is tight above zero', () {
      // Opening ₱20,000, no income, 3 months = 74 days at ₱250/day = ₱18,500 spend -> ₱1,500 left (< 25% of expenses & < 75% of opening)
      const scenario = ProjectionScenario(
        horizonMonths: 3,
        variableMode: VariableSpendMode.flatDaily,
        flatDailyCapMinor: 25000,
      );
      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 2000000,
          scenario: scenario,
        ),
      );

      final verdict = ReportGlance.forForecast(result, scenario);
      expect(verdict.status, ReportHealthStatus.watchOut);
      expect(verdict.badge, 'Tight month ahead');
      expect(verdict.headline, contains('cash gets tight'));
      expect(verdict.detail, contains('Safe daily limit'));
    });

    test('returns overBudget Balance runs short when feasible but overspending', () {
      const scenario = ProjectionScenario(
        horizonMonths: 3,
        variableMode: VariableSpendMode.weekdaySplit,
        highDayCapMinor: 100000, // ₱1,000/day
        lowDayCapMinor: 5000, // ₱50/day
      );
      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 1000000, // ₱10,000
          scenario: scenario,
        ),
      );

      expect(result.breakEven.isFeasible, isTrue);
      expect(result.hasNegativeTrough, isTrue);

      final verdict = ReportGlance.forForecast(result, scenario);
      expect(verdict.status, ReportHealthStatus.overBudget);
      expect(verdict.badge, 'Balance runs short');
      expect(verdict.headline, contains('dips to'));
      expect(verdict.detail, contains('Keeping busy days under'));
    });

    test('returns overBudget Shortfall ahead when bills exceed cash and income', () {
      const scenario = ProjectionScenario(horizonMonths: 3);
      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 100000, // ₱1,000
          activeSchedules: [
            LedgerSchedule(
              uuid: 'sched_big',
              name: 'Rent',
              kind: ScheduleKind.bill,
              timingMode: ScheduleTimingMode.staticTiming,
              cadenceUuid: 'cad_monthly',
              nextRunDate: '2026-12-20',
              templateJson:
                  const ScheduleTemplate(amountMinor: 500000).toJsonString(),
            ),
          ],
          cadences: const [monthlyCadence],
          scenario: scenario,
        ),
      );

      expect(result.breakEven.isFeasible, isFalse);

      final verdict = ReportGlance.forForecast(result, scenario);
      expect(verdict.status, ReportHealthStatus.overBudget);
      expect(verdict.badge, 'Shortfall ahead');
      expect(verdict.headline, contains('bills and loans exceed'));
      expect(verdict.detail, contains('starting numbers'));
    });
  });
}
