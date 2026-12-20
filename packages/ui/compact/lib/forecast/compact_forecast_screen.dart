// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mobile (< 840dp) Cash Forecast screen.
class CompactForecastScreen extends ConsumerStatefulWidget {
  const CompactForecastScreen({super.key});

  @override
  ConsumerState<CompactForecastScreen> createState() =>
      _CompactForecastScreenState();
}

class _CompactForecastScreenState extends ConsumerState<CompactForecastScreen> {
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cash Forecast'),
        actions: [
          Tooltip(
            message: 'Export to Excel (.xlsx)',
            child: TextButton.icon(
              onPressed: forecastAsync.hasValue && !_exportingExcel
                  ? _exportExcel
                  : null,
              icon: _exportingExcel
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.table_view_rounded, size: 18),
              label: Text(_exportingExcel ? 'Exporting' : 'Export Excel'),
            ),
          ),
          const SizedBox(width: 4),
        ],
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
                UnifiedCashForecastChart(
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
                ForecastBreakdownTable(result: result),
              ],
            );
          },
        ),
      ),
    );
  }
}
