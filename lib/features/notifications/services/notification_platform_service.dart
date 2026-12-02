// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform bridge to Android's `TransactionNotificationListener`,
/// `BackgroundKeepAliveService`, battery optimization settings, and the
/// real status-bar test notification trigger.
class NotificationPlatformService {
  static const MethodChannel channel = MethodChannel(
    'com.angyorg.butterfly/notifications',
  );

  static void Function(String jsonLine)? _onCaptured;

  static void setOnNotificationCaptured(
    void Function(String jsonLine) callback,
  ) {
    _onCaptured = callback;
    channel.setMethodCallHandler(_handleNativeCall);
  }

  static void clearOnNotificationCaptured() {
    _onCaptured = null;
    channel.setMethodCallHandler(null);
  }

  static Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onNotificationCaptured') {
      final line = call.arguments;
      if (line is String && line.trim().isNotEmpty) {
        _onCaptured?.call(line);
      }
    }
  }

  @visibleForTesting
  static bool? debugOverrideIsAndroid;

  static bool get _isAndroid => debugOverrideIsAndroid ?? Platform.isAndroid;

  static Future<bool> isNotificationAccessGranted() async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('isNotificationAccessGranted') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> openNotificationAccessSettings() async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod('openNotificationAccessSettings');
    } catch (_) {}
  }

  static Future<bool> isIgnoringBatteryOptimizations() async {
    if (!_isAndroid) return true;
    try {
      return await channel.invokeMethod<bool>(
            'isIgnoringBatteryOptimizations',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> requestIgnoreBatteryOptimizations() async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  static Future<void> openAutostartSettings() async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod('openAutostartSettings');
    } catch (_) {}
  }

  static Future<bool> hasPostNotificationPermission() async {
    if (!_isAndroid) return true;
    try {
      return await channel.invokeMethod<bool>(
            'hasPostNotificationPermission',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> requestPostNotificationPermission() async {
    if (!_isAndroid) return true;
    try {
      return await channel.invokeMethod<bool>(
            'requestPostNotificationPermission',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isKeepAliveEnabled() async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('isKeepAliveEnabled') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isKeepAliveRunning() async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('isKeepAliveRunning') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> setKeepAliveEnabled(bool enabled) async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('setKeepAliveEnabled', {
            'enabled': enabled,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<Set<String>> getEnabledPackages() async {
    if (!_isAndroid) return const {};
    try {
      final list = await channel.invokeListMethod<String>('getEnabledPackages');
      return list?.toSet() ?? const {};
    } on MissingPluginException {
      return const {};
    } on PlatformException {
      return const {};
    }
  }

  static Future<void> setEnabledPackages(Set<String> packages) async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod('setEnabledPackages', {
        'packages': packages.toList(),
      });
    } catch (_) {}
  }

  static Future<List<String>> drainInbox() async {
    if (!_isAndroid) return const [];
    try {
      final list = await channel.invokeListMethod<String>('drainInbox');
      return list ?? const [];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// Actively reads relevant financial notifications currently present in the
  /// Android status bar via `TransactionNotificationListener.activeNotifications`.
  static Future<List<String>> scanActiveNotifications() async {
    if (!_isAndroid) return const [];
    try {
      final list = await channel.invokeListMethod<String>(
        'scanActiveNotifications',
      );
      return list ?? const [];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  static Future<void> clearInbox() async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod('clearInbox');
    } catch (_) {}
  }

  /// Posts a **real** notification into the Android status bar so the user can
  /// verify end-to-end capture by `TransactionNotificationListener`.
  static Future<bool> postTestNotification({
    required String title,
    required String text,
    String? bigText,
    required String simulatedPackage,
  }) async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('postTestNotification', {
            'title': title,
            'text': text,
            'bigText': bigText,
            'simulatedPackage': simulatedPackage,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
