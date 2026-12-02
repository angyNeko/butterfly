// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_storage.dart';
import 'core/database/database_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/views/main_view.dart';
import 'core/views/storage_permission_gate_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String appName = 'Red Cracker';
  try {
    final resolved = (await AppStorage.appName()).trim();
    if (resolved.isNotEmpty) appName = resolved;
  } catch (_) {
    // Fall back to default display name if platform info is unavailable.
  }

  // The gate obtains access to the public Documents folder, opens the
  // Sembast database there, and only then builds the real app.
  runApp(
    StoragePermissionGateView(
      appName: appName,
      builder: (db) => ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          appNameProvider.overrideWithValue(appName),
        ],
        child: const ButterflyApp(),
      ),
    ),
  );
}

class ButterflyApp extends ConsumerWidget {
  const ButterflyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentThemeMode = ref.watch(themeControllerProvider);
    final appName = ref.watch(appNameProvider);

    return MaterialApp(
      title: appName,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: currentThemeMode,
      debugShowCheckedModeBanner: false,
      home: const MainView(),
    );
  }
}
