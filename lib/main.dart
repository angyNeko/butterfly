import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/database/database_provider.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/views/main_view.dart';
import 'core/views/storage_permission_gate_view.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // The gate obtains access to the public Documents folder, opens the
  // Sembast database there, and only then builds the real app.
  runApp(
    StoragePermissionGateView(
      builder: (db) => ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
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

    return MaterialApp(
      title: 'Butterfly',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: currentThemeMode,
      home: const MainView(),
    );
  }
}
