// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'compact_daily_budget_planner_screen.dart';
import 'compact_forecast_screen.dart';

/// Mobile (< 840dp) Weekly & Daily Cash Forecast report exposing intra-month
/// cash dips and per-week / per-day safe limit adjustments relative to the
/// monthly Cash Forecast safe limit.
class CompactGranularForecastScreen extends ConsumerStatefulWidget {
  final GranularForecastGranularity initialGranularity;
  final bool openedFromMonthlyForecast;

  const CompactGranularForecastScreen({
    super.key,
    this.initialGranularity = GranularForecastGranularity.weekly,
    this.openedFromMonthlyForecast = false,
  });

  @override
  ConsumerState<CompactGranularForecastScreen> createState() =>
      _CompactGranularForecastScreenState();
}

class _CompactGranularForecastScreenState
    extends ConsumerState<CompactGranularForecastScreen> {
  late GranularForecastGranularity _granularity = widget.initialGranularity;
  String? _selectedMonthKey;

  Future<void> _applySafeLimitToScenario(GranularForecastResult result) async {
    final adj = result.limitAdjustment;
    final scenario = result.scenario;
    final spec = result.currencySpec;
    if (!adj.hasFeasibleUniformDailyCap) return;

    final ProjectionScenario updated;
    if (adj.needsUniformFallback) {
      updated = scenario.copyWith(
        variableMode: VariableSpendMode.flatDaily,
        flatDailyCapMinor: adj.recommendedDailyCapMinor,
        highDayCapMinor: adj.recommendedDailyCapMinor,
        lowDayCapMinor: adj.recommendedDailyCapMinor,
      );
    } else {
      updated = switch (scenario.variableMode) {
        VariableSpendMode.weekdaySplit => scenario.copyWith(
            highDayCapMinor: adj.recommendedDailyCapMinor,
          ),
        VariableSpendMode.flatDaily => scenario.copyWith(
            flatDailyCapMinor: adj.recommendedDailyCapMinor,
          ),
        VariableSpendMode.historicalPace => scenario.copyWith(
            variableMode: VariableSpendMode.flatDaily,
            flatDailyCapMinor: adj.recommendedDailyCapMinor,
          ),
        VariableSpendMode.flatMonthly => scenario.copyWith(
            flatMonthlyCapMinor: adj.recommendedDailyCapMinor * 30,
          ),
        VariableSpendMode.dayByDay => scenario.copyWith(
            weekdayCapsMinor: adj.dailySafe.scaledWeekdayCapsMinor,
          ),
      };
    }

    await ref.read(forecastActionsProvider).saveScenario(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Updated forecast plan to ${CashFlowForecastTheme.formatMoney(adj.recommendedDailyCapMinor, spec)}/day '
          '(${CashFlowForecastTheme.formatMoney(adj.recommendedWeeklySpendMinor, spec)}/wk).',
        ),
      ),
    );
  }

  Future<void> _applySafeLimitToAppPrefs(GranularForecastResult result) async {
    final adj = result.limitAdjustment;
    final spec = result.currencySpec;
    if (!adj.hasFeasibleUniformDailyCap) return;

    await ref
        .read(preferencesActionsProvider)
        .setDailySpendLimit(adj.recommendedDailyCapMinor);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Updated App Daily Limit to ${CashFlowForecastTheme.formatMoney(adj.recommendedDailyCapMinor, spec)}/day.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final granularAsync = ref.watch(granularCashForecastProvider);
    final scenario = ref.watch(projectionScenarioProvider).asData?.value ??
        const ProjectionScenario();
    final repo = ref.read(forecastActionsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Weekly & Daily Forecast'),
        actions: [
          IconButton(
            tooltip: 'Daily & Weekday Budget',
            icon: const Icon(Icons.event_repeat_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CompactDailyBudgetPlannerScreen(),
              ),
            ),
          ),
        ],
      ),
      body: HyperAmbientCanvas(
        child: granularAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Unable to load weekly & daily forecast: $err'),
            ),
          ),
          data: (result) {
            final verdict = ReportGlance.forGranularForecast(result);
            final validMonthKey = _selectedMonthKey != null &&
                    result.monthly.buckets
                        .any((b) => b.monthKey == _selectedMonthKey)
                ? _selectedMonthKey
                : null;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                GranularForecastTopBar(
                  granularity: _granularity,
                  horizon: scenario.horizon,
                  onGranularityChanged: (g) => setState(() => _granularity = g),
                  onHorizonChanged: (h) => repo.saveScenario(
                    scenario.copyWith(horizonMonths: h.months),
                  ),
                  onOpenMonthlyForecast: widget.openedFromMonthlyForecast
                      ? () => Navigator.of(context).pop()
                      : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const CompactForecastScreen(),
                            ),
                          ),
                ),
                const SizedBox(height: 12),
                ForecastVerdictBanner(verdict: verdict, isWide: false),
                const SizedBox(height: 14),
                GranularForecastKpiStrip(result: result, isWide: false),
                const SizedBox(height: 16),
                LimitAdjustmentGuideCard(
                  result: result,
                  onApplySafeLimitToScenario: () =>
                      _applySafeLimitToScenario(result),
                  onApplySafeLimitToAppPrefs: () =>
                      _applySafeLimitToAppPrefs(result),
                ),
                const SizedBox(height: 16),
                WeeklyCashForecastChart(result: result),
                const SizedBox(height: 16),
                DailyCashForecastChart(
                  result: result,
                  selectedMonthKey: validMonthKey,
                  onSelectMonthKey: (m) =>
                      setState(() => _selectedMonthKey = m),
                ),
                const SizedBox(height: 16),
                Builder(
                  builder: (ctx) {
                    final prefs = ref.watch(appPreferencesProvider).asData?.value ??
                        const AppPreferences();
                    final dayBudgets = result.days.isEmpty
                        ? const <String, DailyBudgetDay>{}
                        : (ref
                                .watch(
                                  dailyBudgetMapProvider(
                                    DateRange(
                                      startDate: result.days.first.isoDate,
                                      endDate: result.days.last.isoDate,
                                    ),
                                  ),
                                )
                                .asData
                                ?.value ??
                            const <String, DailyBudgetDay>{});

                    Future<void> editForecastDay(
                      DailyForecastPoint day,
                      DailyBudgetDay? existing,
                    ) async {
                      final editResult = await showDailyBudgetDayEditSheet(
                        ctx,
                        date: day.date,
                        currentBudgetMinor: existing?.budgetMinor ??
                            day.plannedVariableSpendMinor,
                        templateBudgetMinor:
                            prefs.userDailyLimitForDate(day.date),
                        spec: result.currencySpec,
                        existingRecord: existing,
                      );
                      if (editResult == null) return;
                      final actions = ref.read(preferencesActionsProvider);
                      if (editResult.resetToTemplate) {
                        await actions.clearDailyBudgetForDate(
                          isoDate: day.isoDate,
                          currencyCode: result.currencySpec.code,
                        );
                      } else if (editResult.budgetMinor != null) {
                        await actions.setDailyBudgetForDate(
                          isoDate: day.isoDate,
                          budgetMinor: editResult.budgetMinor!,
                          currencyCode: result.currencySpec.code,
                          notes: editResult.notes,
                        );
                      }
                    }

                    if (_granularity == GranularForecastGranularity.weekly) {
                      return WeeklyForecastBreakdownTable(
                        result: result,
                        dailyBudgetDays: dayBudgets,
                        onEditDayBudget: editForecastDay,
                      );
                    }
                    return DailyForecastBreakdownTable(
                      result: result,
                      selectedMonthKey: validMonthKey,
                      onSelectMonthKey: (m) =>
                          setState(() => _selectedMonthKey = m),
                      dailyBudgetDays: dayBudgets,
                      onEditDayBudget: editForecastDay,
                    );
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
