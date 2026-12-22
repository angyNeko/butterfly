// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'home/wide_dashboard_view.dart';
import 'ledger/wide_ledger_view.dart';
import 'manage/wide_manage_hub.dart';
import 'people/wide_people_view.dart';
import 'receipts/wide_receipts_view.dart';

/// Destination descriptor for [WideFloatingNavBar].
class WideNavItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const WideNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}

/// Top-left horizontal floating frosted-glass pill navigation bar for Wide
/// (`>= 840dp`) screens, styled to match Compact's HyperOS floating dock.
class WideFloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final List<WideNavItem> items;

  const WideFloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
    this.items = defaultItems,
  });

  static const List<WideNavItem> defaultItems = [
    WideNavItem(
      label: 'Home',
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard_rounded,
    ),
    WideNavItem(
      label: 'Finance',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    WideNavItem(
      label: 'Transactions',
      icon: Icons.swap_vert_circle_outlined,
      selectedIcon: Icons.swap_vert_circle_rounded,
    ),
    WideNavItem(
      label: 'People',
      icon: Icons.people_outline_rounded,
      selectedIcon: Icons.people_rounded,
    ),
    WideNavItem(
      label: 'Manage',
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final tabWidth = screenWidth >= 1120 ? 124.0 : 104.0;
    final totalWidth = tabWidth * items.length;

    final dockFill = visual.frostedFill;
    final dockBorder = visual.frostedRim;
    final activePillColor = visual.dockActivePill;
    final activeFg = isDark ? Colors.white : const Color(0xFF0E0F12);
    final inactiveFg = isDark
        ? Colors.white.withValues(alpha: 0.56)
        : const Color(0xFF0E0F12).withValues(alpha: 0.52);

    return HyperFrostedGlass(
      blurSigma: 26,
      fillColor: dockFill,
      borderColor: dockBorder,
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        width: totalWidth,
        height: 44,
        child: Stack(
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
                  borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.28 : 0.07,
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
                for (var i = 0; i < items.length; i++)
                  SizedBox(
                    width: tabWidth,
                    height: 44,
                    child: Semantics(
                      button: true,
                      selected: currentIndex == i,
                      label: items[i].label,
                      child: Material(
                        color: Colors.transparent,
                        borderRadius:
                            BorderRadius.circular(HyperTokens.pillRadius),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            if (i != currentIndex) {
                              HapticFeedback.selectionClick();
                            }
                            onSelectTab(i);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  currentIndex == i
                                      ? items[i].selectedIcon
                                      : items[i].icon,
                                  size: 18,
                                  color:
                                      currentIndex == i ? activeFg : inactiveFg,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    items[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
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
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Wide (`>= 840dp`) Tablet & Web shell featuring a top-left horizontal
/// frosted-glass pill navbar (matching Compact's floating dock) and
/// multi-column workspace aligned with the 5-tab IA:
/// Home, Finance, Transactions, People, Manage.
class WideShell extends ConsumerStatefulWidget {
  const WideShell({super.key});

  @override
  ConsumerState<WideShell> createState() => _WideShellState();
}

class _WideShellState extends ConsumerState<WideShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final showBrandStatus = MediaQuery.sizeOf(context).width >= 1000;
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);

    final pages = [
      WideDashboardView(
        onNavigateIndex: (i) => setState(() => _selectedIndex = i),
      ),
      WideLedgerView(
        onManageWallets: () => setState(() => _selectedIndex = 4),
      ),
      const WideReceiptsView(),
      const WidePeopleView(),
      const WideManageHub(),
    ];

    return Scaffold(
      body: HyperAmbientCanvas(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar: top-left floating pill navbar + top-right status/theme pill
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Row(
                  children: [
                    WideFloatingNavBar(
                      currentIndex: _selectedIndex,
                      onSelectTab: (i) => setState(() => _selectedIndex = i),
                    ),
                    const Spacer(),
                    HyperFrostedGlass(
                      blurSigma: 26,
                      fillColor: visual.frostedFill,
                      borderColor: visual.frostedRim,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: SizedBox(
                        height: 44,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (showBrandStatus) ...[
                              const SizedBox(width: 4),
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: theme.colorScheme.primary,
                                foregroundColor: theme.colorScheme.onPrimary,
                                child: const Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    prefs.appDisplayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      height: 1.1,
                                    ),
                                  ),
                                  Builder(
                                    builder: (context) {
                                      final syncState = ref
                                          .watch(lanSyncStateProvider)
                                          .asData
                                          ?.value;
                                      final String label;
                                      final Color color;
                                      if (capabilities
                                          .supportsLocalSqliteBackup) {
                                        label = syncState?.isPaired == true
                                            ? 'Drift SQLite • LAN Sync'
                                            : 'Local Drift SQLite';
                                        color =
                                            theme.colorScheme.onSurfaceVariant;
                                      } else if (syncState?.hostReachable ==
                                          true) {
                                        label = syncState!.isDemoMode
                                            ? 'LAN Host Ready (Demo)'
                                            : 'LAN Sync Live';
                                        color = syncState.isDemoMode
                                            ? theme.colorScheme.primary
                                            : const Color(0xFF10B981);
                                      } else {
                                        label = 'Web Demo Preview';
                                        color =
                                            theme.colorScheme.onSurfaceVariant;
                                      }
                                      return Text(
                                        label,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: color,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 10.5,
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(width: 8),
                            ],
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Toggle Theme',
                              icon: Icon(
                                theme.brightness == Brightness.dark
                                    ? Icons.light_mode_rounded
                                    : Icons.dark_mode_rounded,
                                size: 20,
                              ),
                              onPressed: () {
                                final next = theme.brightness == Brightness.dark
                                    ? AppThemePreference.light
                                    : AppThemePreference.dark;
                                ref
                                    .read(appPreferencesRepositoryProvider)
                                    .update((p) => p.copyWith(themeMode: next));
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: IndexedStack(index: _selectedIndex, children: pages),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
