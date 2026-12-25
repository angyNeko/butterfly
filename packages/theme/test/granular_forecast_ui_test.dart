// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  GranularForecastResult buildMidMonthDipResult() {
    const monthlyCadence = ScheduleCadence(
      uuid: 'cad-m',
      name: 'Monthly',
      intervalUnit: CadenceIntervalUnit.month,
      intervalCount: 1,
    );
    const bigBill = LedgerSchedule(
      uuid: 'sched-big',
      name: 'Mid-Month Bills',
      kind: ScheduleKind.bill,
      timingMode: ScheduleTimingMode.staticTiming,
      cadenceUuid: 'cad-m',
      nextRunDate: '2027-01-16',
      templateJson:
          '{"kind":"expense","amount_minor":2200000,"currency_code":"PHP"}',
      active: true,
    );
    const scenario = ProjectionScenario(
      horizonMonths: 3,
      variableMode: VariableSpendMode.flatDaily,
      flatDailyCapMinor: 30000,
      firstPaydayDay: 10,
      secondPaydayDay: 25,
    );
    final monthly = CashFlowProjector.project(
      ForecastInputSnapshot(
        asOfDate: DateTime(2026, 12, 31),
        ledgerLiquidCashMinor: 1000000,
        latestCompletedPayslipNetMinor: 1500000,
        activeSchedules: const [bigBill],
        cadences: const [monthlyCadence],
        scenario: scenario,
      ),
    );
    return GranularCashForecastProjector.projectFromMonthly(
      monthly: monthly,
      scenario: scenario,
      appDailyLimitMinor: 30000,
    );
  }

  testWidgets(
    'renders Weekly & Daily forecast KPIs, Safe Limit Guide, chart, and breakdowns',
    (tester) async {
      final result = buildMidMonthDipResult();
      final verdict = ReportGlance.forGranularForecast(result);
      var appliedScenario = false;
      var appliedAppLimit = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: ListView(
              children: [
                ForecastVerdictBanner(verdict: verdict, isWide: false),
                const SizedBox(height: 12),
                GranularForecastKpiStrip(result: result, isWide: false),
                const SizedBox(height: 12),
                LimitAdjustmentGuideCard(
                  result: result,
                  onApplySafeLimitToScenario: () => appliedScenario = true,
                  onApplySafeLimitToAppPrefs: () => appliedAppLimit = true,
                ),
                const SizedBox(height: 12),
                GranularCashForecastChart(
                  result: result,
                  granularity: GranularForecastGranularity.weekly,
                ),
                const SizedBox(height: 12),
                WeeklyForecastBreakdownTable(result: result),
                const SizedBox(height: 12),
                DailyForecastBreakdownTable(result: result),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lowest Day'), findsOneWidget);
      expect(find.text('vs. Monthly Safe'), findsOneWidget);
      expect(find.text('Safe Limit Adjustment Guide'), findsOneWidget);
      expect(find.text('Monthly Cash Forecast Safe Limit'), findsOneWidget);

      final applyBtn = find.text('Apply Safe Cap to Forecast');
      await tester.scrollUntilVisible(applyBtn, 200);
      await tester.ensureVisible(applyBtn);
      await tester.pumpAndSettle();
      await tester.tap(applyBtn);
      await tester.pumpAndSettle();
      expect(appliedScenario, isTrue);

      final appLimitBtn = find.textContaining('Set App Limit to');
      if (appLimitBtn.evaluate().isNotEmpty) {
        await tester.ensureVisible(appLimitBtn);
        await tester.pumpAndSettle();
        await tester.tap(appLimitBtn);
        await tester.pumpAndSettle();
        expect(appliedAppLimit, isTrue);
      }

      await tester.scrollUntilVisible(find.text('Weekly Cash Forecast'), 300);
      expect(find.text('Weekly Cash Forecast'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Week-by-Week Breakdown'), 300);
      expect(find.text('Week-by-Week Breakdown'), findsOneWidget);
    },
  );

  testWidgets('renders Daily mode chart with month zoom chips cleanly', (
    tester,
  ) async {
    final result = buildMidMonthDipResult();
    String? selectedMonth;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ListView(
              children: [
                DailyCashForecastChart(
                  result: result,
                  selectedMonthKey: selectedMonth,
                  onSelectMonthKey: (m) => setState(() => selectedMonth = m),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Daily Cash Forecast'), findsOneWidget);
    expect(find.text('Jan'), findsOneWidget);
    await tester.tap(find.text('Jan'));
    await tester.pumpAndSettle();
    expect(selectedMonth, '2027-01');
  });
}
