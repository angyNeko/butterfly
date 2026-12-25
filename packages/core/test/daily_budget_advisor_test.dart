// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('DailyBudgetAdvisor', () {
    const monthlyCadence = ScheduleCadence(
      uuid: 'cad-monthly',
      name: 'Monthly',
      intervalUnit: CadenceIntervalUnit.month,
      intervalCount: 1,
    );

    GranularForecastResult buildGranular({
      required DateTime asOfDate,
      int liquidCashMinor = 1500000,
      int netPayPerCutoffMinor = 1500000,
      List<LedgerSchedule> schedules = const [],
      ProjectionScenario scenario = const ProjectionScenario(
        horizonMonths: 3,
        variableMode: VariableSpendMode.flatDaily,
        flatDailyCapMinor: 40000,
        firstPaydayDay: 10,
        secondPaydayDay: 25,
      ),
    }) {
      final monthly = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOfDate,
          ledgerLiquidCashMinor: liquidCashMinor,
          latestCompletedPayslipNetMinor: netPayPerCutoffMinor,
          activeSchedules: schedules,
          cadences: const [monthlyCadence],
          scenario: scenario,
        ),
      );
      return GranularCashForecastProjector.projectFromMonthly(
        monthly: monthly,
        scenario: scenario,
      );
    }

    test('5:00 AM cycle cutoff keeps 12:30 AM OT on previous day and flips at 5:00 AM', () {
      // 12:30 AM on Dec 26 (OT midnight) -> still Dec 25 cycle, does not prompt.
      final otMidnight = DateTime(2026, 12, 26, 0, 30);
      expect(
        DailyBudgetAdvisor.budgetCycleIsoDate(otMidnight, resetHour: 5),
        '2026-12-25',
      );

      final granular = buildGranular(asOfDate: DateTime(2026, 12, 26));
      const prefs = AppPreferences(
        dailySpendLimitMinor: 50000,
        dailyLimitResetHour: 5,
        lastDailyLimitConfirmedCycleDate: '2026-12-25',
      );

      final before5am = DailyBudgetAdvisor.compute(
        granular: granular,
        prefs: prefs,
        now: otMidnight,
        spentTodayMinor: 0,
        spentThisWeekMinor: 0,
        spentThisMonthMinor: 0,
      );
      expect(before5am.isBeforeResetCutoff, isTrue);
      expect(before5am.cycleIsoDate, '2026-12-25');
      expect(before5am.needsConfirmation, isFalse);

      // 5:00 AM on Dec 26 -> new cycle starts, prompts once!
      final at5am = DailyBudgetAdvisor.compute(
        granular: granular,
        prefs: prefs,
        now: DateTime(2026, 12, 26, 5, 0),
        spentTodayMinor: 0,
        spentThisWeekMinor: 0,
        spentThisMonthMinor: 0,
      );
      expect(at5am.isBeforeResetCutoff, isFalse);
      expect(at5am.cycleIsoDate, '2026-12-26');
      expect(at5am.needsConfirmation, isTrue);

      // Once confirmed for 2026-12-26 -> does not prompt again today!
      final confirmed = DailyBudgetAdvisor.compute(
        granular: granular,
        prefs: prefs.copyWith(lastDailyLimitConfirmedCycleDate: '2026-12-26'),
        now: DateTime(2026, 12, 26, 9, 15),
        spentTodayMinor: 0,
        spentThisWeekMinor: 0,
        spentThisMonthMinor: 0,
      );
      expect(confirmed.isConfirmedForCycle, isTrue);
      expect(confirmed.needsConfirmation, isFalse);
    });

    test('silent days (Mon & Sat = ₱0) suggest ₱0 and give active days full safe headroom', () {
      const bill = LedgerSchedule(
        uuid: 'sched-big',
        name: 'Mid-Month Bills',
        kind: ScheduleKind.bill,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: 'cad-monthly',
        nextRunDate: '2027-01-16',
        templateJson:
            '{"kind":"expense","amount_minor":2400000,"currency_code":"PHP"}',
        active: true,
      );

      // Jan 2, 2027 is Saturday (Silent = ₱0). Jan 5, 2027 is Tuesday (Active).
      const silentProfile = <int, int>{
        DateTime.monday: 0,
        DateTime.tuesday: 40000,
        DateTime.wednesday: 40000,
        DateTime.thursday: 40000,
        DateTime.friday: 40000,
        DateTime.saturday: 0,
        DateTime.sunday: 20000,
      };
      const prefsWithSilent = AppPreferences(
        dailySpendLimitMinor: 40000,
        weekdayBudgetCapsMinor: silentProfile,
        dailyLimitResetHour: 5,
      );
      const prefsAllActive = AppPreferences(
        dailySpendLimitMinor: 40000,
        weekdayBudgetCapsMinor: {
          DateTime.monday: 40000,
          DateTime.tuesday: 40000,
          DateTime.wednesday: 40000,
          DateTime.thursday: 40000,
          DateTime.friday: 40000,
          DateTime.saturday: 40000,
          DateTime.sunday: 20000,
        },
        dailyLimitResetHour: 5,
      );

      // Saturday (silent day) -> suggests ₱0!
      final satGranular = buildGranular(
        asOfDate: DateTime(2027, 1, 2),
        liquidCashMinor: 1200000,
        netPayPerCutoffMinor: 1500000,
        schedules: const [bill],
      );
      final satResult = DailyBudgetAdvisor.compute(
        granular: satGranular,
        prefs: prefsWithSilent,
        now: DateTime(2027, 1, 2, 8, 0),
        spentTodayMinor: 0,
        spentThisWeekMinor: 0,
        spentThisMonthMinor: 0,
      );
      expect(satResult.isSilentDay, isTrue);
      expect(satResult.suggestedTodayLimitMinor, 0);
      expect(satResult.silentWeekdayCount, 2);

      // Tuesday (active day): having Mon/Sat silent yields a HIGHER safe max
      // on Tuesday than paying for Mon/Sat too!
      final tueGranular = buildGranular(
        asOfDate: DateTime(2027, 1, 5),
        liquidCashMinor: 1200000,
        netPayPerCutoffMinor: 1500000,
        schedules: const [bill],
      );
      final tueWithSilent = DailyBudgetAdvisor.compute(
        granular: tueGranular,
        prefs: prefsWithSilent,
        now: DateTime(2027, 1, 5, 8, 0),
        spentTodayMinor: 0,
        spentThisWeekMinor: 0,
        spentThisMonthMinor: 0,
      );
      final tueAllActive = DailyBudgetAdvisor.compute(
        granular: tueGranular,
        prefs: prefsAllActive,
        now: DateTime(2027, 1, 5, 8, 0),
        spentTodayMinor: 0,
        spentThisWeekMinor: 0,
        spentThisMonthMinor: 0,
      );

      expect(tueWithSilent.isSilentDay, isFalse);
      expect(
        tueWithSilent.safeMaxTodayMinor,
        greaterThan(tueAllActive.safeMaxTodayMinor),
      );
      expect(tueWithSilent.weeklyBudget.budgetMinor, greaterThan(0));
      expect(
        tueWithSilent.monthlyBudget.budgetMinor,
        greaterThan(tueWithSilent.weeklyBudget.budgetMinor),
      );
    });

    test('keeps today suggested total limit stable as you spend throughout the day', () {
      const prefs = AppPreferences(
        dailySpendLimitMinor: 50000,
        weekdayBudgetCapsMinor: {
          1: 50000,
          2: 50000,
          3: 50000,
          4: 50000,
          5: 50000,
          6: 50000,
          7: 50000,
        },
        dailyLimitResetHour: 5,
      );
      const tightBill = LedgerSchedule(
        uuid: 'sched-tight',
        name: 'Tight Bill',
        kind: ScheduleKind.bill,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: 'cad-monthly',
        nextRunDate: '2027-01-16',
        templateJson:
            '{"kind":"expense","amount_minor":2200000,"currency_code":"PHP"}',
        active: true,
      );

      // 5 AM: cash = ₱10,000, spentToday = ₱0
      final morning = DailyBudgetAdvisor.compute(
        granular: buildGranular(
          asOfDate: DateTime(2027, 1, 5),
          liquidCashMinor: 1000000,
          schedules: const [tightBill],
        ),
        prefs: prefs,
        now: DateTime(2027, 1, 5, 5, 30),
        spentTodayMinor: 0,
        spentThisWeekMinor: 0,
        spentThisMonthMinor: 0,
      );

      // 11 AM: spent ₱150 today -> liquid cash is now ₱9,850, spentToday = ₱150
      final midday = DailyBudgetAdvisor.compute(
        granular: buildGranular(
          asOfDate: DateTime(2027, 1, 5),
          liquidCashMinor: 985000,
          schedules: const [tightBill],
        ),
        prefs: prefs,
        now: DateTime(2027, 1, 5, 11, 0),
        spentTodayMinor: 15000,
        spentThisWeekMinor: 15000,
        spentThisMonthMinor: 15000,
      );

      expect(
        midday.suggestedTodayLimitMinor,
        morning.suggestedTodayLimitMinor,
      );
      expect(midday.safeMaxTodayMinor, morning.safeMaxTodayMinor);
    });

    test('3-variable model separates User Limit, Suggested, and Actual Limit for Overspend Report', () {
      // Variable 1 (User Limit): Mon & Sat = ₱0, Tue–Fri = ₱400, Sun = ₱200
      const prefs = AppPreferences(
        dailySpendLimitMinor: 50000,
        weekdayBudgetCapsMinor: {
          DateTime.monday: 0,
          DateTime.tuesday: 40000,
          DateTime.wednesday: 40000,
          DateTime.thursday: 40000,
          DateTime.friday: 40000,
          DateTime.saturday: 0,
          DateTime.sunday: 20000,
        },
        // Dec 29 (Tue): approved suggested limit = ₱250 (Variable 3)
        // Dec 30 (Wed): NOT approved -> falls back to User Limit = ₱400
        // Dec 28 (Mon): NOT approved -> falls back to Silent User Limit = ₱0
        approvedDailyLimitsByDate: {'2026-12-29': 25000},
      );

      // Variable 1 (User Limit) is NEVER overwritten by approved limits:
      expect(prefs.userDailyLimitForDate(DateTime(2026, 12, 29)), 40000);
      expect(prefs.userDailyLimitForDate(DateTime(2026, 12, 28)), 0);

      // Variable 3 (Actual Limit): approved if present, else User Limit:
      expect(prefs.actualDailyLimitForDate(DateTime(2026, 12, 29)), 25000);
      expect(prefs.actualDailyLimitForDate(DateTime(2026, 12, 30)), 40000);
      expect(prefs.actualDailyLimitForDate(DateTime(2026, 12, 28)), 0);

      // Overspend Report evaluates EVERY day against Variable 3 (Actual Limit):
      final adherence = ReportCalculator.buildDailyLimitAdherenceReport(
        today: DateTime(2026, 12, 30),
        windowDays: 3, // Dec 28 (Mon), Dec 29 (Tue), Dec 30 (Wed)
        currencyCode: 'PHP',
        currentDailyLimitMinor: prefs.dailySpendLimitMinor,
        dailyLimitHistory: prefs.dailyLimitHistory,
        weekdayBudgetCapsMinor: prefs.weekdayBudgetCapsMinor,
        approvedDailyLimitsByDate: prefs.approvedDailyLimitsByDate,
        rollups: const [
          // Mon (Silent ₱0): spent ₱100 -> overspent by ₱100!
          DailyRollupBucket(
            date: '2026-12-28',
            accountUuid: 'cat-1',
            currencyCode: 'PHP',
            excludedFromDaily: false,
            expenseMinor: 10000,
            incomeMinor: 0,
            entryCount: 1,
          ),
          // Tue (Approved ₱250): spent ₱300 -> overspent by ₱50 (even though User Limit was ₱400!)
          DailyRollupBucket(
            date: '2026-12-29',
            accountUuid: 'cat-1',
            currencyCode: 'PHP',
            excludedFromDaily: false,
            expenseMinor: 30000,
            incomeMinor: 0,
            entryCount: 1,
          ),
          // Wed (Not approved -> User Limit ₱400): spent ₱350 -> on track!
          DailyRollupBucket(
            date: '2026-12-30',
            accountUuid: 'cat-1',
            currencyCode: 'PHP',
            excludedFromDaily: false,
            expenseMinor: 35000,
            incomeMinor: 0,
            entryCount: 1,
          ),
        ],
      );

      final mon = adherence.days[0];
      final tue = adherence.days[1];
      final wed = adherence.days[2];

      expect(mon.limitMinor, 0);
      expect(mon.isOverLimit, isTrue);
      expect(mon.overspendMinor, 10000);

      expect(tue.limitMinor, 25000);
      expect(tue.isOverLimit, isTrue);
      expect(tue.overspendMinor, 5000);

      expect(wed.limitMinor, 40000);
      expect(wed.isOverLimit, isFalse);
      expect(wed.savedMinor, 5000);
    });
  });
}
