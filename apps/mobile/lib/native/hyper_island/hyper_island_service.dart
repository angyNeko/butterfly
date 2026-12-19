// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:flutter/services.dart';

/// Android MethodChannel bridge to `HyperIslandManager.kt`.
class MobileHyperIslandService implements HyperIslandBridgeContract {
  static const MethodChannel _channel = MethodChannel(
    'com.angyorg.butterfly/hyper_island',
  );

  const MobileHyperIslandService();

  @override
  bool get isSupported => Platform.isAndroid;

  static HyperIslandStatus _parseStatus(Map<String, dynamic>? map) {
    if (map == null) return const HyperIslandStatus();
    return HyperIslandStatus(
      enabled: map['enabled'] == true,
      capturedPaymentEnabled: map['capturedPaymentEnabled'] != false,
      progressTasksEnabled: map['progressTasksEnabled'] != false,
      dailySpendMode: HyperIslandDailySpendMode.fromWire(
        map['dailySpendMode']?.toString(),
      ),
      hasPostNotificationPermission:
          map['hasPostNotificationPermission'] == true,
      canPostPromotedNotifications:
          map['canPostPromotedNotifications'] == true,
      isHyperOsIslandDevice: map['isHyperOsIslandDevice'] == true,
      hyperOsVersion: map['hyperOsVersion']?.toString() ?? '',
      focusProtocol: (map['focusProtocol'] as num?)?.toInt() ?? 0,
      xiaomiFocusAllowed: map['xiaomiFocusAllowed'] as bool?,
      androidSdkInt: (map['androidSdkInt'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<HyperIslandStatus> getStatus() async {
    if (!isSupported) return const HyperIslandStatus();
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getStatus');
      return _parseStatus(raw);
    } catch (_) {
      return const HyperIslandStatus();
    }
  }

  @override
  Future<HyperIslandStatus> updateConfig({
    bool? enabled,
    bool? capturedPaymentEnabled,
    bool? progressTasksEnabled,
    HyperIslandDailySpendMode? dailySpendMode,
  }) async {
    if (!isSupported) return const HyperIslandStatus();
    try {
      final args = <String, dynamic>{};
      if (enabled != null) args['enabled'] = enabled;
      if (capturedPaymentEnabled != null) {
        args['capturedPaymentEnabled'] = capturedPaymentEnabled;
      }
      if (progressTasksEnabled != null) {
        args['progressTasksEnabled'] = progressTasksEnabled;
      }
      if (dailySpendMode != null) {
        args['dailySpendMode'] = dailySpendMode.wireValue;
      }
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'setConfig',
        args,
      );
      return _parseStatus(raw);
    } catch (_) {
      return getStatus();
    }
  }

  @override
  Future<void> openSystemSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('openSettings');
    } catch (_) {}
  }

  @override
  Future<bool> requestNotificationPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'requestPostNotificationPermission',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> showCapturedPayment({
    required String title,
    required String subtitle,
    required String chipText,
    int pendingCount = 1,
    bool isInflow = false,
    bool onlyAlertOnce = true,
  }) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('showCapturedPayment', {
            'title': title,
            'subtitle': subtitle,
            'chipText': chipText,
            'pendingCount': pendingCount,
            'isInflow': isInflow,
            'onlyAlertOnce': onlyAlertOnce,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> dismissCapturedPayment() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('dismissCapturedPayment');
    } catch (_) {}
  }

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
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('showTaskProgress', {
            'taskKey': taskKey,
            'title': title,
            'subtitle': subtitle,
            'progressPercent': progressPercent,
            'isCompleted': isCompleted,
            'isError': isError,
            'openAction': openAction,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> dismissTaskProgress() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('dismissTaskProgress');
    } catch (_) {}
  }

  @override
  Future<HyperIslandTestResult> showTestPreview() async {
    if (!isSupported) {
      return const HyperIslandTestResult(
        posted: false,
        reason: 'HyperIsland is only available on Android.',
      );
    }
    try {
      final raw =
          await _channel.invokeMapMethod<String, dynamic>('showTestPreview');
      if (raw == null) {
        return const HyperIslandTestResult(
          posted: false,
          reason: 'No response from Android HyperIsland service.',
        );
      }
      return HyperIslandTestResult(
        posted: raw['posted'] == true,
        canPostPromotedNotifications:
            raw['canPostPromotedNotifications'] == true,
        xiaomiFocusAllowed: raw['xiaomiFocusAllowed'] as bool?,
        reason: raw['reason']?.toString(),
      );
    } catch (e) {
      return HyperIslandTestResult(
        posted: false,
        reason: 'Failed to send test preview: $e',
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('cancelAll');
    } catch (_) {}
  }
}
