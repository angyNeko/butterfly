import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/dashboard/views/dashboard_view.dart';
import '../../features/people/views/people_view.dart';
import '../../features/receipts/controllers/untagged_items_controller.dart';
import '../../features/receipts/views/receipts_view.dart';
import '../../features/receipts/views/untagged_items_view.dart';
import '../services/ota_update_service.dart';
import 'update_dialog_view.dart';

/// Controls the active bottom-navigation tab so views (e.g. Dashboard "View All"
/// or Untagged badge) can switch tabs smoothly instead of stacking duplicate screens.
class NavigationTabController extends Notifier<int> {
  @override
  int build() => 0;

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
    ReceiptsView(),
    PeopleView(),
    UntaggedItemsView(),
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
      untaggedItemsControllerProvider.select((async) => async.asData?.value.totalCount ?? 0),
    );

    return PopScope(
      canPop: currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ref.read(navigationTabProvider.notifier).selectTab(0);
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
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Receipts',
            ),
            const NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: 'People',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: untaggedCount > 0,
                label: Text(untaggedCount > 99 ? '99+' : '$untaggedCount'),
                child: const Icon(Icons.label_off_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: untaggedCount > 0,
                label: Text(untaggedCount > 99 ? '99+' : '$untaggedCount'),
                child: const Icon(Icons.label_off),
              ),
              label: 'Untagged',
            ),
          ],
        ),
      ),
    );
  }
}
