// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';

/// Drift-backed persistence for AI providers, discovered models, and ordered
/// scanning pipeline steps.
class DriftAiConfigRepository implements AiConfigRepository {
  final AppDatabase db;

  const DriftAiConfigRepository(this.db);

  AiProviderRecord _toProvider(AiProviderRow r) => AiProviderRecord(
        uuid: r.uuid,
        name: r.name,
        origin: AiProviderOrigin.fromDb(r.origin),
        baseUrl: r.baseUrl,
        enabled: r.enabled,
        lastSyncedAt: r.lastSyncedAt,
        lastError: r.lastError,
        createdAt: r.createdAt,
      );

  AiModelRecord _toModel(AiModelRow r) => AiModelRecord(
        uuid: r.uuid,
        providerUuid: r.providerUuid,
        modelId: r.modelId,
        displayName: r.displayName,
        baseModelName: r.baseModelName,
        releaseStage: r.releaseStage,
        preference: r.preference,
        supportsVision: r.supportsVision,
        supportsText: r.supportsText,
        inputTokenLimit: r.inputTokenLimit,
        outputTokenLimit: r.outputTokenLimit,
        availability: AiModelAvailability.fromDb(r.availability),
        availabilityMessage: r.availabilityMessage,
        enabled: r.enabled,
        isCustom: r.isCustom,
        lastSeenAt: r.lastSeenAt,
      );

  AiPipelineStep _toStep(AiPipelineStepRow r) => AiPipelineStep(
        uuid: r.uuid,
        taskType: AiTaskType.fromDb(r.taskType),
        modelUuid: r.modelUuid,
        sortOrder: r.sortOrder,
        enabled: r.enabled,
        lastUsedAt: r.lastUsedAt,
        lastError: r.lastError,
      );

  @override
  Stream<List<AiProviderRecord>> watchProviders() {
    final q = db.select(db.aiProviders)
      ..orderBy([
        (t) => OrderingTerm(expression: t.createdAt),
        (t) => OrderingTerm(expression: t.name),
      ]);
    return q.watch().map((rows) => rows.map(_toProvider).toList());
  }

  @override
  Future<List<AiProviderRecord>> getProviders() async {
    final q = db.select(db.aiProviders)
      ..orderBy([
        (t) => OrderingTerm(expression: t.createdAt),
        (t) => OrderingTerm(expression: t.name),
      ]);
    return (await q.get()).map(_toProvider).toList();
  }

  @override
  Stream<List<AiModelRecord>> watchModels({String? providerUuid}) {
    final q = db.select(db.aiModels);
    if (providerUuid != null) {
      q.where((t) => t.providerUuid.equals(providerUuid));
    }
    q.orderBy([
      (t) => OrderingTerm(expression: t.providerUuid),
      (t) => OrderingTerm(expression: t.displayName),
    ]);
    return q.watch().map((rows) => rows.map(_toModel).toList());
  }

  @override
  Future<List<AiModelRecord>> getModels({String? providerUuid}) async {
    final q = db.select(db.aiModels);
    if (providerUuid != null) {
      q.where((t) => t.providerUuid.equals(providerUuid));
    }
    q.orderBy([
      (t) => OrderingTerm(expression: t.providerUuid),
      (t) => OrderingTerm(expression: t.displayName),
    ]);
    return (await q.get()).map(_toModel).toList();
  }

  JoinedSelectStatement<HasResultSet, dynamic> _pipelineQuery(
    AiTaskType taskType,
  ) {
    final q = db.select(db.aiPipelineSteps).join([
      innerJoin(
        db.aiModels,
        db.aiModels.uuid.equalsExp(db.aiPipelineSteps.modelUuid),
      ),
      innerJoin(
        db.aiProviders,
        db.aiProviders.uuid.equalsExp(db.aiModels.providerUuid),
      ),
    ])
      ..where(db.aiPipelineSteps.taskType.equals(taskType.dbValue))
      ..orderBy([
        OrderingTerm(expression: db.aiPipelineSteps.sortOrder),
        OrderingTerm(expression: db.aiPipelineSteps.uuid),
      ]);
    return q;
  }

  AiPipelineStepWithModel _mapJoinedStep(TypedResult row) =>
      AiPipelineStepWithModel(
        step: _toStep(row.readTable(db.aiPipelineSteps)),
        model: _toModel(row.readTable(db.aiModels)),
        provider: _toProvider(row.readTable(db.aiProviders)),
      );

  @override
  Stream<List<AiPipelineStepWithModel>> watchPipeline({
    AiTaskType taskType = AiTaskType.receiptOcr,
  }) {
    return _pipelineQuery(taskType)
        .watch()
        .map((rows) => rows.map(_mapJoinedStep).toList());
  }

  @override
  Future<List<AiPipelineStepWithModel>> getPipeline({
    AiTaskType taskType = AiTaskType.receiptOcr,
  }) async {
    final rows = await _pipelineQuery(taskType).get();
    return rows.map(_mapJoinedStep).toList();
  }

