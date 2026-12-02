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

/// Native status payload returned by Android `AiCoreBridge`.
class AiCoreNativeStatus {
  final AiCoreAvailability availability;
  final String? message;

  const AiCoreNativeStatus({
    required this.availability,
    this.message,
  });

  factory AiCoreNativeStatus.fromChannelMap(Map<Object?, Object?>? map) {
    final raw = map?['status']?.toString().trim().toLowerCase();
    final msg = map?['message']?.toString().trim();
    final availability = switch (raw) {
      'available' => AiCoreAvailability.available,
      'downloadable' => AiCoreAvailability.downloadable,
      'downloading' => AiCoreAvailability.downloading,
      'unavailable' => AiCoreAvailability.unavailable,
      _ => AiCoreAvailability.unsupported,
    };
    return AiCoreNativeStatus(
      availability: availability,
      message: (msg == null || msg.isEmpty) ? null : msg,
    );
  }
}

/// Platform interface for Android AI Core (ML Kit GenAI Prompt API).
abstract class AiCoreClient {
  Future<AiCoreNativeStatus> checkStatus();
  Future<AiCoreNativeStatus> downloadModel();
  Future<String?> generateFromImage({
    required String imagePath,
    required String prompt,
    String? systemInstruction,
  });
  Future<String?> generateText({
    required String prompt,
    String? systemInstruction,
  });
}

/// Default Android MethodChannel implementation talking to `AiCoreBridge.kt`.
class MethodChannelAiCoreClient implements AiCoreClient {
  static const MethodChannel _channel = MethodChannel(
    'com.angyorg.butterfly/aicore',
  );

  const MethodChannelAiCoreClient();

  @override
  Future<AiCoreNativeStatus> checkStatus() async {
    if (!Platform.isAndroid) {
      return const AiCoreNativeStatus(
        availability: AiCoreAvailability.unsupported,
        message: 'On-device AI Core is only available on Android.',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'checkStatus',
      );
      return AiCoreNativeStatus.fromChannelMap(raw);
    } on MissingPluginException {
      return const AiCoreNativeStatus(
        availability: AiCoreAvailability.unsupported,
        message: 'On-device AI Core bridge is unavailable.',
      );
    } catch (e) {
      return AiCoreNativeStatus(
        availability: AiCoreAvailability.unavailable,
        message: e.toString(),
      );
    }
  }

  @override
  Future<AiCoreNativeStatus> downloadModel() async {
    if (!Platform.isAndroid) {
      return const AiCoreNativeStatus(
        availability: AiCoreAvailability.unsupported,
        message: 'On-device AI Core is only available on Android.',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'downloadModel',
      );
      return AiCoreNativeStatus.fromChannelMap(raw);
    } on MissingPluginException {
      return const AiCoreNativeStatus(
        availability: AiCoreAvailability.unsupported,
        message: 'On-device AI Core bridge is unavailable.',
      );
    } catch (e) {
      return AiCoreNativeStatus(
        availability: AiCoreAvailability.unavailable,
        message: e.toString(),
      );
    }
  }

  @override
  Future<String?> generateFromImage({
    required String imagePath,
    required String prompt,
    String? systemInstruction,
  }) async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('generateFromImage', {
      'imagePath': imagePath,
      'prompt': prompt,
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': systemInstruction.trim(),
    });
  }

  @override
  Future<String?> generateText({
    required String prompt,
    String? systemInstruction,
  }) async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('generateText', {
      'prompt': prompt,
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': systemInstruction.trim(),
    });
  }
}

typedef CloudImageRunner = Future<String?> Function({
  required String modelId,
  required String apiKey,
  required String prompt,
  required String mimeType,
  required Uint8List imageBytes,
});

typedef CloudTextRunner = Future<String?> Function({
  required String modelId,
  required String apiKey,
  required String prompt,
  String? systemInstruction,
});

typedef ApiKeyReader = Future<String?> Function();
typedef SupportDirectoryProvider = Future<Directory> Function();

/// 3-tier hybrid AI service for Butterfly:
/// 1. **On-Device AI Core (Gemini Nano)** via Android ML Kit GenAI Prompt API
/// 2. **Gemini 3.5 Flash-Lite** (`gemini-3.5-flash-lite`) via Google AI SDK
/// 3. **Gemini 4 Hydrogen** (`gemini-4-hydrogen`) via Google AI SDK
///
/// Reads/writes `gemini_api_key` strictly via `flutter_secure_storage` (never
/// included in SQLite or JSON backups) and stores scanned receipt images under
/// `getApplicationSupportDirectory()/attachments/<sha256>.<ext>`.
class MobileGeminiOcrService implements OcrBridge {
  static const String _apiKeyStorageKey = 'gemini_api_key';

