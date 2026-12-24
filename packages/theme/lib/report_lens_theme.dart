// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

import 'avatar_colors.dart';
import 'hyper_glass.dart';

/// Shared color tokens and styling constants for the Dual Cash-Flow vs.
/// Credit/BNPL reporting system, kept cleanly separated inside `packages/theme`.
abstract final class ReportLensColors {
  static const Color cashFlow = Color(0xFF10B981);
  static const Color cardAndLoanPayments = Color(0xFF0EA5E9);
  static const Color creditAndBnpl = Color(0xFFF59E0B);
  static const Color allSpend = Color(0xFF6366F1);
  static const Color debtReduced = Color(0xFF10B981);
  static const Color debtIncreased = Color(0xFFEF4444);

  static Color forLens(ReportLedgerLens lens) => switch (lens) {
        ReportLedgerLens.cashFlow => cashFlow,
        ReportLedgerLens.creditCard => creditAndBnpl,
        ReportLedgerLens.combined => allSpend,
      };

  static IconData iconForLens(ReportLedgerLens lens) => switch (lens) {
        ReportLedgerLens.cashFlow => Icons.account_balance_wallet_rounded,
        ReportLedgerLens.creditCard => Icons.credit_card_rounded,
        ReportLedgerLens.combined => Icons.layers_rounded,
      };
}

/// Frosted-glass 3-segment lens pill (`Cash Flow` | `Credit & BNPL` | `All Spend`).
class HyperReportLensSwitcher extends StatelessWidget {
  final ReportLedgerLens selected;
  final ValueChanged<ReportLedgerLens> onChanged;

