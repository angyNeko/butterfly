// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/native/ocr/gemini_ocr_service.dart';
import 'package:butterfly_mobile/repos/ai_config_repo.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> _values = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _values[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _values.remove(key);
  }
}

class _RecordedIslandEvent {
  final String taskKey;
  final String title;
  final String subtitle;
  final int? progressPercent;
  final bool isCompleted;
  final bool isError;

  const _RecordedIslandEvent({
    required this.taskKey,
    required this.title,
    required this.subtitle,
    required this.progressPercent,
    required this.isCompleted,
    required this.isError,
  });
}

class _RecordingHyperIslandBridge extends UnsupportedHyperIslandBridge {
  final List<_RecordedIslandEvent> events = [];

  @override
  bool get isSupported => true;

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
    events.add(
      _RecordedIslandEvent(
        taskKey: taskKey,
        title: title,
        subtitle: subtitle,
        progressPercent: progressPercent,
        isCompleted: isCompleted,
        isError: isError,
      ),
    );
    return true;
  }
}

class _FakeAiCoreClient implements AiCoreClient {
  AiCoreNativeStatus status;
  List<AiCoreNativeStatus>? profiles;
  String? imageResponse;
  Object? imageError;
  String? textResponse;
  Object? textError;
  int imageCalls = 0;
  int textCalls = 0;
  final List<String> invokedProfiles = [];

  _FakeAiCoreClient({
    required this.status,
    this.profiles,
    this.imageResponse,
    this.imageError,
    this.textResponse,
    this.textError,
  });

  @override
  Future<AiCoreNativeStatus> checkStatus({
    String? releaseStage,
    String? preference,
  }) async {
    if (profiles != null && releaseStage != null && preference != null) {
      for (final p in profiles!) {
        if (p.releaseStage == releaseStage && p.preference == preference) {
          return p;
        }
      }
    }
    return status;
  }

  @override
  Future<List<AiCoreNativeStatus>> listProfiles() async =>
      profiles ??
      [
        AiCoreNativeStatus(
          availability: status.availability,
          message: status.message,
          modelId: 'aicore:stable:full',
          releaseStage: 'stable',
          preference: 'full',
          baseModelName: status.baseModelName ?? 'nano-v2',
          tokenLimit: status.tokenLimit ?? 4096,
        ),
      ];

  @override
  Future<AiCoreNativeStatus> downloadModel({
    String? releaseStage,
    String? preference,
  }) async =>
      status;

  @override
  Future<String?> generateFromImage({
    required String imagePath,
    required String prompt,
    String? systemInstruction,
    String? releaseStage,
    String? preference,
  }) async {
    imageCalls++;
    invokedProfiles.add(
      '${releaseStage ?? 'stable'}:${preference ?? 'full'}',
    );
    if (imageError != null) throw imageError!;
    return imageResponse;
  }

