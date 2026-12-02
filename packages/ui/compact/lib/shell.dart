// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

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
import 'people/compact_people_view.dart';
import 'receipts/compact_receipts_view.dart';
import 'schedules/compact_schedules_view.dart';

/// Compact (< 840dp) phone shell preserving Butterfly's HyperOS 4 floating
/// frosted-glass bottom dock, quick-action orb, and double-back `PopScope`.
class CompactShell extends ConsumerStatefulWidget {
  const CompactShell({super.key});

  @override
  ConsumerState<CompactShell> createState() => _CompactShellState();
}

class _CompactShellState extends ConsumerState<CompactShell> {
  DateTime? _lastBackPress;

  static const List<Widget> _tabs = [
    CompactDashboardView(),
    CompactLedgerView(),
    CompactReceiptsView(),
    CompactPeopleView(),
    CompactManageHub(),
  ];

  Future<void> _openQuickActionsSheet() async {
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
                child: Text(
                  'Quick Actions',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.shopping_bag_rounded,
                      label: 'Expense',
                      color: const Color(0xFFEF4444),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        showEntryComposerSheet(
                          context,
                          ref,
                          initialMode: ManualEntryMode.expense,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.receipt_long_rounded,
                      label: 'Split Receipt',
                      color: const Color(0xFFF97316),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CompactReceiptDetailScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.payments_rounded,
                      label: 'Payslip',
                      color: const Color(0xFF10B981),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        showEntryComposerSheet(
                          context,
                          ref,
                          initialMode: ManualEntryMode.payslip,
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.swap_horiz_rounded,
                      label: 'Transfer',
                      color: const Color(0xFF3B82F6),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        showEntryComposerSheet(
                          context,
                          ref,
                          initialMode: ManualEntryMode.transfer,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.event_repeat_rounded,
                      label: 'Recurring Bill',
                      color: const Color(0xFF6366F1),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        showScheduleEditorSheet(context, ref);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.flag_rounded,
                      label: 'Starting Bal.',
                      color: const Color(0xFF8B5CF6),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        showEntryComposerSheet(
                          context,
                          ref,
                          initialMode: ManualEntryMode.opening,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleActionTap(int currentIndex) async {
    switch (currentIndex) {
      case CompactTabs.receipts:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const CompactReceiptDetailScreen(),
          ),
        );
      case CompactTabs.people:
        await showPersonEditorSheet(context, ref);
      case CompactTabs.manage:
        await showAccountEditorSheet(context, ref);
      default:
        await _openQuickActionsSheet();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(compactTabProvider);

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
        body: IndexedStack(index: currentIndex, children: _tabs),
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
            _handleActionTap(currentIndex);
          },
          onActionLongPress: () {
            HapticFeedback.mediumImpact();
            _openQuickActionsSheet();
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
      label: 'Wallets',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    _DockTabItem(
      label: 'Receipts',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long_rounded,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 12),
      child: Row(
        children: [
          Expanded(
            child: HyperFrostedGlass(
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
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : theme.colorScheme.primary
                                      .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(
                                HyperTokens.pillRadius,
                              ),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.16)
                                    : theme.colorScheme.primary
                                        .withValues(alpha: 0.18),
                              ),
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
                                                ? theme.colorScheme.primary
                                                : theme.colorScheme
                                                    .onSurfaceVariant,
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
                                                    ? theme
                                                        .colorScheme.onSurface
                                                    : theme.colorScheme
                                                        .onSurfaceVariant,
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
            message: 'Quick Actions',
            child: GestureDetector(
              onLongPress: onActionLongPress,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      theme.colorScheme.primary,
                      Color.alphaBlend(
                        Colors.black.withValues(alpha: 0.18),
                        theme.colorScheme.primary,
                      ),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.40),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onActionTap,
                    customBorder: const CircleBorder(),
                    child: Icon(
                      currentIndex == CompactTabs.people
                          ? Icons.person_add_alt_1_rounded
                          : Icons.add_rounded,
                      color: theme.colorScheme.onPrimary,
                      size: 26,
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
    return HyperGlassCard(
      borderRadius: HyperTokens.compactRadius,
      tintColor: color,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
