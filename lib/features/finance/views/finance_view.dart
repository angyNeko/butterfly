import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/currency_totals.dart';
import '../../../core/utils/money_format.dart';
import '../../accounts/controllers/accounts_controller.dart';
import '../../accounts/models/account_model.dart';
import '../../accounts/views/widgets/add_edit_account_dialog.dart';
import '../../receipts/views/receipt_detail_view.dart';
import '../../settings/controllers/settings_controller.dart';
import '../../settings/views/settings_view.dart';
import '../controllers/finance_controller.dart';
import '../models/finance_summary.dart';
import 'widgets/add_edit_transaction_sheet.dart';

enum _FeedFilter { all, expenses, income, transfers, receipts }

class FinanceView extends ConsumerStatefulWidget {
  const FinanceView({super.key});

  @override
  ConsumerState<FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends ConsumerState<FinanceView> {
  _FeedFilter _filter = _FeedFilter.all;

  List<FinanceFeedItem> _applyFilter(List<FinanceFeedItem> items) {
    switch (_filter) {
      case _FeedFilter.all:
        return items;
      case _FeedFilter.expenses:
        return items
            .where(
              (i) =>
                  i.kind == FinanceFeedKind.expense ||
                  i.kind == FinanceFeedKind.receipt,
            )
            .toList();
      case _FeedFilter.income:
        return items.where((i) => i.kind == FinanceFeedKind.income).toList();
      case _FeedFilter.transfers:
        return items.where((i) => i.kind == FinanceFeedKind.transfer).toList();
      case _FeedFilter.receipts:
        return items.where((i) => i.kind == FinanceFeedKind.receipt).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(financeControllerProvider);
    final accountsAsync = ref.watch(accountsControllerProvider);
    final selectedMonth = ref.watch(selectedMonthProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final theme = Theme.of(context);

    final monthLabel = DateFormat.yMMM().format(selectedMonth);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Finance'),
        actions: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Previous Month',
            onPressed: () =>
                ref.read(selectedMonthProvider.notifier).previousMonth(),
          ),
          TextButton(
            onPressed: () =>
                ref.read(selectedMonthProvider.notifier).resetToCurrent(),
            child: Text(
              monthLabel,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next Month',
            onPressed: () =>
                ref.read(selectedMonthProvider.notifier).nextMonth(),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsView()),
              );
            },
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading finance: $err')),
        data: (summary) {
          final filteredFeed = _applyFilter(summary.feedItems);

          return RefreshIndicator(
            onRefresh: () async {
              await Future.wait([
                ref.read(financeControllerProvider.notifier).refresh(),
                ref.read(accountsControllerProvider.notifier).refresh(),
              ]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                // 1. Monthly Cashflow Hero Card
                _CashflowHeroCard(
                  monthLabel: DateFormat.yMMMM().format(summary.month),
                  spendingTotals: summary.spendingTotals,
                  incomeTotals: summary.incomeTotals,
                  netTotals: summary.netTotals,
                  defaultCurrency: defaultCurrency,
                ),

                // 2. Wallets / Accounts Strip
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Wallets',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => showAddEditAccountDialog(context),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Wallet'),
                      ),
                    ],
                  ),
                ),
                accountsAsync.when(
                  loading: () => const SizedBox(
                    height: 98,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text('Error loading wallets: $e'),
                  ),
                  data: (balances) => SizedBox(
                    height: 102,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: balances.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) => _WalletCard(
                        balance: balances[index],
                        onTap: () => showAddEditAccountDialog(
                          context,
                          existing: balances[index].account,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // 3. Spending by Category
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'Spending by Category',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (summary.categoryBreakdown.isEmpty)
                  _EmptySectionCard(
                    icon: Icons.pie_chart_outline,
                    title: 'No spending in $monthLabel',
                    subtitle:
                        'Tag yourself as "Me" on receipt items or log an expense using + below.',
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            for (var i = 0;
                                i < summary.categoryBreakdown.length;
                                i++) ...[
                              _CategorySpendRow(
                                item: summary.categoryBreakdown[i],
                                defaultCurrency: defaultCurrency,
                              ),
                              if (i < summary.categoryBreakdown.length - 1)
                                const SizedBox(height: 12),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),

                // 4. Top Places (when available)
                if (summary.topStores.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      'Top Places',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < summary.topStores.length; i++) ...[
                            ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor:
                                    theme.colorScheme.secondaryContainer,
                                foregroundColor:
                                    theme.colorScheme.onSecondaryContainer,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              title: Text(
                                summary.topStores[i].storeName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${summary.topStores[i].entryCount} ${summary.topStores[i].entryCount == 1 ? "visit" : "visits"}',
                              ),
                              trailing: Text(
                                summary.topStores[i].totals
                                    .format(defaultCurrency),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            if (i < summary.topStores.length - 1)
                              const Divider(height: 1, indent: 56),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // 5. Activity Feed
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'Activity',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Row(
                    children: [
                      for (final f in _FeedFilter.values) ...[
                        FilterChip(
                          label: Text(_filterLabel(f)),
                          selected: _filter == f,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                if (filteredFeed.isEmpty)
                  _EmptySectionCard(
                    icon: Icons.receipt_long_outlined,
                    title: 'No matching activity',
                    subtitle: 'Nothing recorded for this filter in $monthLabel.',
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < filteredFeed.length; i++) ...[
                            _ActivityFeedTile(
                              item: filteredFeed[i],
                              onTap: () {
                                final entry = filteredFeed[i];
                                if (entry.transaction != null) {
                                  showAddEditTransactionSheet(
                                    context,
                                    existing: entry.transaction,
                                  );
                                } else if (entry.receipt != null) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ReceiptDetailView(
                                        receipt: entry.receipt!,
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                            if (i < filteredFeed.length - 1)
                              const Divider(height: 1, indent: 68),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'finance_fab',
        onPressed: () => showAddEditTransactionSheet(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Entry'),
      ),
    );
  }

  String _filterLabel(_FeedFilter f) {
    switch (f) {
      case _FeedFilter.all:
        return 'All';
      case _FeedFilter.expenses:
        return 'Expenses';
      case _FeedFilter.income:
        return 'Income';
      case _FeedFilter.transfers:
        return 'Transfers';
      case _FeedFilter.receipts:
        return 'Receipts';
    }
  }
}

class _CashflowHeroCard extends StatelessWidget {
  final String monthLabel;
  final CurrencyTotals spendingTotals;
  final CurrencyTotals incomeTotals;
  final CurrencyTotals netTotals;
  final String defaultCurrency;

  const _CashflowHeroCard({
    required this.monthLabel,
    required this.spendingTotals,
    required this.incomeTotals,
    required this.netTotals,
    required this.defaultCurrency,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final gradientColors = isDark
        ? [const Color(0xFF173D4A), const Color(0xFF0E2933)]
        : [const Color(0xFF0F6B6E), const Color(0xFF0A4C52)];

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 14),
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
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.insights_outlined,
                  size: 18,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
                const SizedBox(width: 8),
                Text(
                  'My Spending · $monthLabel',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                spendingTotals.format(defaultCurrency),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.6,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.16)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _HeroStat(
                    icon: Icons.arrow_downward,
                    iconColor: Colors.greenAccent.shade200,
                    label: 'Income',
                    value: incomeTotals.format(defaultCurrency),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _HeroStat(
                    icon: Icons.balance,
                    iconColor: Colors.amberAccent.shade100,
                    label: 'Net Cashflow',
                    value: netTotals.format(defaultCurrency),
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

class _HeroStat extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _HeroStat({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: iconColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _WalletCard extends StatelessWidget {
  final AccountBalance balance;
  final VoidCallback onTap;

  const _WalletCard({required this.balance, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = balance.account;

    return SizedBox(
      width: 170,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: acc.color.withValues(alpha: 0.16),
                      foregroundColor: acc.color,
                      child: Icon(acc.icon, size: 16),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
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
                            acc.subtitle,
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
                Text(
                  formatMoney(balance.currentBalance, acc.currency),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: balance.currentBalance < 0
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategorySpendRow extends StatelessWidget {
  final CategorySpend item;
  final String defaultCurrency;

  const _CategorySpendRow({
    required this.item,
    required this.defaultCurrency,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = item.category;
    final pct = (item.shareFraction * 100).round();

    return Column(
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: cat.color.withValues(alpha: 0.16),
              foregroundColor: cat.color,
              child: Icon(cat.icon, size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cat.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${item.entryCount} ${item.entryCount == 1 ? "entry" : "entries"} · $pct%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              item.totals.format(defaultCurrency),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: item.shareFraction,
            minHeight: 5,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            color: cat.color,
          ),
        ),
      ],
    );
  }
}

class _ActivityFeedTile extends StatelessWidget {
  final FinanceFeedItem item;
  final VoidCallback onTap;

  const _ActivityFeedTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color iconColor;
    final IconData iconData;
    final String amountText;
    final Color amountColor;

    switch (item.kind) {
      case FinanceFeedKind.income:
        iconColor = isDark ? Colors.green.shade300 : Colors.green.shade700;
        iconData = item.category?.icon ?? Icons.arrow_downward;
        amountText = '+${formatMoney(item.amount, item.currency)}';
        amountColor = iconColor;
        break;
      case FinanceFeedKind.transfer:
        iconColor = theme.colorScheme.primary;
        iconData = Icons.swap_horiz;
        amountText = formatMoney(item.amount, item.currency);
        amountColor = theme.colorScheme.onSurface;
        break;
      case FinanceFeedKind.receipt:
      case FinanceFeedKind.expense:
        iconColor = item.category?.color ?? theme.colorScheme.secondary;
        iconData = item.category?.icon ?? Icons.receipt_long_outlined;
        amountText = '-${formatMoney(item.amount, item.currency)}';
        amountColor = theme.colorScheme.onSurface;
        break;
    }

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: iconColor.withValues(alpha: 0.15),
        foregroundColor: iconColor,
        child: Icon(iconData, size: 20),
      ),
      title: Text(
        item.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${item.subtitle} · ${DateFormat.MMMd().format(item.date)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        amountText,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: amountColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _EmptySectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptySectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(icon, size: 34, color: theme.colorScheme.outline),
              const SizedBox(height: 8),
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