  /// Tier 1: On-device Gemini Nano via Android AI Core.
  static const String aiCoreModelId = 'aicore-gemini-nano';

  /// Tier 2 & Tier 3: Cloud Gemini fallback chain.
  /// Note: Google's official API model ID for the Lite tier is
  /// `gemini-3.5-flash-lite`, followed by `gemini-4-hydrogen`.
  static const List<String> cloudModels = [
    'gemini-3.5-flash-lite',
    'gemini-4-hydrogen',
  ];

  /// Complete ordered 3-tier waterfall IDs.
  static const List<String> waterfallModelIds = [
    aiCoreModelId,
    ...cloudModels,
  ];

  /// Concise (< 200 words) prompt optimized for on-device Gemini Nano.
  static const String _onDeviceReceiptPrompt = '''
Extract receipt data as JSON only.
Rules:
- Include only chargeable items with price != 0.
- Put free/included set meal sides inside the parent item's "components" array.
- Exclude subtotals, totals, VAT lines, change, and payment methods.
- If qty > 1 (e.g. "2 Latte 240.00"), expand to unit price (120.00, itemQty: 1).
- Include fees/service charges as separate items and discounts as negative itemPrice.
- currency: 3-letter ISO code (PHP, USD, EUR). receiptDate: YYYY-MM-DD.

Example:
{"storeName":"Cafe Luna","receiptDate":"2026-12-02","receiptNumber":"SI-102","currency":"PHP","category":"Food & Dining","totalDue":350.00,"items":[{"itemName":"Meal A","itemPrice":250.00,"itemQty":1,"components":["Rice","Iced Tea"]},{"itemName":"Service Charge","itemPrice":100.00,"itemQty":1,"components":[]}]}
''';

  /// Detailed receipt extraction prompt for Cloud Gemini models.
  static const String _cloudReceiptPrompt = '''
You read restaurant and store receipts for a bill-splitting app. Return the store name, date, currency ISO code, receipt number, category, total due, and chargeable items.

Rules:
1. Each chargeable line with its own price is an item.
2. Bundle/set meal components without their own price go inside the parent item's "components" array.
3. Never return 0-price items, subtotals, totals, change, payment method lines, or VAT breakdown lines (VATable Sales, VAT Amount, VAT-Exempt, Zero-Rated).
4. For quantity > 1 (e.g. "2 Latte 240.00"), return one entry per unit with unit price (120.00 each, itemQty: 1).
5. Fees (service charge, delivery fee, tip, packaging) are separate positive items. Discounts (senior, PWD, promo, voucher) are separate negative-price items.
6. Currency: 3-letter ISO code (PHP, USD, EUR, etc.). Date: YYYY-MM-DD.
7. Self-check: sum of (itemPrice * itemQty) should match totalDue.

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
''';

  final FlutterSecureStorage _secureStorage;
  final ImagePicker _picker;
  final AiCoreClient _aiCore;
  final ApiKeyReader? _apiKeyReaderOverride;
  final CloudImageRunner _cloudImageRunner;
  final CloudTextRunner _cloudTextRunner;
  final SupportDirectoryProvider _supportDirProvider;

