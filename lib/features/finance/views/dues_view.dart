// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/views/main_view.dart';
import '../../accounts/controllers/accounts_controller.dart';
import '../../accounts/models/account_model.dart';
import '../../accounts/views/widgets/account_ledger_sheet.dart';
import '../../dashboard/controllers/dashboard_controller.dart';
import '../../installments/controllers/installments_controller.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../installments/views/widgets/add_edit_installment_dialog.dart';
import '../../installments/views/widgets/pay_installment_dialog.dart';
import '../../recurring/controllers/recurring_controller.dart';
import '../../recurring/models/recurring_rule_model.dart';
import '../../recurring/views/widgets/add_edit_recurring_sheet.dart';
import '../../settings/controllers/settings_controller.dart';
import '../models/monthly_dues.dart';

enum _DuesGroupMode { bySource, byDate }

enum _DuesStatusFilter { all, unpaid, paid }

/// Dedicated full-screen Monthly Dues page showing all bills, split-bill
/// installments, and group splits due in a given month, grouped by financial
/// Source (Maya, Atome, BillEase, BPI, etc.) or chronologically by due date.
class DuesView extends ConsumerStatefulWidget {
  final DateTime? initialMonth;

  const DuesView({super.key, this.initialMonth});

  @override
  ConsumerState<DuesView> createState() => _DuesViewState();
}

class _DuesViewState extends ConsumerState<DuesView> {
  late DateTime _selectedMonth;
  _DuesGroupMode _groupMode = _DuesGroupMode.bySource;
  _DuesStatusFilter _statusFilter = _DuesStatusFilter.all;

  @override
  void initState() {
    super.initState();
    final seed = widget.initialMonth ?? DateTime.now();
    _selectedMonth = DateTime(seed.year, seed.month);
  }

