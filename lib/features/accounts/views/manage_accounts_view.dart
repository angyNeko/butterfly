// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/money_format.dart';
import '../controllers/accounts_controller.dart';
import '../models/account_model.dart';
import 'widgets/account_ledger_sheet.dart';
import 'widgets/add_edit_account_dialog.dart';

enum _ManageMode { bySource, allAccounts }

class _SourceGroup {
  final String name;
  final List<AccountBalance> balances;

  const _SourceGroup({required this.name, required this.balances});

  int get shownCount => balances.where((b) => b.account.showOnHome).length;

  bool get anyShown => shownCount > 0;

  Color get brandColor {
    final suggested = Account.suggestColorForName(name);
    if (suggested != null) return Color(suggested);
    return balances.first.account.color;
  }

  IconData get icon {
    if (balances.length == 1) return balances.first.account.icon;
    final hasWallet = balances.any(
      (b) => b.account.type == AccountType.ewallet,
    );
    final hasBank = balances.any((b) => b.account.type == AccountType.bank);
    final hasCard = balances.any((b) => b.account.isCreditCard);
    if (hasWallet && hasCard) return Icons.account_balance_wallet_outlined;
    if (hasBank && hasCard) return Icons.account_balance_outlined;
    if (hasCard) return Icons.credit_card_outlined;
    if (hasBank) return Icons.account_balance_outlined;
    if (hasWallet) return Icons.account_balance_wallet_outlined;
    return Icons.payments_outlined;
  }

  String get compositionSummary {
    var wallets = 0;
    var banks = 0;
    var cards = 0;
    var cash = 0;
    for (final b in balances) {
      switch (b.account.type) {
        case AccountType.cash:
          cash++;
        case AccountType.ewallet:
          wallets++;
        case AccountType.bank:
          banks++;
        case AccountType.creditCard:
          cards++;
      }
    }
    final parts = <String>[
      if (cash > 0) (cash == 1 ? 'Cash' : '$cash Cash'),
      if (wallets > 0) (wallets == 1 ? 'Wallet' : '$wallets Wallets'),
      if (banks > 0) (banks == 1 ? 'Bank' : '$banks Banks'),
      if (cards > 0) (cards == 1 ? 'Card' : '$cards Cards'),
    ];
    return parts.join(' · ');
  }
}

/// Groups active [AccountBalance] entries by their `effectiveSourceName`,
/// preserving the user's custom display order.
List<_SourceGroup> _groupBySource(List<AccountBalance> balances) {
  final byKey = <String, List<AccountBalance>>{};
  final displayNames = <String, String>{};
  final keyOrder = <String>[];

  for (final bal in balances) {
    final name = bal.account.effectiveSourceName;
    final key = name.toLowerCase();
    if (!byKey.containsKey(key)) {
      byKey[key] = [];
      displayNames[key] = name;
      keyOrder.add(key);
    }
    byKey[key]!.add(bal);
  }

  return [
    for (final key in keyOrder)
      _SourceGroup(name: displayNames[key]!, balances: byKey[key]!),
  ];
}

/// Dedicated management page for Sources, Wallets, Banks & Credit Cards:
/// - **By Source** (default): manage providers like Maya (Wallet, Savings,
///   Landers CC, Black CC) together, drag sources up/down, and tap a source to
///   manage its individual wallets & cards.
/// - **All Cards**: flat hold & drag list across all accounts to customize the
///   exact Home strip order.
class ManageAccountsView extends ConsumerStatefulWidget {
  const ManageAccountsView({super.key});

  @override
  ConsumerState<ManageAccountsView> createState() => _ManageAccountsViewState();
}

class _ManageAccountsViewState extends ConsumerState<ManageAccountsView> {
  _ManageMode _mode = _ManageMode.bySource;
  List<AccountBalance>? _optimisticBalances;
  List<_SourceGroup>? _optimisticGroups;

  Future<void> _onReorderAll(
    List<AccountBalance> current,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) return;

