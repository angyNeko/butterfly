// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/money_format.dart';
import '../../models/budget_model.dart';
import 'add_edit_budget_sheet.dart';

/// Monthly Budgets section shown on `FinanceView` — renders overall monthly
/// budget (with safe-to-spend/day after upcoming recurring bills) plus any
/// per-category monthly ceilings with 80% warning / 100% exceeded indicators.
class BudgetsSectionCard extends StatelessWidget {
  final List<BudgetProgress> budgets;

  const BudgetsSectionCard({super.key, required this.budgets});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (budgets.isEmpty) {
      return HyperGlassCard(
        borderRadius: 22,
        padding: const EdgeInsets.all(16),
        onTap: () => showAddEditBudgetSheet(context),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: theme.colorScheme.primary.withValues(
                alpha: 0.14,
              ),
              foregroundColor: theme.colorScheme.primary,
              child: const Icon(Icons.pie_chart_outline_rounded, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Set a Monthly Budget',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Track overall or per-category limits & daily safe-to-spend.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.add_circle_outline_rounded, size: 22),
          ],
        ),
      );
    }

    return HyperGlassCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < budgets.length; i++) ...[
            if (i > 0)
              Divider(
                height: 22,
                color: HyperTokens.glassBorder(theme.brightness),
              ),
            _BudgetProgressRow(progress: budgets[i]),
          ],
        ],
      ),
    );
  }
}

class _BudgetProgressRow extends StatelessWidget {
  final BudgetProgress progress;

  const _BudgetProgressRow({required this.progress});

  Color _statusColor(ThemeData theme) {
    if (progress.isExceeded) return const Color(0xFFEF4444);
    if (progress.isWarning) return const Color(0xFFF59E0B);
    return progress.budget.isOverall
        ? theme.colorScheme.primary
        : (progress.category?.color ?? theme.colorScheme.secondary);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _statusColor(theme);
    final cur = progress.budget.currency;
    final pct = (progress.utilization * 100).round();

    final statusBadgeText = progress.isExceeded
        ? 'Over by ${formatMoney(progress.remaining.abs(), cur)}'
        : '${formatMoney(progress.remaining, cur)} left';

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => showAddEditBudgetSheet(context, existing: progress.budget),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: color.withValues(alpha: 0.16),
                foregroundColor: color,
                child: Icon(
                  progress.budget.isOverall
                      ? Icons.pie_chart_rounded
                      : (progress.category?.icon ?? Icons.category_outlined),
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      progress.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${formatMoney(progress.spent, cur)} of ${formatMoney(progress.budget.amount, cur)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
                ),
                child: Text(
                  '$pct%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
            child: LinearProgressIndicator(
              value: progress.utilization.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  statusBadgeText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: progress.isExceeded || progress.isWarning
                        ? color
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (progress.daysRemainingInMonth > 0) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Safe ${formatMoney(progress.dailySafeToSpend, cur)}/day',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.secondary,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (progress.budget.isOverall && progress.upcomingBills > 0.005) ...[
            const SizedBox(height: 4),
            Text(
              'Reserves ${formatMoney(progress.upcomingBills, cur)} for upcoming recurring bills this month (${progress.daysRemainingInMonth}d left)',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
