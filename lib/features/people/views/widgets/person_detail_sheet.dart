import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/avatar_colors.dart';
import '../../../../core/utils/currency_totals.dart';
import '../../../../core/utils/money_format.dart';
import '../../../receipts/models/item_model.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../controllers/people_controller.dart';
import '../../models/person_model.dart';

class PersonDetailSheet extends ConsumerWidget {
  final Person person;
  final void Function(List<Item> unpaidItems, CurrencyTotals owed) onSettleAll;

  const PersonDetailSheet({
    super.key,
    required this.person,
    required this.onSettleAll,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cur = ref.watch(currencyProvider);
    final overviewAsync = ref.watch(peopleControllerProvider);
    final theme = Theme.of(context);
    final avatarColor = avatarColorForName(person.name);

    return overviewAsync.when(
      loading: () => const SizedBox(
        height: 240,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: Text('Error: $err'),
      ),
      data: (overview) {
        final items = overview.unpaidItemsFor(person.personId);
        final total = overview.balanceFor(person.personId);
        final isOwed = total.hasPositiveBalance;

        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.82,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Person Header
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: avatarColor,
                      child: Text(
                        person.name.isNotEmpty ? person.name[0].toUpperCase() : '?',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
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
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${items.length} unpaid ${items.length == 1 ? "item" : "items"}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 165),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              total.format(cur),
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: isOwed
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.onSurfaceVariant,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          Text(
                            isOwed ? 'Total Owed' : 'Settled',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                const Divider(),

                // Items breakdown list
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: 54,
                                color: Colors.green.shade500,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'All settled!',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Nothing owed by ${person.name}.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final receipt = overview.receiptsMap[item.receiptId];
                            final itemCurrency =
                                (receipt?.currency?.isNotEmpty == true)
                                    ? receipt!.currency!
                                    : cur;
                            final isSplit = item.assignedPersonIds.length > 1;
                            final receiptLabel = receipt != null
                                ? '${receipt.store} • ${DateFormat.yMMMd().format(receipt.date)}'
                                : 'Receipt';

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                item.itemName,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                [
                                  if (item.componentsLabel != null)
                                    item.componentsLabel!,
                                  receiptLabel,
                                ].join('\n'),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        formatMoney(
                                          item.sharePerPerson,
                                          itemCurrency,
                                        ),
                                        style: theme.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      if (isSplit)
                                        Text(
                                          'split ${item.assignedPersonIds.length} ways',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color:
                                                theme.colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(width: 4),
                                  IconButton(
                                    icon: Icon(
                                      Icons.remove_circle_outline,
                                      size: 20,
                                      color: theme.colorScheme.error,
                                    ),
                                    tooltip: 'Untag item',
                                    onPressed: () => ref
                                        .read(peopleControllerProvider.notifier)
                                        .untagItemForPerson(item, person.personId),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),

                _SettlementHistorySection(personId: person.personId, currency: cur),

                if (items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final text = overview.buildShareSummary(person, cur);
                            await Clipboard.setData(ClipboardData(text: text));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Copied ${person.name}\'s bill summary',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.copy_outlined, size: 18),
                          label: const Text('Copy Summary'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => onSettleAll(items, total),
                          icon: const Icon(Icons.check_circle_outline, size: 18),
                          label: const Text('Settle All'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SettlementHistorySection extends ConsumerWidget {
  final String personId;
  final String currency;

  const _SettlementHistorySection({
    required this.personId,
    required this.currency,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settlementsAsync = ref.watch(personSettlementsProvider(personId));

    return settlementsAsync.maybeWhen(
      data: (settlements) {
        if (settlements.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Divider(),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: Text(
                'Settlement history',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final s in settlements.take(4))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.check_circle,
                  color: Colors.green.shade500,
                  size: 20,
                ),
                title: Text(
                  'Paid ${formatMoney(s.amount, s.currency ?? currency)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                subtitle: Text(
                  '${DateFormat.yMMMd().add_jm().format(s.date)} • '
                  '${s.itemIds.length} ${s.itemIds.length == 1 ? "item" : "items"}',
                ),
              ),
          ],
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}