  @override
  Future<void> upsertProvider(AiProviderRecord provider) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.aiProviders).insertOnConflictUpdate(
          AiProvidersCompanion(
            uuid: Value(provider.uuid),
            name: Value(provider.name),
            origin: Value(provider.origin.dbValue),
            baseUrl: Value(provider.baseUrl),
            enabled: Value(provider.enabled),
            lastSyncedAt: Value(provider.lastSyncedAt),
            lastError: Value(provider.lastError),
            createdAt: Value(provider.createdAt > 0 ? provider.createdAt : now),
          ),
        );
  }

  @override
  Future<void> deleteProvider(String providerUuid) async {
    if (providerUuid == AiProviderIds.aicore ||
        providerUuid == AiProviderIds.geminiStudio) {
      return;
    }
    await (db.delete(db.aiProviders)
          ..where((t) => t.uuid.equals(providerUuid)))
        .go();
  }

  @override
  Future<void> updateProviderSyncMeta(
    String providerUuid, {
    int? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) async {
    await (db.update(db.aiProviders)..where((t) => t.uuid.equals(providerUuid)))
        .write(
      AiProvidersCompanion(
        lastSyncedAt:
            lastSyncedAt != null ? Value(lastSyncedAt) : const Value.absent(),
        lastError: clearError
            ? const Value(null)
            : (lastError != null ? Value(lastError) : const Value.absent()),
      ),
    );
  }

  @override
  Future<void> upsertModels(List<AiModelRecord> models) async {
    if (models.isEmpty) return;
    await db.transaction(() async {
      for (final model in models) {
        final existing = await (db.select(db.aiModels)
              ..where(
                (t) =>
                    t.providerUuid.equals(model.providerUuid) &
                    t.modelId.equals(model.modelId),
              ))
            .getSingleOrNull();

        if (existing != null) {
          await (db.update(db.aiModels)
                ..where((t) => t.uuid.equals(existing.uuid)))
              .write(
            AiModelsCompanion(
              displayName: Value(model.displayName),
              baseModelName: Value(model.baseModelName ?? existing.baseModelName),
              releaseStage: Value(model.releaseStage ?? existing.releaseStage),
              preference: Value(model.preference ?? existing.preference),
              supportsVision: Value(model.supportsVision),
              supportsText: Value(model.supportsText),
              inputTokenLimit:
                  Value(model.inputTokenLimit ?? existing.inputTokenLimit),
              outputTokenLimit:
                  Value(model.outputTokenLimit ?? existing.outputTokenLimit),
              availability: Value(model.availability.dbValue),
              availabilityMessage: Value(model.availabilityMessage),
              lastSeenAt: Value(model.lastSeenAt ?? existing.lastSeenAt),
            ),
          );
        } else {
          await db.into(db.aiModels).insert(
                AiModelsCompanion.insert(
                  uuid: model.uuid.isNotEmpty ? model.uuid : newUuidV7(),
                  providerUuid: model.providerUuid,
                  modelId: model.modelId,
                  displayName: model.displayName,
                  baseModelName: Value(model.baseModelName),
                  releaseStage: Value(model.releaseStage),
                  preference: Value(model.preference),
                  supportsVision: Value(model.supportsVision),
                  supportsText: Value(model.supportsText),
                  inputTokenLimit: Value(model.inputTokenLimit),
                  outputTokenLimit: Value(model.outputTokenLimit),
                  availability: Value(model.availability.dbValue),
                  availabilityMessage: Value(model.availabilityMessage),
                  enabled: Value(model.enabled),
                  isCustom: Value(model.isCustom),
                  lastSeenAt: Value(model.lastSeenAt),
                ),
              );
        }
      }
    });
  }

  @override
  Future<void> markMissingProviderModelsDeprecated(
    String providerUuid,
    Set<String> seenModelIds,
  ) async {
    final existing = await (db.select(db.aiModels)
          ..where((t) => t.providerUuid.equals(providerUuid)))
        .get();
    await db.transaction(() async {
      for (final row in existing) {
        if (row.isCustom) continue;
        if (!seenModelIds.contains(row.modelId)) {
          await (db.update(db.aiModels)..where((t) => t.uuid.equals(row.uuid)))
              .write(
            AiModelsCompanion(
              availability: Value(AiModelAvailability.deprecated.dbValue),
              availabilityMessage: const Value(
                'No longer listed by provider on last refresh.',
              ),
            ),
          );
        }
      }
    });
  }

  @override
  Future<void> updateModelAvailability(
    String modelUuid,
    AiModelAvailability availability, {
    String? message,
  }) async {
    await (db.update(db.aiModels)..where((t) => t.uuid.equals(modelUuid)))
        .write(
      AiModelsCompanion(
        availability: Value(availability.dbValue),
        availabilityMessage: Value(message),
      ),
    );
  }

  @override
  Future<void> setModelEnabled(String modelUuid, bool enabled) async {
    await (db.update(db.aiModels)..where((t) => t.uuid.equals(modelUuid)))
        .write(AiModelsCompanion(enabled: Value(enabled)));
  }

  @override
  Future<AiModelRecord> addCustomModel({
    required String providerUuid,
    required String modelId,
    required String displayName,
    bool supportsVision = true,
  }) async {
    final cleanId = modelId.trim();
    final cleanName = displayName.trim().isEmpty ? cleanId : displayName.trim();
    final existing = await (db.select(db.aiModels)
          ..where(
            (t) =>
                t.providerUuid.equals(providerUuid) &
                t.modelId.equals(cleanId),
          ))
        .getSingleOrNull();
    if (existing != null) {
      await (db.update(db.aiModels)..where((t) => t.uuid.equals(existing.uuid)))
          .write(
        AiModelsCompanion(
          displayName: Value(cleanName),
          supportsVision: Value(supportsVision),
          availability: Value(AiModelAvailability.available.dbValue),
          enabled: const Value(true),
        ),
      );
      return _toModel(
        (await (db.select(db.aiModels)
                  ..where((t) => t.uuid.equals(existing.uuid)))
                .getSingle()),
      );
    }

    final uuid = newUuidV7();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.aiModels).insert(
          AiModelsCompanion.insert(
            uuid: uuid,
            providerUuid: providerUuid,
            modelId: cleanId,
            displayName: cleanName,
            supportsVision: Value(supportsVision),
            supportsText: const Value(true),
            availability: Value(AiModelAvailability.available.dbValue),
            enabled: const Value(true),
            isCustom: const Value(true),
            lastSeenAt: Value(now),
          ),
        );
    return _toModel(
      await (db.select(db.aiModels)..where((t) => t.uuid.equals(uuid)))
          .getSingle(),
    );
  }

  @override
  Future<void> deleteModel(String modelUuid) async {
    await (db.delete(db.aiModels)..where((t) => t.uuid.equals(modelUuid))).go();
  }

  @override
  Future<void> addPipelineStep({
    required AiTaskType taskType,
    required String modelUuid,
  }) async {
    final existing = await (db.select(db.aiPipelineSteps)
          ..where((t) => t.taskType.equals(taskType.dbValue))
          ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
        .get();
    final alreadyPresent = existing.where((e) => e.modelUuid == modelUuid);
    if (alreadyPresent.isNotEmpty) {
      // Re-enable if it was already in the list but toggled off.
      await setPipelineStepEnabled(alreadyPresent.first.uuid, true);
      return;
    }
    final nextOrder = existing.isEmpty ? 0 : existing.last.sortOrder + 1;
    await db.into(db.aiPipelineSteps).insert(
          AiPipelineStepsCompanion.insert(
            uuid: newUuidV7(),
            taskType: Value(taskType.dbValue),
            modelUuid: modelUuid,
            sortOrder: nextOrder,
            enabled: const Value(true),
          ),
        );
  }

  @override
  Future<void> removePipelineStep(String stepUuid) async {
    await db.transaction(() async {
      final target = await (db.select(db.aiPipelineSteps)
            ..where((t) => t.uuid.equals(stepUuid)))
          .getSingleOrNull();
      if (target == null) return;
      await (db.delete(db.aiPipelineSteps)
            ..where((t) => t.uuid.equals(stepUuid)))
          .go();
      final remaining = await (db.select(db.aiPipelineSteps)
            ..where((t) => t.taskType.equals(target.taskType))
            ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
          .get();
      for (var i = 0; i < remaining.length; i++) {
        await (db.update(db.aiPipelineSteps)
              ..where((t) => t.uuid.equals(remaining[i].uuid)))
            .write(AiPipelineStepsCompanion(sortOrder: Value(i)));
      }
    });
  }

  @override
  Future<void> setPipelineStepEnabled(String stepUuid, bool enabled) async {
    await (db.update(db.aiPipelineSteps)..where((t) => t.uuid.equals(stepUuid)))
        .write(AiPipelineStepsCompanion(enabled: Value(enabled)));
  }

  @override
  Future<void> reorderPipelineSteps(
    AiTaskType taskType,
    List<String> orderedStepUuids,
  ) async {
    await db.transaction(() async {
      for (var i = 0; i < orderedStepUuids.length; i++) {
        await (db.update(db.aiPipelineSteps)
              ..where(
                (t) =>
                    t.uuid.equals(orderedStepUuids[i]) &
                    t.taskType.equals(taskType.dbValue),
              ))
            .write(AiPipelineStepsCompanion(sortOrder: Value(i)));
      }
    });
  }

  @override
  Future<void> recordPipelineStepOutcome(
    String stepUuid, {
    int? lastUsedAt,
    String? lastError,
    bool clearError = false,
  }) async {
    await (db.update(db.aiPipelineSteps)..where((t) => t.uuid.equals(stepUuid)))
        .write(
      AiPipelineStepsCompanion(
        lastUsedAt:
            lastUsedAt != null ? Value(lastUsedAt) : const Value.absent(),
        lastError: clearError
            ? const Value(null)
            : (lastError != null ? Value(lastError) : const Value.absent()),
      ),
    );
  }
}
