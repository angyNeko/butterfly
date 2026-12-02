// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../core/utils/currency_totals.dart';

class GrandTotalCard extends StatelessWidget {
  /// Amount owed by other people (the collection pool), grouped by currency.
  final CurrencyTotals total;

  /// Amount you owe to other people (when they paid receipts), grouped by currency.
  final CurrencyTotals youOweTotal;

  /// The user's own share of tagged items ("Me"); not part of [total].
  final CurrencyTotals myShare;
  final String currency;
  final int peopleCount;
  final int receiptsCount;
  final int untaggedCount;
  final VoidCallback? onUntaggedTap;

  const GrandTotalCard({
    super.key,
    required this.total,
    this.youOweTotal = const CurrencyTotals.empty(),
    this.myShare = const CurrencyTotals.empty(),
    this.currency = '₱',
    this.peopleCount = 0,
    this.receiptsCount = 0,
    this.untaggedCount = 0,
    this.onUntaggedTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final gradientColors = isDark
        ? [const Color(0xFF0B4F4A), const Color(0xFF073432)]
        : [theme.colorScheme.primary, const Color(0xFF005A50)];
    const foreground = Colors.white;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? 0.10 : 0.18),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.primary.withValues(
              alpha: isDark ? 0.25 : 0.22,
            ),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 18,
                      color: foreground.withValues(alpha: 0.85),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Total to Collect',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: foreground.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
                if (untaggedCount > 0 && onUntaggedTap != null)
                  Material(
                    color: Colors.amber.shade400.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      onTap: onUntaggedTap,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.amber.shade300.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.label_off_outlined,
                              size: 14,
                              color: Colors.amber.shade200,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$untaggedCount untagged',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.amber.shade100,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right,
                              size: 14,
                              color: Colors.amber.shade200,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                total.format(currency),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: foreground,
                  letterSpacing: -0.8,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: foreground.withValues(alpha: 0.16)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _Metric(
                  icon: Icons.people_outline,
                  label:
                      '$peopleCount ${peopleCount == 1 ? "Person" : "People"}',
                ),
                _Metric(
                  icon: Icons.receipt_long_outlined,
                  label:
                      '$receiptsCount ${receiptsCount == 1 ? "Receipt" : "Receipts"}',
                ),
                if (youOweTotal.isNotEmpty)
                  _Metric(
                    icon: Icons.arrow_outward,
                    label: 'You owe ${youOweTotal.format(currency)}',
                  ),
                if (myShare.isNotEmpty)
                  _Metric(
                    icon: Icons.person_outline,
                    label: 'My share ${myShare.format(currency)}',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final IconData icon;
  final String label;

  const _Metric({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: Colors.white.withValues(alpha: 0.78)),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: Colors.white.withValues(alpha: 0.92),
            fontWeight: FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
