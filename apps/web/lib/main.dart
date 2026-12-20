// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:butterfly_ui_wide/wide_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'native/web_backup_service.dart';
import 'native/web_media_share_service.dart';
import 'repos/mock_repos.dart';
import 'sync/web_lan_sync_controller.dart';

void main() {
  final backend = MockButterflyBackend();
  final lanSync = WebLanSyncController(backend: backend);

  runApp(
    ProviderScope(
      overrides: [
        ...backend.toOverrides(),
        syncDriverProvider.overrideWithValue(lanSync),
        lanSyncBridgeProvider.overrideWithValue(lanSync),
        backupBridgeProvider.overrideWithValue(const WebBackupService()),
        mediaShareBridgeProvider.overrideWithValue(
          const WebMediaShareService(),
        ),
      ],
      child: const ButterflyWebApp(),
    ),
  );
}

class ButterflyWebApp extends ConsumerWidget {
  const ButterflyWebApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final darkTheme = ref.watch(darkThemeProvider);
    final displayName =
        ref.watch(appPreferencesProvider).asData?.value.appDisplayName ??
            'Red Cracker';

    return MaterialApp(
      title: '$displayName (Web)',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      home: const WideShell(),
    );
  }
}
