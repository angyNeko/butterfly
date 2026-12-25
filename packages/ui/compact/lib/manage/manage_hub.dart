// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../forecast/compact_daily_budget_planner_screen.dart';
import '../schedules/compact_schedules_view.dart';
import 'compact_notifications_screen.dart';
import 'compact_wallet_qr_screen.dart';
import 'manage_sections.dart';

/// Compact Masterdata Management Hub (Tab 4 in [CompactShell]).
class CompactManageHub extends ConsumerWidget {
  const CompactManageHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final walletsCount = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .length;
    final categoriesCount = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.expense ||
                  a.nature == AccountNature.income),
        )
        .length;
    final receivingWallets = accounts
        .where(
          (a) => !a.isSystem && !a.archived && a.nature == AccountNature.asset,
        )
        .toList(growable: false);
    final walletQrCount =
        receivingWallets.where((w) => w.hasQrImage).length;
    final providersCount =
        ref.watch(providersListProvider).asData?.value.length ?? 0;
    final merchantsCount =
        ref.watch(merchantsProvider).asData?.value.length ?? 0;
    final peopleCount = ref.watch(peopleProvider).asData?.value.length ?? 0;
    final tagsCount = ref.watch(ledgerTagsProvider).asData?.value.length ?? 0;
    final currenciesCount =
        ref.watch(currenciesProvider).asData?.value.length ?? 0;
    final cadencesCount =
        ref.watch(scheduleCadencesProvider).asData?.value.length ?? 0;
    final activeBillsCount =
        ref.watch(schedulesProvider).asData?.value.length ?? 0;
    final currentMonthDues = ref
            .watch(monthlyDuesProvider((year: now.year, month: now.month)))
            .asData
            ?.value ??
        const [];
    final unpaidDuesCount =
        currentMonthDues.where((d) => !d.isPaid && !d.isSkipped).length;
    final capabilities = ref.watch(platformCapabilitiesProvider);

    void push(Widget page) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    }

    return HyperAmbientCanvas(
      child: CustomScrollView(
        slivers: [
          const HyperSliverAppBar(
            title: 'Manage',
            automaticallyImplyLeading: false,
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              16,
              8,
              16,
              HyperTokens.floatingNavClearance,
            ),
            sliver: SliverList.list(
              children: [
                const HyperSectionLabel('WALLETS, STORES & FRIENDS'),
                HyperGlassCard(
                  child: Column(
                    children: [
                      _HubTile(
                        icon: Icons.account_balance_wallet_rounded,
                        color: const Color(0xFF2563EB),
                        title: 'Wallets & Cards',
                        subtitle:
                            '$walletsCount active • Cash, banks, e-wallets & credit cards',
                        onTap: () => push(
                          const CompactAccountsManageScreen(
                            scope: AccountsManageScope.wallets,
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.category_rounded,
                        color: const Color(0xFFF97316),
                        title: 'Categories',
                        subtitle:
                            '$categoriesCount active • Spending & income categories',
                        onTap: () => push(
                          const CompactAccountsManageScreen(
                            scope: AccountsManageScope.categories,
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.qr_code_2_rounded,
                        color: const Color(0xFF10B981),
                        title: 'Wallet QR Codes',
                        subtitle: walletQrCount > 0
                            ? '$walletQrCount of ${receivingWallets.length} wallets ready • Collection receipt QRs'
                            : 'Upload receiving QR codes for collection receipts',
                        onTap: () => push(const CompactWalletQrScreen()),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.event_repeat_rounded,
                        color: const Color(0xFF6366F1),
                        title: 'Bills & Dues',
                        subtitle: [
                          if (activeBillsCount > 0) '$activeBillsCount active',
                          if (unpaidDuesCount > 0)
                            '$unpaidDuesCount due this month'
                          else if (activeBillsCount == 0)
                            'Monthly dues, recurring bills & installments'
                          else
                            'All paid this month',
                        ].join(' • '),
                        onTap: () => push(const CompactSchedulesScreen()),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.account_balance_rounded,
                        color: const Color(0xFF00B14F),
                        title: 'Banks & E-Wallets',
                        subtitle: capabilities.supportsNotificationCapture
                            ? '$providersCount apps • Auto-detect from notifications'
                            : '$providersCount banks & e-wallets',
                        onTap: () => push(const CompactProvidersManageScreen()),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.storefront_rounded,
                        color: const Color(0xFFF97316),
                        title: 'Stores & Billers',
                        subtitle:
                            '$merchantsCount stores, billers & receipt names',
                        onTap: () => push(const CompactMerchantsManageScreen()),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.people_alt_rounded,
                        color: const Color(0xFFEC4899),
                        title: 'Friends & Contacts',
                        subtitle:
                            '$peopleCount people • Contact info & GCash/bank details',
                        onTap: () => push(const CompactPeopleManageScreen()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const HyperSectionLabel('TAGS & CURRENCIES'),
                HyperGlassCard(
                  child: Column(
                    children: [
                      _HubTile(
                        icon: Icons.label_rounded,
                        color: const Color(0xFF6366F1),
                        title: 'Tags',
                        subtitle:
                            '$tagsCount tags • Daily budget & bill rules',
                        onTap: () => push(const CompactTagsManageScreen()),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.currency_exchange_rounded,
                        color: const Color(0xFF0D9488),
                        title: 'Currencies & Repeat Cycles',
                        subtitle:
                            '$currenciesCount currencies • $cadencesCount repeat cycles',
                        onTap: () =>
                            push(const CompactCurrenciesCadencesScreen()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const HyperSectionLabel('APP'),
                HyperGlassCard(
                  child: Column(
                    children: [
                      if (capabilities.supportsNotificationCapture) ...[
                        Consumer(
                          builder: (context, ref, _) {
                            final pendingCount = ref
                                    .watch(pendingStagedCountProvider)
                                    .asData
                                    ?.value ??
                                0;
                            return _HubTile(
                              icon: Icons.notifications_active_rounded,
                              color: const Color(0xFF0EA5E9),
                              title: 'Captured Alerts',
                              subtitle: pendingCount > 0
                                  ? '$pendingCount alert(s) waiting for your review'
                                  : 'Auto-capture bank & e-wallet notifications',
                              onTap: () =>
                                  push(const CompactNotificationsScreen()),
                            );
                          },
                        ),
                        const Divider(height: 1),
                      ],
                      _HubTile(
                        icon: Icons.event_repeat_rounded,
                        color: const Color(0xFFF59E0B),
                        title: 'Daily & Weekday Budget',
                        subtitle:
                            'Mon–Sun limits, silent days, 5 AM reset & reanalyze',
                        onTap: () =>
                            push(const CompactDailyBudgetPlannerScreen()),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.backup_rounded,
                        color: const Color(0xFF10B981),
                        title: 'Backup & Restore',
                        subtitle: 'Export or restore your local database',
                        onTap: () =>
                            push(const CompactBackupsSettingsScreen()),
                      ),
                      const Divider(height: 1),
                      _HubTile(
                        icon: Icons.tune_rounded,
                        color: const Color(0xFF8B5CF6),
                        title: 'Settings',
                        subtitle:
                            'Theme, daily limit, backups, import & scanner',
                        onTap: () => push(const CompactSettingsScreen()),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _HubTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.16),
        foregroundColor: color,
        child: Icon(icon, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
