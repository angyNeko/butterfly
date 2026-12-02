// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/views/main_view.dart';
import '../../accounts/controllers/accounts_controller.dart';
import '../../accounts/models/account_model.dart';
import '../../accounts/views/manage_accounts_view.dart';
import '../../accounts/views/widgets/account_balance_card.dart';
import '../../accounts/views/widgets/account_ledger_sheet.dart';
import '../../accounts/views/widgets/add_edit_account_dialog.dart';
import '../../budgets/controllers/budgets_controller.dart';
import '../../budgets/models/budget_model.dart';
import '../../budgets/views/widgets/add_edit_budget_sheet.dart';
import '../../finance/views/activity_view.dart';
import '../../finance/views/dues_view.dart';
import '../../finance/views/widgets/add_edit_transaction_sheet.dart';
import '../../finance/views/widgets/spending_charts.dart';
import '../../installments/controllers/installments_controller.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../notifications/controllers/notification_inbox_controller.dart';
import '../../notifications/views/widgets/pending_notifications_banner.dart';
import '../../people/views/people_view.dart';
import '../../people/views/widgets/add_person_dialog.dart';
import '../../receipts/views/receipt_detail_view.dart';
import '../../receipts/views/untagged_items_view.dart';
import '../../receipts/views/widgets/new_manual_receipt_dialog.dart';
import '../../receipts/views/widgets/scan_receipt_flow.dart';
import '../../recurring/controllers/recurring_controller.dart';
import '../../recurring/models/recurring_rule_model.dart';
import '../../recurring/views/widgets/recurring_section_card.dart';
import '../../settings/controllers/settings_controller.dart';
import '../../settings/views/settings_view.dart';
import '../controllers/dashboard_controller.dart';
import '../models/dashboard_summary.dart';
import 'widgets/person_balance_card.dart';
import 'widgets/recent_receipt_tile.dart';

class DashboardView extends ConsumerWidget {
  final bool showEmbeddedFab;

  const DashboardView({super.key, this.showEmbeddedFab = true});

