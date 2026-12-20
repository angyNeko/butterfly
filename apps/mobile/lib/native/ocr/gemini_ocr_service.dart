// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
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
  final String? modelId;
  final String? releaseStage;
  final String? preference;
  final String? baseModelName;
  final int? tokenLimit;

  const AiCoreNativeStatus({
    required this.availability,
    this.message,
    this.modelId,
    this.releaseStage,
    this.preference,
    this.baseModelName,
    this.tokenLimit,
  });

  AiModelAvailability toModelAvailability() => switch (availability) {
        AiCoreAvailability.available => AiModelAvailability.available,
        AiCoreAvailability.downloadable => AiModelAvailability.downloadable,
        AiCoreAvailability.downloading => AiModelAvailability.downloading,
        _ => AiModelAvailability.unavailable,
      };

  factory AiCoreNativeStatus.fromChannelMap(Map<Object?, Object?>? map) {
    final raw = map?['status']?.toString().trim().toLowerCase();
    final msg = map?['message']?.toString().trim();
    final baseName = map?['baseModelName']?.toString().trim();
    final rawTokens = map?['tokenLimit'];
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
      modelId: map?['modelId']?.toString().trim(),
      releaseStage: map?['releaseStage']?.toString().trim(),
      preference: map?['preference']?.toString().trim(),
      baseModelName: (baseName == null || baseName.isEmpty) ? null : baseName,
      tokenLimit: rawTokens is num ? rawTokens.toInt() : null,
    );
  }
}

/// Platform interface for Android AI Core (ML Kit GenAI Prompt API).
abstract class AiCoreClient {
  Future<AiCoreNativeStatus> checkStatus({
    String? releaseStage,
    String? preference,
  });

  Future<List<AiCoreNativeStatus>> listProfiles();

  Future<AiCoreNativeStatus> downloadModel({
    String? releaseStage,
    String? preference,
  });

  Future<String?> generateFromImage({
    required String imagePath,
    required String prompt,
    String? systemInstruction,
    String? releaseStage,
    String? preference,
  });

  Future<String?> generateText({
    required String prompt,
    String? systemInstruction,
    String? releaseStage,
    String? preference,
  });
}

/// Default Android MethodChannel implementation talking to `AiCoreBridge.kt`.
class MethodChannelAiCoreClient implements AiCoreClient {
  static const MethodChannel _channel = MethodChannel(
    'com.angyorg.butterfly/aicore',
  );

  const MethodChannelAiCoreClient();

