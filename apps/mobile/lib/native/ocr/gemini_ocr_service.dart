// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Bridges Android Share intents (`ShareReceiverActivity.kt`) into Flutter.
class MobileShareIntentBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.angyorg.butterfly/share',
  );

  static void Function(String path)? _onSharedImage;

  static void setOnSharedImage(void Function(String path) callback) {
    _onSharedImage = callback;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedImage') {
        final path = call.arguments;
        if (path is String && path.trim().isNotEmpty) {
          _onSharedImage?.call(path);
        }
      }
    });
  }

  static void clearOnSharedImage() {
    _onSharedImage = null;
    _channel.setMethodCallHandler(null);
  }

  static Future<String?> consumePendingSharedImage() async {
    if (!Platform.isAndroid) return null;
    try {
      final path = await _channel.invokeMethod<String>(
        'consumePendingSharedImage',
      );
      if (path == null || path.trim().isEmpty) return null;
      return path;
    } catch (_) {
      return null;
    }
  }
}

/// Hardware-backed Gemini OCR & receipt attachment storage service.
///
/// Reads/writes `gemini_api_key` strictly via `flutter_secure_storage` (never
/// included in SQLite or JSON backups) and stores scanned receipt images under
/// `getApplicationSupportDirectory()/attachments/<sha256>.<ext>`.
class MobileGeminiOcrService implements OcrBridge {
  static const String _apiKeyStorageKey = 'gemini_api_key';

  static const List<String> receiptModels = [
    'gemini-2.5-flash-lite',
    'gemini-2.5-flash',
    'gemini-2.0-flash',
  ];

  final FlutterSecureStorage _secureStorage;
  final ImagePicker _picker;

  MobileGeminiOcrService({
    FlutterSecureStorage? secureStorage,
    ImagePicker? picker,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _picker = picker ?? ImagePicker();

  @override
  Future<bool> hasApiKey() async {
    final key = await _secureStorage.read(key: _apiKeyStorageKey);
    return key != null && key.trim().isNotEmpty;
  }

  @override
  Future<void> saveApiKey(String apiKey) async {
    final clean = apiKey.trim();
    if (clean.isEmpty) {
      await clearApiKey();
      return;
    }
    await _secureStorage.write(key: _apiKeyStorageKey, value: clean);
  }

  @override
  Future<void> clearApiKey() async {
    await _secureStorage.delete(key: _apiKeyStorageKey);
  }

  @override
  Future<OcrReceiptResult?> scanReceipt({
    required bool fromCamera,
    void Function(String status)? onProgress,
  }) async {
    final picked = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 88,
      maxWidth: 2048,
    );
    if (picked == null) return null;
    return parseReceiptImagePath(picked.path, onProgress: onProgress);
  }

  @override
  Future<OcrReceiptResult?> parseReceiptImagePath(
    String imagePath, {
    void Function(String status)? onProgress,
  }) async {
    final apiKey = (await _secureStorage.read(key: _apiKeyStorageKey))?.trim();
    if (apiKey == null || apiKey.isEmpty) {
      throw StateError(
        'No Gemini API key saved yet. Add your key in Manage → Settings first.',
      );
    }

    final sourceFile = File(imagePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Receipt image not found', imagePath);
    }

    onProgress?.call('Saving receipt photo...');
    final bytes = await sourceFile.readAsBytes();
    final digest = sha256.convert(bytes).toString();
    final mimeType = _detectMimeType(bytes);
    final ext = switch (mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => 'jpg',
    };

    final supportDir = await getApplicationSupportDirectory();
    final attachDir = Directory(p.join(supportDir.path, 'attachments'));
    if (!await attachDir.exists()) {
      await attachDir.create(recursive: true);
    }
    final relativePath = 'attachments/$digest.$ext';
    final destFile = File(p.join(supportDir.path, relativePath));
    if (!await destFile.exists()) {
      await destFile.writeAsBytes(bytes, flush: true);
    }

    final prompt = TextPart('''
You read restaurant and store receipts for a bill-splitting app. Return the store name, date, currency ISO code, receipt number, category, total due, and chargeable items.

Rules:
1. Each chargeable line with its own price is an item.
2. Bundle/set meal components without their own price go inside the parent item's "components" array.
3. Never return 0-price items, subtotals, totals, change, payment method lines, or VAT breakdown lines.
4. For quantity > 1 (e.g. "2 Latte 240.00"), return one entry per unit with unit price (120.00 each, itemQty: 1).
5. Fees (service charge, delivery fee, tip) are separate items. Discounts are negative-price items.
6. Currency: 3-letter ISO code (PHP, USD, EUR, etc.). Date: YYYY-MM-DD.

Respond ONLY with JSON:
{
  "storeName": "Store Name",
  "receiptDate": "YYYY-MM-DD",
  "receiptNumber": "SI-0012345",
  "currency": "PHP",
  "category": "Food & Dining",
  "totalDue": 1425.60,
  "items": [
    {"itemName": "Set Meal A", "itemPrice": 299.00, "itemQty": 1, "components": ["Plain Rice", "Iced Tea"]}
  ]
}
''');

    final contents = [
      Content.multi([prompt, DataPart(mimeType, bytes)]),
    ];

    Object? lastError;
    for (var i = 0; i < receiptModels.length; i++) {
      final modelId = receiptModels[i];
      onProgress?.call('Reading receipt (${i + 1}/${receiptModels.length})...');
      try {
        final model = GenerativeModel(
          model: modelId,
          apiKey: apiKey,
          generationConfig: GenerationConfig(
            responseMimeType: 'application/json',
          ),
        );
        final response = await model.generateContent(contents);
        final text = response.text;
        if (text == null || text.trim().isEmpty) {
          throw Exception('Empty response from Gemini ($modelId).');
        }
        return parseJsonResponse(
          text,
          modelUsed: modelId,
          attachmentRelativePath: relativePath,
          attachmentSha256: digest,
          attachmentMimeType: mimeType,
        );
      } catch (e) {
        lastError = e;
        final lower = e.toString().toLowerCase();
        if (lower.contains('api_key_invalid') ||
            lower.contains('api key not valid') ||
            lower.contains('invalid api key')) {
          rethrow;
        }
        if (kDebugMode) {
          debugPrint('Gemini OCR attempt ${i + 1} ($modelId) failed: $e');
        }
        if (i < receiptModels.length - 1) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
        }
      }
    }

    throw Exception('Could not scan receipt: $lastError');
  }

