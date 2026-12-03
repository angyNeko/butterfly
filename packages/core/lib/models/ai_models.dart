// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Well-known UUIDs for seeded default AI providers.
abstract final class AiProviderIds {
  static const String aicore = 'ai-provider-aicore';
  static const String geminiStudio = 'ai-provider-gemini-studio';
}

/// Origin / transport protocol used to invoke and discover models for a provider.
enum AiProviderOrigin {
  aicore('aicore', 'On-Device AI Core'),
  geminiStudio('gemini_studio', 'Google AI Studio'),
  openaiCompatible('openai_compatible', 'OpenAI-Compatible');

  final String dbValue;
  final String displayName;

  const AiProviderOrigin(this.dbValue, this.displayName);

  bool get requiresApiKey => this != AiProviderOrigin.aicore;

  static AiProviderOrigin fromDb(String? raw) => switch (raw?.trim()) {
        'aicore' => AiProviderOrigin.aicore,
        'openai_compatible' => AiProviderOrigin.openaiCompatible,
        _ => AiProviderOrigin.geminiStudio,
      };
}

/// Live readiness state of an AI model in the local catalog.
enum AiModelAvailability {
  available('available', 'Ready'),
  downloadable('downloadable', 'Downloadable'),
  downloading('downloading', 'Downloading'),
  unavailable('unavailable', 'Unavailable'),
  deprecated('deprecated', 'Deprecated'),
  unknown('unknown', 'Unverified');

  final String dbValue;
  final String label;

  const AiModelAvailability(this.dbValue, this.label);

  static AiModelAvailability fromDb(String? raw) => switch (raw?.trim()) {
        'available' => AiModelAvailability.available,
        'downloadable' => AiModelAvailability.downloadable,
        'downloading' => AiModelAvailability.downloading,
        'unavailable' => AiModelAvailability.unavailable,
        'deprecated' => AiModelAvailability.deprecated,
        _ => AiModelAvailability.unknown,
      };
}

/// Task categories that can have their own ordered AI fallback pipeline.
enum AiTaskType {
  receiptOcr('receipt_ocr', 'Receipt Scanner'),
  generalText('general_text', 'General Text');

  final String dbValue;
  final String label;

  const AiTaskType(this.dbValue, this.label);

  static AiTaskType fromDb(String? raw) => switch (raw?.trim()) {
        'general_text' => AiTaskType.generalText,
        _ => AiTaskType.receiptOcr,
      };
}

/// Persisted AI provider configuration (secrets live only in secure storage).
class AiProviderRecord {
  final String uuid;
  final String name;
  final AiProviderOrigin origin;
  final String? baseUrl;
  final bool enabled;
  final int? lastSyncedAt;
  final String? lastError;
  final int createdAt;

  const AiProviderRecord({
    required this.uuid,
    required this.name,
    required this.origin,
    this.baseUrl,
    this.enabled = true,
    this.lastSyncedAt,
    this.lastError,
    this.createdAt = 0,
  });

  bool get isBuiltIn =>
      uuid == AiProviderIds.aicore || uuid == AiProviderIds.geminiStudio;

  AiProviderRecord copyWith({
    String? name,
    AiProviderOrigin? origin,
    String? baseUrl,
    bool clearBaseUrl = false,
    bool? enabled,
    int? lastSyncedAt,
    String? lastError,
    bool clearLastError = false,
  }) {
    return AiProviderRecord(
      uuid: uuid,
      name: name ?? this.name,
      origin: origin ?? this.origin,
      baseUrl: clearBaseUrl ? null : (baseUrl ?? this.baseUrl),
      enabled: enabled ?? this.enabled,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      createdAt: createdAt,
    );
  }
}

/// Persisted AI model entry discovered from AICore, AI Studio, or custom setup.
class AiModelRecord {
  final String uuid;
  final String providerUuid;

  /// Canonical model ID passed to the provider transport, e.g.:
  /// - AICore: `aicore:stable:full`, `aicore:preview:fast`
  /// - AI Studio: `gemini-2.5-flash`, `gemini-3.5-flash-lite`
  /// - OpenAI-compatible: `gpt-4o-mini`, `google/gemini-2.5-flash`
  final String modelId;
  final String displayName;

