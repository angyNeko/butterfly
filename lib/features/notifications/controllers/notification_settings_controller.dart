// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_provider.dart';
import '../models/captured_notification.dart';
import '../services/notification_platform_service.dart';

class NotificationSettingsState {
  final bool isAndroid;
  final bool notificationAccessGranted;
  final bool ignoringBatteryOptimizations;
  final bool postNotificationPermissionGranted;
  final bool keepAliveEnabled;
  final bool keepAliveRunning;
  final Set<String> enabledPackages;
  final bool autoConfirmTransfers;
  final bool realTimeAllMatched;
  final bool autoConfirmKnownMerchants;
  final bool geminiMerchantAssist;
  final bool loading;

  const NotificationSettingsState({
    required this.isAndroid,
    this.notificationAccessGranted = false,
    this.ignoringBatteryOptimizations = false,
    this.postNotificationPermissionGranted = false,
    this.keepAliveEnabled = false,
    this.keepAliveRunning = false,
    this.enabledPackages = const {},
    this.autoConfirmTransfers = true,
    this.realTimeAllMatched = false,
    this.autoConfirmKnownMerchants = false,
    this.geminiMerchantAssist = false,
    this.loading = true,
  });

  bool get isFullyReady =>
      notificationAccessGranted &&
      ignoringBatteryOptimizations &&
      keepAliveEnabled;

  NotificationSettingsState copyWith({
    bool? notificationAccessGranted,
    bool? ignoringBatteryOptimizations,
    bool? postNotificationPermissionGranted,
    bool? keepAliveEnabled,
    bool? keepAliveRunning,
    Set<String>? enabledPackages,
    bool? autoConfirmTransfers,
    bool? realTimeAllMatched,
    bool? autoConfirmKnownMerchants,
    bool? geminiMerchantAssist,
    bool? loading,
  }) {
    return NotificationSettingsState(
      isAndroid: isAndroid,
      notificationAccessGranted:
          notificationAccessGranted ?? this.notificationAccessGranted,
      ignoringBatteryOptimizations:
          ignoringBatteryOptimizations ?? this.ignoringBatteryOptimizations,
      postNotificationPermissionGranted:
          postNotificationPermissionGranted ??
          this.postNotificationPermissionGranted,
      keepAliveEnabled: keepAliveEnabled ?? this.keepAliveEnabled,
      keepAliveRunning: keepAliveRunning ?? this.keepAliveRunning,
      enabledPackages: enabledPackages ?? this.enabledPackages,
      autoConfirmTransfers: autoConfirmTransfers ?? this.autoConfirmTransfers,
      realTimeAllMatched: realTimeAllMatched ?? this.realTimeAllMatched,
      autoConfirmKnownMerchants:
          autoConfirmKnownMerchants ?? this.autoConfirmKnownMerchants,
      geminiMerchantAssist: geminiMerchantAssist ?? this.geminiMerchantAssist,
      loading: loading ?? this.loading,
    );
  }
}