  @override
  Future<String?> generateText({
    required String prompt,
    String? systemInstruction,
    String? releaseStage,
    String? preference,
  }) async {
    textCalls++;
    invokedProfiles.add(
      '${releaseStage ?? 'stable'}:${preference ?? 'full'}',
    );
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

const String _malformedNestedComponentsJson = '''
{
  "storeName": "Barbs. Donut Cafe",
  "receiptDate": "2026-12-01",
  "currency": "PHP",
  "totalDue": 2064.00,
  "items": [
    {
      "itemName": "Spam + Egg",
      "itemPrice": 2064.00,
      "itemQty": 1,
      "components": [
        {"itemName": "Tocino + Egg", "itemPrice": 129.0, "itemQty": 1}
      ]
    }
  ]
}
''';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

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

  test('rejects malformed nested-object components from Nano and falls back to cloud', () async {
    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      imageResponse: _malformedNestedComponentsJson,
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

  test('passes receipt to online model when on-device items total does not match totalDue', () async {
    const mismatchedBarbsJson = '''
{
  "storeName": "Barbs. Donut Cafe",
  "receiptDate": "2026-12-01",
  "currency": "PHP",
  "totalDue": 645.00,
  "items": [
    {"itemName": "Spam + Egg", "itemPrice": 516.00, "itemQty": 4, "components": []},
    {"itemName": "Tocino + Egg", "itemPrice": 129.00, "itemQty": 1, "components": []},
    {"itemName": "Total Savings", "itemPrice": -150.00, "itemQty": 1, "components": []}
  ]
}
''';
    const accurateCloudJson = '''
{
  "storeName": "Barbs. Donut Cafe",
  "receiptDate": "2026-12-01",
  "currency": "PHP",
  "totalDue": 645.00,
  "items": [
    {"itemName": "Spam + Egg", "itemPrice": 129.00, "itemQty": 4, "components": []},
    {"itemName": "Tocino + Egg", "itemPrice": 129.00, "itemQty": 1, "components": []}
  ]
}
''';
    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      imageResponse: mismatchedBarbsJson,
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
        return accurateCloudJson;
      },
    );

    final parsed = await service.parseReceiptImagePath(sampleImage.path);
    expect(parsed, isNotNull);
    expect(parsed!.modelUsed, 'gemini-3.5-flash-lite');
    expect(parsed.totalDueMinor, 64500);
    expect(parsed.itemsTotalMinor, 64500);
    expect(parsed.matchesReportedTotal(), isTrue);
    expect(cloudCalls, ['gemini-3.5-flash-lite']);
  });

  test('strips informational Total Savings line when remaining items match totalDue', () {
    const withInfoSavingsJson = '''
{
  "storeName": "Barbs. Donut Cafe",
  "receiptDate": "2026-12-01",
  "currency": "PHP",
  "totalDue": "P645.00",
  "items": [
    {"itemName": "Spam + Egg", "itemPrice": 129.00, "itemQty": 4, "components": []},
    {"itemName": "Tocino + Egg", "itemPrice": 129.00, "itemQty": 1, "components": []},
    {"itemName": "Total Savings", "itemPrice": -150.00, "itemQty": 1, "components": []}
  ]
}
''';
    final parsed = MobileGeminiOcrService.parseJsonResponse(withInfoSavingsJson);
    expect(parsed.items, hasLength(2));
    expect(parsed.totalDueMinor, 64500);
    expect(parsed.itemsTotalMinor, 64500);
    expect(parsed.matchesReportedTotal(), isTrue);
  });

  test('DB-backed pipeline passes total mismatch to online model and records reason on step', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final aiRepo = DriftAiConfigRepository(db);

    const mismatchedNanoJson = '''
{
  "storeName": "Barbs. Donut Cafe",
  "receiptDate": "2026-12-01",
  "currency": "PHP",
  "totalDue": 645.00,
  "items": [
    {"itemName": "Spam + Egg", "itemPrice": 516.00, "itemQty": 4, "components": []},
    {"itemName": "Tocino + Egg", "itemPrice": 129.00, "itemQty": 1, "components": []}
  ]
}
''';
    const exactCloudJson = '''
{
  "storeName": "Barbs. Donut Cafe",
  "receiptDate": "2026-12-01",
  "currency": "PHP",
  "totalDue": 645.00,
  "items": [
    {"itemName": "Spam + Egg", "itemPrice": 129.00, "itemQty": 4, "components": []},
    {"itemName": "Tocino + Egg", "itemPrice": 129.00, "itemQty": 1, "components": []}
  ]
}
''';

    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      imageResponse: mismatchedNanoJson,
    );
    final cloudCalls = <String>[];

    final service = MobileGeminiOcrService(
      aiCoreClient: aiCore,
      aiConfigRepo: aiRepo,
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
        return exactCloudJson;
      },
    );

    final parsed = await service.parseReceiptImagePath(sampleImage.path);
    expect(parsed, isNotNull);
    expect(parsed!.modelUsed, 'Gemini 3.5 Flash-Lite');
    expect(parsed.itemsTotalMinor, 64500);
    expect(cloudCalls, ['gemini-3.5-flash-lite']);

    final steps = await aiRepo.getPipeline();
    expect(steps.first.step.lastError, contains('Total mismatch'));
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

