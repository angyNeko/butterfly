import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Core imports
import 'core/database/sembast_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/ui/main_screen.dart';
import 'core/ui/storage_permission_gate.dart';

// Global Riverpod Provider for our Sembast database
final dbProvider = Provider<SembastService>((ref) {
  throw UnimplementedError('SembastService has not been initialized');
});

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // The gate obtains access to the public Documents folder, opens the
  // Sembast database there, and only then builds the real app.
  runApp(
    StoragePermissionGate(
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
    final currentThemeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'Butterfly',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: currentThemeMode,
      home: const MainScreen(),
    );
  }
}