  @visibleForTesting
  static OcrReceiptResult parseJsonResponse(
    String responseText, {
    String? modelUsed,
    String? attachmentRelativePath,
    String? attachmentSha256,
    String? attachmentMimeType,
  }) {
    final start = responseText.indexOf('{');
    final end = responseText.lastIndexOf('}');
    if (start == -1 || end == -1 || end <= start) {
      throw const FormatException('Could not parse JSON from Gemini response.');
    }
    final decoded =
        jsonDecode(responseText.substring(start, end + 1)) as Map<String, dynamic>;

    final rawCurrency = decoded['currency']?.toString().trim().toUpperCase();
    final currencyCode = switch (rawCurrency) {
      '₱' || 'P' || 'PHP' || null || '' => 'PHP',
      r'$' || 'USD' => 'USD',
      '€' || 'EUR' => 'EUR',
      _ => rawCurrency.length == 3 ? rawCurrency : 'PHP',
    };

    final parsedDate = _normalizeIsoDate(decoded['receiptDate']?.toString());
    final items = <OcrReceiptLine>[];
    if (decoded['items'] is List) {
      for (final rawItem in decoded['items'] as List) {
        if (rawItem is! Map) continue;
        final name = (rawItem['itemName']?.toString() ?? '').trim();
        final price = double.tryParse(rawItem['itemPrice']?.toString() ?? '') ?? 0;
        final qty = int.tryParse(rawItem['itemQty']?.toString() ?? '1') ?? 1;
        if (name.isEmpty || price == 0) continue;
        final components = (rawItem['components'] as List?)
                ?.map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList() ??
            const <String>[];
        items.add(
          OcrReceiptLine(
            name: name,
            unitPriceMinor: (price * 100).round(),
            qty: qty <= 0 ? 1.0 : qty.toDouble(),
            components: components,
          ),
        );
      }
    }

    return OcrReceiptResult(
      storeName: decoded['storeName']?.toString().trim(),
      dateIso: parsedDate,
      currencyCode: currencyCode,
      categoryHint: decoded['category']?.toString().trim(),
      receiptNumber: decoded['receiptNumber']?.toString().trim(),
      modelUsed: modelUsed,
      attachmentRelativePath: attachmentRelativePath,
      attachmentSha256: attachmentSha256,
      attachmentMimeType: attachmentMimeType,
      items: items,
    );
  }

  static String? _normalizeIsoDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final clean = raw.trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(clean)) return clean;
    final slash = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(clean);
    if (slash != null) {
      final m = int.tryParse(slash.group(1)!) ?? 1;
      final d = int.tryParse(slash.group(2)!) ?? 1;
      final y = int.tryParse(slash.group(3)!) ?? DateTime.now().year;
      return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
    }
    final dt = DateTime.tryParse(clean);
    if (dt == null) return null;
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  static String _detectMimeType(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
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
    return 'image/jpeg';
  }
}
