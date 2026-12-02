// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../core/utils/avatar_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../people/models/person_model.dart';
import '../../models/item_model.dart';

class ReceiptItemCard extends StatelessWidget {
  final Item item;
  final Map<String, Person> peopleMap;
  final String currency;
  final VoidCallback onTag;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const ReceiptItemCard({
    super.key,
    required this.item,
    required this.peopleMap,
    required this.currency,
    required this.onTag,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isTagged = item.assignedPersonIds.isNotEmpty;
    final lineTotal = item.itemPrice * item.itemQty;
    final isDiscount = lineTotal < 0;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isTagged
              ? theme.colorScheme.outlineVariant.withValues(
                  alpha: isDark ? 0.35 : 0.6,
                )
              : Colors.amber.shade700.withValues(alpha: 0.55),
          width: isTagged ? 1 : 1.2,
        ),
      ),
      child: InkWell(
        onTap: onTag,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.itemName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        if (item.componentsLabel != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              item.componentsLabel!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      formatMoney(lineTotal, currency),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: isDiscount
                            ? Colors.green.shade600
                            : theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 20),
                    padding: EdgeInsets.zero,
                    onSelected: (val) {
                      switch (val) {
                        case 'tag':
                          onTag();
                        case 'edit':
                          onEdit();
                        case 'delete':
                          onDelete();
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'tag',
                        child: Row(
                          children: [
                            Icon(Icons.person_add_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Assign Person'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Edit Item'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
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
                              'Delete Item',
                              style: TextStyle(color: Colors.red),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!isTagged)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_add_alt_1_outlined,
                        size: 14,
                        color: isDark
                            ? Colors.amber.shade300
                            : Colors.amber.shade900,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Tap to assign',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.amber.shade300
                              : Colors.amber.shade900,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final personId in item.assignedPersonIds)
                      _AssigneeChip(
                        person: peopleMap[personId],
                        isPaid: item.settledPersonIds.contains(personId),
                      ),
                    if (item.assignedPersonIds.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: Text(
                          '${formatMoney(item.sharePerPerson, currency)} ea',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssigneeChip extends StatelessWidget {
  final Person? person;
  final bool isPaid;

  const _AssigneeChip({required this.person, required this.isPaid});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSelf = person?.isSelf == true;
    final name = person?.name ?? 'Unknown';
    final badgeColor = isSelf
        ? theme.colorScheme.primary
        : avatarColorForName(name);

    return Container(
      padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
      decoration: BoxDecoration(
        color: isPaid
            ? Colors.green.withValues(alpha: 0.12)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isPaid
              ? Colors.green.withValues(alpha: 0.4)
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 10,
            backgroundColor: badgeColor,
            child: isSelf
                ? Icon(
                    Icons.person,
                    size: 12,
                    color: theme.colorScheme.onPrimary,
                  )
                : Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          Text(
            isPaid ? '$name ✓ paid' : name,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isPaid
                  ? Colors.green.shade700
                  : theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
