import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/dashboard/views/dashboard_view.dart';
import '../../features/finance/views/finance_view.dart';
import '../../features/people/views/people_view.dart';
import '../../features/receipts/controllers/untagged_items_controller.dart';
import '../../features/receipts/views/receipts_view.dart';
import '../services/ota_update_service.dart';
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

final navigationTabProvider =
    NotifierProvider<NavigationTabController, int>(NavigationTabController.new);

class MainView extends ConsumerStatefulWidget {
  const MainView({super.key});

  @override
  ConsumerState<MainView> createState() => _MainViewState();
}

class _MainViewState extends ConsumerState<MainView> {
  static bool _hasCheckedUpdatesThisSession = false;

  static const List<Widget> _views = [
    DashboardView(),
    FinanceView(),
    ReceiptsView(),
    PeopleView(),
  ];

  @override
  void initState() {
    super.initState();
    _checkForUpdatesSilently();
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

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(navigationTabProvider);
    final untaggedCount = ref.watch(
      untaggedItemsControllerProvider
          .select((async) => async.asData?.value.totalCount ?? 0),
    );

    return PopScope(
      canPop: currentIndex == MainTabs.home,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ref.read(navigationTabProvider.notifier).selectTab(MainTabs.home);
      },
      child: Scaffold(
        body: IndexedStack(
          index: currentIndex,
          children: _views,
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: currentIndex,
          onDestinationSelected: (index) =>
              ref.read(navigationTabProvider.notifier).selectTab(index),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard),
              label: 'Home',
            ),
            const NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet),
              label: 'Finance',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: untaggedCount > 0,
                label: Text(untaggedCount > 99 ? '99+' : '$untaggedCount'),
                child: const Icon(Icons.receipt_long_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: untaggedCount > 0,
                label: Text(untaggedCount > 99 ? '99+' : '$untaggedCount'),
                child: const Icon(Icons.receipt_long),
              ),
              label: 'Receipts',
            ),
            const NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: 'People',
            ),
          ],
        ),
      ),
    );
  }
}
