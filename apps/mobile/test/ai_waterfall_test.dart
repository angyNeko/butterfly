// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/native/ocr/gemini_ocr_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeAiCoreClient implements AiCoreClient {
  AiCoreNativeStatus status;
  String? imageResponse;
  Object? imageError;
  String? textResponse;
  Object? textError;
  int imageCalls = 0;
  int textCalls = 0;

  _FakeAiCoreClient({
    required this.status,
    this.imageResponse,
    this.imageError,
    this.textResponse,
    this.textError,
  });

  @override
  Future<AiCoreNativeStatus> checkStatus() async => status;

  @override
  Future<AiCoreNativeStatus> downloadModel() async => status;

  @override
  Future<String?> generateFromImage({
    required String imagePath,
    required String prompt,
    String? systemInstruction,
  }) async {
    imageCalls++;
    if (imageError != null) throw imageError!;
    return imageResponse;
  }

  @override
  Future<String?> generateText({
    required String prompt,
    String? systemInstruction,
  }) async {
    textCalls++;
    if (textError != null) throw textError!;
    return textResponse;
  }
}

const String _validReceiptJson = '''
{
  "storeName": "Cafe Luna",
  "receiptDate": "2026-12-02",
  "receiptNumber": "SI-402",
  "currency": "PHP",
  "category": "Food & Dining",
  "totalDue": 299.00,
  "items": [
    {"itemName": "Iced Latte", "itemPrice": 149.50, "itemQty": 2, "components": []}
  ]
}
''';

const String _emptyItemsReceiptJson = '''
{
  "storeName": "Cafe Luna",
  "receiptDate": "2026-12-02",
  "currency": "PHP",
  "items": []
}
''';

void main() {
  late Directory tempDir;
  late File sampleImage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('butterfly_ai_test_');
    sampleImage = File(p.join(tempDir.path, 'receipt.jpg'));
    await sampleImage.writeAsBytes(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]));
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('waterfall model order is AI Core -> Gemini 3.5 Flash-Lite -> Gemini 4 Hydrogen', () {
    expect(
      MobileGeminiOcrService.waterfallModelIds,
      ['aicore-gemini-nano', 'gemini-3.5-flash-lite', 'gemini-4-hydrogen'],
    );
    expect(
      formatAiModelDisplayName('aicore-gemini-nano'),
      'On-Device AI Core (Gemini Nano)',
    );
    expect(
      formatAiModelDisplayName('gemini-3.5-flash-lite'),
      'Gemini 3.5 Flash-Lite',
    );
    expect(
      formatAiModelDisplayName('gemini-4-hydrogen'),
      'Gemini 4 Hydrogen',
    );
  });

  test('Tier 1 On-Device AI Core parses receipt offline without an API key', () async {
    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      imageResponse: _validReceiptJson,
    );
    final cloudCalls = <String>[];
    final progress = <String>[];

    final service = MobileGeminiOcrService(
      aiCoreClient: aiCore,
      apiKeyReader: () async => null,
      supportDirectoryProvider: () async => tempDir,
      cloudImageRunner: ({
        required modelId,
        required apiKey,
        required prompt,
        required mimeType,
        required imageBytes,
      }) async {
        cloudCalls.add(modelId);
        return _validReceiptJson;
      },
    );

    final status = await service.checkEngineStatus();
    expect(status.isAiCoreReady, isTrue);
    expect(status.hasCloudApiKey, isFalse);
    expect(status.canScan, isTrue);

    final parsed = await service.parseReceiptImagePath(
      sampleImage.path,
      onProgress: progress.add,
    );

    expect(parsed, isNotNull);
    expect(parsed!.modelUsed, 'aicore-gemini-nano');
    expect(parsed.modelDisplayName, 'On-Device AI Core (Gemini Nano)');
    expect(parsed.storeName, 'Cafe Luna');
    expect(parsed.items, hasLength(1));
    expect(aiCore.imageCalls, 1);
    expect(cloudCalls, isEmpty);
    expect(progress.any((p) => p.contains('On-Device AI Core')), isTrue);
  });

  test('falls back from AI Core to Gemini 3.5 Flash-Lite when AI Core fails', () async {
    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      imageError: StateError('Nano inference quota reached'),
    );
    final cloudCalls = <String>[];

    final service = MobileGeminiOcrService(
      aiCoreClient: aiCore,
      apiKeyReader: () async => 'test-key',
      supportDirectoryProvider: () async => tempDir,
      cloudImageRunner: ({
        required modelId,
        required apiKey,
        required prompt,
        required mimeType,
        required imageBytes,
      }) async {
        cloudCalls.add(modelId);
        return _validReceiptJson;
      },
    );

    final parsed = await service.parseReceiptImagePath(sampleImage.path);

    expect(parsed, isNotNull);
    expect(parsed!.modelUsed, 'gemini-3.5-flash-lite');
    expect(aiCore.imageCalls, 1);
    expect(cloudCalls, ['gemini-3.5-flash-lite']);
  });

  test('falls back through full waterfall to Gemini 4 Hydrogen last', () async {
    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      imageResponse: _emptyItemsReceiptJson,
    );
    final cloudCalls = <String>[];

    final service = MobileGeminiOcrService(
      aiCoreClient: aiCore,
      apiKeyReader: () async => 'test-key',
      supportDirectoryProvider: () async => tempDir,
      cloudImageRunner: ({
        required modelId,
        required apiKey,
        required prompt,
        required mimeType,
        required imageBytes,
      }) async {
        cloudCalls.add(modelId);
        if (modelId == 'gemini-3.5-flash-lite') {
          throw Exception('Transient 503');
        }
        return _validReceiptJson;
      },
    );

    final parsed = await service.parseReceiptImagePath(sampleImage.path);

    expect(parsed, isNotNull);
    expect(parsed!.modelUsed, 'gemini-4-hydrogen');
    expect(parsed.modelDisplayName, 'Gemini 4 Hydrogen');
    expect(aiCore.imageCalls, 1);
    expect(cloudCalls, ['gemini-3.5-flash-lite', 'gemini-4-hydrogen']);
  });

  test('generateText uses On-Device AI Core first without cloud calls', () async {
    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      textResponse: 'On-device summary',
    );
    final cloudCalls = <String>[];

    final service = MobileGeminiOcrService(
      aiCoreClient: aiCore,
      apiKeyReader: () async => null,
      cloudTextRunner: ({
        required modelId,
        required apiKey,
        required prompt,
        systemInstruction,
      }) async {
        cloudCalls.add(modelId);
        return 'Cloud summary';
      },
    );

    final result = await service.generateText('Summarize my spending');
    expect(result, 'On-device summary');
    expect(aiCore.textCalls, 1);
    expect(cloudCalls, isEmpty);
  });

  test('generateText follows AI Core -> Flash-Lite -> Hydrogen order', () async {
    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      textError: Exception('AICORE_NOT_READY'),
    );
    final cloudCalls = <String>[];

    final service = MobileGeminiOcrService(
      aiCoreClient: aiCore,
      apiKeyReader: () async => 'test-key',
      cloudTextRunner: ({
        required modelId,
        required apiKey,
        required prompt,
        systemInstruction,
      }) async {
        cloudCalls.add(modelId);
        if (modelId == 'gemini-3.5-flash-lite') {
          return '';
        }
        return 'Answer from Hydrogen';
      },
    );

    final result = await service.generateText('Summarize my spending');
    expect(result, 'Answer from Hydrogen');
    expect(aiCore.textCalls, 1);
    expect(cloudCalls, ['gemini-3.5-flash-lite', 'gemini-4-hydrogen']);
  });
}
