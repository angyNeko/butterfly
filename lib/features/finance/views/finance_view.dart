// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/currency_totals.dart';
import '../../../core/utils/money_format.dart';
import '../../accounts/controllers/accounts_controller.dart';
import '../../accounts/views/manage_accounts_view.dart';
import '../../accounts/views/widgets/account_balance_card.dart';
import '../../accounts/views/widgets/account_ledger_sheet.dart';
import '../../accounts/views/widgets/add_edit_account_dialog.dart';
import '../../budgets/controllers/budgets_controller.dart';
import '../../budgets/views/widgets/add_edit_budget_sheet.dart';
import '../../budgets/views/widgets/budgets_section_card.dart';
import '../../installments/controllers/installments_controller.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../installments/views/widgets/add_edit_installment_dialog.dart';
import '../../installments/views/widgets/pay_installment_dialog.dart';
import '../../notifications/controllers/notification_inbox_controller.dart';
import '../../notifications/views/notification_inbox_view.dart';
import '../../notifications/views/widgets/pending_notifications_banner.dart';
import '../../recurring/controllers/recurring_controller.dart';
import '../../recurring/views/widgets/add_edit_recurring_sheet.dart';
import '../../recurring/views/widgets/recurring_section_card.dart';
import '../../settings/controllers/settings_controller.dart';
import '../../settings/views/settings_view.dart';
import '../controllers/finance_controller.dart';
import '../models/finance_summary.dart';
import 'activity_view.dart';
import 'dues_view.dart';
import 'widgets/activity_feed_tile.dart';
import 'widgets/add_edit_transaction_sheet.dart';
import 'widgets/spending_charts.dart';

class FinanceView extends ConsumerStatefulWidget {
  final bool showEmbeddedFab;

  const FinanceView({super.key, this.showEmbeddedFab = true});

