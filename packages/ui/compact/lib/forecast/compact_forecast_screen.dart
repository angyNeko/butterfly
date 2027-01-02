// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'compact_granular_forecast_screen.dart';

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
    final granular = ref.watch(granularCashForecastProvider).asData?.value;
    final driftItems = ref.watch(creditScheduleDriftProvider);
    final allAccounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final liabilityAccounts = allAccounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.liability,
        )
        .toList(growable: false);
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
                if (driftItems.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  CreditScheduleDriftBanner(
                    items: driftItems,
                    spec: result.currencySpec,
                    onReconcile: (item) =>
                        showCreditScheduleDriftReconcileDialog(
                      context,
                      item: item,
                      spec: result.currencySpec,
                      liabilityAccounts: liabilityAccounts,
                      onLinkScheduleToLiability: ({
                        required String scheduleUuid,
                        required String liabilityAccountUuid,
                      }) =>
                          ref
                              .read(scheduleActionsProvider)
                              .linkScheduleToLiability(
                                scheduleUuid: scheduleUuid,
                                liabilityAccountUuid: liabilityAccountUuid,
                              ),
                      onLinkUnlinkedPayment: (payment, occ) => ref
                          .read(scheduleActionsProvider)
                          .linkExistingPaymentToDue(
                            entryUuid: payment.entryUuid,
                            paidAmountMinor: payment.totalOutflowMinor,
                            paidDate: payment.date,
                            currencyCode: payment.currencyCode,
                            selection: CreditDueSettlementSelection(
                              scheduleUuid: occ.scheduleUuid,
                              occurrenceUuid: occ.uuid,
                              dueDate: occ.dueDate,
                            ),
                          ),
                      onMarkPastOccurrencesPaid: (occUuids) => ref
                          .read(scheduleActionsProvider)
                          .markPastOccurrencesPaidForReconciliation(
                            occurrenceUuids: occUuids,
                            paidDate: todayIsoDate(),
                          ),
                      onBookMissingOpeningPrincipal: ({
                        required String liabilityAccountUuid,
                        required int unpaidPrincipalMinor,
                        String? linkUnlinkedScheduleUuid,
                      }) =>
                          ref
                              .read(scheduleActionsProvider)
                              .bookMissingLoanOpeningBalance(
                                date: todayIsoDate(),
                                liabilityAccountUuid: liabilityAccountUuid,
                                unpaidPrincipalMinor: unpaidPrincipalMinor,
                                currencyCode: item.currencyCode,
                                linkUnlinkedScheduleUuid:
                                    linkUnlinkedScheduleUuid,
                                memo:
                                    'Opening principal reconciliation · ${item.liabilityAccountName}',
                              ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _GranularForecastShortcutCard(
                  granular: granular,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactGranularForecastScreen(
                        openedFromMonthlyForecast: true,
                      ),
                    ),
                  ),
                ),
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
                  onScenarioChanged: (updated) => repo.saveScenario(
                    updated,
                    snapshotProjection: false,
                  ),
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

class _GranularForecastShortcutCard extends StatelessWidget {
  final GranularForecastResult? granular;
  final VoidCallback onTap;

  const _GranularForecastShortcutCard({
    required this.granular,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final hasDip = granular?.hasHiddenMidMonthDip ?? false;
    final adj = granular?.limitAdjustment;
    final spec = granular?.currencySpec ?? CurrencySpec.php;
    final accent = hasDip ? ft.breakEvenColor : const Color(0xFF0EA5E9);

    String subtitle;
    if (granular == null || adj == null) {
      subtitle = 'Check week-by-week & day-by-day balance dips and limit adjustments';
    } else if (!adj.hasFeasibleUniformDailyCap) {
      subtitle =
          'Pre-payday bills dip to ${CashFlowForecastTheme.formatMoney(adj.lowestFixedOnlyCashMinor, spec)} — view weekly & daily breakdown';
    } else if (hasDip) {
      subtitle =
          'Monthly safe cap still dips to ${CashFlowForecastTheme.formatMoney(adj.monthlySafeLowestDailyCashMinor, spec)} mid-month · True safe: ${CashFlowForecastTheme.formatMoney(adj.recommendedDailyCapMinor, spec)}/day';
    } else if (adj.dailyDeltaVsMonthlySafeMinor < 0) {
      subtitle =
          'True daily-safe cap: ${CashFlowForecastTheme.formatMoney(adj.recommendedDailyCapMinor, spec)}/day (${CashFlowForecastTheme.formatCompact(adj.recommendedWeeklySpendMinor, spec)}/wk)';
    } else {
      subtitle =
          'Inspect week-by-week & day-by-day balances and safe limit adjustments';
    }

    return HyperGlassCard(
      tintColor: hasDip ? accent : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              hasDip
                  ? Icons.warning_amber_rounded
                  : Icons.calendar_view_week_rounded,
              size: 19,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasDip
                      ? 'Mid-Month Dip Alert · Weekly & Daily Forecast'
                      : 'Weekly & Daily Cash Forecast',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}
