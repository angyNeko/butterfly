// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../features/dashboard/views/dashboard_view.dart';
import '../../features/finance/views/finance_view.dart';
import '../../features/finance/views/widgets/add_edit_transaction_sheet.dart';
import '../../features/notifications/controllers/notification_inbox_controller.dart';
import '../../features/notifications/controllers/notification_settings_controller.dart';
import '../../features/notifications/services/notification_platform_service.dart';
import '../../features/people/views/people_view.dart';
import '../../features/people/views/widgets/add_person_dialog.dart';
import '../../features/receipts/controllers/untagged_items_controller.dart';
import '../../features/receipts/views/receipt_detail_view.dart';
import '../../features/receipts/views/receipts_view.dart';
import '../../features/receipts/views/widgets/new_manual_receipt_dialog.dart';
import '../../features/receipts/views/widgets/scan_receipt_flow.dart';
import '../../features/recurring/controllers/recurring_controller.dart';
import '../services/home_widget_service.dart';
import '../services/ota_update_service.dart';
import '../services/share_intent_service.dart';
import '../theme/hyper_glass.dart';
import 'update_dialog_view.dart';

/// Named indices for the 4 bottom-navigation tabs (Option B layout).
abstract final class MainTabs {
  static const int home = 0;
  static const int finance = 1;
  static const int receipts = 2;
  static const int people = 3;
}

/// Controls the active bottom-navigation tab so views (e.g. Dashboard "View All")
/// can switch tabs smoothly instead of stacking duplicate screens.
class NavigationTabController extends Notifier<int> {
  @override
  int build() => MainTabs.home;

  void selectTab(int index) => state = index;
}

final navigationTabProvider = NotifierProvider<NavigationTabController, int>(
  NavigationTabController.new,
);

class MainView extends ConsumerStatefulWidget {
  const MainView({super.key});

  @override
  ConsumerState<MainView> createState() => _MainViewState();
}