  MobileGeminiOcrService({
    FlutterSecureStorage? secureStorage,
    ImagePicker? picker,
    AiCoreClient? aiCoreClient,
    ApiKeyReader? apiKeyReader,
    CloudImageRunner? cloudImageRunner,
    CloudTextRunner? cloudTextRunner,
    SupportDirectoryProvider? supportDirectoryProvider,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _picker = picker ?? ImagePicker(),
        _aiCore = aiCoreClient ?? const MethodChannelAiCoreClient(),
        _apiKeyReaderOverride = apiKeyReader,
        _cloudImageRunner = cloudImageRunner ?? _defaultCloudImageRunner,
        _cloudTextRunner = cloudTextRunner ?? _defaultCloudTextRunner,
        _supportDirProvider =
            supportDirectoryProvider ?? getApplicationSupportDirectory;

  static Future<String?> _defaultCloudImageRunner({
    required String modelId,
    required String apiKey,
    required String prompt,
    required String mimeType,
    required Uint8List imageBytes,
  }) async {
    final model = GenerativeModel(
      model: modelId,
      apiKey: apiKey,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
      ),
    );
    final response = await model.generateContent([
      Content.multi([TextPart(prompt), DataPart(mimeType, imageBytes)]),
    ]);
    return response.text;
  }

  static Future<String?> _defaultCloudTextRunner({
    required String modelId,
    required String apiKey,
    required String prompt,
    String? systemInstruction,
  }) async {
    final cleanSys = systemInstruction?.trim();
    final model = GenerativeModel(
      model: modelId,
      apiKey: apiKey,
      systemInstruction: (cleanSys != null && cleanSys.isNotEmpty)
          ? Content.system(cleanSys)
          : null,
    );
    final response = await model.generateContent([Content.text(prompt)]);
    return response.text;
  }

  Future<String?> _readApiKey() async {
    final raw = _apiKeyReaderOverride != null
        ? await _apiKeyReaderOverride()
        : await _secureStorage.read(key: _apiKeyStorageKey);
    final clean = raw?.trim();
    return (clean == null || clean.isEmpty) ? null : clean;
  }

  List<String> _buildActiveChainLabels({
    required AiCoreAvailability aiCore,
    required bool hasCloudKey,
  }) {
    final chain = <String>[];
    if (aiCore == AiCoreAvailability.available) {
      chain.add(formatAiModelDisplayName(aiCoreModelId)!);
    }
    if (hasCloudKey) {
      for (final modelId in cloudModels) {
        chain.add(formatAiModelDisplayName(modelId)!);
      }
    }
    return chain;
  }

  @override
  Future<bool> hasApiKey() async => (await _readApiKey()) != null;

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
  Future<AiEngineStatus> checkEngineStatus() async {
    final results = await Future.wait<Object?>([
      _aiCore.checkStatus(),
      hasApiKey(),
    ]);
    final native = results[0]! as AiCoreNativeStatus;
    final hasKey = results[1]! as bool;
    return AiEngineStatus(
      aiCore: native.availability,
      hasCloudApiKey: hasKey,
      aiCoreDetail: native.message,
      activeChainLabels: _buildActiveChainLabels(
        aiCore: native.availability,
        hasCloudKey: hasKey,
      ),
    );
  }

  @override
  Future<AiEngineStatus> prepareAiCore() async {
    final native = await _aiCore.downloadModel();
    final hasKey = await hasApiKey();
    return AiEngineStatus(
      aiCore: native.availability,
      hasCloudApiKey: hasKey,
      aiCoreDetail: native.message,
      activeChainLabels: _buildActiveChainLabels(
        aiCore: native.availability,
        hasCloudKey: hasKey,
      ),
    );
  }

  @override
  Future<String?> generateText(
    String prompt, {
    String? systemInstruction,
  }) async {
    final cleanPrompt = prompt.trim();
    if (cleanPrompt.isEmpty) return null;

    Object? lastError;

    // Tier 1: On-Device AI Core (Gemini Nano)
    final aiCoreStatus = await _aiCore.checkStatus();
    if (aiCoreStatus.availability == AiCoreAvailability.available) {
      try {
        final onDeviceText = await _aiCore.generateText(
          prompt: cleanPrompt,
          systemInstruction: systemInstruction,
        );
        if (onDeviceText != null && onDeviceText.trim().isNotEmpty) {
          return onDeviceText.trim();
        }
        lastError = Exception('Empty response from On-Device AI Core.');
      } catch (e) {
        lastError = e;
        if (kDebugMode) {
          debugPrint('AI Core text attempt failed, falling back to cloud: $e');
        }
      }
    }

    // Tier 2 & 3: Gemini 3.5 Flash-Lite -> Gemini 4 Hydrogen
    final apiKey = await _readApiKey();
    if (apiKey == null) {
      if (lastError != null) {
        throw Exception(
          'On-device AI Core failed ($lastError) and no Gemini API key is saved for cloud fallback.',
        );
      }
      throw StateError(
        'On-device AI Core is ${aiCoreStatus.availability.name} and no Gemini API key is saved. '
        'Enable AI Core or add a Gemini API key in Manage → Settings.',
      );
    }

    for (var i = 0; i < cloudModels.length; i++) {
      final modelId = cloudModels[i];
      try {
        final text = await _cloudTextRunner(
          modelId: modelId,
          apiKey: apiKey,
          prompt: cleanPrompt,
          systemInstruction: systemInstruction,
        );
        if (text != null && text.trim().isNotEmpty) {
          return text.trim();
        }
        throw Exception('Empty response from Gemini ($modelId).');
      } catch (e) {
        lastError = e;
        if (_isInvalidApiKeyError(e)) rethrow;
        if (kDebugMode) {
          debugPrint('Cloud text attempt ($modelId) failed: $e');
        }
      }
    }

    throw Exception('AI generation failed across all models: $lastError');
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
    final sourceFile = File(imagePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Receipt image not found', imagePath);
    }

    final aiCoreStatus = await _aiCore.checkStatus();
    final apiKey = await _readApiKey();
    if (aiCoreStatus.availability != AiCoreAvailability.available &&
        apiKey == null) {
      final hint = switch (aiCoreStatus.availability) {
        AiCoreAvailability.downloadable =>
          'On-device AI Core is ready to download in Manage → Settings → AI Engine, or add a Gemini API key.',
        AiCoreAvailability.downloading =>
          'On-device AI Core is still downloading. Wait a moment or add a Gemini API key in Manage → Settings.',
        _ =>
          'On-device AI Core is not available yet. Add a Gemini API key in Manage → Settings for cloud scanning.',
      };
      throw StateError(hint);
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

    final supportDir = await _supportDirProvider();
    final attachDir = Directory(p.join(supportDir.path, 'attachments'));
    if (!await attachDir.exists()) {
      await attachDir.create(recursive: true);
    }
    final relativePath = 'attachments/$digest.$ext';
    final destFile = File(p.join(supportDir.path, relativePath));
    if (!await destFile.exists()) {
      await destFile.writeAsBytes(bytes, flush: true);
    }

    Object? lastError;

    // -------------------------------------------------------------------------
    // Tier 1: On-Device AI Core (Gemini Nano via ML Kit GenAI Prompt API)
    // -------------------------------------------------------------------------
    if (aiCoreStatus.availability == AiCoreAvailability.available) {
      onProgress?.call('Reading with On-Device AI Core (1/3)...');
      try {
        final onDeviceText = await _aiCore.generateFromImage(
          imagePath: destFile.path,
          prompt: _onDeviceReceiptPrompt,
        );
        if (onDeviceText == null || onDeviceText.trim().isEmpty) {
          throw Exception('Empty response from On-Device AI Core.');
        }
        final parsed = parseJsonResponse(
          onDeviceText,
          modelUsed: aiCoreModelId,
          attachmentRelativePath: relativePath,
          attachmentSha256: digest,
          attachmentMimeType: mimeType,
        );
        if (parsed.items.isNotEmpty) {
          return parsed;
        }
        lastError = Exception('On-Device AI Core returned no receipt items.');
        if (kDebugMode) {
          debugPrint('AI Core returned 0 items, falling back to cloud Gemini.');
        }
      } catch (e) {
        lastError = e;
        if (kDebugMode) {
          debugPrint('AI Core receipt OCR failed, falling back to cloud: $e');
        }
      }
    }

    // -------------------------------------------------------------------------
    // Tier 2 & 3: Gemini 3.5 Flash-Lite -> Gemini 4 Hydrogen
    // -------------------------------------------------------------------------
    if (apiKey == null) {
      throw Exception(
        'On-device AI Core could not read this receipt ($lastError). '
        'Add a Gemini API key in Manage → Settings to enable Gemini 3.5 Flash-Lite & Gemini 4 Hydrogen fallback.',
      );
    }

    for (var i = 0; i < cloudModels.length; i++) {
      final modelId = cloudModels[i];
      final step = i + 2; // 2/3 = Flash-Lite, 3/3 = Hydrogen
      final label = formatAiModelDisplayName(modelId) ?? modelId;
      onProgress?.call('Reading with $label ($step/3)...');
      try {
        final text = await _cloudImageRunner(
          modelId: modelId,
          apiKey: apiKey,
          prompt: _cloudReceiptPrompt,
          mimeType: mimeType,
          imageBytes: bytes,
        );
        if (text == null || text.trim().isEmpty) {
          throw Exception('Empty response from $label ($modelId).');
        }
        final parsed = parseJsonResponse(
          text,
          modelUsed: modelId,
          attachmentRelativePath: relativePath,
          attachmentSha256: digest,
          attachmentMimeType: mimeType,
        );
        // If Flash-Lite returned 0 items and Hydrogen is still next, try Hydrogen.
        if (parsed.items.isEmpty && i < cloudModels.length - 1) {
          lastError = Exception('$label returned no receipt items.');
          if (kDebugMode) {
            debugPrint('$modelId returned 0 items, trying ${cloudModels[i + 1]}.');
          }
          continue;
        }
        return parsed;
      } catch (e) {
        lastError = e;
        if (_isInvalidApiKeyError(e)) rethrow;
        if (kDebugMode) {
          debugPrint('Cloud OCR attempt $step ($modelId) failed: $e');
        }
        if (i < cloudModels.length - 1) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
    }

    throw Exception('Could not scan receipt: $lastError');
  }

  static bool _isInvalidApiKeyError(Object e) {
    final lower = e.toString().toLowerCase();
    return lower.contains('api_key_invalid') ||
        lower.contains('api key not valid') ||
        lower.contains('invalid api key');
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
      throw const FormatException('Could not parse JSON from AI response.');
    }
    final decoded = jsonDecode(responseText.substring(start, end + 1))
        as Map<String, dynamic>;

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
        final price =
            double.tryParse(rawItem['itemPrice']?.toString() ?? '') ?? 0;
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
