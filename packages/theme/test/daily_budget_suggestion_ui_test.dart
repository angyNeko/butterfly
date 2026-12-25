// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DailyBudgetSuggestion buildSuggestion({
    bool confirmed = false,
    bool silentDay = false,
  }) {
    final now = silentDay
        ? DateTime(2027, 1, 2, 8, 0) // Saturday
        : DateTime(2027, 1, 5, 8, 0); // Tuesday
    final scenario = const ProjectionScenario(
      horizonMonths: 3,
      variableMode: VariableSpendMode.flatDaily,
      flatDailyCapMinor: 40000,
    );
    final monthly = CashFlowProjector.project(
      ForecastInputSnapshot(
        asOfDate: DateTime(now.year, now.month, now.day),
        ledgerLiquidCashMinor: 2000000,
        latestCompletedPayslipNetMinor: 1500000,
        scenario: scenario,
      ),
    );
    final granular = GranularCashForecastProjector.projectFromMonthly(
      monthly: monthly,
      scenario: scenario,
    );
    final cycleIso = DailyBudgetAdvisor.budgetCycleIsoDate(now, resetHour: 5);
    return DailyBudgetAdvisor.compute(
      granular: granular,
      prefs: AppPreferences(
        dailySpendLimitMinor: 50000,
        dailyLimitResetHour: 5,
        lastDailyLimitConfirmedCycleDate: confirmed ? cycleIso : null,
        weekdayBudgetCapsMinor: const {
          1: 0,
          2: 40000,
          3: 40000,
          4: 40000,
          5: 40000,
          6: 0,
          7: 20000,
        },
      ),
      now: now,
      spentTodayMinor: 10000,
      spentThisWeekMinor: 50000,
      spentThisMonthMinor: 120000,
    );
  }

  testWidgets('shows once-per-day confirmation actions and Weekly/Monthly budgets', (
    tester,
  ) async {
    var accepted = false;
    var adjusted = false;
    var kept = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: DailyBudgetSuggestionCard(
              suggestion: buildSuggestion(confirmed: false),
              onAcceptSuggested: () => accepted = true,
              onAdjust: () => adjusted = true,
              onKeepCurrent: () => kept = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Suggested Limit'), findsOneWidget);
    expect(find.text('1. User Limit'), findsOneWidget);
    expect(find.text('2. Suggested'), findsOneWidget);
    expect(find.text('3. Actual Today'), findsOneWidget);
    expect(find.text('This Week'), findsOneWidget);
    expect(find.text('This Month'), findsOneWidget);

    await tester.tap(find.textContaining('Approve'));
    await tester.pumpAndSettle();
    expect(accepted, isTrue);

    await tester.tap(find.text('Adjust & Days'));
    await tester.pumpAndSettle();
    expect(adjusted, isTrue);

    await tester.tap(find.textContaining('Use User Limit'));
    await tester.pumpAndSettle();
    expect(kept, isTrue);
  });

  testWidgets('collapses cleanly after today is confirmed and displays Silent Day badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DailyBudgetSuggestionCard(
                suggestion: buildSuggestion(confirmed: true),
                onAcceptSuggested: () {},
                onAdjust: () {},
                onKeepCurrent: () {},
              ),
              const SizedBox(height: 12),
              DailyBudgetSuggestionCard(
                suggestion: buildSuggestion(confirmed: false, silentDay: true),
                onAcceptSuggested: () {},
                onAdjust: () {},
                onKeepCurrent: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('confirmed today'), findsOneWidget);
    expect(find.text('Silent Day'), findsOneWidget);
    expect(find.textContaining('Approve Silent'), findsOneWidget);
  });
}
