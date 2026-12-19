// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_ui_compact/compact_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHyperIslandBridge implements HyperIslandBridgeContract {
  HyperIslandStatus status;
  int testPreviewCalls = 0;
  int openSettingsCalls = 0;
  final List<String> taskEvents = [];

  _FakeHyperIslandBridge(this.status);

  @override
  bool get isSupported => true;

  @override
  Future<HyperIslandStatus> getStatus() async => status;

  @override
  Future<HyperIslandStatus> updateConfig({
    bool? enabled,
    bool? capturedPaymentEnabled,
    bool? progressTasksEnabled,
    HyperIslandDailySpendMode? dailySpendMode,
  }) async {
    status = HyperIslandStatus(
      enabled: enabled ?? status.enabled,
      capturedPaymentEnabled:
          capturedPaymentEnabled ?? status.capturedPaymentEnabled,
      progressTasksEnabled: progressTasksEnabled ?? status.progressTasksEnabled,
      dailySpendMode: dailySpendMode ?? status.dailySpendMode,
      hasPostNotificationPermission: status.hasPostNotificationPermission,
      canPostPromotedNotifications: status.canPostPromotedNotifications,
      isHyperOsIslandDevice: status.isHyperOsIslandDevice,
      hyperOsVersion: status.hyperOsVersion,
      focusProtocol: status.focusProtocol,
      xiaomiFocusAllowed: status.xiaomiFocusAllowed,
      androidSdkInt: status.androidSdkInt,
    );
    return status;
  }

  @override
  Future<void> openSystemSettings() async {
    openSettingsCalls++;
  }

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<bool> showCapturedPayment({
    required String title,
    required String subtitle,
    required String chipText,
    int pendingCount = 1,
    bool isInflow = false,
    bool onlyAlertOnce = true,
  }) async =>
      true;

  @override
  Future<void> dismissCapturedPayment() async {}

  @override
  Future<bool> showTaskProgress({
    required String taskKey,
    required String title,
    required String subtitle,
    int? progressPercent,
    bool isCompleted = false,
    bool isError = false,
    String openAction = 'open_home',
  }) async {
    taskEvents.add('$taskKey:$title:${progressPercent ?? -1}:$isCompleted');
    return true;
  }

  @override
  Future<void> dismissTaskProgress() async {}

  @override
  Future<HyperIslandTestResult> showTestPreview() async {
    testPreviewCalls++;
    return const HyperIslandTestResult(
      posted: true,
      canPostPromotedNotifications: true,
    );
  }

  @override
  Future<void> cancelAll() async {}
}

void main() {
  test('HyperIslandDailySpendMode parses wire values with flash default', () {
    expect(
      HyperIslandDailySpendMode.fromWire('off'),
      HyperIslandDailySpendMode.off,
    );
    expect(
      HyperIslandDailySpendMode.fromWire('flash'),
      HyperIslandDailySpendMode.flash,
    );
    expect(
      HyperIslandDailySpendMode.fromWire('persistent'),
      HyperIslandDailySpendMode.persistent,
    );
    expect(
      HyperIslandDailySpendMode.fromWire('unknown'),
      HyperIslandDailySpendMode.flash,
    );
  });

  testWidgets(
    'CompactHyperIslandSettingsScreen toggles modes and sends test island',
    (tester) async {
      final fake = _FakeHyperIslandBridge(
        const HyperIslandStatus(
          enabled: true,
          capturedPaymentEnabled: true,
          progressTasksEnabled: true,
          dailySpendMode: HyperIslandDailySpendMode.flash,
          hasPostNotificationPermission: true,
          canPostPromotedNotifications: true,
          isHyperOsIslandDevice: true,
          hyperOsVersion: 'OS4.0',
          focusProtocol: 3,
          androidSdkInt: 37,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            platformCapabilitiesProvider.overrideWithValue(
              PlatformCapabilities.mobileAuto,
            ),
            hyperIslandBridgeProvider.overrideWithValue(fake),
          ],
          child: const MaterialApp(
            home: CompactHyperIslandSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HyperIsland Ready'), findsOneWidget);
      expect(find.textContaining('Xiaomi HyperOS OS4.0'), findsOneWidget);
      expect(find.text('Captured Payment Island'), findsOneWidget);
      expect(find.text('Active Task Progress'), findsOneWidget);

      // Tap Test Island button.
      await tester.tap(find.text('Send Test Island'));
      await tester.pumpAndSettle();
      expect(fake.testPreviewCalls, 1);

      // Scroll down to Daily Spend mode options and select Quiet Persistent Pill.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      final quietOption = find.text('Quiet Persistent Pill');
      await tester.ensureVisible(quietOption);
      await tester.pumpAndSettle();
      await tester.tap(quietOption);
      await tester.pumpAndSettle();
      expect(fake.status.dailySpendMode, HyperIslandDailySpendMode.persistent);
    },
  );
}