  @override
  ConsumerState<FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends ConsumerState<FinanceView> {
  static const int _recentMovementsLimit = 10;

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(financeControllerProvider);
    final accountsAsync = ref.watch(accountsControllerProvider);
    final budgetsAsync = ref.watch(budgetsControllerProvider);
    final recurringAsync = ref.watch(recurringControllerProvider);
    final standaloneLoans = ref.watch(standaloneLoansProvider);
    final dueRecurring = ref.watch(dueManualRecurringRulesProvider);
    final enableMonthlyBudgets = ref.watch(enableMonthlyBudgetsProvider);
    final selectedMonth = ref.watch(selectedMonthProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final pendingNotifCount = ref.watch(
      notificationInboxControllerProvider.select(
        (async) => async.asData?.value.length ?? 0,
      ),
    );
    final theme = Theme.of(context);
    final monthLabel = DateFormat.yMMM().format(selectedMonth);

    final headerSliver = HyperSliverAppBar(
      title: 'Finance',
      automaticallyImplyLeading: false,
      collapsedTrailingReserve: 118,
      actions: [
        HyperGlassIconButton(
          tooltip: 'Notification Inbox',
          icon: Badge(
            isLabelVisible: pendingNotifCount > 0,
            label: Text(pendingNotifCount > 99 ? '99+' : '$pendingNotifCount'),
            child: const Icon(Icons.notifications_outlined, size: 20),
          ),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationInboxView()),
            );
          },
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: HyperGlassIconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined, size: 20),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsView()),
              );
            },
          ),
        ),
      ],
    );

    return HyperAmbientCanvas(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: summaryAsync.when(
          loading: () => CustomScrollView(
            slivers: [
              headerSliver,
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
          error: (err, _) => CustomScrollView(
            slivers: [
              headerSliver,
              SliverFillRemaining(
                child: Center(child: Text('Error loading finance: $err')),
              ),
            ],
          ),
          data: (summary) {
            final allMovements = summary.feedItems
                .where((item) => item.isMovement)
                .toList();
            final recentMovements = allMovements
                .take(_recentMovementsLimit)
                .toList();

            return RefreshIndicator(
              onRefresh: () async {
                final newlyCaptured = await ref
                    .read(notificationInboxControllerProvider.notifier)
                    .syncFromDeviceNotifications();
                await ref
                    .read(recurringControllerProvider.notifier)
                    .processAutoLogDueRules();
                await Future.wait([
                  ref.read(financeControllerProvider.notifier).refresh(),
                  ref.read(accountsControllerProvider.notifier).refresh(),
                ]);
                if (context.mounted) {
                  final messenger = ScaffoldMessenger.of(context);
                  messenger.hideCurrentSnackBar();
                  messenger.showSnackBar(
                    SnackBar(
                      duration: const Duration(seconds: 2),
                      content: Text(
                        newlyCaptured > 0
                            ? 'Found $newlyCaptured new notification'
                                  '${newlyCaptured == 1 ? '' : 's'} in status bar'
                            : 'No new notifications found in status bar',
                      ),
                    ),
                  );
                }
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  headerSliver,
                  SliverPadding(
                    padding: const EdgeInsets.only(
                      bottom: HyperTokens.floatingNavClearance,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        // 0. HyperOS 4 Month Switcher Pill (keeps AppBar clean & overflow-free)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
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
                                  icon: const Icon(Icons.chevron_left_rounded),
                                  tooltip: 'Previous Month',
                                  onPressed: () => ref
                                      .read(selectedMonthProvider.notifier)
                                      .previousMonth(),
                                ),
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      HyperTokens.pillRadius,
                                    ),
                                    onTap: () => ref
                                        .read(selectedMonthProvider.notifier)
                                        .resetToCurrent(),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        DateFormat.yMMMM().format(
                                          selectedMonth,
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
                                  icon: const Icon(Icons.chevron_right_rounded),
                                  tooltip: 'Next Month',
                                  onPressed: () => ref
                                      .read(selectedMonthProvider.notifier)
                                      .nextMonth(),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // 1. Monthly Cashflow + Daily Average Hero Card
                        _CashflowHeroCard(
                          monthLabel: monthLabel,
                          todaySpending: summary.todaySpending,
                          dailyAverage: summary.dailyAverage,
                          primaryCurrency: summary.primaryCurrency,
                          spendingTotals: summary.spendingTotals,
                          incomeTotals: summary.incomeTotals,
                          netTotals: summary.netTotals,
                          defaultCurrency: defaultCurrency,
                        ),

                        // 1b. Pending Captured Notifications Banner
                        const PendingNotificationsBanner(),

                        // 2. Wallets & Credit Cards Strip
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 4, 8, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Wallets & Cards',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const ManageAccountsView(),
                                    ),
                                  );
                                },
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                icon: const Icon(Icons.tune_rounded, size: 16),
                                label: const Text('Manage'),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    showAddEditAccountDialog(context),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Add'),
                              ),
                            ],
                          ),
                        ),
                        accountsAsync.when(
                          loading: () => const SizedBox(
                            height: 142,
                            child: Center(child: CircularProgressIndicator()),
                          ),
                          error: (e, _) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text('Error loading wallets: $e'),
                          ),
                          data: (balances) => SizedBox(
                            height: 142,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              itemCount: balances.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 10),
                              itemBuilder: (context, index) =>
                                  AccountBalanceCard(
                                    balance: balances[index],
                                    onTap: () => showAccountLedgerSheet(
                                      context,
                                      initialBalance: balances[index],
                                    ),
                                  ),
                            ),
                          ),
                        ),

                        // 2b. Due Manual Recurring Banner (if any)
                        if (dueRecurring.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                            child: DueRecurringBanner(dueRules: dueRecurring),
                          ),

                        const SizedBox(height: 14),

                        // 2c. Monthly Budgets Section (shown when enabled in Settings or when budgets exist)
                        if (enableMonthlyBudgets ||
                            (budgetsAsync.asData?.value.isNotEmpty ??
                                false)) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 0, 10, 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Monthly Budgets',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.2,
                                        ),
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () =>
                                      showAddEditBudgetSheet(context),
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('Add'),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: BudgetsSectionCard(
                              budgets: budgetsAsync.asData?.value ?? const [],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // 2d. Unified Bills & Plans Section (Recurring Rules + Standalone Loans)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 10, 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Bills & Plans',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          DuesView(initialMonth: selectedMonth),
                                    ),
                                  );
                                },
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.calendar_month_outlined,
                                  size: 16,
                                ),
                                label: const Text('Dues'),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Add Bill or Loan',
                                onSelected: (choice) {
                                  if (choice == 'recurring') {
                                    showAddEditRecurringSheet(context);
                                  } else if (choice == 'loan') {
                                    showAddInstallmentPlanSheet(
                                      context,
                                      account: null,
                                    );
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'recurring',
                                    child: ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(
                                        Icons.event_repeat_rounded,
                                        size: 20,
                                      ),
                                      title: Text('Recurring Bill / Income'),
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'loan',
                                    child: ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(
                                        Icons.account_balance_outlined,
                                        size: 20,
                                      ),
                                      title: Text('Standalone Loan / Plan'),
                                    ),
                                  ),
                                ],
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.add_rounded,
                                        size: 18,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Add',
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color: theme.colorScheme.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: RecurringSectionCard(
                            rules: recurringAsync.asData?.value ?? const [],
                          ),
                        ),
                        if (standaloneLoans.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                            child: _StandaloneLoansCard(plans: standaloneLoans),
                          ),

                        const SizedBox(height: 18),

                        // 3. Daily Spending Bar Chart (7 Days)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Daily Spending',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Avg ${formatMoney(summary.dailyAverage, summary.primaryCurrency)}/day',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: HyperGlassCard(
                            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                            child: DailySpendingBarChart(
                              points: summary.last7Days,
                              currency: summary.primaryCurrency,
                              average: summary.dailyAverage,
                              height: 124,
                            ),
                          ),
                        ),

                        const SizedBox(height: 18),

                        // 3b. Bills & Debt Paid vs. Daily Spending Chart
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Bills & Debt Paid',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  '${formatMoney(summary.billsVsDaily.billsTotal, summary.primaryCurrency)} paid',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: HyperGlassCard(
                            padding: const EdgeInsets.all(16),
                            child: BillsVsDailyChart(
                              summary: summary.billsVsDaily,
                              currency: summary.primaryCurrency,
                            ),
                          ),
                        ),

                        const SizedBox(height: 18),

                        // 4. Spending by Category (Donut Chart + Breakdown Rows)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                          child: Text(
                            'Spending by Category',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        if (summary.categoryBreakdown.isEmpty)
                          _EmptySectionCard(
                            icon: Icons.pie_chart_outline,
                            title: 'No spending in $monthLabel',
                            subtitle: 'Tag yourself as "Me" on receipt items or log an expense using + below.',
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: HyperGlassCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                children: [
                                  Center(
                                    child: CategoryDonutChart(
                                      categories: summary.categoryBreakdown,
                                      centerAmountLabel: summary.spendingTotals
                                          .format(defaultCurrency),
                                      centerSubtitle: DateFormat.MMM().format(
                                        summary.month,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  for (
                                    var i = 0;
                                    i < summary.categoryBreakdown.length;
                                    i++
                                  ) ...[
                                    _CategorySpendRow(
                                      item: summary.categoryBreakdown[i],
                                      defaultCurrency: defaultCurrency,
                                    ),
                                    if (i <
                                        summary.categoryBreakdown.length - 1)
                                      const SizedBox(height: 12),
                                  ],
                                ],
                              ),
                            ),
                          ),

                        // 5. 6-Month Spending vs. Income Trend
                        if (summary.sixMonthTrend.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                            child: Text(
                              '6-Month Trend',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: HyperGlassCard(
                              padding: const EdgeInsets.all(16),
                              child: MonthlyCashflowChart(
                                points: summary.sixMonthTrend,
                                currency: summary.primaryCurrency,
                              ),
                            ),
                          ),
                        ],

                        // 6. Top Places (when available)
                        if (summary.topStores.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                            child: Text(
                              'Top Places',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: HyperGlassCard(
                              child: Column(
                                children: [
                                  for (
                                    var i = 0;
                                    i < summary.topStores.length;
                                    i++
                                  ) ...[
                                    ListTile(
                                      dense: true,
                                      leading: CircleAvatar(
                                        radius: 16,
                                        backgroundColor: theme
                                            .colorScheme
                                            .secondaryContainer,
                                        foregroundColor: theme
                                            .colorScheme
                                            .onSecondaryContainer,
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
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${summary.topStores[i].entryCount} ${summary.topStores[i].entryCount == 1 ? "visit" : "visits"}',
                                      ),
                                      trailing: Text(
                                        summary.topStores[i].totals.format(
                                          defaultCurrency,
                                        ),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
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

                        const SizedBox(height: 18),

                        // 7. Recent Activity (last 10 movements: payments & transfers)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 10, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Recent Activity',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const ActivityView(),
                                    ),
                                  );
                                },
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 16,
                                ),
                                iconAlignment: IconAlignment.end,
                                label: const Text('View All'),
                              ),
                            ],
                          ),
                        ),
                        if (recentMovements.isEmpty)
                          _EmptySectionCard(
                            icon: Icons.receipt_long_outlined,
                            title: 'No recent movements',
                            subtitle:
                                'Payments and transfers recorded in $monthLabel will appear here.',
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: HyperGlassCard(
                              child: Column(
                                children: [
                                  for (
                                    var i = 0;
                                    i < recentMovements.length;
                                    i++
                                  ) ...[
                                    ActivityFeedTile(item: recentMovements[i]),
                                    if (i < recentMovements.length - 1)
                                      const Divider(height: 1, indent: 68),
                                  ],
                                  if (summary.feedItems.length >
                                      recentMovements.length) ...[
                                    const Divider(height: 1),
                                    InkWell(
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const ActivityView(),
                                          ),
                                        );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                          horizontal: 16,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              allMovements.length >
                                                      _recentMovementsLimit
                                                  ? 'See all ${allMovements.length} movements'
                                                  : 'See all activity',
                                              style: theme.textTheme.labelLarge
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .primary,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                            const SizedBox(width: 4),
                                            Icon(
                                              Icons.chevron_right_rounded,
                                              size: 18,
                                              color: theme.colorScheme.primary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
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
            );
          },
        ),
        floatingActionButton: widget.showEmbeddedFab
            ? FloatingActionButton.extended(
                heroTag: 'finance_fab',
                onPressed: () => showAddEditTransactionSheet(context),
                icon: const Icon(Icons.add),
                label: const Text('Add Entry'),
              )
            : null,
      ),
    );
  }
}

