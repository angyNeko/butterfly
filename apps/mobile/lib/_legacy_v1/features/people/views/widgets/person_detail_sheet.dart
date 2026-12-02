// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/avatar_colors.dart';
import '../../../../core/utils/currency_totals.dart';
import '../../../../core/utils/money_format.dart';
import '../../../accounts/controllers/accounts_controller.dart';
import '../../../notifications/controllers/notification_inbox_controller.dart';
import '../../../receipts/models/item_model.dart';
import '../../../receipts/models/receipt_model.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../controllers/people_controller.dart';
import '../../models/people_overview.dart';
import '../../models/person_model.dart';
import '../../models/settlement_model.dart';
import 'settle_balance_dialog.dart';

class PersonDetailSheet extends ConsumerStatefulWidget {
  final Person person;

  const PersonDetailSheet({super.key, required this.person});

  @override
  ConsumerState<PersonDetailSheet> createState() => _PersonDetailSheetState();
}

class _PersonDetailSheetState extends ConsumerState<PersonDetailSheet> {
  bool _selectionMode = false;
  final Set<String> _selectedItemIds = <String>{};

  CurrencyTotals _computeSubsetTotals(
    List<Item> subset,
    Map<String, Receipt> receiptsMap,
    String defaultCurrency,
  ) {
    final map = <String, double>{};
    for (final item in subset) {
      final receipt = receiptsMap[item.receiptId];
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final signed = (receipt != null && !receipt.isPaidBySelf)
          ? -item.sharePerPerson
          : item.sharePerPerson;
      map[cur] = (map[cur] ?? 0.0) + signed;
    }
    return CurrencyTotals.fromMap(map);
  }

  Future<void> _settleItems({
    required List<Item> targetItems,
    required PeopleOverview overview,
    required String defaultCurrency,
    String? scopeLabel,
  }) async {
    if (targetItems.isEmpty) return;

    final netBalance = _computeSubsetTotals(
      targetItems,
      overview.receiptsMap,
      defaultCurrency,
    );

    final result = await showSettleBalanceDialog(
      context,
      person: widget.person,
      itemCount: targetItems.length,
      netBalance: netBalance,
      scopeLabel: scopeLabel,
    );
    if (result == null || !mounted) return;

    final isFullSettle =
        targetItems.length ==
        overview.unpaidItemsFor(widget.person.personId).length;

    final settlements = await ref
        .read(peopleControllerProvider.notifier)
        .settlePerson(
          widget.person.personId,
          accountId: result.accountId,
          onlyItemIds: isFullSettle
              ? null
              : targetItems.map((i) => i.itemId).toSet(),
          settledDate: result.settledDate,
          note: result.note,
        );

    if (settlements.isNotEmpty) {
      if (result.linkedTransaction != null) {
        await ref
            .read(notificationInboxControllerProvider.notifier)
            .linkTransactionToSettlement(
              tx: result.linkedTransaction!,
              settlement: settlements.first,
            );
      }
      if (mounted) {
        setState(() {
          _selectionMode = false;
          _selectedItemIds.clear();
        });

        final settledTotals = CurrencyTotals.fromMap({
          for (final s in settlements)
            s.currency ?? defaultCurrency: s.amount.abs(),
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Settled ${settledTotals.format(defaultCurrency)} with ${widget.person.name} (${DateFormat.yMMMd().format(result.settledDate)})',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = ref.watch(currencyProvider);
    final overviewAsync = ref.watch(peopleControllerProvider);
    final theme = Theme.of(context);
    final avatarColor = avatarColorForName(widget.person.name);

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
        final items = overview.unpaidItemsFor(widget.person.personId);
        final total = overview.balanceFor(widget.person.personId);
        final isDark = theme.brightness == Brightness.dark;
        final isYouOwe = total.isNetYouOwe;
        final isOwedToYou = total.hasPositiveBalance;
        final amountColor = isYouOwe
            ? (isDark ? Colors.amber.shade300 : Colors.amber.shade800)
            : isOwedToYou
            ? theme.colorScheme.error
            : theme.colorScheme.onSurfaceVariant;
        final headerAmount = isYouOwe
            ? total.abs().format(cur)
            : total.format(cur);
        final headerLabel = isYouOwe
            ? 'You Owe'
            : isOwedToYou
            ? 'Owes You'
            : 'Settled';

        // Prune stale selections if items changed underneath.
        final validIds = {for (final i in items) i.itemId};
        _selectedItemIds.removeWhere((id) => !validIds.contains(id));
        if (items.isEmpty && _selectionMode) {
          _selectionMode = false;
        }

        // Group unpaid items by receipt (newest receipt first)
        final grouped = <String, List<Item>>{};
        for (final item in items) {
          grouped.putIfAbsent(item.receiptId, () => []).add(item);
        }
        final receiptIds = grouped.keys.toList()
          ..sort((a, b) {
            final ra = overview.receiptsMap[a];
            final rb = overview.receiptsMap[b];
            if (ra == null && rb == null) return 0;
            if (ra == null) return 1;
            if (rb == null) return -1;
            return rb.date.compareTo(ra.date);
          });

        final selectedItems = _selectionMode
            ? items.where((i) => _selectedItemIds.contains(i.itemId)).toList()
            : items;

        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.86,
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
                        widget.person.name.isNotEmpty
                            ? widget.person.name[0].toUpperCase()
                            : '?',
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
                            widget.person.name,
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
                              headerAmount,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: amountColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          Text(
                            headerLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                if (items.length > 1) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selectionMode
                              ? '${_selectedItemIds.length} of ${items.length} selected'
                              : 'Grouped by receipt (${receiptIds.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (_selectionMode)
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () {
                            setState(() {
                              if (_selectedItemIds.length == items.length) {
                                _selectedItemIds.clear();
                              } else {
                                _selectedItemIds
                                  ..clear()
                                  ..addAll(items.map((i) => i.itemId));
                              }
                            });
                          },
                          child: Text(
                            _selectedItemIds.length == items.length
                                ? 'Clear'
                                : 'All',
                          ),
                        ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () {
                          setState(() {
                            _selectionMode = !_selectionMode;
                            if (_selectionMode && _selectedItemIds.isEmpty) {
                              _selectedItemIds.addAll(
                                items.map((i) => i.itemId),
                              );
                            } else if (!_selectionMode) {
                              _selectedItemIds.clear();
                            }
                          });
                        },
                        icon: Icon(
                          _selectionMode
                              ? Icons.close
                              : Icons.checklist_outlined,
                          size: 16,
                        ),
                        label: Text(_selectionMode ? 'Done' : 'Partial Settle'),
                      ),
                    ],
                  ),
                ] else
                  const SizedBox(height: 10),
                const Divider(height: 1),

                // Items breakdown list (grouped by receipt)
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
                                'No open balance with ${widget.person.name}.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView(
                          children: [
                            for (final rid in receiptIds) ...[
                              _buildReceiptGroupHeader(
                                context: context,
                                receipt: overview.receiptsMap[rid],
                                groupItems: grouped[rid]!,
                                overview: overview,
                                defaultCurrency: cur,
                                showQuickSettle:
                                    !_selectionMode && receiptIds.length > 1,
                              ),
                              for (final item in grouped[rid]!)
                                _buildItemRow(
                                  context: context,
                                  item: item,
                                  receipt: overview.receiptsMap[item.receiptId],
                                  defaultCurrency: cur,
                                  isDark: isDark,
                                ),
                              const Divider(height: 8),
                            ],
                          ],
                        ),
                ),