  Future<void> _createManualReceipt(BuildContext context) async {
    final receipt = await showNewManualReceiptDialog(context);
    if (receipt != null && context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ReceiptDetailView(receipt: receipt),
        ),
      );
    }
  }

  Future<void> _editDailySpendLimit(
    BuildContext context,
    WidgetRef ref,
    double currentLimit,
    String currency,
  ) async {
    final ctrl = TextEditingController(text: currentLimit.toStringAsFixed(0));
    final updated = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Daily Spend Limit'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Daily Limit ($currency)',
            hintText: 'e.g. 1000',
            helperText: 'Gauge turns amber near limit and red when overspent',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim().replaceAll(',', ''));
              if (val != null && val > 0) Navigator.pop(context, val);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated != null) {
      await ref
          .read(settingsControllerProvider.notifier)
          .saveDailySpendLimit(updated);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(dashboardControllerProvider);
    final accountsAsync = ref.watch(accountsControllerProvider);
    final installmentsAsync = ref.watch(installmentsControllerProvider);
    final recurringAsync = ref.watch(recurringControllerProvider);
    final dueRecurring = ref.watch(dueManualRecurringRulesProvider);
    final overallBudget = ref
        .watch(currentMonthOverallBudgetProvider)
        .asData
        ?.value;
    final cur = ref.watch(currencyProvider);
    final dailyLimit = ref.watch(dailySpendLimitProvider);
    final appName = ref.watch(appNameProvider);
    final theme = Theme.of(context);
    final allInstallments =
        installmentsAsync.asData?.value ?? const <InstallmentPlan>[];
    final allRecurringRules =
        recurringAsync.asData?.value ?? const <RecurringRule>[];

    final todayAmount =
        summaryAsync.asData?.value.todaySpending.amountFor(
          summaryAsync.asData?.value.primaryCurrency ?? cur,
        ) ??
        0.0;
    final ratio = dailyLimit > 0 ? todayAmount / dailyLimit : 0.0;
    final ambientTint = ratio >= 1.0
        ? const Color(0xFFEF4444)
        : (ratio >= 0.70 ? const Color(0xFFF59E0B) : theme.colorScheme.primary);

    final headerSliver = HyperSliverAppBar(
      title: appName,
      automaticallyImplyLeading: false,
      collapsedTrailingReserve: 118,
      actions: [
        HyperGlassIconButton(
          tooltip: 'Activity',
          icon: const Icon(Icons.history_rounded, size: 20),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ActivityView()),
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
                MaterialPageRoute(builder: (context) => const SettingsView()),
              );
            },
          ),
        ),
      ],
    );

    return HyperAmbientCanvas(
      accentColor: ambientTint,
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
                child: Center(child: Text('Error loading dashboard: $err')),
              ),
            ],
          ),
          data: (summary) => RefreshIndicator(
            onRefresh: () async {
              final newlyCaptured = await ref
                  .read(notificationInboxControllerProvider.notifier)
                  .syncFromDeviceNotifications();
              await ref
                  .read(recurringControllerProvider.notifier)
                  .processAutoLogDueRules();
              await Future.wait([
                ref.read(dashboardControllerProvider.notifier).refresh(),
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
                      // 1. Daily Spending Half-Circle Gauge Hero + Quick Add Receipt
                      _DailySpendingGaugeHeroCard(
                        summary: summary,
                        currency: cur,
                        dailyLimit: dailyLimit,
                        onEditLimit: () =>
                            _editDailySpendLimit(context, ref, dailyLimit, cur),
                        onScanReceipt: () => scanReceiptAndOpenDetail(
                          context,
                          ref,
                          ImageSource.gallery,
                        ),
                        onAddExpense: () =>
                            showAddEditTransactionSheet(context),
                        onOpenFinance: () => ref
                            .read(navigationTabProvider.notifier)
                            .selectTab(MainTabs.finance),
                        onUntaggedTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const UntaggedItemsView(),
                            ),
                          );
                        },
                      ),

                      // 1b. Pending Captured Notifications Banner
                      const PendingNotificationsBanner(),

                      // 1c. Due Manual Recurring Bills / Income Banner
                      if (dueRecurring.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: DueRecurringBanner(dueRules: dueRecurring),
                        ),

                      // 2. Monthly Due (This Month's Split Bills & Recurring Bills) + To Collect
                      _MonthlyDueCard(
                        summary: summary,
                        installments: allInstallments,
                        recurringRules: allRecurringRules,
                        currency: cur,
                        onTapDue: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const DuesView()),
                          );
                        },
                        onTapCollect: () => ref
                            .read(navigationTabProvider.notifier)
                            .selectTab(MainTabs.people),
                      ),

                      // 2b. Compact Monthly Budget Safe-to-Spend Strip (when set)
                      if (overallBudget != null)
                        _HomeMonthlyBudgetStrip(
                          progress: overallBudget,
                          onTap: () => showAddEditBudgetSheet(
                            context,
                            existing: overallBudget.budget,
                          ),
                        ),

                      // 3. Live Wallets & Credit Cards Strip (shows user-selected accounts)
                      Builder(
                        builder: (context) {
                          final allBalances =
                              accountsAsync.asData?.value ??
                              const <AccountBalance>[];
                          final visibleBalances = allBalances
                              .where((b) => b.account.showOnHome)
                              .toList();
                          final hiddenCount =
                              allBalances.length - visibleBalances.length;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(18, 4, 8, 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              'Wallets & Cards',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: -0.2,
                                                  ),
                                            ),
                                          ),
                                          if (hiddenCount > 0) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: theme.colorScheme.primary
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                '${visibleBalances.length}/${allBalances.length}',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: theme
                                                          .colorScheme
                                                          .primary,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ],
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
                                      icon: const Icon(
                                        Icons.tune_rounded,
                                        size: 16,
                                      ),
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
                                      icon: const Icon(
                                        Icons.add_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Add'),
                                    ),
                                  ],
                                ),
                              ),
                              accountsAsync.when(
                                loading: () => const SizedBox(
                                  height: 142,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ),
                                error: (_, _) => const SizedBox.shrink(),
                                data: (acctBalances) {
                                  final shown = acctBalances
                                      .where((b) => b.account.showOnHome)
                                      .toList();
                                  if (shown.isEmpty) {
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                      child: HyperGlassCard(
                                        borderRadius: 20,
                                        onTap: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  const ManageAccountsView(),
                                            ),
                                          );
                                        },
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 14,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.visibility_off_outlined,
                                              size: 20,
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                'No wallets pinned to Home',
                                                style: theme
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      color: theme
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ),
                                            Text(
                                              'Choose',
                                              style: theme.textTheme.labelLarge
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .primary,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }
                                  return SizedBox(
                                    height: 142,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                      itemCount: shown.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(width: 10),
                                      itemBuilder: (context, index) =>
                                          AccountBalanceCard(
                                            balance: shown[index],
                                            onTap: () => showAccountLedgerSheet(
                                              context,
                                              initialBalance: shown[index],
                                            ),
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 16),

                      // 4. Recent Receipts Section (core receipt-first workflow)
                      _SectionHeader(
                        title: 'Recent Receipts',
                        onViewAll: () => ref
                            .read(navigationTabProvider.notifier)
                            .selectTab(MainTabs.receipts),
                      ),
                      if (summary.recentReceipts.isEmpty)
                        _EmptyCard(
                          icon: Icons.receipt_long_outlined,
                          title: 'No receipts yet',
                          subtitle: 'Add a receipt from your gallery to track your daily spending and split with friends',
                          action: FilledButton.tonalIcon(
                            onPressed: () => scanReceiptAndOpenDetail(
                              context,
                              ref,
                              ImageSource.gallery,
                            ),
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 18,
                            ),
                            label: const Text('Add Receipt'),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: summary.recentReceipts.length > 5
                              ? 5
                              : summary.recentReceipts.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final receipt = summary.recentReceipts[index];
                            return RecentReceiptTile(
                              receipt: receipt,
                              total: summary.totalForReceipt(receipt.receiptId),
                              itemCount: summary.itemCountForReceipt(
                                receipt.receiptId,
                              ),
                              untaggedCount: summary.untaggedCountForReceipt(
                                receipt.receiptId,
                              ),
                              defaultCurrency: cur,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        ReceiptDetailView(receipt: receipt),
                                  ),
                                );
                              },
                            );
                          },
                        ),

                      const SizedBox(height: 18),

                      // 5. People Balances Section
                      _SectionHeader(
                        title: 'People Balances',
                        onViewAll: () => ref
                            .read(navigationTabProvider.notifier)
                            .selectTab(MainTabs.people),
                      ),
                      if (summary.people.isEmpty)
                        _EmptyCard(
                          icon: Icons.person_add_outlined,
                          title: 'No people added yet',
                          subtitle: 'Add friends or housemates to start splitting bills',
                          action: FilledButton.tonalIcon(
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (context) => const AddPersonDialog(),
                              );
                            },
                            icon: const Icon(Icons.person_add, size: 18),
                            label: const Text('Add Person'),
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 12.0,
                                  mainAxisSpacing: 12.0,
                                  mainAxisExtent: 158,
                                ),
                            itemCount: summary.people.length > 4
                                ? 4
                                : summary.people.length,
                            itemBuilder: (context, index) {
                              final person = summary.people[index];
                              return PersonBalanceCard(
                                person: person,
                                total: summary.balanceFor(person.personId),
                                unpaidItemCount: summary.unpaidItemCountFor(
                                  person.personId,
                                ),
                                currency: cur,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => PeopleView(
                                        initialPersonId: person.personId,
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
        floatingActionButton: showEmbeddedFab
            ? SpeedDial(
                heroTag: 'dashboard_fab',
                icon: Icons.add,
                activeIcon: Icons.close,
                spacing: 12,
                overlayColor: Colors.black,
                overlayOpacity: 0.45,
                children: [
                  SpeedDialChild(
                    child: const Icon(Icons.photo_library_outlined),
                    backgroundColor: theme.colorScheme.primaryContainer,
                    foregroundColor: theme.colorScheme.onPrimaryContainer,
                    label: 'Add Receipt',
                    onTap: () => scanReceiptAndOpenDetail(
                      context,
                      ref,
                      ImageSource.gallery,
                    ),
                  ),
                  SpeedDialChild(
                    child: const Icon(Icons.camera_alt_outlined),
                    backgroundColor: theme.colorScheme.secondaryContainer,
                    foregroundColor: theme.colorScheme.onSecondaryContainer,
                    label: 'Take Photo',
                    onTap: () => scanReceiptAndOpenDetail(
                      context,
                      ref,
                      ImageSource.camera,
                    ),
                  ),
                  SpeedDialChild(
                    child: const Icon(Icons.add_card_outlined),
                    backgroundColor: theme.colorScheme.primaryContainer,
                    foregroundColor: theme.colorScheme.onPrimaryContainer,
                    label: 'Add Transaction',
                    onTap: () => showAddEditTransactionSheet(context),
                  ),
                  SpeedDialChild(
                    child: const Icon(Icons.edit_note),
                    backgroundColor: theme.colorScheme.tertiaryContainer,
                    foregroundColor: theme.colorScheme.onTertiaryContainer,
                    label: 'Manual Receipt',
                    onTap: () => _createManualReceipt(context),
                  ),
                  SpeedDialChild(
                    child: const Icon(Icons.person_add_outlined),
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    foregroundColor: theme.colorScheme.onSurface,
                    label: 'Add Person',
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (context) => const AddPersonDialog(),
                      );
                    },
                  ),
                ],
              )
            : null,
      ),
    );
  }
}