  test('DB-backed pipeline syncs multi-profile AICore, honors custom order, and self-heals 404', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final aiRepo = DriftAiConfigRepository(db);

    final aiCore = _FakeAiCoreClient(
      status: const AiCoreNativeStatus(availability: AiCoreAvailability.available),
      profiles: const [
        AiCoreNativeStatus(
          availability: AiCoreAvailability.available,
          modelId: 'aicore:stable:full',
          releaseStage: 'stable',
          preference: 'full',
          baseModelName: 'nano-v2',
          tokenLimit: 4096,
        ),
        AiCoreNativeStatus(
          availability: AiCoreAvailability.available,
          modelId: 'aicore:preview:fast',
          releaseStage: 'preview',
          preference: 'fast',
          baseModelName: 'nano-v4',
          tokenLimit: 8192,
        ),
      ],
      imageResponse: _validReceiptJson,
    );

    final cloudCalls = <String>[];
    var remoteFetchCalls = 0;

    final service = MobileGeminiOcrService(
      aiCoreClient: aiCore,
      aiConfigRepo: aiRepo,
      apiKeyReader: () async => 'test-key',
      supportDirectoryProvider: () async => tempDir,
      remoteModelsFetcher: ({required provider, required apiKey}) async {
        remoteFetchCalls++;
        return [
          AiModelRecord(
            uuid: 'remote-flash',
            providerUuid: provider.uuid,
            modelId: 'gemini-2.5-flash',
            displayName: 'Gemini 2.5 Flash',
            inputTokenLimit: 1048576,
            availability: AiModelAvailability.available,
          ),
        ];
      },
      cloudImageRunner: ({
        required modelId,
        required apiKey,
        required prompt,
        required mimeType,
        required imageBytes,
      }) async {
        cloudCalls.add(modelId);
        if (modelId == 'gemini-3.5-flash-lite') {
          throw Exception('models/gemini-3.5-flash-lite is not found (404)');
        }
        return _validReceiptJson;
      },
    );

    // 1. Sync catalog discovers both AICore profiles + AI Studio models.
    await service.syncCatalog(force: true);
    expect(remoteFetchCalls, 1);

    final allModels = await aiRepo.getModels();
    final nano4Fast = allModels.firstWhere(
      (m) => m.modelId == 'aicore:preview:fast',
    );
    expect(nano4Fast.baseModelName, 'nano-v4');
    expect(nano4Fast.inputTokenLimit, 8192);
    expect(
      allModels.any((m) => m.modelId == 'gemini-2.5-flash'),
      isTrue,
    );

    // 2. Add Nano 4 Fast to pipeline, move it to #1, and disable Stable Full.
    await aiRepo.addPipelineStep(
      taskType: AiTaskType.receiptOcr,
      modelUuid: nano4Fast.uuid,
    );
    final pipelineBefore = await aiRepo.getPipeline();
    final nano4Step = pipelineBefore.firstWhere(
      (s) => s.model.modelId == 'aicore:preview:fast',
    );
    final stableStep = pipelineBefore.firstWhere(
      (s) => s.model.modelId == 'aicore:stable:full',
    );
    await aiRepo.setPipelineStepEnabled(stableStep.step.uuid, false);
    final reordered = [
      nano4Step.step.uuid,
      for (final s in pipelineBefore)
        if (s.step.uuid != nano4Step.step.uuid) s.step.uuid,
    ];
    await aiRepo.reorderPipelineSteps(AiTaskType.receiptOcr, reordered);

    final parsed1 = await service.parseReceiptImagePath(sampleImage.path);
    expect(parsed1, isNotNull);
    expect(parsed1!.modelUsed, 'Gemini Nano 4 [Preview · Fast]');
    expect(aiCore.invokedProfiles, ['preview:fast']);
    expect(cloudCalls, isEmpty);

    // 3. When Nano 4 fails and Flash-Lite returns 404, Flash-Lite is auto-marked
    // deprecated and pipeline falls through to Gemini 4 Hydrogen.
    aiCore.imageError = Exception('Nano busy');
    final parsed2 = await service.parseReceiptImagePath(sampleImage.path);
    expect(parsed2, isNotNull);
    expect(parsed2!.modelUsed, 'Gemini 4 Hydrogen');
    expect(cloudCalls, ['gemini-3.5-flash-lite', 'gemini-4-hydrogen']);

    final updatedModels = await aiRepo.getModels();
    final flashLite = updatedModels.firstWhere(
      (m) => m.modelId == 'gemini-3.5-flash-lite',
    );
    expect(flashLite.availability, AiModelAvailability.deprecated);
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

  group('MobileGeminiOcrService.normalizeIsoDate', () {
    final dec4 = DateTime(2026, 12, 4, 12, 30);

    test('disambiguates DD/MM/YYYY vs MM/DD/YYYY using proximity to today', () {
      // Pizza Hut Philippines receipt printed 04/12/2026 on Dec 4, 2026
      expect(
        MobileGeminiOcrService.normalizeIsoDate('04/12/2026', now: dec4),
        '2026-12-04',
      );
      expect(
        MobileGeminiOcrService.normalizeIsoDate('04-12-26', now: dec4),
        '2026-12-04',
      );
      // Unambiguous DD/MM/YYYY
      expect(
        MobileGeminiOcrService.normalizeIsoDate('25/12/2026', now: dec4),
        '2026-12-25',
      );
    });

    test('self-heals LLM-inverted YYYY-MM-DD when swapped date is within 7 days', () {
      // Model mistakenly turned 04/12/2026 into 2026-04-12 on Dec 4, 2026
      expect(
        MobileGeminiOcrService.normalizeIsoDate('2026-04-12', now: dec4),
        '2026-12-04',
      );
      // When actually April 12, keep 2026-04-12
      expect(
        MobileGeminiOcrService.normalizeIsoDate(
          '2026-04-12',
          now: DateTime(2026, 4, 12),
        ),
        '2026-04-12',
      );
      // Genuine recent past date whose swap is far away is preserved
      expect(
        MobileGeminiOcrService.normalizeIsoDate('2026-11-05', now: dec4),
        '2026-11-05',
      );
    });

    test('snaps OCR-misread future years back to a valid current/recent year', () {
      final dec8 = DateTime(2026, 12, 8, 13, 19);
      // Thermal receipt 2026 misread as 2028 -> snaps to 2026-12-08
      expect(
        MobileGeminiOcrService.normalizeIsoDate('2028-12-08', now: dec8),
        '2026-12-08',
      );
      expect(
        MobileGeminiOcrService.normalizeIsoDate('08/12/2028', now: dec8),
        '2026-12-08',
      );
      expect(
        MobileGeminiOcrService.normalizeIsoDate('12/08/28', now: dec8),
        '2026-12-08',
      );
      // Misread future year + inverted month/day -> heals both
      expect(
        MobileGeminiOcrService.normalizeIsoDate('2028-08-12', now: dec8),
        '2026-12-08',
      );
      // Dec -> Jan boundary with misread future year snaps to previous year
      expect(
        MobileGeminiOcrService.normalizeIsoDate(
          '2028-12-30',
          now: DateTime(2026, 1, 3),
        ),
        '2025-12-30',
      );
      // Future year whose month/day is also future falls back to today
      expect(
        MobileGeminiOcrService.normalizeIsoDate(
          '2028-06-15',
          now: DateTime(2026, 3, 10),
        ),
        '2026-03-10',
      );
      // 1-day timezone grace across New Year's Eve is preserved
      expect(
        MobileGeminiOcrService.normalizeIsoDate(
          '2027-01-01',
          now: DateTime(2026, 12, 31),
        ),
        '2027-01-01',
      );
    });
  });

  test(
    'payslip pipeline emits payslip-specific progress, falls back on net mismatch, and updates HyperIsland',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final aiRepo = DriftAiConfigRepository(db);
      final island = _RecordingHyperIslandBridge();
      final progress = <String>[];

      const mismatchedPayslipJson = '''
{
  "employerName": "Acme Corp",
  "paydayDate": "2026-12-15",
  "currency": "PHP",
  "netPay": 20000.00,
  "lines": [
    {"label": "Basic pay", "category": "earning_taxable", "amount": 15000.00, "isLumped": false}
  ]
}
''';
      const validPayslipJson = '''
{
  "employerName": "Acme Corp",
  "paydayDate": "2026-12-15",
  "currency": "PHP",
  "netPay": 18000.00,
  "lines": [
    {"label": "Basic pay", "category": "earning_taxable", "amount": 20000.00, "isLumped": false},
    {"label": "Withholding Tax", "category": "deduction_tax", "amount": 2000.00, "isLumped": false}
  ]
}
''';

      final aiCore = _FakeAiCoreClient(
        status: const AiCoreNativeStatus(
          availability: AiCoreAvailability.available,
        ),
        imageResponse: mismatchedPayslipJson,
      );

      final service = MobileGeminiOcrService(
        aiCoreClient: aiCore,
        aiConfigRepo: aiRepo,
        apiKeyReader: () async => 'test-key',
        supportDirectoryProvider: () async => tempDir,
        hyperIslandBridge: island,
        cloudImageRunner: ({
          required modelId,
          required apiKey,
          required prompt,
          required mimeType,
          required imageBytes,
        }) async =>
            validPayslipJson,
      );

      final parsed = await service.parsePayslipImagePath(
        sampleImage.path,
        onProgress: progress.add,
      );

      expect(parsed, isNotNull);
      expect(parsed!.employerName, 'Acme Corp');
      expect(parsed.lines, hasLength(2));
      expect(parsed.modelUsed, 'Gemini 3.5 Flash-Lite');

      // Progress should never mention "receipt" during payslip scanning.
      expect(progress, contains('Saving payslip photo...'));
      expect(
        progress.any((m) => m.toLowerCase().contains('receipt')),
        isFalse,
      );
      expect(
        progress.any((m) => m.contains('Net mismatch on') && m.contains('Gemini 3.5 Flash-Lite')),
        isTrue,
      );

      // HyperIsland receives start, progress updates, and completed summary.
      expect(island.events.first.title, 'Scanning Payslip');
      expect(island.events.last.title, 'Payslip Ready');
      expect(island.events.last.subtitle, 'Acme Corp · 2 line(s)');
      expect(island.events.last.progressPercent, 100);
      expect(island.events.last.isCompleted, isTrue);
    },
  );

