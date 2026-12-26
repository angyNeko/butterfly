// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final asOf = DateTime(2026, 12, 16);

  ForecastResult buildSampleResult({
    ProjectionScenario scenario = const ProjectionScenario(
      horizonMonths: 6,
      variableMode: VariableSpendMode.weekdaySplit,
      highDayCapMinor: 70000,
      lowDayCapMinor: 20000,
    ),
    List<ProjectionAdjustment> adjustments = const [],
  }) {
    return CashFlowProjector.project(
      ForecastInputSnapshot(
        asOfDate: asOf,
        ledgerLiquidCashMinor: 5000000,
        latestCompletedPayslipNetMinor: 2500000,
        scenario: scenario,
        adjustments: adjustments,
      ),
    );
  }

  testWidgets(
    'UnifiedCashForecastChart renders both panels cleanly and KPI shows Safe Busy Cap',
    (tester) async {
      final result = buildSampleResult();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: ListView(
              children: [
                ForecastKpiStrip(result: result, isWide: false),
                const SizedBox(height: 16),
                UnifiedCashForecastChart(
                  result: result,
                  showFixedOnly: true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Safe Busy Cap'), findsOneWidget);
      expect(find.text('Start vs. Ending Balance'), findsOneWidget);
      expect(find.text('Income vs. Outflows'), findsOneWidget);
      expect(find.text('Start Bal'), findsOneWidget);
      expect(find.text('End Bal'), findsOneWidget);
      expect(find.text('Income'), findsOneWidget);
      expect(find.text('Bills'), findsOneWidget);
      expect(find.text('Cards & Loans'), findsOneWidget);
      expect(find.text('Extras'), findsOneWidget);
      expect(find.text('Daily'), findsOneWidget);
    },
  );

  testWidgets(
    'Selected mode chip uses high-contrast labelStyle and past Planned Extras show Past · excluded badge',
    (tester) async {
      final pastAdj = ProjectionAdjustment(
        uuid: 'adj_past',
        title: 'Old Expense',
        direction: AdjustmentDirection.outflow,
        targetDate: '2026-12-16',
        amountMinor: 100000,
      );
      final futureAdj = ProjectionAdjustment(
        uuid: 'adj_future',
        title: 'Next Year Bonus',
        direction: AdjustmentDirection.inflow,
        targetDate: '2027-01-15',
        amountMinor: 500000,
      );
      const scenario = ProjectionScenario(
        horizonMonths: 6,
        variableMode: VariableSpendMode.weekdaySplit,
      );
      final result = buildSampleResult(
        scenario: scenario,
        adjustments: [pastAdj, futureAdj],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ForecastScenarioControlsPanel(
                scenario: scenario,
                result: result,
                adjustments: [pastAdj, futureAdj],
                onScenarioChanged: (_) {},
                onToggleAdjustment: (_, _) {},
                onEditAdjustment: (_) {},
                onDeleteAdjustment: (_) {},
                onAddWhatIf: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final selectedChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Busy vs. Quiet Days'),
      );
      expect(selectedChip.selected, isTrue);
      expect(selectedChip.selectedColor, Colors.white);
      expect(selectedChip.checkmarkColor, const Color(0xFF0B0E14));
      expect(selectedChip.labelStyle?.color, const Color(0xFF0B0E14));

      // Past adjustment shows "Past · excluded" once; future adjustment does not.
      expect(find.text('Past · excluded'), findsOneWidget);
      expect(find.text('Old Expense'), findsOneWidget);
      expect(find.text('Next Year Bonus'), findsOneWidget);
    },
  );

  testWidgets(
    'ForecastTopBar shows Export Excel button when callback is provided and triggers on tap',
    (tester) async {
      var tapped = false;
      const scenario = ProjectionScenario(horizonMonths: 6);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: ForecastTopBar(
                scenario: scenario,
                onHorizonChanged: (_) {},
                onAddWhatIf: () {},
                onOpenOverrides: () {},
                onExportExcel: () => tapped = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final exportBtn = find.text('Export Excel');
      expect(exportBtn, findsOneWidget);
      await tester.tap(exportBtn);
      await tester.pump();
      expect(tapped, isTrue);
    },
  );

  testWidgets(
    'Day-by-Day mode renders 7-day editor, low-sample notice, KPI Safe Daily Avg, edit dialog, and Reset to actuals',
    (tester) async {
      const lowSampleRunRate = VariableSpendRunRate(
        totalExpenseMinor: 140000,
        elapsedDays: 10,
        lookbackDays: 30,
        weekdayAverageMinor: {
          DateTime.monday: 20000,
          DateTime.tuesday: 25000,
          DateTime.wednesday: 30000,
          DateTime.thursday: 35000,
          DateTime.friday: 50000,
          DateTime.saturday: 60000,
          DateTime.sunday: 40000,
        },
        sampleCountsByWeekday: {
          DateTime.monday: 2,
          DateTime.tuesday: 2,
          DateTime.wednesday: 1,
          DateTime.thursday: 1,
          DateTime.friday: 2,
          DateTime.saturday: 1,
          DateTime.sunday: 1,
        },
      );

      var currentScenario = const ProjectionScenario(
        horizonMonths: 6,
        variableMode: VariableSpendMode.dayByDay,
      );

      ForecastResult projectCurrent() => CashFlowProjector.project(
            ForecastInputSnapshot(
              asOfDate: asOf,
              ledgerLiquidCashMinor: 5000000,
              latestCompletedPayslipNetMinor: 2500000,
              runRate: lowSampleRunRate,
              scenario: currentScenario,
            ),
          );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: StatefulBuilder(
            builder: (context, setState) {
              final result = projectCurrent();
              return Scaffold(
                body: ListView(
                  children: [
                    ForecastKpiStrip(result: result, isWide: false),
                    const SizedBox(height: 12),
                    ForecastScenarioControlsPanel(
                      scenario: currentScenario,
                      result: result,
                      adjustments: const [],
                      onScenarioChanged: (next) =>
                          setState(() => currentScenario = next),
                      onToggleAdjustment: (_, _) {},
                      onEditAdjustment: (_) {},
                      onDeleteAdjustment: (_) {},
                      onAddWhatIf: () {},
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // KPI card shows Safe Daily Avg with weekly equivalent and % scale.
      expect(find.text('Safe Daily Avg'), findsOneWidget);
      expect(find.textContaining('/wk'), findsWidgets);

      // Selected Day-by-Day chip uses high-contrast dark text styling.
      final dayByDayChip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Day-by-Day'),
      );
      expect(dayByDayChip.selected, isTrue);
      expect(dayByDayChip.selectedColor, Colors.white);
      expect(dayByDayChip.labelStyle?.color, const Color(0xFF0B0E14));

      // All 7 weekdays + low-sample inline note are rendered.
      for (final label in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        find.text('Limited history — averages may swing with one-off spend'),
        findsOneWidget,
      );

      // Tap Monday row, change amount to 450, save.
      final monRow = find.byKey(
        const ValueKey<String>('forecast_weekday_row_1'),
      );
      await tester.ensureVisible(monRow);
      await tester.tap(monRow);
      await tester.pumpAndSettle();

      expect(find.text('Monday Daily Spend'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '450');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(currentScenario.weekdayCapsMinor, isNotNull);
      expect(currentScenario.weekdayCapsMinor![DateTime.monday], 45000);
      expect(currentScenario.weekdayCapsMinor![DateTime.friday], 50000);

      // Tap "Reset to actuals" and verify weekdayCapsMinor clears back to null.
      final resetBtn = find.text('Reset to actuals');
      await tester.ensureVisible(resetBtn);
      await tester.pumpAndSettle();
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();

      expect(currentScenario.weekdayCapsMinor, isNull);
    },
  );

  test('12M X-axis label visibility helper never renders adjacent colliding labels', () {
    // Default (no selection): even indices only -> 0, 2, 4, 6, 8, 10 (no 10+11 OctNov collision!).
    final shownDefault = [
      for (var i = 0; i < 12; i++)
        if (shouldShowForecastMonthLabel(index: i, count: 12)) i,
    ];
    expect(shownDefault, [0, 2, 4, 6, 8, 10]);

    // With any selected index 0..11, no two shown indices may be adjacent.
    for (var sel = 0; sel < 12; sel++) {
      final shown = [
        for (var i = 0; i < 12; i++)
          if (shouldShowForecastMonthLabel(
            index: i,
            count: 12,
            selectedIndex: sel,
          ))
            i,
      ];
      expect(shown, contains(sel));
      for (var j = 1; j < shown.length; j++) {
        expect(
          shown[j] - shown[j - 1],
          greaterThan(1),
          reason: 'Adjacent labels ${shown[j - 1]} and ${shown[j]} collided for selectedIndex=$sel',
        );
      }
    }
  });

  testWidgets(
    'UnifiedCashForecastChart 12M mode avoids OctNov collision at end of X-axis',
    (tester) async {
      // Starting Dec 2026 for 12M:
      // idx 0=Dec, 1=Jan, 2=Feb, 3=Mar, 4=Apr, 5=May, 6=Jun, 7=Jul, 8=Aug, 9=Sep, 10=Oct, 11=Nov.
      final result = buildSampleResult(
        scenario: const ProjectionScenario(
          horizonMonths: 12,
          variableMode: VariableSpendMode.dayByDay,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: ListView(
              children: [
                UnifiedCashForecastChart(
                  result: result,
                  showFixedOnly: false,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Index 10 ("Oct") renders, while index 11 ("Nov") is omitted to prevent "OctNov" collision.
      expect(find.text('Oct'), findsOneWidget);
      expect(find.text('Nov'), findsNothing);
    },
  );
}
