import 'dart:io';

import 'package:flutter/material.dart';
import '../../features/dashboard/ui/dashboard_screen.dart';
import '../../features/manage/ui/manage_screen.dart';
import '../services/ota_update_service.dart';
import 'update_dialog.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  static bool _hasCheckedUpdatesThisSession = false;
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    DashboardScreen(),
    ManageScreen(),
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
      // Only auto-prompt on release builds so dev builds aren't nagged.
      if (!mounted || result.isDevBuild || !result.updateAvailable) return;
      await showUpdateDialog(context, result);
    } catch (_) {
      // Silent startup check: ignore offline/API failures.
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // If we are on the Dashboard (index 0), allow it to close the app.
      canPop: _currentIndex == 0,

      // Updated to the new Flutter standard to avoid deprecation warnings
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }

        // The user pressed back while on the Manage tab.
        // Switch them back to the Dashboard!
        setState(() {
          _currentIndex = 0;
        });
      },
      child: Scaffold(
        body: _screens[_currentIndex],
        bottomNavigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) {
            setState(() {
              _currentIndex = index;
            });
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder),
              label: 'Manage',
            ),
          ],
        ),
      ),
    );
  }
}