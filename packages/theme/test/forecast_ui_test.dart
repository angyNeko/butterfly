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
      expect(find.text('Loans'), findsOneWidget);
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
}
