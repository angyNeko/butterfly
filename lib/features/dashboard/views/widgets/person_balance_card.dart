// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/avatar_colors.dart';
import '../../../../core/utils/currency_totals.dart';
import '../../../people/models/person_model.dart';

class PersonBalanceCard extends StatelessWidget {
  final Person person;
  final CurrencyTotals total;
  final int unpaidItemCount;
  final String currency;
  final VoidCallback? onTap;

  const PersonBalanceCard({
    super.key,
    required this.person,
    required this.total,
    this.unpaidItemCount = 0,
    this.currency = '₱',
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isYouOwe = total.isNetYouOwe;
    final isOwedToYou = total.hasPositiveBalance;
    final isSettled = !total.hasNonZeroBalance;
    final avatarColor = avatarColorForName(person.name);

    final Color statusColor;
    final String statusLabel;
    final String formattedAmount;

    if (isYouOwe) {
      statusColor = isDark ? Colors.amber.shade300 : Colors.amber.shade800;
      statusLabel = 'You owe';
      formattedAmount = total.abs().format(currency);
    } else if (isOwedToYou) {
      statusColor = theme.colorScheme.error;
      statusLabel = 'Owes you';
      formattedAmount = total.format(currency);
    } else {
      statusColor = isDark ? const Color(0xFF34D399) : Colors.green.shade600;
      statusLabel = 'Settled';
      formattedAmount = total.format(currency);
    }

    return HyperGlassCard(
      borderRadius: 22,
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: avatarColor,
                child: Text(
                  person.name.isNotEmpty ? person.name[0].toUpperCase() : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(
                          HyperTokens.pillRadius,
                        ),
                      ),
                      child: Text(
                        statusLabel,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                person.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formattedAmount,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: isSettled
                        ? theme.colorScheme.onSurfaceVariant
                        : statusColor,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                unpaidItemCount == 0
                    ? 'All settled'
                    : '$unpaidItemCount unpaid ${unpaidItemCount == 1 ? "item" : "items"}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
