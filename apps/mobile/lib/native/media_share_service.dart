// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Mobile implementation of [MediaShareBridge] supporting:
/// - Picking & resizing receiving wallet QR images via `image_picker`
/// - Sharing rendered collection receipt PNGs via Android `FileProvider` +
///   `Intent.ACTION_SEND` chooser (`com.angyorg.butterfly/share`).
class MobileMediaShareService implements MediaShareBridge {
  static const MethodChannel _shareChannel = MethodChannel(
    'com.angyorg.butterfly/share',
  );

  final ImagePicker _picker;

  MobileMediaShareService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  @override
  Future<PickedQrImage?> pickQrImage({bool fromCamera = false}) async {
    final picked = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    if (picked == null) return null;

    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) return null;

    final mimeType = _detectImageMimeType(bytes, picked.path);
    final decodedPayload = await decodeQrFromImageBytes(bytes);

    return PickedQrImage(
      base64Data: base64Encode(bytes),
      mimeType: mimeType,
      byteLength: bytes.length,
      decodedPayload: decodedPayload,
    );
  }

  @override
  Future<String?> decodeQrFromImageBytes(Uint8List imageBytes) async {
    if (imageBytes.isEmpty) return null;
    try {
      final raw = await _shareChannel.invokeMethod<String>(
        'decodeQrFromImage',
        {'bytes': imageBytes},
      );
      if (raw == null || raw.trim().isEmpty) return null;
      return raw.trim();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uint8List?> compressQrImageBytes(
    Uint8List imageBytes, {
    int maxDimension = 440,
    int quality = 85,
  }) async {
    if (imageBytes.isEmpty) return null;
    try {
      final compressed = await _shareChannel.invokeMethod<Uint8List>(
        'compressQrImage',
        {
          'bytes': imageBytes,
          'maxDimension': maxDimension,
          'quality': quality,
        },
      );
      if (compressed == null ||
          compressed.isEmpty ||
          compressed.length >= imageBytes.length) {
        return null;
      }
      return compressed;
    } catch (_) {
      return null;
    }
  }

  /// Sniffs real magic bytes rather than trusting the filename extension
  /// (some e-wallets like GCash export JPEG bytes saved as `myQR.png`).
  static String _detectImageMimeType(Uint8List bytes, String filePath) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    final ext = p.extension(filePath).toLowerCase();
    return switch (ext) {
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => 'image/jpeg',
    };
  }

  @override
  Future<void> sharePngImage({
    required Uint8List pngBytes,
    required String fileName,
    String? text,
    String? subject,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final sharedDir = Directory(p.join(cacheDir.path, 'shared'));
    if (!await sharedDir.exists()) {
      await sharedDir.create(recursive: true);
    }

    // Prune older temporary shared receipts so cache stays tidy.
    try {
      final now = DateTime.now();
      await for (final entity in sharedDir.list()) {
        if (entity is File) {
          final stat = await entity.stat();
          if (now.difference(stat.modified) > const Duration(hours: 24)) {
            await entity.delete();
          }
        }
      }
    } catch (_) {}

    final safeName = fileName
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final finalName = safeName.toLowerCase().endsWith('.png')
        ? safeName
        : '$safeName.png';
    final file = File(p.join(sharedDir.path, finalName));
    await file.writeAsBytes(pngBytes, flush: true);

    await _shareChannel.invokeMethod<bool>('shareImage', {
      'path': file.path,
      'mimeType': 'image/png',
      'text': text,
      'subject': subject,
    });
  }
}
