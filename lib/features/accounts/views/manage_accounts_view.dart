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

/// Dedicated management page for Wallets, Banks & Credit Cards:
/// - Hold & drag up/down (or drag the handle) to set custom display order.
/// - Toggle which accounts appear on the Home screen's Wallets & Cards strip.
/// - Tap any card to edit its PH brand color, limit, last 4 digits, or archive.
class ManageAccountsView extends ConsumerStatefulWidget {
  const ManageAccountsView({super.key});

  @override
  ConsumerState<ManageAccountsView> createState() => _ManageAccountsViewState();
}

class _ManageAccountsViewState extends ConsumerState<ManageAccountsView> {
  /// Optimistic local order kept while a drag-reorder persists so there is
  /// zero visual snap-back.
  List<AccountBalance>? _optimisticBalances;

  Future<void> _onReorderItem(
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

  Future<void> _toggleShowOnHome(Account account) async {
    HapticFeedback.selectionClick();
    await ref
        .read(accountsControllerProvider.notifier)
        .setShowOnHome(account, !account.showOnHome);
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
            final shownCount = balances
                .where((b) => b.account.showOnHome)
                .length;
            final archived = archivedAsync.asData?.value ?? const <Account>[];

            return Column(
              children: [
                // Summary & quick-toggle banner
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
                                'Hold & drag to reorder · Tap eye to pin on Home',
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

                // Reorderable list of active wallets & cards
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                    buildDefaultDragHandles: false,
                    itemCount: balances.length,
                    onReorderItem: (oldIndex, newIndex) =>
                        _onReorderItem(balances, oldIndex, newIndex),
                    proxyDecorator: (child, index, animation) {
                      return AnimatedBuilder(
                        animation: animation,
                        builder: (context, child) {
                          final elev = lerpDouble(0, 12, animation.value) ?? 6;
                          return Material(
                            color: Colors.transparent,
                            elevation: elev,
                            shadowColor: Colors.black.withValues(
                              alpha: isDark ? 0.55 : 0.25,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            child: Transform.scale(
                              scale: lerpDouble(1.0, 1.02, animation.value)!,
                              child: child,
                            ),
                          );
                        },
                        child: child,
                      );
                    },
                    footer: archived.isEmpty
                        ? null
                        : _ArchivedAccountsSection(archived: archived),
                    itemBuilder: (context, index) {
                      final balance = balances[index];
                      final acc = balance.account;
                      final colorName = Account.colorNameFor(acc.colorValue);

                      return Padding(
                        key: ValueKey(acc.accountId),
                        padding: const EdgeInsets.only(bottom: 10),
                        child: ReorderableDelayedDragStartListener(
                          index: index,
                          child: HyperGlassCard(
                            borderRadius: 20,
                            onTap: () => showAddEditAccountDialog(
                              context,
                              existing: acc,
                            ),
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
                                      color: theme.colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.7),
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
                                  child: Icon(
                                    acc.icon,
                                    size: 19,
                                    color: acc.color,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              acc.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                          if (!acc.showOnHome) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 1.5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: theme
                                                    .colorScheme
                                                    .surfaceContainerHighest,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                'Hidden',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      fontSize: 9.5,
                                                      color: theme
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        colorName != null
                                            ? '${acc.subtitle} · $colorName'
                                            : acc.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        balance.availableCredit != null
                                            ? '${formatMoney(balance.availableCredit!, acc.currency)} avail · Owed ${formatMoney(balance.amountOwed, acc.currency)}'
                                            : (acc.isCreditCard
                                                  ? 'Owed ${formatMoney(balance.amountOwed, acc.currency)}'
                                                  : formatMoney(
                                                      balance.currentBalance,
                                                      acc.currency,
                                                    )),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              color: theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.8),
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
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
                                        : theme.colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.55),
                                  ),
                                  onPressed: () => _toggleShowOnHome(acc),
                                ),
                                IconButton(
                                  tooltip: 'Open Ledger',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.receipt_long_outlined,
                                    size: 19,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  onPressed: () => showAccountLedgerSheet(
                                    context,
                                    initialBalance: balance,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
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
                            acc.subtitle,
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