class _DailySpendingGaugeHeroCard extends StatelessWidget {
  final DashboardSummary summary;
  final String currency;
  final double dailyLimit;
  final VoidCallback onEditLimit;
  final VoidCallback onScanReceipt;
  final VoidCallback onAddExpense;
  final VoidCallback onOpenFinance;
  final VoidCallback onUntaggedTap;

  const _DailySpendingGaugeHeroCard({
    required this.summary,
    required this.currency,
    required this.dailyLimit,
    required this.onEditLimit,
    required this.onScanReceipt,
    required this.onAddExpense,
    required this.onOpenFinance,
    required this.onUntaggedTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final todayAmount = summary.todaySpending.amountFor(
      summary.primaryCurrency,
    );
    final ratio = dailyLimit > 0 ? todayAmount / dailyLimit : 0.0;

    // HyperOS 4 Soft Light Glass hero card: ambient-tinted smoked glass in dark
    // mode, luminous atmospheric sapphire/coral glass in light mode.
    final List<Color> gradientColors;
    final Color glowColor;
    if (ratio >= 1.0) {
      gradientColors = isDark
          ? [const Color(0xFF471820), const Color(0xFF1F0E15)]
          : [const Color(0xFFBE2032), const Color(0xFF7A1525)];
      glowColor = const Color(0xFFEF4444);
    } else if (ratio >= 0.70) {
      gradientColors = isDark
          ? [const Color(0xFF3B2B14), const Color(0xFF1A1612)]
          : [const Color(0xFFB45309), const Color(0xFF78350F)];
      glowColor = const Color(0xFFF59E0B);
    } else {
      gradientColors = isDark
          ? [const Color(0xFF142A47), const Color(0xFF0E1726)]
          : [const Color(0xFF2563EB), const Color(0xFF1D4ED8)];
      glowColor = const Color(0xFF3B82F6);
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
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
            color: glowColor.withValues(alpha: isDark ? 0.22 : 0.24),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          children: [
            // Clean 2-element header row so "Daily Spend · Nov 28" NEVER truncates.
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.today_rounded,
                    size: 14,
                    color: Colors.white.withValues(alpha: 0.92),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Daily Spend · ${DateFormat.MMMd().format(DateTime.now())}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: Colors.white.withValues(alpha: 0.95),
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: onOpenFinance,
                  borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(
                        HyperTokens.pillRadius,
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Text(
                      '${DateFormat.MMM().format(DateTime.now())} ${summary.thisMonthSpending.format(currency)}',
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),

            if (summary.untaggedCount > 0) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: Colors.amber.shade400.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
                  child: InkWell(
                    onTap: onUntaggedTap,
                    borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          HyperTokens.pillRadius,
                        ),
                        border: Border.all(
                          color: Colors.amber.shade300.withValues(alpha: 0.65),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.label_off_outlined,
                            size: 12,
                            color: Colors.amber.shade100,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${summary.untaggedCount} untagged ${summary.untaggedCount == 1 ? "item" : "items"}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.amber.shade100,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 8),
            DailySpendGaugeChart(
              spentToday: todayAmount,
              dailyLimit: dailyLimit,
              currency: summary.primaryCurrency,
              onDarkHero: true,
              onEditLimit: onEditLimit,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0B1220),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: onScanReceipt,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text(
                      'Add Receipt',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.16),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: onAddExpense,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Log'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Visual at-a-glance Soft Light Glass cards for This Month's Due bills
/// (split-bill installments + recurring bills due this month + splits owed)
/// alongside To Collect.
class _MonthlyDueCard extends StatelessWidget {
  final DashboardSummary summary;
  final List<InstallmentPlan> installments;
  final List<RecurringRule> recurringRules;
  final String currency;
  final VoidCallback onTapDue;
  final VoidCallback onTapCollect;

  const _MonthlyDueCard({
    required this.summary,
    this.installments = const [],
    this.recurringRules = const [],
    required this.currency,
    required this.onTapDue,
    required this.onTapCollect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final monthShort = DateFormat.MMM().format(now);

    final due = MonthlyDueSummary.compute(
      installmentPlans: installments,
      recurringRules: recurringRules,
      splitsYouOwe: summary.youOweTotal.amountFor(currency),
      currency: currency,
      now: now,
    );

    final allClear = due.remainingDue <= 0.005;
    final clearColor = isDark
        ? const Color(0xFF34D399)
        : const Color(0xFF16A34A);
    final dueColor = allClear ? clearColor : const Color(0xFFF59E0B);

    final String subtitle;
    if (allClear) {
      subtitle = due.totalBillsCount > 0
          ? 'All ${due.totalBillsCount} $monthShort bills paid'
          : 'No bills due in $monthShort';
    } else if (due.unpaidBillsCount > 0 && due.paidBillsCount > 0) {
      subtitle =
          '${due.unpaidBillsCount} due · ${due.paidBillsCount}/${due.totalBillsCount} paid';
    } else if (due.unpaidBillsCount > 0) {
      subtitle =
          '${due.unpaidBillsCount} ${due.unpaidBillsCount == 1 ? "bill" : "bills"} due in $monthShort';
    } else {
      subtitle = 'Splits you owe';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Row(
        children: [
          Expanded(
            child: HyperGlassCard(
              borderRadius: 22,
              onTap: onTapDue,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: dueColor.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          allClear
                              ? Icons.check_circle_outline_rounded
                              : Icons.calendar_month_rounded,
                          size: 14,
                          color: dueColor,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Due · $monthShort',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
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
                      formatMoney(due.remainingDue, currency),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: allClear ? clearColor : dueColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: due.totalBillsCount > 0
                          ? due.paidProgress
                          : (allClear ? 0.0 : 1.0),
                      minHeight: 5,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                      color: dueColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: HyperGlassCard(
              borderRadius: 22,
              onTap: onTapCollect,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondary.withValues(
                            alpha: 0.16,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.people_rounded,
                          size: 14,
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'To Collect',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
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
                      summary.grandTotal.format(currency),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.secondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: summary.grandTotal.isNotEmpty ? 1.0 : 0.0,
                      minHeight: 5,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                      color: theme.colorScheme.secondary.withValues(
                        alpha: 0.75,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${summary.recentReceipts.length} ${summary.recentReceipts.length == 1 ? "receipt" : "receipts"} · Splits',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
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

class _SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback onViewAll;

  const _SectionHeader({required this.title, required this.onViewAll});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 10, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
          ),
          TextButton(
            onPressed: onViewAll,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('View All'),
                SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeMonthlyBudgetStrip extends StatelessWidget {
  final BudgetProgress progress;
  final VoidCallback onTap;

  const _HomeMonthlyBudgetStrip({required this.progress, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cur = progress.budget.currency;
    final color = progress.isExceeded
        ? const Color(0xFFEF4444)
        : (progress.isWarning
              ? const Color(0xFFF59E0B)
              : theme.colorScheme.secondary);
    final pct = (progress.utilization * 100).round();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: HyperGlassCard(
        borderRadius: 20,
        tintColor: progress.isExceeded || progress.isWarning ? color : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.pie_chart_outline_rounded, size: 17, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Monthly Budget · $pct%',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    progress.isExceeded
                        ? 'Over ${formatMoney(progress.remaining.abs(), cur)}'
                        : 'Safe ${formatMoney(progress.dailySafeToSpend, cur)}/day',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
              child: LinearProgressIndicator(
                value: progress.utilization.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const _EmptyCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: HyperGlassCard(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Icon(icon, size: 38, color: theme.colorScheme.outline),
            const SizedBox(height: 10),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}
