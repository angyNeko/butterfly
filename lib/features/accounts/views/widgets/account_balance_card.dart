// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/money_format.dart';
import '../../models/account_model.dart';

/// Compact HyperOS 4 Soft Light Glass horizontal card for a Wallet, Bank
/// Account, or Credit Card. Overflow-proof across font scales.
class AccountBalanceCard extends StatelessWidget {
  final AccountBalance balance;
  final VoidCallback onTap;
  final double width;

  const AccountBalanceCard({
    super.key,
    required this.balance,
    required this.onTap,
    this.width = 192,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = balance.account;
    final isCardWithLimit = balance.availableCredit != null;
    final util = balance.utilizationFraction;
    final utilColor = util >= 0.85
        ? theme.colorScheme.error
        : (util >= 0.55 ? const Color(0xFFF59E0B) : acc.color);

    return SizedBox(
      width: width,
      child: HyperGlassCard(
        borderRadius: 22,
        onTap: onTap,
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: acc.color.withValues(alpha: 0.16),
                  foregroundColor: acc.color,
                  child: Icon(acc.icon, size: 17),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        acc.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        acc.subtitleWithSource,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (isCardWithLimit)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatMoney(balance.availableCredit!, acc.currency),
                            maxLines: 1,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'avail',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: util,
                      minHeight: 4.5,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                      color: utilColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Owed ${formatMoney(balance.amountOwed, acc.currency)} / ${formatMoney(balance.creditLimit!, acc.currency)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: balance.amountOwed > 0
                          ? utilColor
                          : theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    acc.isCreditCard ? 'Balance Owed' : 'Available',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatMoney(
                        acc.isCreditCard
                            ? balance.amountOwed
                            : balance.currentBalance,
                        acc.currency,
                      ),
                      maxLines: 1,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: (!acc.isCreditCard && balance.currentBalance < 0)
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