class NotificationSettingsController
    extends Notifier<NotificationSettingsState> {
  static const keyAutoConfirmTransfers = 'notif_auto_confirm_transfers';
  static const keyRealTimeAllMatched = 'notif_realtime_all_matched';
  static const keyAutoConfirm = 'notif_auto_confirm_known';
  static const keyGeminiAssist = 'notif_gemini_merchant_assist';

  @override
  NotificationSettingsState build() {
    Future.microtask(refreshStatus);
    return NotificationSettingsState(
      isAndroid: Platform.isAndroid,
      enabledPackages: SupportedFinanceApp.defaultPackages,
      loading: true,
    );
  }

  Future<void> refreshStatus() async {
    final db = ref.read(dbProvider);
    final results = await Future.wait([
      NotificationPlatformService.isNotificationAccessGranted(),
      NotificationPlatformService.isIgnoringBatteryOptimizations(),
      NotificationPlatformService.hasPostNotificationPermission(),
      NotificationPlatformService.isKeepAliveEnabled(),
      NotificationPlatformService.isKeepAliveRunning(),
      NotificationPlatformService.getEnabledPackages(),
      db.getSetting(keyAutoConfirm),
      db.getSetting(keyGeminiAssist),
      db.getSetting(keyAutoConfirmTransfers),
      db.getSetting(keyRealTimeAllMatched),
    ]);

    if (!ref.mounted) return;

    final nativePackages = results[5] as Set<String>;
    final rawAutoTransfers = results[8] as String?;
    state = state.copyWith(
      notificationAccessGranted: results[0] as bool,
      ignoringBatteryOptimizations: results[1] as bool,
      postNotificationPermissionGranted: results[2] as bool,
      keepAliveEnabled: results[3] as bool,
      keepAliveRunning: results[4] as bool,
      enabledPackages: nativePackages.isEmpty
          ? SupportedFinanceApp.defaultPackages
          : nativePackages,
      autoConfirmKnownMerchants: (results[6] as String?) == 'true',
      geminiMerchantAssist: (results[7] as String?) == 'true',
      // Default to ON so Maya Wallet <-> Savings & CC payments move in real time.
      autoConfirmTransfers: rawAutoTransfers != 'false',
      realTimeAllMatched: (results[9] as String?) == 'true',
      loading: false,
    );
  }

  Future<void> openNotificationAccessSettings() async {
    await NotificationPlatformService.openNotificationAccessSettings();
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    await NotificationPlatformService.requestIgnoreBatteryOptimizations();
  }

  Future<void> openAutostartSettings() async {
    await NotificationPlatformService.openAutostartSettings();
  }

  Future<bool> setKeepAliveEnabled(bool enabled) async {
    if (enabled) {
      final hasPerm =
          await NotificationPlatformService.hasPostNotificationPermission();
      if (!hasPerm) {
        await NotificationPlatformService.requestPostNotificationPermission();
      }
    }
    final ok = await NotificationPlatformService.setKeepAliveEnabled(enabled);
    await refreshStatus();
    return ok;
  }

  Future<void> togglePackage(String packageName, bool enabled) async {
    final updated = Set<String>.from(state.enabledPackages);
    if (enabled) {
      updated.add(packageName);
    } else {
      updated.remove(packageName);
    }
    state = state.copyWith(enabledPackages: updated);
    await NotificationPlatformService.setEnabledPackages(updated);
  }

  Future<void> setAutoConfirmTransfers(bool value) async {
    state = state.copyWith(autoConfirmTransfers: value);
    await ref
        .read(dbProvider)
        .saveSetting(keyAutoConfirmTransfers, value ? 'true' : 'false');
  }

  Future<void> setRealTimeAllMatched(bool value) async {
    state = state.copyWith(realTimeAllMatched: value);
    await ref
        .read(dbProvider)
        .saveSetting(keyRealTimeAllMatched, value ? 'true' : 'false');
  }

  Future<void> setAutoConfirmKnownMerchants(bool value) async {
    state = state.copyWith(autoConfirmKnownMerchants: value);
    await ref
        .read(dbProvider)
        .saveSetting(keyAutoConfirm, value ? 'true' : 'false');
  }

  Future<void> setGeminiMerchantAssist(bool value) async {
    state = state.copyWith(geminiMerchantAssist: value);
    await ref
        .read(dbProvider)
        .saveSetting(keyGeminiAssist, value ? 'true' : 'false');
  }

  /// Posts a **real** notification into the Android status bar (debug builds
  /// only) so developers can verify end-to-end capture by
  /// `TransactionNotificationListener`.
  Future<bool> triggerRealNotification({
    required String title,
    required String text,
    String? bigText,
    required String simulatedPackage,
  }) async {
    if (!kDebugMode) return false;
    var hasPerm =
        await NotificationPlatformService.hasPostNotificationPermission();
    if (!hasPerm) {
      hasPerm =
          await NotificationPlatformService.requestPostNotificationPermission();
    }
    if (!hasPerm) {
      await refreshStatus();
      return false;
    }

    final posted = await NotificationPlatformService.postTestNotification(
      title: title,
      text: text,
      bigText: bigText,
      simulatedPackage: simulatedPackage,
    );
    await refreshStatus();
    return posted;
  }
}

final notificationSettingsControllerProvider =
    NotifierProvider<NotificationSettingsController, NotificationSettingsState>(
      NotificationSettingsController.new,
    );
