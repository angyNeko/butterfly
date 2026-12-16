// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mobile (< 840dp) Cash Forecast screen.
class CompactForecastScreen extends ConsumerWidget {
  const CompactForecastScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forecastAsync = ref.watch(cashFlowForecastProvider);
    final scenario =
        ref.watch(projectionScenarioProvider).asData?.value ??
            const ProjectionScenario();
    final adjustments =
        ref.watch(projectionAdjustmentsProvider).asData?.value ?? const [];
    final repo = ref.read(forecastActionsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cash Forecast'),
      ),
      body: HyperAmbientCanvas(
        child: forecastAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Unable to load forecast: $err'),
            ),
          ),
          data: (result) {
            final verdict = ReportGlance.forForecast(result, scenario);
            final hasCustomOverrides =
                result.isOpeningCashOverridden || result.isNetPayOverridden;

            Future<void> openOverrides() async {
              final updated = await showForecastAssumptionsDialog(
                context,
                scenario: scenario,
                result: result,
              );
              if (updated != null) {
                await repo.saveScenario(updated);
              }
            }

            Future<void> addExtra() async {
              final created = await showWhatIfEditorDialog(
                context,
                spec: result.currencySpec,
              );
              if (created != null) {
                await repo.upsertAdjustment(created);
              }
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                ForecastTopBar(
                  scenario: scenario,
                  hasCustomOverrides: hasCustomOverrides,
                  onHorizonChanged: (h) => repo.saveScenario(
                    scenario.copyWith(horizonMonths: h.months),
                  ),
                  onAddWhatIf: addExtra,
                  onOpenOverrides: openOverrides,
                ),
                const SizedBox(height: 12),
                ForecastVerdictBanner(verdict: verdict, isWide: false),
                const SizedBox(height: 14),
                ForecastKpiStrip(result: result, isWide: false),
                const SizedBox(height: 16),
                CashRunwayLineChart(
                  result: result,
                  showFixedOnly: scenario.showFixedOnlyCurve,
                ),
                const SizedBox(height: 16),
                ForecastScenarioControlsPanel(
                  scenario: scenario,
                  result: result,
                  adjustments: adjustments,
                  onScenarioChanged: repo.saveScenario,
                  onToggleAdjustment: repo.toggleAdjustment,
                  onEditAdjustment: (adj) async {
                    final updated = await showWhatIfEditorDialog(
                      context,
                      existing: adj,
                      spec: result.currencySpec,
                    );
                    if (updated != null) {
                      await repo.upsertAdjustment(updated);
                    }
                  },
                  onDeleteAdjustment: repo.deleteAdjustment,
                  onAddWhatIf: addExtra,
                  onOpenOverrides: openOverrides,
                ),
                const SizedBox(height: 16),
                CashFlowComboChart(result: result),
                const SizedBox(height: 16),
                ForecastBreakdownTable(result: result),
              ],
            );
          },
        ),
      ),
    );
  }
}