  /// Underlying model identifier reported by the runtime (e.g. `nano-v2`, `nano-v4`).
  final String? baseModelName;

  /// AICore `ModelReleaseStage`: `'stable'` or `'preview'`.
  final String? releaseStage;

  /// AICore `ModelPreference`: `'full'` or `'fast'`.
  final String? preference;
  final bool supportsVision;
  final bool supportsText;
  final int? inputTokenLimit;
  final int? outputTokenLimit;
  final AiModelAvailability availability;
  final String? availabilityMessage;
  final bool enabled;
  final bool isCustom;
  final int? lastSeenAt;

  const AiModelRecord({
    required this.uuid,
    required this.providerUuid,
    required this.modelId,
    required this.displayName,
    this.baseModelName,
    this.releaseStage,
    this.preference,
    this.supportsVision = true,
    this.supportsText = true,
    this.inputTokenLimit,
    this.outputTokenLimit,
    this.availability = AiModelAvailability.unknown,
    this.availabilityMessage,
    this.enabled = true,
    this.isCustom = false,
    this.lastSeenAt,
  });

  bool get isAiCore =>
      providerUuid == AiProviderIds.aicore ||
      modelId.startsWith('aicore:') ||
      modelId == 'aicore-gemini-nano';

  AiModelRecord copyWith({
    String? displayName,
    String? baseModelName,
    String? releaseStage,
    String? preference,
    bool? supportsVision,
    bool? supportsText,
    int? inputTokenLimit,
    int? outputTokenLimit,
    AiModelAvailability? availability,
    String? availabilityMessage,
    bool clearAvailabilityMessage = false,
    bool? enabled,
    bool? isCustom,
    int? lastSeenAt,
  }) {
    return AiModelRecord(
      uuid: uuid,
      providerUuid: providerUuid,
      modelId: modelId,
      displayName: displayName ?? this.displayName,
      baseModelName: baseModelName ?? this.baseModelName,
      releaseStage: releaseStage ?? this.releaseStage,
      preference: preference ?? this.preference,
      supportsVision: supportsVision ?? this.supportsVision,
      supportsText: supportsText ?? this.supportsText,
      inputTokenLimit: inputTokenLimit ?? this.inputTokenLimit,
      outputTokenLimit: outputTokenLimit ?? this.outputTokenLimit,
      availability: availability ?? this.availability,
      availabilityMessage: clearAvailabilityMessage
          ? null
          : (availabilityMessage ?? this.availabilityMessage),
      enabled: enabled ?? this.enabled,
      isCustom: isCustom ?? this.isCustom,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }
}

/// Ordered step in the user's AI fallback chain (e.g. Receipt Scanning Order).
class AiPipelineStep {
  final String uuid;
  final AiTaskType taskType;
  final String modelUuid;
  final int sortOrder;
  final bool enabled;
  final int? lastUsedAt;
  final String? lastError;

  const AiPipelineStep({
    required this.uuid,
    required this.taskType,
    required this.modelUuid,
    required this.sortOrder,
    this.enabled = true,
    this.lastUsedAt,
    this.lastError,
  });
}

/// Hydrated pipeline step with its joined [AiModelRecord] and [AiProviderRecord].
class AiPipelineStepWithModel {
  final AiPipelineStep step;
  final AiModelRecord model;
  final AiProviderRecord provider;

  const AiPipelineStepWithModel({
    required this.step,
    required this.model,
    required this.provider,
  });
}

/// Persistence contract for AI providers, discovered models, and scanning order.
abstract class AiConfigRepository {
  Stream<List<AiProviderRecord>> watchProviders();
  Stream<List<AiModelRecord>> watchModels({String? providerUuid});
  Stream<List<AiPipelineStepWithModel>> watchPipeline({
    AiTaskType taskType = AiTaskType.receiptOcr,
  });

  Future<List<AiProviderRecord>> getProviders();
  Future<List<AiModelRecord>> getModels({String? providerUuid});
  Future<List<AiPipelineStepWithModel>> getPipeline({
    AiTaskType taskType = AiTaskType.receiptOcr,
  });

