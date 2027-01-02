// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Wide (>= 840dp) Desktop/Web Cash Forecast workspace.
class WideForecastView extends ConsumerStatefulWidget {
  final VoidCallback? onOpenGranularForecast;

  const WideForecastView({
    super.key,
    this.onOpenGranularForecast,
  });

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
                if (widget.onOpenGranularForecast != null) ...[
                  const SizedBox(height: 12),
                  _WideGranularForecastBanner(
                    granular: granular,
                    onTap: widget.onOpenGranularForecast!,
                  ),
                ],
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

class _WideGranularForecastBanner extends StatelessWidget {
  final GranularForecastResult? granular;
  final VoidCallback onTap;

  const _WideGranularForecastBanner({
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

    final subtitle = (granular == null || adj == null)
        ? 'View week-by-week and day-by-day balance dips & safe limit adjustments'
        : !adj.hasFeasibleUniformDailyCap
            ? 'Pre-payday bills dip to ${CashFlowForecastTheme.formatMoney(adj.lowestFixedOnlyCashMinor, spec)} even at ${spec.symbol}0/day.'
            : hasDip
                ? 'Monthly safe limit still dips to ${CashFlowForecastTheme.formatMoney(adj.monthlySafeLowestDailyCashMinor, spec)} mid-month — true daily-safe cap is ${CashFlowForecastTheme.formatMoney(adj.recommendedDailyCapMinor, spec)}/day (${CashFlowForecastTheme.formatCompact(adj.recommendedWeeklySpendMinor, spec)}/wk).'
                : 'Inspect weekly & daily running balances and compare safe limit adjustments.';

    return HyperGlassCard(
      tintColor: hasDip ? accent : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: accent.withValues(alpha: 0.16),
            foregroundColor: accent,
            child: Icon(
              hasDip
                  ? Icons.warning_amber_rounded
                  : Icons.calendar_view_week_rounded,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasDip
                      ? 'Mid-Month Dip Alert · Weekly & Daily Cash Forecast'
                      : 'Weekly & Daily Cash Forecast',
                  style: theme.textTheme.titleSmall?.copyWith(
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
          const SizedBox(width: 12),
          FilledButton.tonalIcon(
            onPressed: onTap,
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text('Open Weekly & Daily'),
          ),
        ],
      ),
    );
  }
}
