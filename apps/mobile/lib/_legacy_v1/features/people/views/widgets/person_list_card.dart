// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../core/utils/avatar_colors.dart';
import '../../../../core/utils/currency_totals.dart';
import '../../models/person_model.dart';

class PersonListCard extends StatelessWidget {
  final Person person;
  final CurrencyTotals balance;
  final int unpaidItemCount;
  final String currency;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onSettle;
  final VoidCallback onDelete;
  final bool selectionMode;
  final bool selected;
  final ValueChanged<bool?>? onSelectChanged;

  const PersonListCard({
    super.key,
    required this.person,
    required this.balance,
    required this.unpaidItemCount,
    required this.currency,
    required this.onTap,
    required this.onEdit,
    required this.onSettle,
    required this.onDelete,
    this.selectionMode = false,
    this.selected = false,
    this.onSelectChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final avatarColor = avatarColorForName(person.name);
    final isYouOwe = balance.isNetYouOwe;
    final isOwedToYou = balance.hasPositiveBalance;
    final isSettled = !balance.hasNonZeroBalance;
    final canSelect = unpaidItemCount > 0;

    final Color statusColor;
    final String statusLabel;
    final String formattedAmount;

    if (isYouOwe) {
      statusColor = isDark ? Colors.amber.shade300 : Colors.amber.shade800;
      statusLabel = 'You owe';
      formattedAmount = balance.abs().format(currency);
    } else if (isOwedToYou) {
      statusColor = theme.colorScheme.error;
      statusLabel = 'Owes you';
      formattedAmount = balance.format(currency);
    } else {
      statusColor = isDark ? Colors.green.shade300 : Colors.green.shade600;
      statusLabel = 'Settled';
      formattedAmount = balance.format(currency);
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: selectionMode
            ? (canSelect ? () => onSelectChanged?.call(!selected) : null)
            : onTap,
        child: Opacity(
          opacity: selectionMode && !canSelect ? 0.5 : 1.0,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              selectionMode ? 6 : 14,
              13,
              selectionMode ? 14 : 6,
              13,
            ),
            child: Row(
              children: [
                if (selectionMode)
                  Checkbox(
                    value: selected,
                    onChanged: canSelect ? onSelectChanged : null,
                  ),
                CircleAvatar(
                  radius: 22,
                  backgroundColor: avatarColor,
                  child: Text(
                    person.name.isNotEmpty ? person.name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        unpaidItemCount == 0
                            ? 'Nothing owed'
                            : '$unpaidItemCount unpaid ${unpaidItemCount == 1 ? "item" : "items"}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          formattedAmount,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: isSettled
                                ? theme.colorScheme.onSurfaceVariant
                                : statusColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 10,
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!selectionMode)
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 20),
                    onSelected: (val) {
                      switch (val) {
                        case 'details':
                          onTap();
                        case 'edit':
                          onEdit();
                        case 'settle':
                          onSettle();
                        case 'delete':
                          onDelete();
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'details',
                        child: Row(
                          children: [
                            Icon(Icons.receipt_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('View Items'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Edit Name'),
                          ],
                        ),
                      ),
                      if (unpaidItemCount > 0)
                        const PopupMenuItem(
                          value: 'settle',
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: 18,
                                color: Colors.green,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Settle All',
                                style: TextStyle(color: Colors.green),
                              ),
                            ],
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: Colors.red,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Delete Person',
                              style: TextStyle(color: Colors.red),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