class _CashflowHeroCard extends StatelessWidget {
  final String monthLabel;
  final CurrencyTotals todaySpending;
  final double dailyAverage;
  final String primaryCurrency;
  final CurrencyTotals spendingTotals;
  final CurrencyTotals incomeTotals;
  final CurrencyTotals netTotals;
  final String defaultCurrency;

  const _CashflowHeroCard({
    required this.monthLabel,
    required this.todaySpending,
    required this.dailyAverage,
    required this.primaryCurrency,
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
        ? [const Color(0xFF152C4B), const Color(0xFF0E1828)]
        : [const Color(0xFF2563EB), const Color(0xFF1E40AF)];

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? 0.14 : 0.24),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB)
                .withValues(alpha: isDark ? 0.18 : 0.22),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.insights_rounded,
                  size: 18,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'My Spending · $monthLabel',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
                  ),
                  child: Text(
                    'Today ${todaySpending.format(defaultCurrency)}',
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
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
                    icon: Icons.today_outlined,
                    iconColor: Colors.lightBlueAccent.shade100,
                    label: 'Daily Avg',
                    value: formatMoney(dailyAverage, primaryCurrency),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HeroStat(
                    icon: Icons.arrow_downward_rounded,
                    iconColor: Colors.greenAccent.shade200,
                    label: 'Income',
                    value: incomeTotals.format(defaultCurrency),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HeroStat(
                    icon: Icons.balance_rounded,
                    iconColor: Colors.amberAccent.shade100,
                    label: 'Net',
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
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _CategorySpendRow extends StatelessWidget {
  final CategorySpend item;
  final String defaultCurrency;

  const _CategorySpendRow({required this.item, required this.defaultCurrency});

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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${item.entryCount} ${item.entryCount == 1 ? "entry" : "entries"} · $pct%',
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
          borderRadius: BorderRadius.circular(99),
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
      child: HyperGlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 34, color: theme.colorScheme.outline),
            const SizedBox(height: 8),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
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
    );
  }
}