  const HyperReportLensSwitcher({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return HyperGlassCard(
      borderRadius: 99,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final lens in ReportLedgerLens.values)
            Expanded(
              child: _LensPillSegment(
                lens: lens,
                isSelected: lens == selected,
                isDark: isDark,
                onTap: () {
                  if (lens != selected) onChanged(lens);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _LensPillSegment extends StatelessWidget {
  final ReportLedgerLens lens;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _LensPillSegment({
    required this.lens,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = ReportLensColors.forLens(lens);
    final fg = isSelected
        ? accent
        : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.9);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            color: isSelected
                ? accent.withValues(alpha: isDark ? 0.20 : 0.14)
                : Colors.transparent,
            border: isSelected
                ? Border.all(color: accent.withValues(alpha: 0.35), width: 1)
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ReportLensColors.iconForLens(lens), size: 13.5, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  lens.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact companion status strip shown on the Home Daily Spending card
/// showing today's spend breakdown by payment source (Cash, E-Wallet, Bank,
/// Credit) in a single horizontally scrollable row.
class HyperDailyCompanionStrip extends StatelessWidget {
  final String? cashSpendLabel;
  final String? eWalletSpendLabel;
  final String? bankSpendLabel;
  final String? creditSpendLabel;
  final String? debtPaymentsLabel;
  final VoidCallback? onTap;

  const HyperDailyCompanionStrip({
    super.key,
    this.cashSpendLabel,
    this.eWalletSpendLabel,
    this.bankSpendLabel,
    this.creditSpendLabel,
    this.debtPaymentsLabel,
    this.onTap,
  });

  static const Color _cashColor = Color(0xFF10B981);
  static const Color _eWalletColor = Color(0xFF0EA5E9);
  static const Color _bankColor = Color(0xFF6366F1);

  @override
  Widget build(BuildContext context) {
    final badges = <Widget>[
      if (cashSpendLabel != null && cashSpendLabel!.isNotEmpty)
        _CompanionBadge(
          icon: Icons.payments_outlined,
          color: _cashColor,
          label: cashSpendLabel!,
        ),
      if (eWalletSpendLabel != null && eWalletSpendLabel!.isNotEmpty)
        _CompanionBadge(
          icon: Icons.smartphone_rounded,
          color: _eWalletColor,
          label: eWalletSpendLabel!,
        ),
      if (bankSpendLabel != null && bankSpendLabel!.isNotEmpty)
        _CompanionBadge(
          icon: Icons.account_balance_rounded,
          color: _bankColor,
          label: bankSpendLabel!,
        ),
      if (creditSpendLabel != null && creditSpendLabel!.isNotEmpty)
        _CompanionBadge(
          icon: Icons.credit_card_rounded,
          color: ReportLensColors.creditAndBnpl,
          label: creditSpendLabel!,
        ),
      if (debtPaymentsLabel != null && debtPaymentsLabel!.isNotEmpty)
        _CompanionBadge(
          icon: Icons.payments_rounded,
          color: ReportLensColors.cardAndLoanPayments,
          label: debtPaymentsLabel!,
        ),
    ];
    if (badges.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < badges.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                badges[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CompanionBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _CompanionBadge({
    required this.icon,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.28), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 10.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cash Flow breakdown card listing Card, BNPL & Loan principal payments made
/// from liquid accounts during the active report period.
class HyperDebtPaymentsBreakdownCard extends StatelessWidget {
  final int totalMinor;
  final List<ReportPaymentSourceStat> items;
  final CurrencySpec spec;
  final VoidCallback? onOpenCreditActivity;

  const HyperDebtPaymentsBreakdownCard({
    super.key,
    required this.totalMinor,
    required this.items,
    required this.spec,
    this.onOpenCreditActivity,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String fmt(int m) => Money(m, spec.code).format(spec);

    return HyperGlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      tintColor: HyperVisualTheme.of(context).isOled
          ? null
          : ReportLensColors.cardAndLoanPayments,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: ReportLensColors.cardAndLoanPayments
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.credit_score_rounded,
                  size: 16,
                  color: ReportLensColors.cardAndLoanPayments,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Card & Loan Payments',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Included in Cash Flow outflows',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                fmt(totalMinor),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: ReportLensColors.cardAndLoanPayments,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 6),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colorFromHex(
                          item.colorHex,
                          fallback: ReportLensColors.cardAndLoanPayments,
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${item.entryCount}×  ',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      fmt(item.amountMinor),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (onOpenCreditActivity != null) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onOpenCreditActivity,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: ReportLensColors.creditAndBnpl,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 14),
                label: const Text(
                  'View Credit & BNPL Activity',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Hero summary card for System 2: Credit Cards, BNPL & Loans.
class HyperCreditSummaryHeroCard extends StatelessWidget {
  final CreditActivityReportData report;
  final CurrencySpec spec;
  final String periodLabel;

  const HyperCreditSummaryHeroCard({
    super.key,
    required this.report,
    required this.spec,
    required this.periodLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String fmt(int m) => Money(m, spec.code).format(spec);
    final netDelta = report.netDebtChangeMinor;
    final reduced = netDelta <= 0;
    final deltaColor = reduced
        ? ReportLensColors.debtReduced
        : ReportLensColors.debtIncreased;
    final deltaText = netDelta == 0
        ? 'Debt unchanged'
        : reduced
            ? 'Paid down ${fmt(-netDelta)}'
            : 'Added ${fmt(netDelta)} debt';
    final util = report.overallUtilizationFraction;

    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      tintColor: HyperVisualTheme.of(context).isOled
          ? null
          : ReportLensColors.creditAndBnpl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CREDIT & BNPL ACTIVITY',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 0.7,
                        fontWeight: FontWeight.w800,
                        color: ReportLensColors.creditAndBnpl,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      periodLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: deltaColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  deltaText,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: deltaColor,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Charged',
                  value: fmt(report.totalChargedMinor),
                  color: ReportLensColors.creditAndBnpl,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: 'Paid Back',
                  value: fmt(report.totalRepaidMinor),
                  color: ReportLensColors.cardAndLoanPayments,
                ),
              ),
            ],
          ),
          if (report.totalInterestFeesMinor > 0 ||
              report.totalCurrentOwedMinor > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Current Owed',
                    value: fmt(report.totalCurrentOwedMinor),
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (report.totalInterestFeesMinor > 0) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricTile(
                      label: 'Interest & Fees',
                      value: fmt(report.totalInterestFeesMinor),
                      color: ReportLensColors.debtIncreased,
                    ),
                  ),
                ] else if (report.totalAvailableCreditMinor > 0) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricTile(
                      label: 'Available Limit',
                      value: fmt(report.totalAvailableCreditMinor),
                      color: ReportLensColors.cashFlow,
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (util != null && report.totalCreditLimitMinor > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  'Credit utilization',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  '${(util * 100).round()}% of ${fmt(report.totalCreditLimitMinor)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: util.clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.7),
                valueColor: AlwaysStoppedAnimation<Color>(
                  util >= 0.8
                      ? ReportLensColors.debtIncreased
                      : (util >= 0.5
                          ? ReportLensColors.creditAndBnpl
                          : ReportLensColors.cashFlow),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Per-card / BNPL / loan activity row card used in Credit & BNPL views.
class HyperCreditAccountRowCard extends StatelessWidget {
  final CreditAccountPeriodSummary account;
  final CurrencySpec spec;

  const HyperCreditAccountRowCard({
    super.key,
    required this.account,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String fmt(int m) => Money(m, spec.code).format(spec);
    final accent = colorFromHex(
      account.colorHex,
      fallback: ReportLensColors.creditAndBnpl,
    );
    final netDelta = account.netDebtChangeMinor;
    final deltaColor = netDelta <= 0
        ? ReportLensColors.debtReduced
        : ReportLensColors.debtIncreased;
    final util = account.utilizationFraction;

    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  account.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (netDelta != 0)
                Text(
                  netDelta < 0
                      ? '−${fmt(-netDelta)} debt'
                      : '+${fmt(netDelta)} debt',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: deltaColor,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Charged: ${fmt(account.chargedMinor)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: ReportLensColors.creditAndBnpl,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(
                'Paid: ${fmt(account.repaidMinor)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: ReportLensColors.cardAndLoanPayments,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Owed: ${fmt(account.currentOwedMinor)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (account.availableCreditMinor != null)
                Text(
                  '${fmt(account.availableCreditMinor!)} left',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: ReportLensColors.cashFlow,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          if (util != null && account.creditLimitMinor != null && account.creditLimitMinor! > 0) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: util.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.7),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