  Future<void> upsertProvider(AiProviderRecord provider);
  Future<void> deleteProvider(String providerUuid);
  Future<void> updateProviderSyncMeta(
    String providerUuid, {
    int? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  });

  Future<void> upsertModels(List<AiModelRecord> models);
  Future<void> markMissingProviderModelsDeprecated(
    String providerUuid,
    Set<String> seenModelIds,
  );
  Future<void> updateModelAvailability(
    String modelUuid,
    AiModelAvailability availability, {
    String? message,
  });
  Future<void> setModelEnabled(String modelUuid, bool enabled);
  Future<AiModelRecord> addCustomModel({
    required String providerUuid,
    required String modelId,
    required String displayName,
    bool supportsVision = true,
  });
  Future<void> deleteModel(String modelUuid);

  Future<void> addPipelineStep({
    required AiTaskType taskType,
    required String modelUuid,
  });
  Future<void> removePipelineStep(String stepUuid);
  Future<void> setPipelineStepEnabled(String stepUuid, bool enabled);
  Future<void> reorderPipelineSteps(
    AiTaskType taskType,
    List<String> orderedStepUuids,
  );
  Future<void> recordPipelineStepOutcome(
    String stepUuid, {
    int? lastUsedAt,
    String? lastError,
    bool clearError = false,
  });
}

/// Safe default no-op implementation used on platforms without local AI config.
class UnsupportedAiConfigRepository implements AiConfigRepository {
  const UnsupportedAiConfigRepository();

  @override
  Stream<List<AiProviderRecord>> watchProviders() => Stream.value(const []);

  @override
  Stream<List<AiModelRecord>> watchModels({String? providerUuid}) =>
      Stream.value(const []);

  @override
  Stream<List<AiPipelineStepWithModel>> watchPipeline({
    AiTaskType taskType = AiTaskType.receiptOcr,
  }) =>
      Stream.value(const []);

  @override
  Future<List<AiProviderRecord>> getProviders() async => const [];

  @override
  Future<List<AiModelRecord>> getModels({String? providerUuid}) async =>
      const [];

  @override
  Future<List<AiPipelineStepWithModel>> getPipeline({
    AiTaskType taskType = AiTaskType.receiptOcr,
  }) async =>
      const [];

  @override
  Future<void> upsertProvider(AiProviderRecord provider) async {}

  @override
  Future<void> deleteProvider(String providerUuid) async {}

  @override
  Future<void> updateProviderSyncMeta(
    String providerUuid, {
    int? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) async {}

  @override
  Future<void> upsertModels(List<AiModelRecord> models) async {}

  @override
  Future<void> markMissingProviderModelsDeprecated(
    String providerUuid,
    Set<String> seenModelIds,
  ) async {}

  @override
  Future<void> updateModelAvailability(
    String modelUuid,
    AiModelAvailability availability, {
    String? message,
  }) async {}

  @override
  Future<void> setModelEnabled(String modelUuid, bool enabled) async {}

  @override
  Future<AiModelRecord> addCustomModel({
    required String providerUuid,
    required String modelId,
    required String displayName,
    bool supportsVision = true,
  }) async =>
      AiModelRecord(
        uuid: 'unsupported',
        providerUuid: providerUuid,
        modelId: modelId,
        displayName: displayName,
        supportsVision: supportsVision,
        isCustom: true,
      );

  @override
  Future<void> deleteModel(String modelUuid) async {}

  @override
  Future<void> addPipelineStep({
    required AiTaskType taskType,
    required String modelUuid,
  }) async {}

  @override
  Future<void> removePipelineStep(String stepUuid) async {}

  @override
  Future<void> setPipelineStepEnabled(String stepUuid, bool enabled) async {}

  @override
  Future<void> reorderPipelineSteps(
    AiTaskType taskType,
    List<String> orderedStepUuids,
  ) async {}

  @override
  Future<void> recordPipelineStepOutcome(
    String stepUuid, {
    int? lastUsedAt,
    String? lastError,
    bool clearError = false,
  }) async {}
}