    final updated = List<AccountBalance>.from(current);
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);

    setState(() => _optimisticBalances = updated);
    HapticFeedback.lightImpact();

    await ref.read(accountsControllerProvider.notifier).reorderAccounts([
      for (final b in updated) b.account,
    ]);

    if (mounted) {
      setState(() => _optimisticBalances = null);
    }
  }

  Future<void> _onReorderSources(
    List<_SourceGroup> current,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) return;

    final updated = List<_SourceGroup>.from(current);
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);

    setState(() => _optimisticGroups = updated);
    HapticFeedback.lightImpact();

    await ref.read(accountsControllerProvider.notifier).reorderSourceGroups([
      for (final g in updated) [for (final b in g.balances) b.account],
    ]);

    if (mounted) {
      setState(() => _optimisticGroups = null);
    }
  }

  Future<void> _toggleShowOnHome(Account account) async {
    HapticFeedback.selectionClick();
    await ref
        .read(accountsControllerProvider.notifier)
        .setShowOnHome(account, !account.showOnHome);
  }

  Future<void> _toggleSourceShowOnHome(_SourceGroup group) async {
    HapticFeedback.selectionClick();
    final next = !group.anyShown;
    await ref.read(accountsControllerProvider.notifier).setSourceShowOnHome([
      for (final b in group.balances) b.account,
    ], next);
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsControllerProvider);
    final archivedAsync = ref.watch(archivedAccountsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return HyperAmbientCanvas(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text(
            'Wallets & Cards',
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.3),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.tonalIcon(
                onPressed: () => showAddEditAccountDialog(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: accountsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) =>
              Center(child: Text('Error loading accounts: $err')),
          data: (liveBalances) {
            final balances =
                (_optimisticBalances != null &&
                    _optimisticBalances!.length == liveBalances.length)
                ? _optimisticBalances!
                : liveBalances;
            final liveGroups = _groupBySource(liveBalances);
            final groups =
                (_optimisticGroups != null &&
                    _optimisticGroups!.length == liveGroups.length)
                ? _optimisticGroups!
                : liveGroups;
            final shownCount = balances
                .where((b) => b.account.showOnHome)
                .length;
            final archived = archivedAsync.asData?.value ?? const <Account>[];

            return Column(
              children: [
                // Mode switcher (By Source vs All Cards)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: HyperSegmentedControl<_ManageMode>(
                    selected: _mode,
                    segments: [
                      HyperSegment(
                        value: _ManageMode.bySource,
                        icon: Icons.workspaces_outlined,
                        label: 'By Source (${groups.length})',
                      ),
                      HyperSegment(
                        value: _ManageMode.allAccounts,
                        icon: Icons.view_list_rounded,
                        label: 'All (${balances.length})',
                      ),
                    ],
                    onChanged: (next) => setState(() => _mode = next),
                  ),
                ),

                // Summary & quick-toggle banner
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: HyperGlassCard(
                    borderRadius: 18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.swap_vert_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$shownCount of ${balances.length} shown on Home',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _mode == _ManageMode.bySource
                                    ? 'Tap a source to manage its cards · Hold & drag to reorder'
                                    : 'Hold & drag to reorder · Tap eye to pin on Home',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (shownCount < balances.length)
                          TextButton(
                            onPressed: () => ref
                                .read(accountsControllerProvider.notifier)
                                .setAllShowOnHome(true),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            child: const Text('Show all'),
                          ),
                      ],
                    ),
                  ),
                ),

                // Reorderable body
                Expanded(
                  child: _mode == _ManageMode.bySource
                      ? _buildSourcesList(
                          context,
                          groups: groups,
                          archived: archived,
                          isDark: isDark,
                        )
                      : _buildAllAccountsList(
                          context,
                          balances: balances,
                          archived: archived,
                          isDark: isDark,
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSourcesList(
    BuildContext context, {
    required List<_SourceGroup> groups,
    required List<Account> archived,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
      buildDefaultDragHandles: false,
      itemCount: groups.length,
      onReorderItem: (oldIndex, newIndex) =>
          _onReorderSources(groups, oldIndex, newIndex),
      proxyDecorator: (child, index, animation) =>
          _dragProxyDecorator(child, animation, isDark),
      footer: archived.isEmpty
          ? null
          : _ArchivedAccountsSection(archived: archived),
      itemBuilder: (context, index) {
        final group = groups[index];
        final brandColor = group.brandColor;
        final singleBalance = group.balances.length == 1
            ? group.balances.first
            : null;

        return Padding(
          key: ValueKey('src_${group.name.toLowerCase()}'),
          padding: const EdgeInsets.only(bottom: 10),
          child: ReorderableDelayedDragStartListener(
            index: index,
            child: HyperGlassCard(
              borderRadius: 20,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SourceAccountsView(sourceName: group.name),
                  ),
                );
              },
              padding: const EdgeInsets.fromLTRB(10, 12, 8, 12),
              child: Row(
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      child: Icon(
                        Icons.drag_handle_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: brandColor.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: brandColor.withValues(alpha: 0.55),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(group.icon, size: 20, color: brandColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                group.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: brandColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${group.balances.length}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: brandColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          group.balances.length > 1
                              ? '${group.compositionSummary} · ${group.shownCount}/${group.balances.length} on Home'
                              : (singleBalance!.account.showOnHome
                                    ? singleBalance.account.subtitle
                                    : '${singleBalance.account.subtitle} · Hidden on Home'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (group.balances.length > 1) ...[
                          const SizedBox(height: 3),
                          Text(
                            group.balances
                                .map((b) => b.account.name)
                                .join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.78,
                              ),
                            ),
                          ),
                        ] else if (singleBalance != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            _balanceLine(singleBalance),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.8,
                              ),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: group.anyShown
                        ? 'Hide ${group.name} from Home'
                        : 'Show ${group.name} on Home',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      group.anyShown
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: group.anyShown
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.55,
                            ),
                    ),
                    onPressed: () => _toggleSourceShowOnHome(group),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAllAccountsList(
    BuildContext context, {
    required List<AccountBalance> balances,
    required List<Account> archived,
    required bool isDark,
  }) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
      buildDefaultDragHandles: false,
      itemCount: balances.length,
      onReorderItem: (oldIndex, newIndex) =>
          _onReorderAll(balances, oldIndex, newIndex),
      proxyDecorator: (child, index, animation) =>
          _dragProxyDecorator(child, animation, isDark),
      footer: archived.isEmpty
          ? null
          : _ArchivedAccountsSection(archived: archived),
      itemBuilder: (context, index) => _AccountManageTile(
        key: ValueKey(balances[index].account.accountId),
        index: index,
        balance: balances[index],
        showSourceInSubtitle: true,
        onToggleHome: () => _toggleShowOnHome(balances[index].account),
      ),
    );
  }
}

/// Sub-page for managing all wallets, savings, and credit cards under a single
/// provider / source (e.g. `Maya` -> Maya Wallet, Maya Savings, Landers CC,
/// Maya Black CC).
class SourceAccountsView extends ConsumerStatefulWidget {
  final String sourceName;

  const SourceAccountsView({super.key, required this.sourceName});

  @override
  ConsumerState<SourceAccountsView> createState() => _SourceAccountsViewState();
}

class _SourceAccountsViewState extends ConsumerState<SourceAccountsView> {
  List<AccountBalance>? _optimisticSubset;

  Future<void> _onReorder(
    List<AccountBalance> allBalances,
    List<AccountBalance> currentSubset,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) return;

    final updated = List<AccountBalance>.from(currentSubset);
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);

    setState(() => _optimisticSubset = updated);
    HapticFeedback.lightImpact();

    await ref
        .read(accountsControllerProvider.notifier)
        .reorderWithinSource(
          allActiveAccounts: [for (final b in allBalances) b.account],
          reorderedSubset: [for (final b in updated) b.account],
        );

    if (mounted) {
      setState(() => _optimisticSubset = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsControllerProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final targetKey = widget.sourceName.toLowerCase();
    final brandColorVal = Account.suggestColorForName(widget.sourceName);
    final brandColor = brandColorVal != null
        ? Color(brandColorVal)
        : theme.colorScheme.primary;

    return HyperAmbientCanvas(
      accentColor: brandColor,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            widget.sourceName,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.tonalIcon(
                onPressed: () => showAddEditAccountDialog(
                  context,
                  initialSourceName: widget.sourceName,
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: accountsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) =>
              Center(child: Text('Error loading accounts: $err')),
          data: (allBalances) {
            final liveSubset = allBalances
                .where(
                  (b) =>
                      b.account.effectiveSourceName.toLowerCase() == targetKey,
                )
                .toList();
            final subset =
                (_optimisticSubset != null &&
                    _optimisticSubset!.length == liveSubset.length)
                ? _optimisticSubset!
                : liveSubset;

            if (subset.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 40,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No wallets or cards under ${widget.sourceName}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => showAddEditAccountDialog(
                          context,
                          initialSourceName: widget.sourceName,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text('Add to ${widget.sourceName}'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final shownCount = subset.where((b) => b.account.showOnHome).length;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: HyperGlassCard(
                    borderRadius: 18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.swap_vert_rounded,
                          size: 18,
                          color: brandColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$shownCount of ${subset.length} shown on Home',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Hold & drag to reorder · Tap card to edit color or details',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                    buildDefaultDragHandles: false,
                    itemCount: subset.length,
                    onReorderItem: (oldIndex, newIndex) =>
                        _onReorder(allBalances, subset, oldIndex, newIndex),
                    proxyDecorator: (child, index, animation) =>
                        _dragProxyDecorator(child, animation, isDark),
                    itemBuilder: (context, index) => _AccountManageTile(
                      key: ValueKey(subset[index].account.accountId),
                      index: index,
                      balance: subset[index],
                      showSourceInSubtitle: false,
                      onToggleHome: () async {
                        HapticFeedback.selectionClick();
                        await ref
                            .read(accountsControllerProvider.notifier)
                            .setShowOnHome(
                              subset[index].account,
                              !subset[index].account.showOnHome,
                            );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AccountManageTile extends StatelessWidget {
  final int index;
  final AccountBalance balance;
  final bool showSourceInSubtitle;
  final VoidCallback onToggleHome;

  const _AccountManageTile({
    super.key,
    required this.index,
    required this.balance,
    required this.showSourceInSubtitle,
    required this.onToggleHome,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = balance.account;
    final colorName = Account.colorNameFor(acc.colorValue);
    final baseSub = showSourceInSubtitle
        ? acc.subtitleWithSource
        : acc.subtitle;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ReorderableDelayedDragStartListener(
        index: index,
        child: HyperGlassCard(
          borderRadius: 20,
          onTap: () => showAddEditAccountDialog(context, existing: acc),
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Icon(
                    Icons.drag_handle_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: acc.color.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: acc.color.withValues(alpha: 0.55),
                    width: 1.5,
                  ),
                ),
                child: Icon(acc.icon, size: 19, color: acc.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            acc.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!acc.showOnHome) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Hidden',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      colorName != null ? '$baseSub · $colorName' : baseSub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _balanceLine(balance),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.8,
                        ),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: acc.showOnHome
                    ? 'Shown on Home (tap to hide)'
                    : 'Hidden from Home (tap to show)',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  acc.showOnHome
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_outlined,
                  size: 20,
                  color: acc.showOnHome
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.55,
                        ),
                ),
                onPressed: onToggleHome,
              ),
              IconButton(
                tooltip: 'Open Ledger',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.receipt_long_outlined,
                  size: 19,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onPressed: () =>
                    showAccountLedgerSheet(context, initialBalance: balance),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _balanceLine(AccountBalance balance) {
  final acc = balance.account;
  if (balance.availableCredit != null) {
    return '${formatMoney(balance.availableCredit!, acc.currency)} avail · Owed ${formatMoney(balance.amountOwed, acc.currency)}';
  }
  if (acc.isCreditCard) {
    return 'Owed ${formatMoney(balance.amountOwed, acc.currency)}';
  }
  return formatMoney(balance.currentBalance, acc.currency);
}

Widget _dragProxyDecorator(
  Widget child,
  Animation<double> animation,
  bool isDark,
) {
  return AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final elev = lerpDouble(0, 12, animation.value) ?? 6;
      return Material(
        color: Colors.transparent,
        elevation: elev,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.25),
        borderRadius: BorderRadius.circular(20),
        child: Transform.scale(
          scale: lerpDouble(1.0, 1.02, animation.value)!,
          child: child,
        ),
      );
    },
    child: child,
  );
}

class _ArchivedAccountsSection extends ConsumerWidget {
  final List<Account> archived;

  const _ArchivedAccountsSection({required this.archived});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'ARCHIVED (${archived.length})',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final acc in archived)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: HyperGlassCard(
                borderRadius: 18,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: acc.color.withValues(alpha: 0.14),
                      foregroundColor: acc.color,
                      child: Icon(acc.icon, size: 16),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            acc.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            acc.subtitleWithSource,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => ref
                          .read(accountsControllerProvider.notifier)
                          .unarchiveAccount(acc),
                      child: const Text('Restore'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