  test(
    'checkEngineStatus honors custom OpenAI-compatible provider key and non-default AICore profile',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final aiRepo = DriftAiConfigRepository(db);
      final storage = _InMemorySecureStorage();

      // Default stable:full AICore is unavailable, no Gemini key saved.
      final aiCore = _FakeAiCoreClient(
        status: const AiCoreNativeStatus(
          availability: AiCoreAvailability.unavailable,
        ),
        profiles: const [
          AiCoreNativeStatus(
            availability: AiCoreAvailability.unavailable,
            modelId: 'aicore:stable:full',
            releaseStage: 'stable',
            preference: 'full',
          ),
          AiCoreNativeStatus(
            availability: AiCoreAvailability.available,
            modelId: 'aicore:preview:fast',
            releaseStage: 'preview',
            preference: 'fast',
            baseModelName: 'nano-v4',
          ),
        ],
      );

      final service = MobileGeminiOcrService(
        secureStorage: storage,
        aiCoreClient: aiCore,
        aiConfigRepo: aiRepo,
        supportDirectoryProvider: () async => tempDir,
        remoteModelsFetcher: ({required provider, required apiKey}) async =>
            const [],
      );

      // Before configuring any custom provider or preview AICore step, cannot scan.
      final initial = await service.checkEngineStatus();
      expect(initial.canScan, isFalse);

      // Add a custom OpenAI-compatible provider with a saved API key to pipeline.
      const customProvider = AiProviderRecord(
        uuid: 'custom-openai',
        name: 'Custom OpenAI',
        origin: AiProviderOrigin.openaiCompatible,
        baseUrl: 'https://api.example.com/v1',
      );
      await aiRepo.upsertProvider(customProvider);
      await aiRepo.upsertModels([
        const AiModelRecord(
          uuid: 'custom-vision',
          providerUuid: 'custom-openai',
          modelId: 'gpt-4o-mini',
          displayName: 'GPT-4o Mini',
          availability: AiModelAvailability.available,
        ),
      ]);
      await aiRepo.addPipelineStep(
        taskType: AiTaskType.receiptOcr,
        modelUuid: 'custom-vision',
      );
      await service.saveProviderApiKey('custom-openai', 'sk-test-123');

      final withCustomCloud = await service.checkEngineStatus();
      expect(withCustomCloud.hasCloudApiKey, isTrue);
      expect(withCustomCloud.canScan, isTrue);

      // Clear custom key and add available preview:fast AICore profile instead.
      await service.clearProviderApiKey('custom-openai');
      await aiRepo.upsertModels([
        const AiModelRecord(
          uuid: 'aicore-preview-fast',
          providerUuid: AiProviderIds.aicore,
          modelId: 'aicore:preview:fast',
          displayName: 'Gemini Nano 4 [Preview · Fast]',
          releaseStage: 'preview',
          preference: 'fast',
          availability: AiModelAvailability.available,
        ),
      ]);
      await aiRepo.addPipelineStep(
        taskType: AiTaskType.receiptOcr,
        modelUuid: 'aicore-preview-fast',
      );

      final withPreviewAiCore = await service.checkEngineStatus();
      expect(withPreviewAiCore.hasCloudApiKey, isFalse);
      expect(withPreviewAiCore.isAiCoreReady, isTrue);
      expect(withPreviewAiCore.canScan, isTrue);
    },
  );
}
