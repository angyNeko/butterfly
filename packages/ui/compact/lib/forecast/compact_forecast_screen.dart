// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mobile (< 840dp) Cash Flow Forecast screen.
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
        title: const Text('Cash Flow Forecast'),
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
          data: (result) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              ForecastTopBar(
                scenario: scenario,
                onHorizonChanged: (h) =>
                    repo.saveScenario(scenario.copyWith(horizonMonths: h.months)),
                onModeChanged: (m) =>
                    repo.saveScenario(scenario.copyWith(variableMode: m)),
                onAddWhatIf: () async {
                  final created = await showWhatIfEditorDialog(
                    context,
                    spec: result.currencySpec,
                  );
                  if (created != null) {
                    await repo.upsertAdjustment(created);
                  }
                },
                onOpenOverrides: () async {
                  final updated = await showForecastAssumptionsDialog(
                    context,
                    scenario: scenario,
                    result: result,
                  );
                  if (updated != null) {
                    await repo.saveScenario(updated);
                  }
                },
              ),
              const SizedBox(height: 16),
              ForecastKpiStrip(result: result, isWide: false),
              const SizedBox(height: 16),
              CashFlowComboChart(result: result),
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
                onAddWhatIf: () async {
                  final created = await showWhatIfEditorDialog(
                    context,
                    spec: result.currencySpec,
                  );
                  if (created != null) {
                    await repo.upsertAdjustment(created);
                  }
                },
              ),
              const SizedBox(height: 16),
              ForecastBreakdownTable(result: result),
            ],
          ),
        ),
      ),
    );
  }
}
