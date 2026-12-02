// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'home/wide_dashboard_view.dart';
import 'ledger/wide_ledger_view.dart';
import 'manage/wide_manage_hub.dart';
import 'people/wide_people_view.dart';
import 'receipts/wide_receipts_view.dart';
import 'schedules/wide_schedules_view.dart';

/// Wide (`>= 840dp`) Tablet & Web shell featuring a frosted-glass
/// [NavigationRail] sidebar and multi-column master-detail workspace.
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
    final isWideExtended = MediaQuery.sizeOf(context).width >= 1180;
    final theme = Theme.of(context);

    final pages = [
      WideDashboardView(
        onNavigateIndex: (i) => setState(() => _selectedIndex = i),
      ),
      const WideLedgerView(),
      const WideReceiptsView(),
      const WidePeopleView(),
      const WideSchedulesView(),
      const WideManageHub(),
    ];

    return Scaffold(
      body: HyperAmbientCanvas(
        child: SafeArea(
          child: Row(
            children: [
              // Frosted NavigationRail sidebar
              Container(
                decoration: BoxDecoration(
                  color: HyperTokens.glassFill(theme.brightness, opacity: 0.72),
                  border: Border(
                    right: BorderSide(
                      color: HyperTokens.glassBorder(theme.brightness),
                    ),
                  ),
                ),
                child: NavigationRail(
                  extended: isWideExtended,
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (i) =>
                      setState(() => _selectedIndex = i),
                  leading: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: theme.colorScheme.onPrimary,
                          child: const Icon(Icons.auto_awesome_rounded, size: 20),
                        ),
                        if (isWideExtended) ...[
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                prefs.appDisplayName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                !capabilities.supportsLocalSqliteBackup
                                    ? 'Web Demo Preview'
                                    : 'Local Drift SQLite',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  trailing: Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: IconButton(
                          tooltip: 'Toggle Theme',
                          icon: Icon(
                            theme.brightness == Brightness.dark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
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
                      ),
                    ),
                  ),
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.space_dashboard_outlined),
                      selectedIcon: Icon(Icons.space_dashboard_rounded),
                      label: Text('Home'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.account_balance_wallet_outlined),
                      selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                      label: Text('Wallets'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.receipt_long_outlined),
                      selectedIcon: Icon(Icons.receipt_long_rounded),
                      label: Text('Receipts'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.people_outline_rounded),
                      selectedIcon: Icon(Icons.people_rounded),
                      label: Text('People'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.event_repeat_outlined),
                      selectedIcon: Icon(Icons.event_repeat_rounded),
                      label: Text('Bills'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.tune_outlined),
                      selectedIcon: Icon(Icons.tune_rounded),
                      label: Text('Manage'),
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
