// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: child),
      );

  group('Pass 2 Daily Budget Day Theme Widgets', () {
    testWidgets(
      'DailyBudgetSourcePill shows Custom/Locked for overrides and hides template by default',
      (tester) async {
        final manual = DailyBudgetDay(
          uuid: '2026-12-28_PHP',
          date: '2026-12-28',
          currencyCode: 'PHP',
          budgetMinor: 45000,
          userLimitMinor: 50000,
          budgetSource: DailyBudgetSource.manualOverride,
        );
        final template = DailyBudgetDay(
          uuid: '2026-12-29_PHP',
          date: '2026-12-29',
          currencyCode: 'PHP',
          budgetMinor: 50000,
          userLimitMinor: 50000,
          budgetSource: DailyBudgetSource.template,
        );

        await tester.pumpWidget(
          wrap(
            Column(
              children: [
                DailyBudgetSourcePill(record: manual),
                DailyBudgetSourcePill(record: template),
                DailyBudgetSourcePill(record: template, showWhenTemplate: true),
              ],
            ),
          ),
        );

        expect(find.text('Custom'), findsOneWidget);
        expect(find.text('Template'), findsOneWidget);
      },
    );

    testWidgets(
      'ProjectedVsActualVarianceBadge omits when null and renders under/over variance when present',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const Column(
              children: [
                ProjectedVsActualVarianceBadge(
                  actualMinor: 30000,
                  projectedSpendMinor: null,
                  spec: CurrencySpec.php,
                ),
                ProjectedVsActualVarianceBadge(
                  actualMinor: 30000,
                  projectedSpendMinor: 50000,
                  projectedEndingCashMinor: 1200000,
                  spec: CurrencySpec.php,
                ),
                ProjectedVsActualVarianceBadge(
                  actualMinor: 65000,
                  projectedSpendMinor: 50000,
                  spec: CurrencySpec.php,
                ),
              ],
            ),
          ),
        );

        expect(find.text('-₱200.00 vs proj'), findsOneWidget);
        expect(find.text('+₱150.00 vs proj'), findsOneWidget);
        expect(find.textContaining('Proj cash'), findsOneWidget);
      },
    );

    testWidgets(
      'showDailyBudgetDayEditSheet supports saving a single-day override and resetting to template',
      (tester) async {
        DailyBudgetDayEditResult? lastResult;
        final existing = DailyBudgetDay(
          uuid: '2026-12-29_PHP',
          date: '2026-12-29',
          currencyCode: 'PHP',
          budgetMinor: 75000,
          userLimitMinor: 50000,
          budgetSource: DailyBudgetSource.manualOverride,
          notes: 'Dinner',
        );

        await tester.pumpWidget(
          wrap(
            Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  lastResult = await showDailyBudgetDayEditSheet(
                    context,
                    date: DateTime(2026, 12, 29),
                    currentBudgetMinor: 75000,
                    templateBudgetMinor: 50000,
                    spec: CurrencySpec.php,
                    existingRecord: existing,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        );

        // 1. Open and tap Save with edited value.
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text("Edit day's budget"), findsOneWidget);
        expect(find.text('Reset to template'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, '820');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(lastResult, isNotNull);
        expect(lastResult!.resetToTemplate, isFalse);
        expect(lastResult!.budgetMinor, 82000);
        expect(lastResult!.notes, 'Dinner');

        // 2. Re-open and tap Reset to template.
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reset to template'));
        await tester.pumpAndSettle();

        expect(lastResult, isNotNull);
        expect(lastResult!.resetToTemplate, isTrue);
      },
    );

    testWidgets(
      'WeeklyDayBudgetBreakdownCard renders rows, variance, and fires edit callback',
      (tester) async {
        String? editedIso;
        final days = [
          ReportDayPoint(
            date: DateTime(2026, 12, 28),
            isoDate: '2026-12-28',
            actualDiscretionaryMinor: 40000,
            snapshottedProjectedSpendMinor: 50000,
            snapshottedProjectedEndingCashMinor: 1000000,
            isToday: true,
          ),
          ReportDayPoint(
            date: DateTime(2026, 12, 29),
            isoDate: '2026-12-29',
            isFuture: true,
          ),
        ];
        final budgetMap = {
          '2026-12-28': DailyBudgetDay(
            uuid: '2026-12-28_PHP',
            date: '2026-12-28',
            currencyCode: 'PHP',
            budgetMinor: 45000,
            userLimitMinor: 50000,
            budgetSource: DailyBudgetSource.manualOverride,
          ),
        };

        await tester.pumpWidget(
          wrap(
            SingleChildScrollView(
              child: WeeklyDayBudgetBreakdownCard(
                days: days,
                dailyBudgetDays: budgetMap,
                resolveDayBudgetMinor: (iso) =>
                    budgetMap[iso]?.budgetMinor ?? 50000,
                spec: CurrencySpec.php,
                onEditDayBudget: (day, _) => editedIso = day.isoDate,
              ),
            ),
          ),
        );

        expect(find.text('Custom'), findsOneWidget);
        expect(find.text('-₱100 vs proj'), findsOneWidget);
        await tester.tap(find.byTooltip("Edit day's budget").first);
        await tester.pump();
        expect(editedIso, '2026-12-28');
      },
    );
  });
}
