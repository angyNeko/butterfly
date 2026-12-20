// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Wide (>= 840dp) Desktop/Web Cash Forecast workspace.
class WideForecastView extends ConsumerStatefulWidget {
  const WideForecastView({super.key});

  @override
  ConsumerState<WideForecastView> createState() => _WideForecastViewState();
}

class _WideForecastViewState extends ConsumerState<WideForecastView> {
  bool _exportingExcel = false;

  Future<void> _exportExcel() async {
    if (_exportingExcel) return;
    setState(() => _exportingExcel = true);
    try {
      final saved =
          await ref.read(forecastActionsProvider).exportForecastExcel();
      if (!mounted) return;
      if (saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported Excel forecast: $saved')),
        );
      }
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Excel export failed: $err')),
      );
    } finally {
      if (mounted) {
        setState(() => _exportingExcel = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final forecastAsync = ref.watch(cashFlowForecastProvider);
    final scenario =
        ref.watch(projectionScenarioProvider).asData?.value ??
            const ProjectionScenario();
    final adjustments =
        ref.watch(projectionAdjustmentsProvider).asData?.value ?? const [];
    final repo = ref.read(forecastActionsProvider);

    return forecastAsync.when(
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

        return LayoutBuilder(
          builder: (context, constraints) {
            final twoColumn = constraints.maxWidth >= 1060;

            final controls = ForecastScenarioControlsPanel(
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
            );

            final unifiedChart = UnifiedCashForecastChart(
              result: result,
              showFixedOnly: scenario.showFixedOnlyCurve,
            );

            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                ForecastTopBar(
                  scenario: scenario,
                  hasCustomOverrides: hasCustomOverrides,
                  onHorizonChanged: (h) => repo.saveScenario(
                    scenario.copyWith(horizonMonths: h.months),
                  ),
                  onAddWhatIf: addExtra,
                  onOpenOverrides: openOverrides,
                  onExportExcel: _exportExcel,
                  exportingExcel: _exportingExcel,
                ),
                const SizedBox(height: 12),
                ForecastVerdictBanner(verdict: verdict, isWide: true),
                const SizedBox(height: 14),
                ForecastKpiStrip(result: result, isWide: true),
                const SizedBox(height: 16),
                if (twoColumn)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: unifiedChart),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: controls),
                    ],
                  )
                else ...[
                  unifiedChart,
                  const SizedBox(height: 16),
                  controls,
                ],
                const SizedBox(height: 16),
                ForecastBreakdownTable(result: result),
              ],
            );
          },
        );
      },
    );
  }
}