                _SettlementHistorySection(
                  person: widget.person,
                  currency: cur,
                  receiptsMap: overview.receiptsMap,
                ),

                if (items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final text = overview.buildShareSummary(
                              widget.person,
                              cur,
                            );
                            await Clipboard.setData(ClipboardData(text: text));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Copied ${widget.person.name}\'s bill summary',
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
                          onPressed: selectedItems.isEmpty
                              ? null
                              : () => _settleItems(
                                  targetItems: selectedItems,
                                  overview: overview,
                                  defaultCurrency: cur,
                                  scopeLabel: _selectionMode
                                      ? 'Settle ${selectedItems.length} Selected?'
                                      : 'Settle All?',
                                ),
                          icon: const Icon(
                            Icons.check_circle_outline,
                            size: 18,
                          ),
                          label: Text(
                            _selectionMode
                                ? 'Settle (${selectedItems.length})'
                                : 'Settle All',
                          ),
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

  Widget _buildReceiptGroupHeader({
    required BuildContext context,
    required Receipt? receipt,
    required List<Item> groupItems,
    required PeopleOverview overview,
    required String defaultCurrency,
    required bool showQuickSettle,
  }) {
    final theme = Theme.of(context);
    final isPaidByOther = receipt != null && !receipt.isPaidBySelf;
    final storeLabel = receipt?.store ?? 'Receipt';
    final dateLabel = receipt != null
        ? DateFormat.yMMMd().format(receipt.date)
        : '';

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Row(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 15,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              [
                storeLabel,
                if (dateLabel.isNotEmpty) dateLabel,
                if (isPaidByOther) 'Paid by ${widget.person.name}',
              ].join(' · '),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (showQuickSettle)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 28),
              ),
              onPressed: () => _settleItems(
                targetItems: groupItems,
                overview: overview,
                defaultCurrency: defaultCurrency,
                scopeLabel: 'Settle "$storeLabel"?',
              ),
              child: const Text('Settle Receipt'),
            ),
        ],
      ),
    );
  }

  Widget _buildItemRow({
    required BuildContext context,
    required Item item,
    required Receipt? receipt,
    required String defaultCurrency,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final isPaidByOther = receipt != null && !receipt.isPaidBySelf;
    final itemCurrency = resolveReceiptCurrency(receipt, defaultCurrency);
    final isSplit = item.assignedPersonIds.length > 1;
    final isChecked = _selectedItemIds.contains(item.itemId);

    return ListTile(
      dense: _selectionMode,
      contentPadding: EdgeInsets.zero,
      onTap: _selectionMode
          ? () {
              setState(() {
                if (isChecked) {
                  _selectedItemIds.remove(item.itemId);
                } else {
                  _selectedItemIds.add(item.itemId);
                }
              });
            }
          : null,
      leading: _selectionMode
          ? Checkbox(
              value: isChecked,
              onChanged: (checked) {
                setState(() {
                  if (checked == true) {
                    _selectedItemIds.add(item.itemId);
                  } else {
                    _selectedItemIds.remove(item.itemId);
                  }
                });
              },
            )
          : null,
      title: Row(
        children: [
          Flexible(
            child: Text(
              item.itemName,
              style: const TextStyle(fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isPaidByOther) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'You owe',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: item.componentsLabel != null
          ? Text(
              item.componentsLabel!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${isPaidByOther ? "-" : ""}${formatMoney(item.sharePerPerson, itemCurrency)}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isPaidByOther
                      ? (isDark ? Colors.amber.shade300 : Colors.amber.shade800)
                      : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (isSplit)
                Text(
                  'split ${item.assignedPersonIds.length} ways',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (!_selectionMode) ...[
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
                  .untagItemForPerson(
                    item,
                    isPaidByOther ? Person.selfId : widget.person.personId,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SettlementHistorySection extends ConsumerStatefulWidget {
  final Person person;
  final String currency;
  final Map<String, Receipt> receiptsMap;

  const _SettlementHistorySection({
    required this.person,
    required this.currency,
    required this.receiptsMap,
  });

  @override
  ConsumerState<_SettlementHistorySection> createState() =>
      _SettlementHistorySectionState();
}

class _SettlementHistorySectionState
    extends ConsumerState<_SettlementHistorySection> {
  bool _showAll = false;
  final Set<String> _expandedIds = <String>{};

  Future<void> _confirmUndo(BuildContext context, Settlement s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Undo Settlement?'),
        content: Text(
          'Restore ${s.itemIds.length} ${s.itemIds.length == 1 ? "item" : "items"} '
          'as unpaid with ${widget.person.name} and reverse any linked wallet change?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Undo'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(peopleControllerProvider.notifier).undoSettlement(s);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Undid settlement with ${widget.person.name}'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settlementsAsync = ref.watch(
      personSettlementsProvider(widget.person.personId),
    );
    final accountsMap =
        ref.watch(accountsMapProvider).asData?.value ?? const {};
    final itemsMap =
        ref.watch(settlementItemsMapProvider).asData?.value ?? const {};

    return settlementsAsync.maybeWhen(
      data: (settlements) {
        if (settlements.isEmpty) return const SizedBox.shrink();
        final visible = _showAll ? settlements : settlements.take(3).toList();
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 230),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 2),
                        child: Text(
                          'Settlement history (${settlements.length})',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    if (settlements.length > 3)
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => setState(() => _showAll = !_showAll),
                        child: Text(_showAll ? 'Show less' : 'Show all'),
                      ),
                  ],
                ),
                for (final s in visible) ...[
                  Builder(
                    builder: (context) {
                      final isExpanded = _expandedIds.contains(s.settlementId);
                      final cur = s.currency ?? widget.currency;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            onTap: () {
                              setState(() {
                                if (isExpanded) {
                                  _expandedIds.remove(s.settlementId);
                                } else {
                                  _expandedIds.add(s.settlementId);
                                }
                              });
                            },
                            leading: Icon(
                              Icons.check_circle,
                              color: Colors.green.shade500,
                              size: 20,
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    s.isMutualOffset
                                        ? 'Offset settled (${formatMoney(0, cur)})'
                                        : s.isYouPaidThem
                                        ? 'You paid ${formatMoney(s.amount.abs(), cur)}'
                                        : 'Paid you ${formatMoney(s.amount, cur)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                if (s.batchId != null) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Batch',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              [
                                'Settled ${DateFormat.yMMMd().format(s.date)}',
                                '${s.itemIds.length} ${s.itemIds.length == 1 ? "item" : "items"}',
                                if (s.accountId != null &&
                                    accountsMap[s.accountId!] != null)
                                  accountsMap[s.accountId!]!.name,
                                if (s.note != null && s.note!.isNotEmpty)
                                  s.note!,
                              ].join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isExpanded
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                  size: 18,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                IconButton(
                                  icon: const Icon(Icons.undo, size: 18),
                                  tooltip: 'Undo settlement',
                                  onPressed: () => _confirmUndo(context, s),
                                ),
                              ],
                            ),
                          ),
                          if (isExpanded && s.itemIds.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(34, 0, 8, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final itemId in s.itemIds)
                                    Builder(
                                      builder: (context) {
                                        final item = itemsMap[itemId];
                                        if (item == null) {
                                          return const SizedBox.shrink();
                                        }
                                        final receipt =
                                            widget.receiptsMap[item.receiptId];
                                        final itemCur = resolveReceiptCurrency(
                                          receipt,
                                          cur,
                                        );
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 2,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${item.itemName}${receipt != null ? " (${receipt.store})" : ""}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                formatMoney(
                                                  item.sharePerPerson,
                                                  itemCur,
                                                ),
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}
