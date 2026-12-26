// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'home/compact_dashboard_view.dart';
import 'ledger/compact_ledger_view.dart';
import 'ledger/entry_composer_sheet.dart';
import 'manage/manage_editors.dart';
import 'manage/manage_hub.dart';
import 'navigation.dart';
import 'payslips/compact_payslips_screen.dart';
import 'people/compact_people_view.dart';
import 'receipts/compact_receipts_view.dart';
import 'schedules/compact_schedules_view.dart';
import 'shared/ui_helpers.dart';
import 'transactions/compact_transactions_view.dart';

/// Compact (< 840dp) phone shell preserving Butterfly's HyperOS 4 floating
/// frosted-glass bottom dock, page-aware quick-action orb, and double-back
/// `PopScope`.
class CompactShell extends ConsumerStatefulWidget {
  const CompactShell({super.key});

  @override
  ConsumerState<CompactShell> createState() => _CompactShellState();
}

class _PageActionOption {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PageActionOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
}

class _CompactShellState extends ConsumerState<CompactShell> {
  DateTime? _lastBackPress;
  final Set<int> _visitedTabs = {CompactTabs.home};

  static const List<Widget> _tabs = [
    CompactDashboardView(),
    CompactFinanceView(),
    CompactTransactionsView(),
    CompactPeopleView(),
    CompactManageHub(),
  ];

