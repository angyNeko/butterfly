// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/services.dart';

/// Bridges Android's `ACTION_SEND` (`image/*`) share intents from `MainActivity`
/// into Flutter so users can share scanned receipts directly into Butterfly.
class ShareIntentService {
  static const MethodChannel channel = MethodChannel(
    'com.angyorg.butterfly/share',
  );

  static void Function(String path)? _onSharedImage;

  /// Registers a listener for warm-start shares (when the app is already open).
  static void setOnSharedImage(void Function(String path) callback) {
    _onSharedImage = callback;
    channel.setMethodCallHandler(_handleNativeCall);
  }

  /// Clears the warm-start share listener.
  static void clearOnSharedImage() {
    _onSharedImage = null;
    channel.setMethodCallHandler(null);
  }

  /// Fetches and clears any image shared while the app was cold-starting.
  static Future<String?> consumePendingSharedImage() async {
    try {
      final path = await channel.invokeMethod<String>(
        'consumePendingSharedImage',
      );
      if (path == null || path.trim().isEmpty) return null;
      return path;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onSharedImage') {
      final path = call.arguments;
      if (path is String && path.trim().isNotEmpty) {
        _onSharedImage?.call(path);
      }
    }
  }
}