  @override
  Future<AiCoreNativeStatus> checkStatus({
    String? releaseStage,
    String? preference,
  }) async {
    if (!Platform.isAndroid) {
      return const AiCoreNativeStatus(
        availability: AiCoreAvailability.unsupported,
        message: 'On-device AI Core is only available on Android.',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'checkStatus',
        {
          'releaseStage': ?releaseStage,
          'preference': ?preference,
        },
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
  Future<List<AiCoreNativeStatus>> listProfiles() async {
    if (!Platform.isAndroid) {
      return const [
        AiCoreNativeStatus(
          availability: AiCoreAvailability.unsupported,
          modelId: 'aicore:stable:full',
          releaseStage: 'stable',
          preference: 'full',
          message: 'On-device AI Core is only available on Android.',
        ),
      ];
    }
    try {
      final raw = await _channel.invokeListMethod<Object?>('listProfiles');
      if (raw == null || raw.isEmpty) {
        return [await checkStatus()];
      }
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(AiCoreNativeStatus.fromChannelMap)
          .toList();
    } on MissingPluginException {
      return [await checkStatus()];
    } catch (e) {
      return [
        AiCoreNativeStatus(
          availability: AiCoreAvailability.unavailable,
          modelId: 'aicore:stable:full',
          releaseStage: 'stable',
          preference: 'full',
          message: e.toString(),
        ),
      ];
    }
  }

  @override
  Future<AiCoreNativeStatus> downloadModel({
    String? releaseStage,
    String? preference,
  }) async {
    if (!Platform.isAndroid) {
      return const AiCoreNativeStatus(
        availability: AiCoreAvailability.unsupported,
        message: 'On-device AI Core is only available on Android.',
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'downloadModel',
        {
          'releaseStage': ?releaseStage,
          'preference': ?preference,
        },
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
    String? releaseStage,
    String? preference,
  }) async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('generateFromImage', {
      'imagePath': imagePath,
      'prompt': prompt,
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': systemInstruction.trim(),
      'releaseStage': ?releaseStage,
      'preference': ?preference,
    });
  }

  @override
  Future<String?> generateText({
    required String prompt,
    String? systemInstruction,
    String? releaseStage,
    String? preference,
  }) async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('generateText', {
      'prompt': prompt,
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': systemInstruction.trim(),
      'releaseStage': ?releaseStage,
      'preference': ?preference,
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

typedef RemoteModelsFetcher = Future<List<AiModelRecord>> Function({
  required AiProviderRecord provider,
  required String apiKey,
});

typedef ApiKeyReader = Future<String?> Function();
typedef SupportDirectoryProvider = Future<Directory> Function();

/// Dynamic multi-provider AI service for Butterfly:
/// - **On-Device AI Core** (probes `STABLE`/`PREVIEW` × `FULL`/`FAST`)
/// - **Google AI Studio** (`GET /v1beta/models` discovery + Gemini multimodal)
/// - **OpenAI-Compatible** (`GET /models` + `/chat/completions` vision/text)
///
/// Executes models in the exact priority order configured by the user in
/// [AiConfigRepository], validates structured receipt JSON (rejecting malformed
/// outputs so they cleanly fall through), and self-heals retired/404 models.
///
/// Secrets live exclusively in `flutter_secure_storage` (never SQLite backups).
class MobileGeminiOcrService implements OcrBridge {
  static const String _legacyApiKeyStorageKey = 'gemini_api_key';
  static const String _providerKeyPrefix = 'ai_provider_key_';
  static const Duration _remoteSyncTtl = Duration(hours: 24);

  /// Tier 1 legacy ID kept for backwards compatibility.
  static const String aiCoreModelId = 'aicore-gemini-nano';

  /// Legacy cloud fallback defaults when no DB config repo is attached.
  static const List<String> cloudModels = [
    'gemini-3.5-flash-lite',
    'gemini-4-hydrogen',
  ];

  /// Complete legacy ordered 3-tier waterfall IDs.
  static const List<String> waterfallModelIds = [
    aiCoreModelId,
    ...cloudModels,
  ];

  /// Concise (< 200 words) prompt optimized for on-device Gemini Nano.
  static const String _onDeviceReceiptPrompt = '''
Extract receipt data as JSON only.
Rules:
- Put EVERY chargeable item as its own object inside the top-level "items" array.
- "components" must ONLY be plain text names of free sides (e.g. ["Rice"]), NEVER objects or prices.
- Exclude subtotals, totals, VAT lines, change, payment methods, and informational "Total Savings"/"You Saved" lines when Subtotal already equals TOTAL.
- When a receipt prints "(4) P516.00" or "2 Latte 240.00", the printed price is the LINE TOTAL for all units: divide by qty for itemPrice (e.g. 129.00, itemQty: 4 — or 4 separate entries of 129.00, itemQty: 1). NEVER put the line total into itemPrice with itemQty > 1.
- Include real fees/service charges as separate positive items and real discounts (that reduce Subtotal to TOTAL) as negative itemPrice.
- currency: 3-letter ISO code (PHP, USD, EUR). receiptDate: YYYY-MM-DD.
- Always include totalDue (final TOTAL printed on receipt). Verify: sum(itemPrice * itemQty) == totalDue.

Example:
{"storeName":"Cafe Luna","receiptDate":"2026-12-02","receiptNumber":"SI-102","currency":"PHP","category":"Food & Dining","totalDue":350.00,"items":[{"itemName":"Meal A","itemPrice":250.00,"itemQty":1,"components":["Rice","Iced Tea"]},{"itemName":"Service Charge","itemPrice":100.00,"itemQty":1,"components":[]}]}
''';

  /// Detailed receipt extraction prompt for Cloud models.
  static const String _cloudReceiptPrompt = '''
You read restaurant and store receipts for a bill-splitting app. Return the store name, date, currency ISO code, receipt number, category, total due, and chargeable items.

Rules:
1. Each chargeable line with its own price is a separate object in the top-level "items" array.
2. Bundle/set meal components without their own price go inside the parent item's "components" array as plain strings ONLY (never JSON objects).
3. Never return 0-price items, subtotals, totals, change, payment method lines, VAT breakdown lines (VATable Sales, VAT Amount, VAT (12% incl.), VAT-Exempt, Zero-Rated), or informational "Total Savings" / "You Saved" lines when Subtotal already equals TOTAL.
4. For quantity > 1 (e.g. "Spam + Egg (4) P516.00" or "2 Latte 240.00"), the printed number is the LINE TOTAL for all units. Divide by qty to get the unit price and return one entry per unit (e.g. four entries of itemPrice: 129.00, itemQty: 1). NEVER put the line total into itemPrice with itemQty > 1.
5. Fees (service charge, delivery fee, tip, packaging) are separate positive items. Only include discounts (senior, PWD, promo, voucher) as negative-price items if they actually reduce Subtotal to reach TOTAL.
6. Currency: 3-letter ISO code (PHP, USD, EUR, etc.). Date: YYYY-MM-DD.
7. Self-check: sum of (itemPrice * itemQty) MUST equal totalDue.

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

  static String _buildReceiptPrompt({required bool isOnDevice, DateTime? now}) {
    final ref = now ?? DateTime.now();
    final todayIso =
        '${ref.year.toString().padLeft(4, '0')}-${ref.month.toString().padLeft(2, '0')}-${ref.day.toString().padLeft(2, '0')}';
    final base = isOnDevice ? _onDeviceReceiptPrompt : _cloudReceiptPrompt;
    return '$base\nToday is $todayIso. Never return a future year after ${ref.year} (thermal receipts often blur 6/8 or 5/6 in the year). If the receipt prints an ambiguous numeric date (DD/MM/YYYY or MM/DD/YYYY), choose the valid date on or closest before today.\n';
  }

  final FlutterSecureStorage _secureStorage;
  final ImagePicker _picker;
  final AiCoreClient _aiCore;
  final AiConfigRepository? _aiConfigRepo;
  final ApiKeyReader? _apiKeyReaderOverride;
  final CloudImageRunner _cloudImageRunner;
  final CloudTextRunner _cloudTextRunner;
  final RemoteModelsFetcher _remoteModelsFetcher;
  final SupportDirectoryProvider _supportDirProvider;
  final HyperIslandBridgeContract? _hyperIslandBridge;

  bool _syncInFlight = false;

  MobileGeminiOcrService({
    FlutterSecureStorage? secureStorage,
    ImagePicker? picker,
    AiCoreClient? aiCoreClient,
    AiConfigRepository? aiConfigRepo,
    ApiKeyReader? apiKeyReader,
    CloudImageRunner? cloudImageRunner,
    CloudTextRunner? cloudTextRunner,
    RemoteModelsFetcher? remoteModelsFetcher,
    SupportDirectoryProvider? supportDirectoryProvider,
    HyperIslandBridgeContract? hyperIslandBridge,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _picker = picker ?? ImagePicker(),
        _aiCore = aiCoreClient ?? const MethodChannelAiCoreClient(),
        // ignore: prefer_initializing_formals
        _aiConfigRepo = aiConfigRepo,
        _apiKeyReaderOverride = apiKeyReader,
        _cloudImageRunner = cloudImageRunner ?? _defaultCloudImageRunner,
        _cloudTextRunner = cloudTextRunner ?? _defaultCloudTextRunner,
        _remoteModelsFetcher = remoteModelsFetcher ?? _defaultFetchRemoteModels,
        _supportDirProvider =
            supportDirectoryProvider ?? getApplicationSupportDirectory,
        // ignore: prefer_initializing_formals
        _hyperIslandBridge = hyperIslandBridge;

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

  static Future<String?> _runOpenAiCompatibleImage({
    required String baseUrl,
    required String modelId,
    required String apiKey,
    required String prompt,
    required String mimeType,
    required Uint8List imageBytes,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
      final uri = Uri.parse('$cleanBase/chat/completions');
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 45));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
      req.headers.contentType = ContentType.json;
      final b64 = base64Encode(imageBytes);
      req.write(
        jsonEncode({
          'model': modelId,
          'temperature': 0.2,
          'messages': [
            {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': prompt},
                {
                  'type': 'image_url',
                  'image_url': {'url': 'data:$mimeType;base64,$b64'},
                },
              ],
            },
          ],
        }),
      );
      final resp = await req.close().timeout(const Duration(seconds: 45));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('HTTP ${resp.statusCode}: $body', uri: uri);
      }
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final choices = decoded['choices'] as List?;
      if (choices == null || choices.isEmpty) return null;
      final msg = (choices.first as Map)['message'] as Map?;
      return msg?['content']?.toString();
    } finally {
      client.close(force: true);
    }
  }

  static Future<String?> _runOpenAiCompatibleText({
    required String baseUrl,
    required String modelId,
    required String apiKey,
    required String prompt,
    String? systemInstruction,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
      final uri = Uri.parse('$cleanBase/chat/completions');
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 45));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
      req.headers.contentType = ContentType.json;
      final messages = <Map<String, String>>[
        if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
          {'role': 'system', 'content': systemInstruction.trim()},
        {'role': 'user', 'content': prompt},
      ];
      req.write(
        jsonEncode({
          'model': modelId,
          'temperature': 0.2,
          'messages': messages,
        }),
      );
      final resp = await req.close().timeout(const Duration(seconds: 45));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('HTTP ${resp.statusCode}: $body', uri: uri);
      }
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final choices = decoded['choices'] as List?;
      if (choices == null || choices.isEmpty) return null;
      final msg = (choices.first as Map)['message'] as Map?;
      return msg?['content']?.toString();
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<AiModelRecord>> _defaultFetchRemoteModels({
    required AiProviderRecord provider,
    required String apiKey,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      if (provider.origin == AiProviderOrigin.geminiStudio) {
        final base = (provider.baseUrl ??
                'https://generativelanguage.googleapis.com/v1beta')
            .replaceAll(RegExp(r'/+$'), '');
        final uri = Uri.parse('$base/models?pageSize=1000');
        final req = await client.getUrl(uri).timeout(const Duration(seconds: 15));
        req.headers.set('x-goog-api-key', apiKey);
        final resp = await req.close().timeout(const Duration(seconds: 15));
        final body = await resp.transform(utf8.decoder).join();
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw HttpException('HTTP ${resp.statusCode}: $body', uri: uri);
        }
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        final rawList = decoded['models'] as List? ?? const [];
        final result = <AiModelRecord>[];
        for (final entry in rawList.whereType<Map>()) {
          final methods = (entry['supportedGenerationMethods'] as List?)
                  ?.map((e) => e.toString())
                  .toSet() ??
              const <String>{};
          if (!methods.contains('generateContent')) continue;

          final rawName = (entry['name']?.toString() ?? '').trim();
          final modelId = rawName.startsWith('models/')
              ? rawName.substring('models/'.length)
              : rawName;
          if (modelId.isEmpty) continue;
          final lower = modelId.toLowerCase();
          // Skip non-chat/utility endpoints that advertise generateContent poorly for OCR.
          if (lower.contains('embedding') ||
              lower.contains('aqa') ||
              lower.contains('tts') ||
              lower.contains('imagen') ||
              lower.contains('veo')) {
            continue;
          }

          final displayName =
              (entry['displayName']?.toString().trim().isNotEmpty ?? false)
                  ? entry['displayName'].toString().trim()
                  : modelId;
          final inputLimit = entry['inputTokenLimit'];
          final outputLimit = entry['outputTokenLimit'];
          final supportsVision = !lower.contains('text-only');

          result.add(
            AiModelRecord(
              uuid: newUuidV7(),
              providerUuid: provider.uuid,
              modelId: modelId,
              displayName: displayName,
              baseModelName: entry['baseModelId']?.toString().trim(),
              supportsVision: supportsVision,
              supportsText: true,
              inputTokenLimit: inputLimit is num ? inputLimit.toInt() : null,
              outputTokenLimit: outputLimit is num ? outputLimit.toInt() : null,
              availability: AiModelAvailability.available,
              availabilityMessage: 'Available via Google AI Studio.',
              enabled: true,
              isCustom: false,
              lastSeenAt: now,
            ),
          );
        }
        return result;
      }

      if (provider.origin == AiProviderOrigin.openaiCompatible) {
        final rawBase = (provider.baseUrl ?? '').trim();
        if (rawBase.isEmpty) {
          throw StateError('Provider "${provider.name}" has no Base URL configured.');
        }
        final base = rawBase.replaceAll(RegExp(r'/+$'), '');
        final uri = Uri.parse('$base/models');
        final req = await client.getUrl(uri).timeout(const Duration(seconds: 15));
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $apiKey');
        final resp = await req.close().timeout(const Duration(seconds: 15));
        final body = await resp.transform(utf8.decoder).join();
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw HttpException('HTTP ${resp.statusCode}: $body', uri: uri);
        }
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        final rawList = decoded['data'] as List? ?? const [];
        final result = <AiModelRecord>[];
        for (final entry in rawList.whereType<Map>()) {
          final modelId = (entry['id']?.toString() ?? '').trim();
          if (modelId.isEmpty) continue;
          final lower = modelId.toLowerCase();
          if (lower.contains('embedding') ||
              lower.contains('whisper') ||
              lower.contains('tts') ||
              lower.contains('moderation') ||
              lower.contains('dall-e')) {
            continue;
          }
          final displayName =
              (entry['name']?.toString().trim().isNotEmpty ?? false)
                  ? entry['name'].toString().trim()
                  : modelId;
          result.add(
            AiModelRecord(
              uuid: newUuidV7(),
              providerUuid: provider.uuid,
              modelId: modelId,
              displayName: displayName,
              supportsVision: true,
              supportsText: true,
              availability: AiModelAvailability.available,
              availabilityMessage: 'Available via ${provider.name}.',
              enabled: true,
              isCustom: false,
              lastSeenAt: now,
            ),
          );
        }
        return result;
      }

      return const [];
    } finally {
      client.close(force: true);
    }
  }

  String _storageKeyForProvider(String providerUuid) {
    if (providerUuid == AiProviderIds.geminiStudio) {
      return _legacyApiKeyStorageKey;
    }
    return '$_providerKeyPrefix$providerUuid';
  }

  Future<String?> _readProviderApiKey(String providerUuid) async {
    if (providerUuid == AiProviderIds.geminiStudio &&
        _apiKeyReaderOverride != null) {
      final raw = await _apiKeyReaderOverride();
      final clean = raw?.trim();
      return (clean == null || clean.isEmpty) ? null : clean;
    }
    final raw = await _secureStorage.read(
      key: _storageKeyForProvider(providerUuid),
    );
    final clean = raw?.trim();
    return (clean == null || clean.isEmpty) ? null : clean;
  }

  Future<String?> _readApiKey() =>
      _readProviderApiKey(AiProviderIds.geminiStudio);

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

  static String _formatAiCoreDisplayName(AiCoreNativeStatus profile) {
    final stageLabel =
        profile.releaseStage == 'preview' ? 'Preview' : 'Stable';
    final prefLabel = profile.preference == 'fast' ? 'Fast' : 'Full';
    final base = profile.baseModelName?.trim();
    if (base != null && base.isNotEmpty) {
      final prettyBase = _prettifyBaseModel(base);
      return '$prettyBase [$stageLabel · $prefLabel]';
    }
    return 'On-Device AI Core ($stageLabel · $prefLabel)';
  }

  static String _prettifyBaseModel(String raw) {
    final lower = raw.toLowerCase();
    if (lower == 'nano-v4' || lower.contains('nano-v4') || lower.contains('nano_v4')) {
      return 'Gemini Nano 4';
    }
    if (lower == 'nano-v3' || lower.contains('nano-v3') || lower.contains('nano_v3')) {
      return 'Gemini Nano 3';
    }
    if (lower == 'nano-v2' || lower.contains('nano-v2') || lower.contains('nano_v2')) {
      return 'Gemini Nano 2';
    }
    return 'Gemini Nano ($raw)';
  }

  static ({String releaseStage, String preference}) _parseAiCoreProfile(
    String modelId, {
    String? releaseStage,
    String? preference,
  }) {
    if (releaseStage != null && preference != null) {
      return (releaseStage: releaseStage, preference: preference);
    }
    final parts = modelId.split(':');
    if (parts.length >= 3 && parts[0] == 'aicore') {
      return (
        releaseStage: parts[1] == 'preview' ? 'preview' : 'stable',
        preference: parts[2] == 'fast' ? 'fast' : 'full',
      );
    }
    return (releaseStage: 'stable', preference: 'full');
  }

  @override
  Future<bool> hasApiKey() async => (await _readApiKey()) != null;

  @override
  Future<void> saveApiKey(String apiKey) =>
      saveProviderApiKey(AiProviderIds.geminiStudio, apiKey);

  @override
  Future<void> clearApiKey() =>
      clearProviderApiKey(AiProviderIds.geminiStudio);

  @override
  Future<bool> hasProviderApiKey(String providerUuid) async =>
      (await _readProviderApiKey(providerUuid)) != null;

  @override
  Future<void> saveProviderApiKey(String providerUuid, String apiKey) async {
    final clean = apiKey.trim();
    if (clean.isEmpty) {
      await clearProviderApiKey(providerUuid);
      return;
    }
    await _secureStorage.write(
      key: _storageKeyForProvider(providerUuid),
      value: clean,
    );
    if (_aiConfigRepo != null) {
      await syncCatalog(force: true, providerUuid: providerUuid);
    }
  }

  @override
  Future<void> clearProviderApiKey(String providerUuid) async {
    await _secureStorage.delete(key: _storageKeyForProvider(providerUuid));
    if (_aiConfigRepo != null) {
      await _aiConfigRepo.updateProviderSyncMeta(
        providerUuid,
        clearError: true,
      );
    }
  }

  @override
  Future<void> syncCatalog({bool force = false, String? providerUuid}) async {
    final repo = _aiConfigRepo;
    if (repo == null) return;
    if (_syncInFlight && !force) return;
    _syncInFlight = true;
    try {
      final providers = await repo.getProviders();
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final provider in providers) {
        if (providerUuid != null && provider.uuid != providerUuid) continue;
        if (!provider.enabled) continue;

        if (provider.origin == AiProviderOrigin.aicore) {
          await _syncAiCoreProvider(repo, provider, now);
          continue;
        }

        final isFresh = !force &&
            provider.lastSyncedAt != null &&
            (now - provider.lastSyncedAt!) < _remoteSyncTtl.inMilliseconds;
        if (isFresh) continue;

        final apiKey = await _readProviderApiKey(provider.uuid);
        if (apiKey == null) {
          await repo.updateProviderSyncMeta(
            provider.uuid,
            clearError: true,
          );
          continue;
        }

        try {
          final fetched = await _remoteModelsFetcher(
            provider: provider,
            apiKey: apiKey,
          );
          await repo.upsertModels(fetched);
          if (fetched.isNotEmpty) {
            await repo.markMissingProviderModelsDeprecated(
              provider.uuid,
              fetched.map((m) => m.modelId).toSet(),
            );
          }
          await repo.updateProviderSyncMeta(
            provider.uuid,
            lastSyncedAt: now,
            clearError: true,
          );
        } catch (e) {
          if (kDebugMode) {
            debugPrint('AI catalog sync failed for ${provider.name}: $e');
          }
          await repo.updateProviderSyncMeta(
            provider.uuid,
            lastError: e.toString(),
          );
        }
      }
    } finally {
      _syncInFlight = false;
    }
  }

  Future<void> _syncAiCoreProvider(
    AiConfigRepository repo,
    AiProviderRecord provider,
    int now,
  ) async {
    try {
      final profiles = await _aiCore.listProfiles();
      final models = <AiModelRecord>[];
      for (final p in profiles) {
        final stage = p.releaseStage ?? 'stable';
        final pref = p.preference ?? 'full';
        final modelId = p.modelId ?? 'aicore:$stage:$pref';
        models.add(
          AiModelRecord(
            uuid: newUuidV7(),
            providerUuid: provider.uuid,
            modelId: modelId,
            displayName: _formatAiCoreDisplayName(p),
            baseModelName: p.baseModelName,
            releaseStage: stage,
            preference: pref,
            supportsVision: true,
            supportsText: true,
            inputTokenLimit: p.tokenLimit,
            availability: p.toModelAvailability(),
            availabilityMessage: p.message,
            enabled: true,
            isCustom: false,
            lastSeenAt: now,
          ),
        );
      }
      await repo.upsertModels(models);
      await repo.updateProviderSyncMeta(
        provider.uuid,
        lastSyncedAt: now,
        clearError: true,
      );
    } catch (e) {
      await repo.updateProviderSyncMeta(
        provider.uuid,
        lastError: e.toString(),
      );
    }
  }

  @override
  Future<void> downloadAiCoreModel(String modelId) async {
    final parsed = _parseAiCoreProfile(modelId);
    final updated = await _aiCore.downloadModel(
      releaseStage: parsed.releaseStage,
      preference: parsed.preference,
    );
    if (_aiConfigRepo != null) {
      await syncCatalog(force: true, providerUuid: AiProviderIds.aicore);
    } else {
      // Keep status check warm in non-repo usage.
      if (kDebugMode) {
        debugPrint('AICore download result ($modelId): ${updated.availability}');
      }
    }
  }

  @override
  Future<AiEngineStatus> checkEngineStatus() async {
    final results = await Future.wait<Object?>([
      _aiCore.checkStatus(),
      hasApiKey(),
    ]);
    final native = results[0]! as AiCoreNativeStatus;
    var effectiveAiCore = native.availability;
    var effectiveAiCoreDetail = native.message;
    var hasKey = results[1]! as bool;
    List<String> chainLabels;
    if (_aiConfigRepo != null) {
      final steps = await _aiConfigRepo.getPipeline(
        taskType: AiTaskType.receiptOcr,
      );
      final activeSteps = [
        for (final s in steps)
          if (s.step.enabled && s.model.enabled && s.provider.enabled) s,
      ];
      chainLabels = [for (final s in activeSteps) s.model.displayName];

      for (final s in activeSteps) {
        if (s.provider.origin == AiProviderOrigin.aicore &&
            effectiveAiCore != AiCoreAvailability.available) {
          final profile = _parseAiCoreProfile(
            s.model.modelId,
            releaseStage: s.model.releaseStage,
            preference: s.model.preference,
          );
          final profileStatus = await _aiCore.checkStatus(
            releaseStage: profile.releaseStage,
            preference: profile.preference,
          );
          if (profileStatus.availability == AiCoreAvailability.available ||
              (profileStatus.availability == AiCoreAvailability.downloadable &&
                  effectiveAiCore != AiCoreAvailability.downloading)) {
            effectiveAiCore = profileStatus.availability;
            effectiveAiCoreDetail = profileStatus.message;
          }
        } else if (s.provider.origin.requiresApiKey && !hasKey) {
          if (await hasProviderApiKey(s.provider.uuid)) {
            hasKey = true;
          }
        }
      }
    } else {
      chainLabels = _buildActiveChainLabels(
        aiCore: effectiveAiCore,
        hasCloudKey: hasKey,
      );
    }
    return AiEngineStatus(
      aiCore: effectiveAiCore,
      hasCloudApiKey: hasKey,
      aiCoreDetail: effectiveAiCoreDetail,
      activeChainLabels: chainLabels,
    );
  }

  @override
  Future<AiEngineStatus> prepareAiCore() async {
    final native = await _aiCore.downloadModel();
    if (_aiConfigRepo != null) {
      await syncCatalog(force: true, providerUuid: AiProviderIds.aicore);
    }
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

    final repo = _aiConfigRepo;
    if (repo != null) {
      final configured =
          await repo.getPipeline(taskType: AiTaskType.receiptOcr);
      final activeSteps = configured
          .where((s) => s.step.enabled && s.model.enabled && s.provider.enabled)
          .toList();
      if (activeSteps.isNotEmpty) {
        return _executeConfiguredTextPipeline(
          repo: repo,
          steps: activeSteps,
          prompt: cleanPrompt,
          systemInstruction: systemInstruction,
        );
      }
    }

    return _executeLegacyTextWaterfall(
      cleanPrompt,
      systemInstruction: systemInstruction,
    );
  }

  Future<String?> _executeConfiguredTextPipeline({
    required AiConfigRepository repo,
    required List<AiPipelineStepWithModel> steps,
    required String prompt,
    String? systemInstruction,
  }) async {
    Object? lastError;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final item in steps) {
      try {
        final String? text;
        switch (item.provider.origin) {
          case AiProviderOrigin.aicore:
            final profile = _parseAiCoreProfile(
              item.model.modelId,
              releaseStage: item.model.releaseStage,
              preference: item.model.preference,
            );
            final status = await _aiCore.checkStatus(
              releaseStage: profile.releaseStage,
              preference: profile.preference,
            );
            if (status.availability != AiCoreAvailability.available) {
              throw StateError(
                '${item.model.displayName} is ${status.availability.name}.',
              );
            }
            text = await _aiCore.generateText(
              prompt: prompt,
              systemInstruction: systemInstruction,
              releaseStage: profile.releaseStage,
              preference: profile.preference,
            );
          case AiProviderOrigin.geminiStudio:
            final apiKey = await _readProviderApiKey(item.provider.uuid);
            if (apiKey == null) {
              throw StateError('No API key saved for ${item.provider.name}.');
            }
            text = await _cloudTextRunner(
              modelId: item.model.modelId,
              apiKey: apiKey,
              prompt: prompt,
              systemInstruction: systemInstruction,
            );
          case AiProviderOrigin.openaiCompatible:
            final apiKey = await _readProviderApiKey(item.provider.uuid);
            if (apiKey == null) {
              throw StateError('No API key saved for ${item.provider.name}.');
            }
            text = await _runOpenAiCompatibleText(
              baseUrl: item.provider.baseUrl ?? '',
              modelId: item.model.modelId,
              apiKey: apiKey,
              prompt: prompt,
              systemInstruction: systemInstruction,
            );
        }

        if (text != null && text.trim().isNotEmpty) {
          await repo.recordPipelineStepOutcome(
            item.step.uuid,
            lastUsedAt: now,
            clearError: true,
          );
          return text.trim();
        }
        throw Exception('Empty response from ${item.model.displayName}.');
      } catch (e) {
        lastError = e;
        await _handleModelFailure(repo, item, e);
        if (_isInvalidApiKeyError(e)) rethrow;
      }
    }
    throw Exception('AI generation failed across all active models: $lastError');
  }

  Future<String?> _executeLegacyTextWaterfall(
    String cleanPrompt, {
    String? systemInstruction,
  }) async {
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

    final island = _hyperIslandBridge;
    void emitProgress(String status) {
      onProgress?.call(status);
      if (island != null && island.isSupported) {
        unawaited(
          island.showTaskProgress(
            taskKey: 'ocr',
            title: 'Scanning Receipt',
            subtitle: status,
            progressPercent: null,
          ),
        );
      }
    }

    if (island != null && island.isSupported) {
      unawaited(
        island.showTaskProgress(
          taskKey: 'ocr',
          title: 'Scanning Receipt',
          subtitle: 'Analyzing receipt image…',
          progressPercent: null,
        ),
      );
    }

    try {
      final repo = _aiConfigRepo;
      final OcrReceiptResult parsed;
      if (repo != null) {
        final configured =
            await repo.getPipeline(taskType: AiTaskType.receiptOcr);
        final activeSteps = configured
            .where((s) => s.step.enabled && s.model.enabled && s.provider.enabled)
            .toList();
        if (activeSteps.isEmpty) {
          throw StateError(
            'No active AI models in your Scanning Order. Add or enable a model in Manage → Settings → AI Engine & Scanner.',
          );
        }
        parsed = await _executeConfiguredReceiptPipeline(
          repo: repo,
          steps: activeSteps,
          sourceFile: sourceFile,
          onProgress: emitProgress,
        );
      } else {
        parsed = await _executeLegacyReceiptWaterfall(
          sourceFile: sourceFile,
          onProgress: emitProgress,
        );
      }

      if (island != null && island.isSupported) {
        unawaited(
          island.showTaskProgress(
            taskKey: 'ocr',
            title: 'Receipt Ready',
            subtitle: parsed.storeName?.isNotEmpty == true
                ? '${parsed.storeName} · ${parsed.items.length} item(s)'
                : '${parsed.items.length} item(s) extracted',
            progressPercent: 100,
            isCompleted: true,
          ),
        );
      }
      return parsed;
    } catch (_) {
      if (island != null && island.isSupported) {
        unawaited(
          island.showTaskProgress(
            taskKey: 'ocr',
            title: 'Receipt Scan Failed',
            subtitle: 'Tap to retry or enter manually',
            isError: true,
          ),
        );
      }
      rethrow;
    }
  }

  @override
  Future<OcrPayslipResult?> scanPayslip({
    required bool fromCamera,
    void Function(String status)? onProgress,
  }) async {
    final picked = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 92,
      maxWidth: 2400,
    );
    if (picked == null) return null;
    return parsePayslipImagePath(picked.path, onProgress: onProgress);
  }

  @override
  Future<OcrPayslipResult?> parsePayslipImagePath(
    String imagePath, {
    void Function(String status)? onProgress,
  }) async {
    final sourceFile = File(imagePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Payslip image not found', imagePath);
    }

    final island = _hyperIslandBridge;
    void emitProgress(String status) {
      onProgress?.call(status);
      if (island != null && island.isSupported) {
        unawaited(
          island.showTaskProgress(
            taskKey: 'ocr',
            title: 'Scanning Payslip',
            subtitle: status,
            progressPercent: null,
          ),
        );
      }
    }

    if (island != null && island.isSupported) {
      unawaited(
        island.showTaskProgress(
          taskKey: 'ocr',
          title: 'Scanning Payslip',
          subtitle: 'Analyzing payslip image…',
          progressPercent: null,
        ),
      );
    }

    try {
      final repo = _aiConfigRepo;
      final OcrPayslipResult parsed;
      if (repo != null) {
        final configured =
            await repo.getPipeline(taskType: AiTaskType.receiptOcr);
        final activeSteps = configured
            .where((s) => s.step.enabled && s.model.enabled && s.provider.enabled)
            .toList();
        if (activeSteps.isEmpty) {
          throw StateError(
            'No active AI models in your Scanning Order. Add or enable a model in Manage → Settings → AI Engine & Scanner.',
          );
        }
        parsed = await _executeConfiguredPayslipPipeline(
          repo: repo,
          steps: activeSteps,
          sourceFile: sourceFile,
          onProgress: emitProgress,
        );
      } else {
        parsed = await _executeLegacyPayslipWaterfall(
          sourceFile: sourceFile,
          onProgress: emitProgress,
        );
      }

      if (island != null && island.isSupported) {
        final employer = parsed.employerName?.trim();
        final lineCount = parsed.lines.length;
        final readySubtitle = employer != null && employer.isNotEmpty
            ? (lineCount > 0 ? '$employer · $lineCount line(s)' : employer)
            : (lineCount > 0
                ? '$lineCount line(s) extracted'
                : 'Payslip fields extracted');
        unawaited(
          island.showTaskProgress(
            taskKey: 'ocr',
            title: 'Payslip Ready',
            subtitle: readySubtitle,
            progressPercent: 100,
            isCompleted: true,
          ),
        );
      }
      return parsed;
    } catch (_) {
      if (island != null && island.isSupported) {
        unawaited(
          island.showTaskProgress(
            taskKey: 'ocr',
            title: 'Payslip Scan Failed',
            subtitle: 'Tap to retry or enter manually',
            isError: true,
          ),
        );
      }
      rethrow;
    }
  }

  static String _buildPayslipPrompt({required bool isOnDevice}) {
    final today = DateTime.now();
    final todayIso =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    if (isOnDevice) {
      return '''
Extract this payslip into a single strict JSON object. No markdown, no extra text.
Today is $todayIso. Format paydayDate as YYYY-MM-DD.
All amounts must be POSITIVE numbers (never negative). Omit zero/blank/"-" rows.
Categories MUST be one of:
- "earning_taxable" (Basic pay, Overtime pay, Bonus/13th Month Pay, Vacation leave pay, Differential pay, Payroll adjustments)
- "earning_non_taxable" (Transportation allowance, Rice allowance, Communication allowance, Meal allowance, De minimis)
- "deduction_tax" (Withholding Tax)
- "deduction_statutory" (SSS, PhilHealth/PHIC, Pag-IBIG/HDMF, or compiled "SSS, PHIC & HDMF Contributions")
- "deduction_other" (SSS/HDMF Loan, Other contributions/loans, Advances)
Return exact JSON:
{"employerName":"COMPANY","paydayDate":"YYYY-MM-DD","currency":"PHP","netPay":0.00,"employerGrossYtd":null,"employerTaxWithheldYtd":null,"lines":[{"label":"Basic pay","category":"earning_taxable","amount":0.00,"isLumped":false}]}''';
    }
    return '''
You are extracting a Philippine (or international) employee payslip image into strict JSON.
Return ONLY valid JSON with no markdown fences and no commentary.
Today is $todayIso. Convert dates like "25-Nov-2026" or "11/25/2026" to ISO "YYYY-MM-DD".
CRITICAL RULES:
1. Extract EVERY non-zero line item from Earnings/Basic Pay, Deductions, and Allowances/Others. Skip "-" or 0.00 rows and skip section subtotal headers.
2. Every line "amount" MUST be a POSITIVE decimal number (e.g. 14950.00). Do NOT use negative signs for deductions; their category indicates deduction.
3. Classify each line's "category" strictly as one of:
   - "earning_taxable": Basic pay, Overtime pay, Bonus/13th Month Pay, Holiday/Night Diff, Leave pay, Payroll adjustments
   - "earning_non_taxable": Transportation allowance, Rice allowance, Communication allowance, Meal allowance, De minimis allowances
   - "deduction_tax": Withholding Tax / Income Tax
   - "deduction_statutory": SSS, PhilHealth/PHIC, Pag-IBIG/HDMF, or combined "SSS, PHIC & HDMF Contributions" (set "isLumped": true if multiple agencies are combined on one row)
   - "deduction_other": SSS/HDMF Loan, Company loan, Advances to O & E, HMO, Other deductions
4. Double-check math: (sum of earning_* lines) - (sum of deduction_* lines) MUST equal "netPay".
5. Also read the footer YTD values if printed: "Gross compensation to date" -> "employerGrossYtd", "Tax w/held to date" -> "employerTaxWithheldYtd".

Return exact schema:
{
  "employerName": "string or null",
  "paydayDate": "YYYY-MM-DD or null",
  "periodLabel": "string or null",
  "currency": "PHP",
  "netPay": 17832.68,
  "employerGrossYtd": 414670.09,
  "employerTaxWithheldYtd": 15460.00,
  "lines": [
    {"label": "Basic pay", "category": "earning_taxable", "amount": 14950.00, "isLumped": false}
  ]
}''';
  }

  static String? _checkPayslipMismatch(OcrPayslipResult parsed) {
    if (parsed.lines.isEmpty) return 'No payslip line items extracted.';
    final expected = parsed.netPayMinor;
    if (expected == null || expected <= 0) {
      return 'Net pay missing from payslip scan.';
    }
    final totals = PayslipCalculator.summarizeLines(parsed.lines);
    if ((totals.computedNetMinor - expected).abs() > _totalMatchToleranceMinor) {
      return 'Payslip net mismatch: lines ${_formatMinorForLog(totals.computedNetMinor)} vs net pay ${_formatMinorForLog(expected)}.';
    }
    return null;
  }

  Future<OcrPayslipResult> _executeConfiguredPayslipPipeline({
    required AiConfigRepository repo,
    required List<AiPipelineStepWithModel> steps,
    required File sourceFile,
    void Function(String status)? onProgress,
  }) async {
    final saved = await _saveAttachment(
      sourceFile,
      onProgress: onProgress,
      documentLabel: 'payslip',
    );
    final total = steps.length;
    Object? lastError;
    OcrPayslipResult? bestFallback;
    var bestFallbackIsOnline = false;
    final now = DateTime.now().millisecondsSinceEpoch;

    for (var i = 0; i < total; i++) {
      final item = steps[i];
      final stepNumber = i + 1;
      final label = item.model.displayName;
      final isOnline = item.provider.origin != AiProviderOrigin.aicore;
      onProgress?.call('Reading payslip with $label ($stepNumber/$total)...');

      try {
        final String? rawText;
        switch (item.provider.origin) {
          case AiProviderOrigin.aicore:
            final profile = _parseAiCoreProfile(
              item.model.modelId,
              releaseStage: item.model.releaseStage,
              preference: item.model.preference,
            );
            final status = await _aiCore.checkStatus(
              releaseStage: profile.releaseStage,
              preference: profile.preference,
            );
            if (status.availability != AiCoreAvailability.available) {
              await repo.updateModelAvailability(
                item.model.uuid,
                status.toModelAvailability(),
                message: status.message,
              );
              throw StateError('$label is ${status.availability.name}.');
            }
            rawText = await _aiCore.generateFromImage(
              imagePath: saved.destFile.path,
              prompt: _buildPayslipPrompt(isOnDevice: true),
              releaseStage: profile.releaseStage,
              preference: profile.preference,
            );
          case AiProviderOrigin.geminiStudio:
            final apiKey = await _readProviderApiKey(item.provider.uuid);
            if (apiKey == null) {
              throw StateError('No API key saved for ${item.provider.name}.');
            }
            rawText = await _cloudImageRunner(
              modelId: item.model.modelId,
              apiKey: apiKey,
              prompt: _buildPayslipPrompt(isOnDevice: false),
              mimeType: saved.mimeType,
              imageBytes: saved.bytes,
            );
          case AiProviderOrigin.openaiCompatible:
            final apiKey = await _readProviderApiKey(item.provider.uuid);
            if (apiKey == null) {
              throw StateError('No API key saved for ${item.provider.name}.');
            }
            rawText = await _runOpenAiCompatibleImage(
              baseUrl: item.provider.baseUrl ?? '',
              modelId: item.model.modelId,
              apiKey: apiKey,
              prompt: _buildPayslipPrompt(isOnDevice: false),
              mimeType: saved.mimeType,
              imageBytes: saved.bytes,
            );
        }

        if (rawText == null || rawText.trim().isEmpty) {
          throw Exception('Empty response from $label.');
        }

        final parsed = parsePayslipJsonResponse(
          rawText,
          modelUsed: label,
          attachmentRelativePath: saved.relativePath,
          attachmentSha256: saved.digest,
          attachmentMimeType: saved.mimeType,
        );

        final mismatch = _checkPayslipMismatch(parsed);
        if (mismatch != null) {
          if (bestFallback == null ||
              (isOnline && !bestFallbackIsOnline) ||
              parsed.lines.length > bestFallback.lines.length) {
            bestFallback = parsed;
            bestFallbackIsOnline = isOnline;
          }
          if (i < total - 1) {
            lastError = FormatException(mismatch);
            await repo.recordPipelineStepOutcome(
              item.step.uuid,
              lastError: '$mismatch Passed to next model.',
            );
            onProgress?.call(
              'Net mismatch on $label — trying ${steps[i + 1].model.displayName}...',
            );
            continue;
          }
          await repo.recordPipelineStepOutcome(
            item.step.uuid,
            lastUsedAt: now,
            lastError: mismatch,
          );
          return bestFallback;
        }

        await repo.recordPipelineStepOutcome(
          item.step.uuid,
          lastUsedAt: now,
          clearError: true,
        );
        return parsed;
      } catch (e) {
        lastError = e;
        await _handleModelFailure(repo, item, e);
        if (_isInvalidApiKeyError(e)) rethrow;
        if (i < total - 1) {
          onProgress?.call(
            '$label unavailable — trying ${steps[i + 1].model.displayName}...',
          );
          if (item.provider.origin != AiProviderOrigin.aicore) {
            await Future<void>.delayed(const Duration(milliseconds: 350));
          }
        }
      }
    }

    if (bestFallback != null) return bestFallback;
    throw Exception('Could not scan payslip: $lastError');
  }

  Future<OcrPayslipResult> _executeLegacyPayslipWaterfall({
    required File sourceFile,
    void Function(String status)? onProgress,
  }) async {
    final aiCoreStatus = await _aiCore.checkStatus();
    final apiKey = await _readApiKey();
    if (aiCoreStatus.availability != AiCoreAvailability.available &&
        apiKey == null) {
      throw StateError(
        'Configure On-Device AI Core or a Gemini API key in Manage → Settings → AI Engine to scan payslips.',
      );
    }

    final saved = await _saveAttachment(
      sourceFile,
      onProgress: onProgress,
      documentLabel: 'payslip',
    );
    Object? lastError;
    OcrPayslipResult? bestFallback;
    final totalSteps = (aiCoreStatus.availability == AiCoreAvailability.available ? 1 : 0) +
        (apiKey != null ? cloudModels.length : 0);
    var currentStep = 0;

    if (aiCoreStatus.availability == AiCoreAvailability.available) {
      currentStep++;
      onProgress?.call(
        'Reading payslip with On-Device AI Core ($currentStep/$totalSteps)...',
      );
      try {
        final raw = await _aiCore.generateFromImage(
          imagePath: saved.destFile.path,
          prompt: _buildPayslipPrompt(isOnDevice: true),
        );
        if (raw != null && raw.trim().isNotEmpty) {
          final parsed = parsePayslipJsonResponse(
            raw,
            modelUsed: aiCoreModelId,
            attachmentRelativePath: saved.relativePath,
            attachmentSha256: saved.digest,
            attachmentMimeType: saved.mimeType,
          );
          if (_checkPayslipMismatch(parsed) == null) return parsed;
          bestFallback = parsed;
          if (apiKey != null && cloudModels.isNotEmpty) {
            onProgress?.call(
              'Net mismatch on On-Device AI Core — trying cloud model...',
            );
          }
        }
      } catch (e) {
        lastError = e;
        if (apiKey != null && cloudModels.isNotEmpty) {
          onProgress?.call(
            'On-Device AI Core unavailable — trying cloud model...',
          );
        }
      }
    }

    if (apiKey != null) {
      for (var i = 0; i < cloudModels.length; i++) {
        final modelId = cloudModels[i];
        currentStep++;
        final label = formatAiModelDisplayName(modelId) ?? modelId;
        onProgress?.call(
          'Reading payslip with $label ($currentStep/$totalSteps)...',
        );
        try {
          final raw = await _cloudImageRunner(
            modelId: modelId,
            apiKey: apiKey,
            prompt: _buildPayslipPrompt(isOnDevice: false),
            mimeType: saved.mimeType,
            imageBytes: saved.bytes,
          );
          if (raw == null || raw.trim().isEmpty) continue;
          final parsed = parsePayslipJsonResponse(
            raw,
            modelUsed: label,
            attachmentRelativePath: saved.relativePath,
            attachmentSha256: saved.digest,
            attachmentMimeType: saved.mimeType,
          );
          if (_checkPayslipMismatch(parsed) == null) return parsed;
          bestFallback = parsed;
          if (i < cloudModels.length - 1) {
            onProgress?.call(
              'Net mismatch on $label — trying next model...',
            );
          }
        } catch (e) {
          lastError = e;
          if (_isInvalidApiKeyError(e)) rethrow;
          if (i < cloudModels.length - 1) {
            onProgress?.call('$label unavailable — trying next model...');
          }
        }
      }
    }

    if (bestFallback != null) return bestFallback;
    throw Exception('Could not scan payslip: $lastError');
  }

  /// Parses structured JSON returned by the AI payslip scanner into an
  /// [OcrPayslipResult]. Supports `DD-MMM-YYYY` dates (e.g. `25-Nov-2026`).
  @visibleForTesting
  static OcrPayslipResult parsePayslipJsonResponse(
    String responseText, {
    required String modelUsed,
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

    final employer = decoded['employerName']?.toString().trim();
    final paydayDate = _normalizePayslipDate(decoded['paydayDate']?.toString());
    final periodLabel = decoded['periodLabel']?.toString().trim();

    int? parseMinor(Object? raw) {
      final d = _parseMoneyAmount(raw);
      if (d == null) return null;
      return (d.abs() * 100).round();
    }

    final netPayMinor = parseMinor(decoded['netPay'] ?? decoded['net']);
    final empGrossYtd = parseMinor(
      decoded['employerGrossYtd'] ?? decoded['grossToDate'],
    );
    final empTaxYtd = parseMinor(
      decoded['employerTaxWithheldYtd'] ?? decoded['taxWithheldToDate'],
    );

    final lines = <PayslipLineItem>[];
    final rawLines = decoded['lines'];
    if (rawLines is List) {
      for (final item in rawLines) {
        if (item is! Map) continue;
        final label = (item['label']?.toString() ?? '').trim();
        final amtMinor = parseMinor(item['amount']);
        if (label.isEmpty || amtMinor == null || amtMinor <= 0) continue;

        final rawCat = item['category']?.toString().trim().toLowerCase() ?? '';
        final PayslipLineCategory cat;
        switch (rawCat) {
          case 'earning_taxable':
            cat = PayslipLineCategory.earningTaxable;
          case 'earning_non_taxable':
            cat = PayslipLineCategory.earningNonTaxable;
          case 'deduction_tax':
            cat = PayslipLineCategory.deductionTax;
          case 'deduction_statutory':
            cat = PayslipLineCategory.deductionStatutory;
          case 'deduction_other':
            cat = PayslipLineCategory.deductionOther;
          default:
            final lower = label.toLowerCase();
            if (lower.contains('tax')) {
              cat = PayslipLineCategory.deductionTax;
            } else if (lower.contains('sss') ||
                lower.contains('phic') ||
                lower.contains('philhealth') ||
                lower.contains('hdmf') ||
                lower.contains('pag-ibig')) {
              cat = lower.contains('loan')
                  ? PayslipLineCategory.deductionOther
                  : PayslipLineCategory.deductionStatutory;
            } else if (lower.contains('allowance') ||
                lower.contains('rice') ||
                lower.contains('meal') ||
                lower.contains('transpo') ||
                lower.contains('comm')) {
              cat = PayslipLineCategory.earningNonTaxable;
            } else if (lower.contains('loan') ||
                lower.contains('advance') ||
                lower.contains('deduct')) {
              cat = PayslipLineCategory.deductionOther;
            } else {
              cat = PayslipLineCategory.earningTaxable;
            }
        }

        final isLumped = (item['isLumped'] as bool?) ??
            (cat == PayslipLineCategory.deductionStatutory &&
                label.toLowerCase().contains('sss') &&
                (label.toLowerCase().contains('phic') ||
                    label.toLowerCase().contains('hdmf')));

        lines.add(
          PayslipLineItem(
            id: newUuidV7(),
            label: label,
            category: cat,
            amountMinor: amtMinor,
            isLumped: isLumped,
          ),
        );
      }
    }

    final warnings = <String>[];
    if (netPayMinor != null && lines.isNotEmpty) {
      final computed = PayslipCalculator.summarizeLines(lines).computedNetMinor;
      if (computed != netPayMinor) {
        warnings.add(
          'Scanned lines net (${_formatMinorForLog(computed)}) differs from printed net pay (${_formatMinorForLog(netPayMinor)}). Please double-check.',
        );
      }
    }

    return OcrPayslipResult(
      employerName: (employer == null || employer.isEmpty) ? null : employer,
      paydayDate: paydayDate,
      periodLabel: (periodLabel == null || periodLabel.isEmpty)
          ? (paydayDate != null
              ? PayslipCalculator.suggestPeriodLabel(paydayDate)
              : null)
          : periodLabel,
      netPayMinor: netPayMinor,
      currencyCode: currencyCode,
      lines: lines,
      employerGrossYtdMinor: empGrossYtd,
      employerTaxWithheldYtdMinor: empTaxYtd,
      modelUsed: modelUsed,
      attachmentRelativePath: attachmentRelativePath,
      attachmentSha256: attachmentSha256,
      attachmentMimeType: attachmentMimeType,
      warnings: warnings,
    );
  }

  static String? _normalizePayslipDate(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim();
    if (clean.isEmpty) return null;

    // Handle "25-Nov-2026" / "10 Aug 2026" / "Nov 25, 2026"
    const months = {
      'jan': 1, 'january': 1,
      'feb': 2, 'february': 2,
      'mar': 3, 'march': 3,
      'apr': 4, 'april': 4,
      'may': 5,
      'jun': 6, 'june': 6,
      'jul': 7, 'july': 7,
      'aug': 8, 'august': 8,
      'sep': 9, 'sept': 9, 'september': 9,
      'oct': 10, 'october': 10,
      'nov': 11, 'november': 11,
      'dec': 12, 'december': 12,
    };
    final dmy = RegExp(
      r'^(\d{1,2})[\s/-]+([A-Za-z]+)[\s,/-]+(\d{2,4})$',
    ).firstMatch(clean);
    if (dmy != null) {
      final d = int.tryParse(dmy.group(1)!);
      final m = months[dmy.group(2)!.toLowerCase()];
      var y = int.tryParse(dmy.group(3)!);
      if (d != null && m != null && y != null) {
        if (y < 100) y += 2000;
        return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
      }
    }
    final mdy = RegExp(
      r'^([A-Za-z]+)[\s/-]+(\d{1,2})[\s,/-]+(\d{2,4})$',
    ).firstMatch(clean);
    if (mdy != null) {
      final m = months[mdy.group(1)!.toLowerCase()];
      final d = int.tryParse(mdy.group(2)!);
      var y = int.tryParse(mdy.group(3)!);
      if (d != null && m != null && y != null) {
        if (y < 100) y += 2000;
        return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
      }
    }
    return normalizeIsoDate(clean);
  }

  Future<({
    Uint8List bytes,
    String digest,
    String mimeType,
    String relativePath,
    File destFile,
  })> _saveAttachment(
    File sourceFile, {
    void Function(String status)? onProgress,
    String documentLabel = 'receipt',
  }) async {
    onProgress?.call('Saving $documentLabel photo...');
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
    return (
      bytes: bytes,
      digest: digest,
      mimeType: mimeType,
      relativePath: relativePath,
      destFile: destFile,
    );
  }

  static const int _totalMatchToleranceMinor = 50;

  static String? _checkTotalMismatch(
    OcrReceiptResult parsed, {
    required bool requireReportedTotal,
  }) {
    final expected = parsed.totalDueMinor;
    if (expected == null || expected <= 0) {
      if (requireReportedTotal) {
        return 'Receipt total missing; passing to next model to verify.';
      }
      return null;
    }
    final actual = parsed.itemsTotalMinor;
    if ((actual - expected).abs() > _totalMatchToleranceMinor) {
      return 'Total mismatch: items ${_formatMinorForLog(actual)} vs receipt total ${_formatMinorForLog(expected)}.';
    }
    return null;
  }

  static bool _isBetterFallback({
    required OcrReceiptResult candidate,
    required bool candidateIsOnline,
    required OcrReceiptResult? current,
    required bool currentIsOnline,
  }) {
    if (current == null) return true;
    if (candidateIsOnline != currentIsOnline) return candidateIsOnline;
    final candDiff = candidate.totalDiscrepancyMinor;
    final curDiff = current.totalDiscrepancyMinor;
    if (candDiff != null && curDiff == null) return true;
    if (candDiff != null && curDiff != null) return candDiff < curDiff;
    return false;
  }

  static String _formatMinorForLog(int minor) =>
      (minor / 100).toStringAsFixed(2);

  Future<OcrReceiptResult> _executeConfiguredReceiptPipeline({
    required AiConfigRepository repo,
    required List<AiPipelineStepWithModel> steps,
    required File sourceFile,
    void Function(String status)? onProgress,
  }) async {
    final saved = await _saveAttachment(sourceFile, onProgress: onProgress);
    final total = steps.length;
    Object? lastError;
    OcrReceiptResult? bestFallback;
    var bestFallbackIsOnline = false;
    final now = DateTime.now().millisecondsSinceEpoch;

    for (var i = 0; i < total; i++) {
      final item = steps[i];
      final stepNumber = i + 1;
      final label = item.model.displayName;
      final isOnline = item.provider.origin != AiProviderOrigin.aicore;
      onProgress?.call('Reading with $label ($stepNumber/$total)...');

      try {
        final String? rawText;
        switch (item.provider.origin) {
          case AiProviderOrigin.aicore:
            final profile = _parseAiCoreProfile(
              item.model.modelId,
              releaseStage: item.model.releaseStage,
              preference: item.model.preference,
            );
            final status = await _aiCore.checkStatus(
              releaseStage: profile.releaseStage,
              preference: profile.preference,
            );
            if (status.availability != AiCoreAvailability.available) {
              await repo.updateModelAvailability(
                item.model.uuid,
                status.toModelAvailability(),
                message: status.message,
              );
              throw StateError(
                '$label is ${status.availability.name}.',
              );
            }
            rawText = await _aiCore.generateFromImage(
              imagePath: saved.destFile.path,
              prompt: _buildReceiptPrompt(isOnDevice: true),
              releaseStage: profile.releaseStage,
              preference: profile.preference,
            );
          case AiProviderOrigin.geminiStudio:
            final apiKey = await _readProviderApiKey(item.provider.uuid);
            if (apiKey == null) {
              throw StateError('No API key saved for ${item.provider.name}.');
            }
            rawText = await _cloudImageRunner(
              modelId: item.model.modelId,
              apiKey: apiKey,
              prompt: _buildReceiptPrompt(isOnDevice: false),
              mimeType: saved.mimeType,
              imageBytes: saved.bytes,
            );
          case AiProviderOrigin.openaiCompatible:
            final apiKey = await _readProviderApiKey(item.provider.uuid);
            if (apiKey == null) {
              throw StateError('No API key saved for ${item.provider.name}.');
            }
            rawText = await _runOpenAiCompatibleImage(
              baseUrl: item.provider.baseUrl ?? '',
              modelId: item.model.modelId,
              apiKey: apiKey,
              prompt: _buildReceiptPrompt(isOnDevice: false),
              mimeType: saved.mimeType,
              imageBytes: saved.bytes,
            );
        }

        if (rawText == null || rawText.trim().isEmpty) {
          throw Exception('Empty response from $label.');
        }

        final parsed = parseJsonResponse(
          rawText,
          modelUsed: item.model.displayName,
          attachmentRelativePath: saved.relativePath,
          attachmentSha256: saved.digest,
          attachmentMimeType: saved.mimeType,
        );

        if (parsed.items.isEmpty && i < total - 1) {
          lastError = Exception('$label returned no receipt items.');
          await repo.recordPipelineStepOutcome(
            item.step.uuid,
            lastError: 'Returned 0 items; fell back to next model.',
          );
          onProgress?.call(
            'No items from $label — trying ${steps[i + 1].model.displayName}...',
          );
          continue;
        }

        if (parsed.items.isNotEmpty) {
          final mismatch = _checkTotalMismatch(
            parsed,
            requireReportedTotal: !isOnline,
          );
          if (mismatch != null) {
            if (_isBetterFallback(
              candidate: parsed,
              candidateIsOnline: isOnline,
              current: bestFallback,
              currentIsOnline: bestFallbackIsOnline,
            )) {
              bestFallback = parsed;
              bestFallbackIsOnline = isOnline;
            }
            if (i < total - 1) {
              lastError = FormatException(mismatch);
              await repo.recordPipelineStepOutcome(
                item.step.uuid,
                lastError: '$mismatch Passed to next model.',
              );
              onProgress?.call(
                'Total mismatch on $label — trying ${steps[i + 1].model.displayName}...',
              );
              if (kDebugMode) {
                debugPrint(
                  'OCR step $stepNumber/$total ($label): $mismatch Passing to next model.',
                );
              }
              continue;
            }
            await repo.recordPipelineStepOutcome(
              item.step.uuid,
              lastUsedAt: now,
              lastError: mismatch,
            );
            return bestFallback ?? parsed;
          }
        }

        await repo.recordPipelineStepOutcome(
          item.step.uuid,
          lastUsedAt: now,
          clearError: true,
        );
        return parsed;
      } catch (e) {
        lastError = e;
        await _handleModelFailure(repo, item, e);
        if (_isInvalidApiKeyError(e)) rethrow;
        if (kDebugMode) {
          debugPrint(
            'OCR step $stepNumber/$total ($label) failed: $e',
          );
        }
        if (i < total - 1) {
          onProgress?.call(
            '$label unavailable — trying ${steps[i + 1].model.displayName}...',
          );
          if (item.provider.origin != AiProviderOrigin.aicore) {
            await Future<void>.delayed(const Duration(milliseconds: 350));
          }
        }
      }
    }

    if (bestFallback != null) {
      return bestFallback;
    }

    throw Exception('Could not scan receipt: $lastError');
  }

  Future<void> _handleModelFailure(
    AiConfigRepository repo,
    AiPipelineStepWithModel item,
    Object error,
  ) async {
    final msg = error.toString();
    await repo.recordPipelineStepOutcome(
      item.step.uuid,
      lastError: msg.length > 200 ? '${msg.substring(0, 200)}…' : msg,
    );

    if (_isModelRetiredOrNotFoundError(error)) {
      await repo.updateModelAvailability(
        item.model.uuid,
        AiModelAvailability.deprecated,
        message: 'Model unavailable or retired on provider.',
      );
      // Trigger non-blocking catalog refresh to pull latest models.
      unawaited(syncCatalog(force: true, providerUuid: item.provider.uuid));
    }
  }

  Future<OcrReceiptResult> _executeLegacyReceiptWaterfall({
    required File sourceFile,
    void Function(String status)? onProgress,
  }) async {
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

    final saved = await _saveAttachment(sourceFile, onProgress: onProgress);
    Object? lastError;
    OcrReceiptResult? bestFallback;
    var bestFallbackIsOnline = false;

    // Tier 1: On-Device AI Core (Gemini Nano via ML Kit GenAI Prompt API)
    if (aiCoreStatus.availability == AiCoreAvailability.available) {
      onProgress?.call('Reading with On-Device AI Core (1/3)...');
      try {
        final onDeviceText = await _aiCore.generateFromImage(
          imagePath: saved.destFile.path,
          prompt: _buildReceiptPrompt(isOnDevice: true),
        );
        if (onDeviceText == null || onDeviceText.trim().isEmpty) {
          throw Exception('Empty response from On-Device AI Core.');
        }
        final parsed = parseJsonResponse(
          onDeviceText,
          modelUsed: aiCoreModelId,
          attachmentRelativePath: saved.relativePath,
          attachmentSha256: saved.digest,
          attachmentMimeType: saved.mimeType,
        );
        if (parsed.items.isNotEmpty) {
          final mismatch = _checkTotalMismatch(
            parsed,
            requireReportedTotal: true,
          );
          if (mismatch == null) {
            return parsed;
          }
          bestFallback = parsed;
          bestFallbackIsOnline = false;
          lastError = FormatException(mismatch);
          if (kDebugMode) {
            debugPrint(
              'AI Core total mismatch ($mismatch), falling back to cloud Gemini.',
            );
          }
        } else {
          lastError = Exception('On-Device AI Core returned no receipt items.');
          if (kDebugMode) {
            debugPrint('AI Core returned 0 items, falling back to cloud Gemini.');
          }
        }
      } catch (e) {
        lastError = e;
        if (kDebugMode) {
          debugPrint('AI Core receipt OCR failed, falling back to cloud: $e');
        }
      }
    }

    // Tier 2 & 3: Gemini 3.5 Flash-Lite -> Gemini 4 Hydrogen
    if (apiKey == null) {
      if (bestFallback != null) {
        return bestFallback;
      }
      throw Exception(
        'On-device AI Core could not read this receipt ($lastError). '
        'Add a Gemini API key in Manage → Settings to enable Gemini 3.5 Flash-Lite & Gemini 4 Hydrogen fallback.',
      );
    }

    for (var i = 0; i < cloudModels.length; i++) {
      final modelId = cloudModels[i];
      final step = i + 2;
      final label = formatAiModelDisplayName(modelId) ?? modelId;
      onProgress?.call('Reading with $label ($step/3)...');
      try {
        final text = await _cloudImageRunner(
          modelId: modelId,
          apiKey: apiKey,
          prompt: _buildReceiptPrompt(isOnDevice: false),
          mimeType: saved.mimeType,
          imageBytes: saved.bytes,
        );
        if (text == null || text.trim().isEmpty) {
          throw Exception('Empty response from $label ($modelId).');
        }
        final parsed = parseJsonResponse(
          text,
          modelUsed: modelId,
          attachmentRelativePath: saved.relativePath,
          attachmentSha256: saved.digest,
          attachmentMimeType: saved.mimeType,
        );
        if (parsed.items.isEmpty && i < cloudModels.length - 1) {
          lastError = Exception('$label returned no receipt items.');
          if (kDebugMode) {
            debugPrint('$modelId returned 0 items, trying ${cloudModels[i + 1]}.');
          }
          continue;
        }
        if (parsed.items.isNotEmpty) {
          final mismatch = _checkTotalMismatch(
            parsed,
            requireReportedTotal: false,
          );
          if (mismatch != null) {
            if (_isBetterFallback(
              candidate: parsed,
              candidateIsOnline: true,
              current: bestFallback,
              currentIsOnline: bestFallbackIsOnline,
            )) {
              bestFallback = parsed;
              bestFallbackIsOnline = true;
            }
            if (i < cloudModels.length - 1) {
              lastError = FormatException(mismatch);
              if (kDebugMode) {
                debugPrint(
                  'Cloud OCR attempt $step ($modelId): $mismatch Trying next model.',
                );
              }
              continue;
            }
            return bestFallback ?? parsed;
          }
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

    if (bestFallback != null) {
      return bestFallback;
    }

    throw Exception('Could not scan receipt: $lastError');
  }

  static bool _isInvalidApiKeyError(Object e) {
    final lower = e.toString().toLowerCase();
    return lower.contains('api_key_invalid') ||
        lower.contains('api key not valid') ||
        lower.contains('invalid api key') ||
        lower.contains('http 401');
  }

  static bool _isModelRetiredOrNotFoundError(Object e) {
    final lower = e.toString().toLowerCase();
    return (lower.contains('404') && lower.contains('model')) ||
        lower.contains('is not found for api version') ||
        lower.contains('not supported for generatecontent') ||
        lower.contains('model_not_found');
  }

  static double? _parseMoneyAmount(Object? raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    final cleaned = raw
        .toString()
        .trim()
        .replaceAll(RegExp(r'[₱$€£,\s]'), '')
        .replaceFirstMapped(
          RegExp(r'^(-?)(?:PHP|[Pp])(?=\d)'),
          (m) => m.group(1) ?? '',
        );
    return double.tryParse(cleaned);
  }

  static bool _isInformationalSavingsLine(OcrReceiptLine line) {
    if (line.unitPriceMinor >= 0) return false;
    final lower = line.name.toLowerCase();
    return lower.contains('total savings') ||
        lower.contains('you saved') ||
        lower == 'savings';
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

    final rawTotal = _parseMoneyAmount(
      decoded['totalDue'] ?? decoded['total'] ?? decoded['grandTotal'],
    );
    final totalDueMinor =
        (rawTotal != null && rawTotal > 0) ? (rawTotal * 100).round() : null;

    final parsedDate = normalizeIsoDate(decoded['receiptDate']?.toString());
    final items = <OcrReceiptLine>[];
    if (decoded['items'] is List) {
      for (final rawItem in decoded['items'] as List) {
        if (rawItem is! Map) continue;
        final name = (rawItem['itemName']?.toString() ?? '').trim();
        final price = _parseMoneyAmount(rawItem['itemPrice']) ?? 0;
        final qty = int.tryParse(rawItem['itemQty']?.toString() ?? '1') ?? 1;
        if (name.isEmpty || price == 0) continue;

        final rawComponents = rawItem['components'];
        final components = <String>[];
        if (rawComponents is List) {
          for (final entry in rawComponents) {
            if (entry is Map || entry is List) {
              throw const FormatException(
                'Malformed receipt JSON: nested item object inside components.',
              );
            }
            final label = entry.toString().trim();
            if (label.isEmpty) continue;
            if (label.startsWith('{') && label.contains('itemName')) {
              throw const FormatException(
                'Malformed receipt JSON: serialized item object inside components.',
              );
            }
            components.add(label);
          }
        }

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

    // Drop informational "Total Savings" / "You Saved" negative lines if
    // removing them makes the remaining items match totalDue.
    if (totalDueMinor != null && items.any(_isInformationalSavingsLine)) {
      final sumWithAll = items.fold<int>(
        0,
        (s, i) => s + (i.unitPriceMinor * i.qty).round(),
      );
      final withoutInfoSavings =
          items.where((i) => !_isInformationalSavingsLine(i)).toList();
      final sumWithoutInfo = withoutInfoSavings.fold<int>(
        0,
        (s, i) => s + (i.unitPriceMinor * i.qty).round(),
      );
      if ((sumWithAll - totalDueMinor).abs() > _totalMatchToleranceMinor &&
          (sumWithoutInfo - totalDueMinor).abs() <= _totalMatchToleranceMinor) {
        items
          ..clear()
          ..addAll(withoutInfoSavings);
      }
    }

    return OcrReceiptResult(
      storeName: decoded['storeName']?.toString().trim(),
      dateIso: parsedDate,
      currencyCode: currencyCode,
      categoryHint: decoded['category']?.toString().trim(),
      receiptNumber: decoded['receiptNumber']?.toString().trim(),
      totalDueMinor: totalDueMinor,
      modelUsed: modelUsed,
      attachmentRelativePath: attachmentRelativePath,
      attachmentSha256: attachmentSha256,
      attachmentMimeType: attachmentMimeType,
      items: items,
    );
  }

  /// Normalizes receipt date strings (`YYYY-MM-DD`, `DD/MM/YYYY`, `MM/DD/YYYY`,
  /// `DD-MM-YY`, etc.), guards against OCR-misread future years (e.g., thermal
  /// receipt `2026` read as `2028`), and disambiguates day/month swaps using
  /// [now] so PH `DD/MM/YYYY` receipts (e.g., `04/12/2026` on Dec 4) don't get
  /// misread as `2026-04-12`.
  static String? normalizeIsoDate(String? raw, {DateTime? now}) {
    if (raw == null || raw.trim().isEmpty) return null;
    final clean = raw.trim();
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);

    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    DateTime? validDate(int y, int m, int d) {
      if (m < 1 || m > 12 || d < 1 || d > 31) return null;
      final dt = DateTime(y, m, d);
      if (dt.year != y || dt.month != m || dt.day != d) return null;
      return dt;
    }

    /// Snaps an OCR-misread future year (e.g. `2028-12-08` on `2026-12-08`,
    /// where `6` was misread as `8`) back to a realistic year on or before
    /// [today]. Keeps a 1-day timezone grace (e.g. Jan 1 on Dec 31).
    DateTime clampFutureYear(DateTime dt) {
      if (dt.year <= today.year || dt.difference(today).inDays <= 1) {
        return dt;
      }
      final sameYear = validDate(today.year, dt.month, dt.day) ??
          (dt.month == 2 && dt.day == 29 ? DateTime(today.year, 2, 28) : null);
      if (sameYear != null && !sameYear.isAfter(today)) {
        return sameYear;
      }
      // Handle Dec->Jan year boundary (e.g. receipt from Dec 30 read as future
      // year on Jan 3): check if previous year lands within the last 31 days.
      final prevYear = validDate(today.year - 1, dt.month, dt.day) ??
          (dt.month == 2 && dt.day == 29
              ? DateTime(today.year - 1, 2, 28)
              : null);
      if (prevYear != null &&
          !prevYear.isAfter(today) &&
          today.difference(prevYear).inDays <= 31) {
        return prevYear;
      }
      return today;
    }

    DateTime maybeHealDayMonthSwap(DateTime primary) {
      final y = primary.year;
      final m = primary.month;
      final d = primary.day;
      // Self-heal LLM day/month inversion on ambiguous dates (e.g., receipt
      // printed 04/12/2026 on Dec 4, LLM returned 2026-04-12): if swapping
      // month & day lands within 7 days of today while the unswapped date
      // is > 30 days away (or in the future), prefer the swapped date.
      if (m != d && d <= 12) {
        final swapped = validDate(y, d, m);
        if (swapped != null) {
          final primaryAge = today.difference(primary).inDays;
          final swappedAge = today.difference(swapped).inDays;
          final swappedRecent = swappedAge >= 0 && swappedAge <= 7;
          final primaryFarOrFuture = primaryAge < 0 || primaryAge > 30;
          if (swappedRecent && primaryFarOrFuture) {
            return swapped;
          }
        }
      }
      return primary;
    }

    DateTime pickBest(DateTime a, DateTime b) {
      final aFuture = a.isAfter(today);
      final bFuture = b.isAfter(today);
      if (aFuture != bFuture) return aFuture ? b : a;
      final diffA = (today.difference(a).inDays).abs();
      final diffB = (today.difference(b).inDays).abs();
      return diffB < diffA ? b : a;
    }

    final isoMatch =
        RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[T\s].*)?$').firstMatch(clean);
    if (isoMatch != null) {
      final y = int.tryParse(isoMatch.group(1)!);
      final m = int.tryParse(isoMatch.group(2)!);
      final d = int.tryParse(isoMatch.group(3)!);
      if (y != null && m != null && d != null) {
        final primary = validDate(y, m, d);
        if (primary != null) {
          // If OCR misread both year AND inverted month/day (e.g. 2028-08-12
          // on 2026-12-08), also test swapping under today.year before clamping.
          if (y > today.year && m != d && d <= 12) {
            final swappedThisYear = validDate(today.year, d, m);
            if (swappedThisYear != null) {
              final swappedAge = today.difference(swappedThisYear).inDays;
              if (swappedAge >= 0 && swappedAge <= 7) {
                return fmt(swappedThisYear);
              }
            }
          }
          return fmt(maybeHealDayMonthSwap(clampFutureYear(primary)));
        }
      }
    }

    final sepMatch =
        RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})$').firstMatch(clean);
    if (sepMatch != null) {
      final p1 = int.tryParse(sepMatch.group(1)!);
      final p2 = int.tryParse(sepMatch.group(2)!);
      var y = int.tryParse(sepMatch.group(3)!);
      if (p1 != null && p2 != null && y != null) {
        if (y < 100) y += 2000;
        final asMmDd = validDate(y, p1, p2);
        final asDdMm = validDate(y, p2, p1);
        final normMmDd = asMmDd != null ? clampFutureYear(asMmDd) : null;
        final normDdMm = asDdMm != null ? clampFutureYear(asDdMm) : null;
        if (normMmDd != null && normDdMm != null) {
          return fmt(pickBest(normMmDd, normDdMm));
        }
        final only = normMmDd ?? normDdMm;
        if (only != null) return fmt(only);
      }
    }

    final dt = DateTime.tryParse(clean);
    if (dt == null) return null;
    return fmt(clampFutureYear(DateTime(dt.year, dt.month, dt.day)));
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