  void _previousMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    });
  }

  void _resetToCurrentMonth() {
    final now = DateTime.now();
    setState(() {
      _selectedMonth = DateTime(now.year, now.month);
    });
  }

  bool _matchesStatus(MonthlyDueItem item) {
    switch (_statusFilter) {
      case _DuesStatusFilter.all:
        return true;
      case _DuesStatusFilter.unpaid:
        return !item.isPaid;
      case _DuesStatusFilter.paid:
        return item.isPaid;
    }
  }

  Future<void> _handlePayItem(MonthlyDueItem item) async {
    if (item.kind == MonthlyDueKind.installment &&
        item.installmentPlan != null &&
        item.installmentMini != null) {
      await showPayInstallmentMiniDialog(
        context,
        plan: item.installmentPlan!,
        mini: item.installmentMini!,
      );
      return;
    }

    if (item.kind == MonthlyDueKind.recurring && item.recurringRule != null) {
      if (item.isProjected) {
        await showAddEditRecurringSheet(context, existing: item.recurringRule);
        return;
      }
      final rule = item.recurringRule!;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Pay ${rule.title}?'),
          content: Text(
            'Log ${formatMoney(rule.remainingThisCycle, rule.currency)} and advance the next due date?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Pay Now'),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await ref.read(recurringControllerProvider.notifier).logRuleNow(rule);
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Logged ${rule.title}')));
        }
      }
      return;
    }

    if (item.kind == MonthlyDueKind.split) {
      Navigator.of(context).pop();
      ref.read(navigationTabProvider.notifier).selectTab(MainTabs.people);
    }
  }

  void _openItemDetails(
    MonthlyDueItem item,
    Map<String, AccountBalance> balancesById,
  ) {
    if (item.kind == MonthlyDueKind.split) {
      Navigator.of(context).pop();
      ref.read(navigationTabProvider.notifier).selectTab(MainTabs.people);
      return;
    }
    if (item.kind == MonthlyDueKind.recurring && item.recurringRule != null) {
      showAddEditRecurringSheet(context, existing: item.recurringRule);
      return;
    }
    if (item.kind == MonthlyDueKind.installment &&
        item.installmentPlan != null) {
      final account =
          item.accountId != null ? balancesById[item.accountId!]?.account : null;
      showAddInstallmentPlanSheet(
        context,
        account: account,
        existing: item.installmentPlan,
      );
      return;
    }
    if (item.accountId != null && balancesById.containsKey(item.accountId)) {
      showAccountLedgerSheet(
        context,
        initialBalance: balancesById[item.accountId!]!,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final installmentsAsync = ref.watch(installmentsControllerProvider);
    final recurringAsync = ref.watch(recurringControllerProvider);
    final accountsAsync = ref.watch(accountsControllerProvider);
    final dashboardAsync = ref.watch(dashboardControllerProvider);
    final cur = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final now = DateTime.now();

    final isLoading =
        installmentsAsync.isLoading ||
        recurringAsync.isLoading ||
        accountsAsync.isLoading;

    final balances = accountsAsync.asData?.value ?? const <AccountBalance>[];
    final accountsMap = <String, Account>{
      for (final b in balances) b.account.accountId: b.account,
    };
    final balancesById = <String, AccountBalance>{
      for (final b in balances) b.account.accountId: b,
    };

    final installments =
        installmentsAsync.asData?.value ?? const <InstallmentPlan>[];
    final recurring = recurringAsync.asData?.value ?? const <RecurringRule>[];
    final splitsYouOwe =
        dashboardAsync.asData?.value.youOweTotal.amountFor(cur) ?? 0.0;

    final snapshot = MonthlyDuesSnapshot.compute(
      month: _selectedMonth,
      installmentPlans: installments,
      recurringRules: recurring,
      accountsMap: accountsMap,
      splitsYouOwe: splitsYouOwe,
      currency: cur,
      now: now,
    );

    final filteredItems = snapshot.items.where(_matchesStatus).toList();
    final filteredGroups = <SourceDuesGroup>[
      for (final group in snapshot.bySource)
        if (group.items.any(_matchesStatus))
          SourceDuesGroup(
            sourceName: group.sourceName,
            accentColor: group.accentColor,
            accountNames: group.accountNames,
            items: group.items.where(_matchesStatus).toList(),
            totalAmount: group.totalAmount,
            paidAmount: group.paidAmount,
            remainingAmount: group.remainingAmount,
            unpaidCount: group.unpaidCount,
            paidCount: group.paidCount,
          ),
    ];

    final monthShort = DateFormat.MMM().format(_selectedMonth);
    final headerSliver = HyperSliverAppBar(
      title: 'Monthly Dues',
      collapsedTrailingReserve: 72,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: PopupMenuButton<String>(
            tooltip: 'Add Bill or Loan',
            icon: const Icon(Icons.add_rounded, size: 22),
            onSelected: (choice) {
              if (choice == 'recurring') {
                showAddEditRecurringSheet(context);
              } else if (choice == 'loan') {
                showAddInstallmentPlanSheet(context, account: null);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'recurring',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.event_repeat_rounded, size: 20),
                  title: Text('Recurring Bill / Income'),
                ),
              ),
              PopupMenuItem(
                value: 'loan',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.account_balance_outlined, size: 20),
                  title: Text('Standalone Loan / Plan'),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return HyperAmbientCanvas(
      accentColor: snapshot.remainingAmount > 0.005
          ? const Color(0xFFF59E0B)
          : const Color(0xFF10B981),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: isLoading && balances.isEmpty
            ? CustomScrollView(
                slivers: [
                  headerSliver,
                  const SliverFillRemaining(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              )
            : RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(recurringControllerProvider);
                  await Future.wait([
                    ref.read(installmentsControllerProvider.notifier).refresh(),
                    ref.read(accountsControllerProvider.notifier).refresh(),
                    ref.read(dashboardControllerProvider.notifier).refresh(),
                  ]);
                },
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    headerSliver,
                    SliverPadding(
                      padding: const EdgeInsets.only(bottom: 36),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          // 1. Month Switcher Pill
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                            child: HyperGlassCard(
                              borderRadius: HyperTokens.pillRadius,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Row(
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.chevron_left_rounded,
                                    ),
                                    tooltip: 'Previous Month',
                                    onPressed: _previousMonth,
                                  ),
                                  Expanded(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(
                                        HyperTokens.pillRadius,
                                      ),
                                      onTap: _resetToCurrentMonth,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                        ),
                                        child: Text(
                                          DateFormat.yMMMM().format(
                                            _selectedMonth,
                                          ),
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    tooltip: 'Next Month',
                                    onPressed: _nextMonth,
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // 2. Hero Monthly Dues Summary Card
                          _DuesHeroCard(
                            snapshot: snapshot,
                            monthShort: monthShort,
                          ),

                          const SizedBox(height: 12),

                          // 3. Grouping Toggle (By Source vs By Due Date) + Status Chips
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: SegmentedButton<_DuesGroupMode>(
                              segments: const [
                                ButtonSegment(
                                  value: _DuesGroupMode.bySource,
                                  label: Text('By Source'),
                                  icon: Icon(
                                    Icons.account_balance_outlined,
                                    size: 16,
                                  ),
                                ),
                                ButtonSegment(
                                  value: _DuesGroupMode.byDate,
                                  label: Text('By Due Date'),
                                  icon: Icon(
                                    Icons.calendar_month_outlined,
                                    size: 16,
                                  ),
                                ),
                              ],
                              selected: {_groupMode},
                              onSelectionChanged: (sel) =>
                                  setState(() => _groupMode = sel.first),
                              showSelectedIcon: false,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Row(
                              children: [
                                FilterChip(
                                  label: Text('All (${snapshot.totalCount})'),
                                  selected:
                                      _statusFilter == _DuesStatusFilter.all,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) => setState(
                                    () => _statusFilter = _DuesStatusFilter.all,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilterChip(
                                  label: Text(
                                    'Unpaid (${snapshot.unpaidCount})',
                                  ),
                                  selected:
                                      _statusFilter == _DuesStatusFilter.unpaid,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) => setState(
                                    () => _statusFilter =
                                        _DuesStatusFilter.unpaid,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilterChip(
                                  label: Text('Paid (${snapshot.paidCount})'),
                                  selected:
                                      _statusFilter == _DuesStatusFilter.paid,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) => setState(
                                    () =>
                                        _statusFilter = _DuesStatusFilter.paid,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 4. Sources Breakdown or Chronological Timeline
                          if (filteredItems.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: HyperGlassCard(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  children: [
                                    Icon(
                                      snapshot.totalCount == 0
                                          ? Icons.event_available_rounded
                                          : Icons.check_circle_outline_rounded,
                                      size: 38,
                                      color: isDark
                                          ? const Color(0xFF34D399)
                                          : Colors.green.shade700,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      snapshot.totalCount == 0
                                          ? 'No dues in $monthShort'
                                          : 'Nothing matches this filter',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      snapshot.totalCount == 0
                                          ? 'Installments, recurring expenses, and owed splits for $monthShort will appear here grouped by source.'
                                          : 'Switch filter above to view all dues for $monthShort.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else if (_groupMode == _DuesGroupMode.bySource)
                            for (final group in filteredGroups)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  12,
                                ),
                                child: _SourceDuesCard(
                                  group: group,
                                  currency: cur,
                                  now: now,
                                  onPay: _handlePayItem,
                                  onOpenDetails: (item) =>
                                      _openItemDetails(item, balancesById),
                                ),
                              )
                          else
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: HyperGlassCard(
                                child: Column(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < filteredItems.length;
                                      i++
                                    ) ...[
                                      _DueItemRow(
                                        item: filteredItems[i],
                                        now: now,
                                        showSourceBadge: true,
                                        onPay: () =>
                                            _handlePayItem(filteredItems[i]),
                                        onTap: () => _openItemDetails(
                                          filteredItems[i],
                                          balancesById,
                                        ),
                                      ),
                                      if (i < filteredItems.length - 1)
                                        const Divider(height: 1, indent: 64),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _DuesHeroCard extends StatelessWidget {
  final MonthlyDuesSnapshot snapshot;
  final String monthShort;

  const _DuesHeroCard({required this.snapshot, required this.monthShort});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasDue = snapshot.remainingAmount > 0.005;
    final accent = hasDue
        ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706))
        : (isDark ? const Color(0xFF34D399) : Colors.green.shade700);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: HyperGlassCard(
        borderRadius: 24,
        tintColor: accent,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  hasDue
                      ? Icons.calendar_today_rounded
                      : Icons.check_circle_rounded,
                  size: 16,
                  color: accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Remaining Due · $monthShort',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${snapshot.bySource.length} ${snapshot.bySource.length == 1 ? "source" : "sources"}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                hasDue
                    ? formatMoney(snapshot.remainingAmount, snapshot.currency)
                    : 'All settled',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: accent,
                  letterSpacing: -0.6,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: snapshot.paidProgress,
                minHeight: 6,
                backgroundColor: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.55),
                color: hasDue ? accent : const Color(0xFF34D399),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Paid ${formatMoney(snapshot.paidAmount, snapshot.currency)} of ${formatMoney(snapshot.totalAmount, snapshot.currency)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  '${snapshot.paidCount}/${snapshot.totalCount} paid',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (snapshot.installmentsRemaining > 0.005 ||
                snapshot.recurringRemaining > 0.005 ||
                snapshot.splitsRemaining > 0.005) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (snapshot.installmentsRemaining > 0.005)
                    _BreakdownPill(
                      icon: Icons.credit_card_rounded,
                      label:
                          'Installments ${formatMoney(snapshot.installmentsRemaining, snapshot.currency)}',
                    ),
                  if (snapshot.recurringRemaining > 0.005)
                    _BreakdownPill(
                      icon: Icons.event_repeat_rounded,
                      label:
                          'Bills ${formatMoney(snapshot.recurringRemaining, snapshot.currency)}',
                    ),
                  if (snapshot.splitsRemaining > 0.005)
                    _BreakdownPill(
                      icon: Icons.groups_outlined,
                      label:
                          'Splits ${formatMoney(snapshot.splitsRemaining, snapshot.currency)}',
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BreakdownPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _BreakdownPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceDuesCard extends StatelessWidget {
  final SourceDuesGroup group;
  final String currency;
  final DateTime now;
  final Future<void> Function(MonthlyDueItem item) onPay;
  final void Function(MonthlyDueItem item) onOpenDetails;

  const _SourceDuesCard({
    required this.group,
    required this.currency,
    required this.now,
    required this.onPay,
    required this.onOpenDetails,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final settledColor = isDark
        ? const Color(0xFF34D399)
        : Colors.green.shade700;
    final dueColor = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

    final initial = group.sourceName.trim().isNotEmpty
        ? group.sourceName.trim()[0].toUpperCase()
        : '?';

    final accountSummary = group.accountNames.isNotEmpty
        ? group.accountNames.join(', ')
        : '${group.items.length} ${group.items.length == 1 ? "item" : "items"}';

    return HyperGlassCard(
      borderRadius: 22,
      tintColor: group.accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Source Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: group.accentColor.withValues(alpha: 0.18),
                  foregroundColor: group.accentColor,
                  child: Text(
                    initial,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.sourceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        accountSummary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (group.isFullyPaid)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: settledColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Paid',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: settledColor,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          )
                        else
                          Text(
                            formatMoney(group.remainingAmount, currency),
                            maxLines: 1,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: dueColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          group.paidAmount > 0.005
                              ? 'Paid ${formatMoney(group.paidAmount, currency)}'
                              : '${group.unpaidCount} due',
                          maxLines: 1,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Individual dues under this Source
          for (var i = 0; i < group.items.length; i++) ...[
            _DueItemRow(
              item: group.items[i],
              now: now,
              showSourceBadge: false,
              onPay: () => onPay(group.items[i]),
              onTap: () => onOpenDetails(group.items[i]),
            ),
            if (i < group.items.length - 1)
              const Divider(height: 1, indent: 60),
          ],
        ],
      ),
    );
  }
}

class _DueItemRow extends StatelessWidget {
  final MonthlyDueItem item;
  final DateTime now;
  final bool showSourceBadge;
  final VoidCallback onPay;
  final VoidCallback onTap;

  const _DueItemRow({
    required this.item,
    required this.now,
    required this.showSourceBadge,
    required this.onPay,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final settledColor = isDark
        ? const Color(0xFF34D399)
        : Colors.green.shade700;
    final dueRed = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final warnAmber = isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFD97706);

    final overdue = item.isOverdue(now);
    final dueSoon = item.isDueSoon(now);

    final IconData leadingIcon;
    switch (item.kind) {
      case MonthlyDueKind.installment:
        leadingIcon = Icons.credit_card_rounded;
        break;
      case MonthlyDueKind.recurring:
        leadingIcon = Icons.event_repeat_rounded;
        break;
      case MonthlyDueKind.split:
        leadingIcon = Icons.groups_outlined;
        break;
    }

    final statusColor = item.isPaid
        ? settledColor
        : (overdue ? dueRed : (dueSoon ? warnAmber : item.accentColor));

    final subtitleParts = <String>[
      if (showSourceBadge)
        item.accountName != null &&
                item.accountName!.toLowerCase() != item.sourceName.toLowerCase()
            ? '${item.sourceName} · ${item.accountName}'
            : item.sourceName
      else if (item.accountName != null &&
          item.accountName!.toLowerCase() != item.sourceName.toLowerCase())
        item.accountName!,
      if (item.detailLabel != null) item.detailLabel!,
      if (item.kind != MonthlyDueKind.split)
        'Due ${DateFormat.MMMd().format(item.dueDate)}',
    ];

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: statusColor.withValues(alpha: 0.14),
              foregroundColor: statusColor,
              child: Icon(
                item.isPaid ? Icons.check_rounded : leadingIcon,
                size: 18,
              ),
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
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            decoration: item.isPaid
                                ? TextDecoration.lineThrough
                                : null,
                            color: item.isPaid
                                ? theme.colorScheme.onSurfaceVariant
                                : null,
                          ),
                        ),
                      ),
                      if (overdue) ...[
                        const SizedBox(width: 6),
                        _TinyStatusTag(label: 'Overdue', color: dueRed),
                      ] else if (dueSoon) ...[
                        const SizedBox(width: 6),
                        _TinyStatusTag(label: 'Soon', color: warnAmber),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  item.isPaid
                      ? formatMoney(item.totalAmount, item.currency)
                      : formatMoney(item.remainingAmount, item.currency),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: item.isPaid ? settledColor : dueRed,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (item.hasPartialPayment)
                  Text(
                    'of ${formatMoney(item.totalAmount, item.currency)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (!item.isPaid && !item.isProjected) ...[
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: onPay,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 32),
                ),
                child: Text(
                  item.kind == MonthlyDueKind.split ? 'Settle' : 'Pay',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TinyStatusTag extends StatelessWidget {
  final String label;
  final Color color;

  const _TinyStatusTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