class _StandaloneLoansCard extends StatelessWidget {
  final List<InstallmentPlan> plans;

  const _StandaloneLoansCard({required this.plans});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final paidColor = isDark ? const Color(0xFF34D399) : Colors.green.shade700;

    return HyperGlassCard(
      borderRadius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < plans.length; i++) ...[
            if (i > 0)
              Divider(
                height: 16,
                color: HyperTokens.glassBorder(theme.brightness),
              ),
            Builder(
              builder: (context) {
                final plan = plans[i];
                final nextMini = plan.nextUnpaidMini;
                final cur = plan.currency;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => showAddInstallmentPlanSheet(
                    context,
                    account: null,
                    existing: plan,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: (plan.isCompleted
                                  ? paidColor
                                  : theme.colorScheme.primary)
                              .withValues(alpha: 0.14),
                          foregroundColor: plan.isCompleted
                              ? paidColor
                              : theme.colorScheme.primary,
                          child: Icon(
                            plan.isCompleted
                                ? Icons.check_rounded
                                : Icons.account_balance_outlined,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                plan.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                plan.isCompleted
                                    ? '${plan.effectiveProviderName} · Paid off'
                                    : '${plan.effectiveProviderName} · ${plan.paidCount}/${plan.termMonths} paid${nextMini != null ? ' · Next ${DateFormat.MMMd().format(nextMini.dueDate)}' : ''}',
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
                              plan.isCompleted
                                  ? 'Settled'
                                  : formatMoney(plan.remainingAmount, cur),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: plan.isCompleted ? paidColor : null,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            if (nextMini != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    HyperTokens.pillRadius,
                                  ),
                                  onTap: () => showPayInstallmentMiniDialog(
                                    context,
                                    plan: plan,
                                    mini: nextMini,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(
                                        HyperTokens.pillRadius,
                                      ),
                                    ),
                                    child: Text(
                                      'Pay ${formatMoney(nextMini.remainingAmount, cur)}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 10.5,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