class _MainViewState extends ConsumerState<MainView>
    with WidgetsBindingObserver {
  static bool _hasCheckedUpdatesThisSession = false;

  static const List<Widget> _views = [
    DashboardView(showEmbeddedFab: false),
    FinanceView(showEmbeddedFab: false),
    ReceiptsView(showEmbeddedFab: false),
    PeopleView(showEmbeddedFab: false),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkForUpdatesSilently();
    _initShareReceiver();
    _initNotificationCapture();
    _initHomeWidgetActions();
    _processRecurringAutoLogs();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ShareIntentService.clearOnSharedImage();
    NotificationPlatformService.clearOnNotificationCaptured();
    HomeWidgetService.clearOnWidgetAction();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(notificationInboxControllerProvider.notifier).drainNativeInbox();
      ref.read(notificationSettingsControllerProvider.notifier).refreshStatus();
      ref.read(recurringControllerProvider.notifier).processAutoLogDueRules();
    }
  }

  void _processRecurringAutoLogs() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(recurringControllerProvider.notifier).processAutoLogDueRules();
    });
  }

  void _initNotificationCapture() {
    NotificationPlatformService.setOnNotificationCaptured((jsonLine) {
      if (!mounted) return;
      ref
          .read(notificationInboxControllerProvider.notifier)
          .ingestRawJsonLine(jsonLine);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(notificationInboxControllerProvider.notifier).drainNativeInbox();
    });
  }

  void _initShareReceiver() {
    ShareIntentService.setOnSharedImage(_handleSharedImage);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final pendingPath = await ShareIntentService.consumePendingSharedImage();
      if (pendingPath != null && mounted) {
        _handleSharedImage(pendingPath);
      }
    });
  }

  void _initHomeWidgetActions() {
    HomeWidgetService.setOnWidgetAction(_handleWidgetAction);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final action = await HomeWidgetService.consumePendingWidgetAction();
      if (action != null && mounted) {
        _handleWidgetAction(action);
      }
    });
  }

  Future<void> _handleWidgetAction(String action) async {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    switch (action) {
      case HomeWidgetActions.scanReceipt:
        ref.read(navigationTabProvider.notifier).selectTab(MainTabs.receipts);
        await scanReceiptAndOpenDetail(context, ref, ImageSource.gallery);
        break;
      case HomeWidgetActions.addTransaction:
        ref.read(navigationTabProvider.notifier).selectTab(MainTabs.finance);
        await showAddEditTransactionSheet(context);
        break;
      case HomeWidgetActions.openFinance:
        ref.read(navigationTabProvider.notifier).selectTab(MainTabs.finance);
        break;
      case HomeWidgetActions.openHome:
      default:
        ref.read(navigationTabProvider.notifier).selectTab(MainTabs.home);
        break;
    }
  }

  Future<void> _handleSharedImage(String imagePath) async {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    ref.read(navigationTabProvider.notifier).selectTab(MainTabs.receipts);
    await scanReceiptFileAndOpenDetail(
      context,
      ref,
      imagePath,
      deleteSourceOnComplete: true,
    );
  }

  Future<void> _checkForUpdatesSilently() async {
    if (!Platform.isAndroid || _hasCheckedUpdatesThisSession) return;
    _hasCheckedUpdatesThisSession = true;
    try {
      final result = await OtaUpdateService.checkForUpdate();
      if (!mounted || result.isDevBuild || !result.updateAvailable) return;
      await showUpdateDialog(context, result);
    } catch (_) {
      // Silent startup check: ignore offline/API failures.
    }
  }

  Future<void> _createManualReceipt() async {
    final receipt = await showNewManualReceiptDialog(context);
    if (receipt != null && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ReceiptDetailView(receipt: receipt),
        ),
      );
    }
  }

  Future<void> _handleDockAction(int currentIndex) async {
    switch (currentIndex) {
      case MainTabs.finance:
        await showAddEditTransactionSheet(context);
        return;
      case MainTabs.people:
        await showDialog(
          context: context,
          builder: (_) => const AddPersonDialog(),
        );
        return;
      case MainTabs.receipts:
      case MainTabs.home:
      default:
        await _openQuickActionsSheet(
          receiptOnly: currentIndex == MainTabs.receipts,
        );
        return;
    }
  }

  Future<void> _openQuickActionsSheet({bool receiptOnly = false}) async {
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
                  receiptOnly ? 'Add Receipt' : 'Quick Actions',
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
                      icon: Icons.photo_library_rounded,
                      label: 'Add Receipt',
                      color: theme.colorScheme.primary,
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        scanReceiptAndOpenDetail(
                          context,
                          ref,
                          ImageSource.gallery,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.camera_alt_rounded,
                      label: 'Camera',
                      color: theme.colorScheme.secondary,
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        scanReceiptAndOpenDetail(
                          context,
                          ref,
                          ImageSource.camera,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.edit_note_rounded,
                      label: 'Manual',
                      color: Colors.amber.shade700,
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _createManualReceipt();
                      },
                    ),
                  ),
                ],
              ),
              if (!receiptOnly) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionTile(
                        icon: Icons.add_card_rounded,
                        label: 'Add Transaction',
                        color: const Color(0xFF8B5CF6),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          showAddEditTransactionSheet(context);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionTile(
                        icon: Icons.person_add_alt_1_rounded,
                        label: 'Add Person',
                        color: const Color(0xFFEC4899),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          showDialog(
                            context: context,
                            builder: (_) => const AddPersonDialog(),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keep Android / HyperOS home screen widgets synced on every data change.
    ref.watch(homeWidgetSyncProvider);
    final currentIndex = ref.watch(navigationTabProvider);
    final untaggedCount = ref.watch(
      untaggedItemsControllerProvider.select(
        (async) => async.asData?.value.totalCount ?? 0,
      ),
    );

    return PopScope(
      canPop: currentIndex == MainTabs.home,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ref.read(navigationTabProvider.notifier).selectTab(MainTabs.home);
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(index: currentIndex, children: _views),
        bottomNavigationBar: _HyperFloatingDock(
          currentIndex: currentIndex,
          untaggedCount: untaggedCount,
          onSelectTab: (index) {
            if (index != currentIndex) {
              HapticFeedback.selectionClick();
            }
            ref.read(navigationTabProvider.notifier).selectTab(index);
          },
          onActionTap: () {
            HapticFeedback.lightImpact();
            _handleDockAction(currentIndex);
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

/// HyperOS 4 floating frosted-glass navigation capsule paired with a circular
/// high-contrast action orb so scrollable content glides behind the glass pill
/// and no floating button ever overlaps content cards.
class _HyperFloatingDock extends StatelessWidget {
  final int currentIndex;
  final int untaggedCount;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onActionTap;
  final VoidCallback onActionLongPress;

  const _HyperFloatingDock({
    required this.currentIndex,
    required this.untaggedCount,
    required this.onSelectTab,
    required this.onActionTap,
    required this.onActionLongPress,
  });

  String get _actionTooltip {
    switch (currentIndex) {
      case MainTabs.finance:
        return 'Add Entry';
      case MainTabs.people:
        return 'Add Person';
      case MainTabs.receipts:
        return 'Add Receipt';
      case MainTabs.home:
      default:
        return 'Quick Actions';
    }
  }

  IconData get _actionIcon {
    switch (currentIndex) {
      case MainTabs.people:
        return Icons.person_add_alt_1_rounded;
      case MainTabs.home:
      case MainTabs.finance:
      case MainTabs.receipts:
      default:
        return Icons.add_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    const tabs = [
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
        label: 'Receipts',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
      ),
      _DockTabItem(
        label: 'People',
        icon: Icons.people_outline_rounded,
        selectedIcon: Icons.people_rounded,
      ),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 12),
      child: Row(
        children: [
          // Floating Frosted-Glass Tab Capsule
          Expanded(
            child: HyperFrostedGlass(
              padding: const EdgeInsets.all(5),
              child: SizedBox(
                height: 54,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final tabWidth = constraints.maxWidth / tabs.length;
                    return Stack(
                      children: [
                        // Morphing active glass pill indicator
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          left: currentIndex * tabWidth,
                          top: 0,
                          bottom: 0,
                          width: tabWidth,
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : theme.colorScheme.primary.withValues(
                                      alpha: 0.12,
                                    ),
                              borderRadius: BorderRadius.circular(
                                HyperTokens.pillRadius,
                              ),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.16)
                                    : theme.colorScheme.primary.withValues(
                                        alpha: 0.18,
                                      ),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < tabs.length; i++)
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  selected: currentIndex == i,
                                  label: tabs[i].label,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      HyperTokens.pillRadius,
                                    ),
                                    onTap: () => onSelectTab(i),
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Badge(
                                              isLabelVisible:
                                                  i == MainTabs.receipts &&
                                                  untaggedCount > 0,
                                              label: Text(
                                                untaggedCount > 99
                                                    ? '99+'
                                                    : '$untaggedCount',
                                              ),
                                              child: Icon(
                                                currentIndex == i
                                                    ? tabs[i].selectedIcon
                                                    : tabs[i].icon,
                                                size: 21,
                                                color: currentIndex == i
                                                    ? (isDark
                                                          ? Colors.white
                                                          : theme
                                                                .colorScheme
                                                                .primary)
                                                    : theme
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                tabs[i].label,
                                                maxLines: 1,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: currentIndex == i
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: currentIndex == i
                                                      ? (isDark
                                                            ? Colors.white
                                                            : theme
                                                                  .colorScheme
                                                                  .primary)
                                                      : theme
                                                            .colorScheme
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

          // Circular High-Contrast HyperOS 4 Action Orb
          Tooltip(
            message: _actionTooltip,
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark ? Colors.white : theme.colorScheme.primary,
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? Colors.black : theme.colorScheme.primary)
                        .withValues(alpha: isDark ? 0.45 : 0.34),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onActionTap,
                  onLongPress: onActionLongPress,
                  customBorder: const CircleBorder(),
                  child: Center(
                    child: Icon(
                      _actionIcon,
                      size: 26,
                      color: isDark ? const Color(0xFF0A0D12) : Colors.white,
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
    final theme = Theme.of(context);
    return HyperGlassCard(
      borderRadius: 20,
      tintColor: color,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.18),
            ),
            child: Icon(icon, size: 22, color: color),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
