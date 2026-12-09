// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/main.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:butterfly_ui_compact/compact_ui.dart';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeOcrBridge extends UnsupportedOcrBridge {
  final Map<String, String> _keys = {};

  @override
  Future<bool> hasApiKey() async =>
      (_keys[AiProviderIds.geminiStudio] ?? '').isNotEmpty;

  @override
  Future<void> saveApiKey(String apiKey) async {
    _keys[AiProviderIds.geminiStudio] = apiKey;
  }

  @override
  Future<void> clearApiKey() async {
    _keys.remove(AiProviderIds.geminiStudio);
  }

  @override
  Future<bool> hasProviderApiKey(String providerUuid) async =>
      (_keys[providerUuid] ?? '').isNotEmpty;

  @override
  Future<void> saveProviderApiKey(String providerUuid, String apiKey) async {
    _keys[providerUuid] = apiKey;
  }

  @override
  Future<void> clearProviderApiKey(String providerUuid) async {
    _keys.remove(providerUuid);
  }

  @override
  Future<AiEngineStatus> checkEngineStatus() async => AiEngineStatus(
        aiCore: AiCoreAvailability.available,
        hasCloudApiKey: (_keys[AiProviderIds.geminiStudio] ?? '').isNotEmpty,
        aiCoreDetail: 'On-device AI Core (Gemini Nano) is ready.',
      );
}

class _FakeOtaUpdateBridge extends UnsupportedOtaUpdateBridge {
  @override
  Future<OtaCheckSummary> checkForUpdate() async => const OtaCheckSummary(
        currentVersion: '2.1.0',
        latestVersion: '2.2.0',
        releaseNotes: '- Dedicated Settings pages\n- Cleaner UI',
        apkSizeBytes: 52 * 1024 * 1024,
        updateAvailable: true,
      );

  @override
  Future<bool> downloadAndInstall(
    OtaCheckSummary summary, {
    void Function(double progress)? onProgress,
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Downloading update…');
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    onStatus?.call('Creating pre-update backup…');
    onStatus?.call('Opening Android installer…');
    return true;
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
      'CompactSettingsScreen navigates to dedicated category pages and manages AI pipeline',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.inMemory();
    addTearDown(() => tester.runAsync(db.close));

    final fakeOcr = _FakeOcrBridge();
    final fakeOta = _FakeOtaUpdateBridge();

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(
          db: db,
          prefs: prefs,
          capabilities: PlatformCapabilities.mobileAuto,
        ),
        child: ProviderScope(
          overrides: [
            ocrBridgeProvider.overrideWithValue(fakeOcr),
            otaUpdateBridgeProvider.overrideWithValue(fakeOta),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const CompactSettingsScreen(),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    // Hub shows every category cleanly with zero AlertDialogs or inline text fields
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Ledger & Daily Limit'), findsOneWidget);
    expect(find.text('Captured Alerts'), findsOneWidget);
    expect(find.text('AI Engine & Scanner'), findsOneWidget);
    expect(find.text('3 active models in scanning order'), findsOneWidget);
    expect(find.text('Backups & Import'), findsOneWidget);
    expect(find.text('App Updates'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    // 1. Appearance dedicated page
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.byType(CompactAppearanceSettingsScreen), findsOneWidget);
    expect(find.text('System Default'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Dark mode'), findsOneWidget);

    // 2. Ledger & Daily Limit dedicated page
    await tester.tap(find.text('Ledger & Daily Limit'));
    await tester.pumpAndSettle();
    expect(find.byType(CompactLedgerSettingsScreen), findsOneWidget);
    await tester.tap(find.text('₱1000'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Daily Limit'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('₱1,000.00 / day'), findsOneWidget);

    // 3. AI Engine & Scanner dedicated page
    await tester.tap(find.text('AI Engine & Scanner'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactAiSettingsScreen), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('SCANNING ORDER'), findsOneWidget);
    expect(find.text('On-Device AI Core (Stable · Full)'), findsWidgets);
    expect(find.text('Gemini 3.5 Flash-Lite'), findsOneWidget);
    expect(find.text('Gemini 4 Hydrogen'), findsOneWidget);

    // Remove the 3rd scanning order item and verify it disappears from the pipeline
    final removeButtons = find.byTooltip('Remove from order');
    expect(removeButtons, findsNWidgets(3));
    await tester.tap(removeButtons.last);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove from order'), findsNWidgets(2));

    // Re-add Gemini 4 Hydrogen via the "Add Model" sheet
    await tester.tap(find.text('Add Model'));
    await tester.pumpAndSettle();
    expect(find.text('Add Model to Order'), findsOneWidget);
    await tester.tap(find.text('Gemini 4 Hydrogen'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove from order'), findsNWidgets(3));

    // Scroll down to Google AI Studio provider card and save/remove API key
    await tester.scrollUntilVisible(
      find.text('Save API Key'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Not set'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'AIzaTestKey123');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save API Key'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Saved on device'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Remove Saved Key'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove Saved Key'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Not set'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // 4. App Updates dedicated page
    await tester.tap(find.text('App Updates'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompactUpdatesSettingsScreen), findsOneWidget);
    expect(find.text('Update Available: v2.2.0'), findsOneWidget);
    expect(find.textContaining('Dedicated Settings pages'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('AppTheme.darkTheme selected FilterChip uses high-contrast dark label text',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Row(
            children: [
              FilterChip(
                label: const Text('Me', style: TextStyle(fontSize: 11.5)),
                selected: true,
                onSelected: (_) {},
              ),
              FilterChip(
                label: const Text('Alice', style: TextStyle(fontSize: 11.5)),
                selected: false,
                onSelected: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final selectedDefaultStyle = DefaultTextStyle.of(
      tester.element(find.text('Me')),
    ).style;
    final unselectedDefaultStyle = DefaultTextStyle.of(
      tester.element(find.text('Alice')),
    ).style;

    expect(selectedDefaultStyle.color, const Color(0xFF0B0E14));
    expect(
      unselectedDefaultStyle.color,
      isNot(const Color(0xFF0B0E14)),
    );
  });
}