  Future<void> _scanStatusBarAlerts() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bridge = ref.read(notificationCaptureBridgeProvider);
      final found = await bridge.scanStatusBarNow();
      if (!mounted) return;
      final msg = found > 0
          ? 'Found $found new notification(s)'
          : 'No new notifications found in status bar';
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Alert scan failed: $e')));
    }
  }

  Future<void> _openPageActionsSheet(int tabIndex) async {
    final theme = Theme.of(context);
    final capabilities = ref.read(platformCapabilitiesProvider);

    final (title, subtitle) = switch (tabIndex) {
      CompactTabs.finance => (
        'Finance Actions',
        'Wallets, cards, bills & balances',
      ),
      CompactTabs.transactions => (
        'Add Transaction',
        'Log, scan, or split activity',
      ),
      CompactTabs.people => (
        'People Actions',
        'Add friends, split bills & settle',
      ),
      CompactTabs.manage => ('Create New', 'Accounts, bills, contacts & tags'),
      _ => ('Quick Actions', 'Log spending, receipts & alerts'),
    };

    List<_PageActionOption> buildOptions(BuildContext sheetCtx) {
      void runAfterClose(VoidCallback action) {
        Navigator.pop(sheetCtx);
        action();
      }

      final expenseOpt = _PageActionOption(
        icon: Icons.shopping_bag_rounded,
        label: 'Expense',
        color: const Color(0xFFEF4444),
        onTap: () => runAfterClose(
          () => showEntryComposerSheet(
            context,
            ref,
            initialMode: ManualEntryMode.expense,
          ),
        ),
      );
      final cashInOpt = _PageActionOption(
        icon: Icons.south_west_rounded,
        label: 'Cash In',
        color: const Color(0xFF10B981),
        onTap: () => runAfterClose(
          () => showEntryComposerSheet(
            context,
            ref,
            initialMode: ManualEntryMode.income,
          ),
        ),
      );
      final splitReceiptOpt = _PageActionOption(
        icon: Icons.receipt_long_rounded,
        label: 'Split Receipt',
        color: const Color(0xFFF97316),
        onTap: () => runAfterClose(
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const CompactReceiptDetailScreen(),
            ),
          ),
        ),
      );
      final scanReceiptOpt = _PageActionOption(
        icon: Icons.document_scanner_rounded,
        label: 'Scan Receipt',
        color: const Color(0xFF0EA5E9),
        onTap: () =>
            runAfterClose(() => showReceiptScanSourceSheet(context, ref)),
      );
      final payslipOpt = _PageActionOption(
        icon: Icons.payments_rounded,
        label: 'Payslips',
        color: const Color(0xFF10B981),
        onTap: () => runAfterClose(
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const CompactPayslipsScreen(),
            ),
          ),
        ),
      );
      final transferOpt = _PageActionOption(
        icon: Icons.swap_horiz_rounded,
        label: 'Transfer',
        color: const Color(0xFF3B82F6),
        onTap: () => runAfterClose(
          () => showEntryComposerSheet(
            context,
            ref,
            initialMode: ManualEntryMode.transfer,
          ),
        ),
      );
      final startingBalOpt = _PageActionOption(
        icon: Icons.flag_rounded,
        label: 'Starting Bal.',
        color: const Color(0xFF8B5CF6),
        onTap: () => runAfterClose(
          () => showEntryComposerSheet(
            context,
            ref,
            initialMode: ManualEntryMode.opening,
          ),
        ),
      );
      final addBillOpt = _PageActionOption(
        icon: Icons.event_repeat_rounded,
        label: 'Add Bill',
        color: const Color(0xFF6366F1),
        onTap: () => runAfterClose(() => showScheduleEditorSheet(context, ref)),
      );
      final addWalletOpt = _PageActionOption(
        icon: Icons.account_balance_wallet_rounded,
        label: 'Wallet / Card',
        color: const Color(0xFF0EA5E9),
        onTap: () => runAfterClose(() => showAccountEditorSheet(context, ref)),
      );
      final addPersonOpt = _PageActionOption(
        icon: Icons.person_add_alt_1_rounded,
        label: 'Add Person',
        color: const Color(0xFFEC4899),
        onTap: () => runAfterClose(() => showPersonEditorSheet(context, ref)),
      );

      return switch (tabIndex) {
        CompactTabs.finance => [
          addWalletOpt,
          cashInOpt,
          transferOpt,
          addBillOpt,
          payslipOpt,
          startingBalOpt,
        ],
        CompactTabs.transactions => [
          expenseOpt,
          cashInOpt,
          splitReceiptOpt,
          if (capabilities.supportsGeminiOcr) scanReceiptOpt else addBillOpt,
          transferOpt,
          payslipOpt,
        ],
        CompactTabs.people => [
          addPersonOpt,
          splitReceiptOpt,
          if (capabilities.supportsGeminiOcr) scanReceiptOpt else expenseOpt,
        ],
        CompactTabs.manage => [
          addWalletOpt,
          addBillOpt,
          addPersonOpt,
          _PageActionOption(
            icon: Icons.storefront_rounded,
            label: 'Store / Biller',
            color: const Color(0xFFF97316),
            onTap: () =>
                runAfterClose(() => showMerchantEditorSheet(context, ref)),
          ),
          _PageActionOption(
            icon: Icons.account_balance_rounded,
            label: 'Bank / App',
            color: const Color(0xFF10B981),
            onTap: () =>
                runAfterClose(() => showProviderEditorSheet(context, ref)),
          ),
          _PageActionOption(
            icon: Icons.label_rounded,
            label: 'Tag',
            color: const Color(0xFF8B5CF6),
            onTap: () =>
                runAfterClose(() => showLedgerTagEditorSheet(context, ref)),
          ),
        ],
        _ => [
          expenseOpt,
          cashInOpt,
          splitReceiptOpt,
          if (capabilities.supportsGeminiOcr) scanReceiptOpt else addBillOpt,
          transferOpt,
          if (capabilities.supportsNotificationCapture)
            _PageActionOption(
              icon: Icons.radar_rounded,
              label: 'Scan Alerts',
              color: const Color(0xFF6366F1),
              onTap: () => runAfterClose(_scanStatusBarAlerts),
            )
          else
            payslipOpt,
        ],
      };
    }

    final openPeopleBalances = tabIndex == CompactTabs.people
        ? (ref.read(peopleBalancesProvider).asData?.value ?? const [])
              .where((b) => b.netMinor != 0)
              .toList()
        : const <PersonBalance>[];
    final currencies = tabIndex == CompactTabs.people
        ? (ref.read(currenciesProvider).asData?.value ?? const [])
        : const <CurrencyRecord>[];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        final options = buildOptions(sheetCtx);
        final rows = <List<_PageActionOption>>[];
        for (var i = 0; i < options.length; i += 3) {
          rows.add(options.sublist(i, (i + 3).clamp(0, options.length)));
        }

        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HyperSheetHandle(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (var r = 0; r < rows.length; r++) ...[
                    if (r > 0) const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var c = 0; c < rows[r].length; c++) ...[
                          if (c > 0) const SizedBox(width: 10),
                          Expanded(
                            child: _QuickActionTile(
                              icon: rows[r][c].icon,
                              label: rows[r][c].label,
                              color: rows[r][c].color,
                              onTap: rows[r][c].onTap,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (openPeopleBalances.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const HyperSectionLabel('QUICK SETTLE'),
                    HyperGlassCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (
                            var i = 0;
                            i < openPeopleBalances.take(3).length;
                            i++
                          ) ...[
                            if (i > 0) const Divider(height: 1),
                            Builder(
                              builder: (_) {
                                final bal = openPeopleBalances[i];
                                final spec = resolveCurrencySpec(
                                  currencies,
                                  bal.currencyCode,
                                );
                                final isCollect = bal.netMinor > 0;
                                final accent = isCollect
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444);
                                return ListTile(
                                  dense: true,
                                  leading: CircleAvatar(
                                    radius: 16,
                                    backgroundColor: accent.withValues(
                                      alpha: 0.16,
                                    ),
                                    foregroundColor: accent,
                                    child: Icon(
                                      isCollect
                                          ? Icons.south_west_rounded
                                          : Icons.north_east_rounded,
                                      size: 16,
                                    ),
                                  ),
                                  title: Text(
                                    bal.person.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    isCollect ? 'Owes you' : 'You owe',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  trailing: Text(
                                    formatMinor(bal.netMinor.abs(), spec),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: accent,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  onTap: () {
                                    Navigator.pop(sheetCtx);
                                    showSettlementSheet(
                                      context,
                                      ref,
                                      personBalance: bal,
                                    );
                                  },
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(compactTabProvider);
    _visitedTabs.add(currentIndex);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (currentIndex != CompactTabs.home) {
          ref.read(compactTabProvider.notifier).selectTab(CompactTabs.home);
          return;
        }
        final now = DateTime.now();
        if (_lastBackPress != null &&
            now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
          SystemNavigator.pop();
          return;
        }
        _lastBackPress = now;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Press back again to exit'),
              duration: Duration(seconds: 2),
            ),
          );
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: currentIndex,
          children: [
            for (var i = 0; i < _tabs.length; i++)
              _visitedTabs.contains(i) ? _tabs[i] : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: _HyperFloatingDock(
          currentIndex: currentIndex,
          onSelectTab: (index) {
            if (index != currentIndex) {
              HapticFeedback.selectionClick();
            }
            ref.read(compactTabProvider.notifier).selectTab(index);
          },
          onActionTap: () {
            HapticFeedback.lightImpact();
            _openPageActionsSheet(currentIndex);
          },
          onActionLongPress: () {
            HapticFeedback.mediumImpact();
            _openPageActionsSheet(CompactTabs.home);
          },
        ),
      ),
    );
  }
}

class _DockTabItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _DockTabItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}

class _HyperFloatingDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onActionTap;
  final VoidCallback onActionLongPress;

  const _HyperFloatingDock({
    required this.currentIndex,
    required this.onSelectTab,
    required this.onActionTap,
    required this.onActionLongPress,
  });

  static const _tabs = [
    _DockTabItem(
      label: 'Home',
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard_rounded,
    ),
    _DockTabItem(
      label: 'Finance',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    _DockTabItem(
      label: 'Transactions',
      icon: Icons.swap_vert_circle_outlined,
      selectedIcon: Icons.swap_vert_circle_rounded,
    ),
    _DockTabItem(
      label: 'People',
      icon: Icons.people_outline_rounded,
      selectedIcon: Icons.people_rounded,
    ),
    _DockTabItem(
      label: 'Manage',
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune_rounded,
    ),
  ];

  (IconData, String) _fabMeta(int index) => switch (index) {
    CompactTabs.finance => (Icons.add_card_rounded, 'Finance Actions'),
    CompactTabs.transactions => (Icons.post_add_rounded, 'Add Transaction'),
    CompactTabs.people => (Icons.person_add_alt_1_rounded, 'People Actions'),
    CompactTabs.manage => (Icons.library_add_rounded, 'Create New'),
    _ => (Icons.add_rounded, 'Quick Actions'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    // Theme-aware smoked frosted floating pill with recessed active capsule.
    final dockFill = visual.frostedFill;
    final dockBorder = visual.frostedRim;
    final activePillColor = visual.dockActivePill;
    final activeFg = isDark ? Colors.white : const Color(0xFF0E0F12);
    final inactiveFg = isDark
        ? Colors.white.withValues(alpha: 0.56)
        : const Color(0xFF0E0F12).withValues(alpha: 0.52);
    final (fabIcon, fabTooltip) = _fabMeta(currentIndex);

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 12),
      child: Row(
        children: [
          Expanded(
            child: HyperFrostedGlass(
              blurSigma: 26,
              fillColor: dockFill,
              borderColor: dockBorder,
              padding: const EdgeInsets.all(4),
              child: SizedBox(
                height: 54,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final tabWidth = constraints.maxWidth / _tabs.length;
                    return Stack(
                      children: [
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          left: currentIndex * tabWidth,
                          top: 0,
                          bottom: 0,
                          width: tabWidth,
                          child: Container(
                            decoration: BoxDecoration(
                              color: activePillColor,
                              borderRadius: BorderRadius.circular(
                                HyperTokens.pillRadius,
                              ),
                              boxShadow: isDark
                                  ? [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.28,
                                        ),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.07,
                                        ),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < _tabs.length; i++)
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  selected: currentIndex == i,
                                  label: _tabs[i].label,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      HyperTokens.pillRadius,
                                    ),
                                    onTap: () => onSelectTab(i),
                                    child: Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            currentIndex == i
                                                ? _tabs[i].selectedIcon
                                                : _tabs[i].icon,
                                            size: 20,
                                            color: currentIndex == i
                                                ? activeFg
                                                : inactiveFg,
                                          ),
                                          const SizedBox(height: 2),
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              _tabs[i].label,
                                              maxLines: 1,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: currentIndex == i
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: currentIndex == i
                                                    ? activeFg
                                                    : inactiveFg,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: fabTooltip,
            child: GestureDetector(
              onLongPress: onActionLongPress,
              child: HyperFrostedGlass(
                blurSigma: 26,
                fillColor: isDark
                    ? visual.frostedFill
                    : const Color(0xFF141518),
                borderColor: isDark
                    ? visual.frostedRim
                    : Colors.black.withValues(alpha: 0.08),
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onActionTap,
                      customBorder: const CircleBorder(),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, anim) => ScaleTransition(
                          scale: Tween<double>(
                            begin: 0.78,
                            end: 1.0,
                          ).animate(anim),
                          child: FadeTransition(opacity: anim, child: child),
                        ),
                        child: Icon(
                          fabIcon,
                          key: ValueKey(currentIndex),
                          color: Colors.white,
                          size: 25,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isOled = HyperVisualTheme.of(context).isOled;
    return HyperGlassCard(
      borderRadius: HyperTokens.compactRadius,
      tintColor: color,
      padding: EdgeInsets.symmetric(vertical: isOled ? 12 : 14, horizontal: 8),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isOled)
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.16),
              ),
              child: Icon(icon, color: color, size: 20),
            )
          else
            Icon(icon, color: color, size: 24),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
