// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';
import '../db/syncable.dart';

/// Local-only Drift repository for Cash Flow Forecast scenario config and
/// What-If sandbox adjustments.
class DriftForecastRepository implements ForecastRepository {
  final AppDatabase db;

  const DriftForecastRepository(this.db);

  @override
  Stream<ProjectionScenario> watchScenario() {
    return (db.select(db.projectionScenarios)
          ..where((t) => t.uuid.equals(ProjectionScenario.defaultUuid))
          ..limit(1))
        .watchSingleOrNull()
        .map((row) {
      if (row == null) return const ProjectionScenario();
      return _scenarioFromRow(row);
    });
  }

  @override
  Future<void> saveScenario(ProjectionScenario scenario) async {
    final now = nowEpochMs();
    final weekdaysList = scenario.highSpendWeekdays.toList()..sort();
    final String? weekdayCapsJson = scenario.weekdayCapsMinor == null
        ? null
        : jsonEncode({
            for (var d = DateTime.monday; d <= DateTime.sunday; d++)
              '$d': (scenario.weekdayCapsMinor![d] ?? 0).clamp(0, 999999999999),
          });
    await db.into(db.projectionScenarios).insertOnConflictUpdate(
          ProjectionScenariosCompanion.insert(
            uuid: scenario.uuid,
            name: Value(scenario.name),
            horizonMonths: Value(scenario.horizonMonths),
            variableMode: Value(scenario.variableMode.dbValue),
            openingCashOverrideMinor: Value(scenario.openingCashOverrideMinor),
            netPayPerCutoffOverrideMinor:
                Value(scenario.netPayPerCutoffOverrideMinor),
            baseSalaryMonthlyMinor: Value(scenario.baseSalaryMonthlyMinor),
            firstPaydayDay: Value(scenario.firstPaydayDay),
            secondPaydayDay: Value(scenario.secondPaydayDay),
            lookbackDays: Value(scenario.lookbackDays.clamp(14, 30)),
            flatDailyCapMinor: Value(scenario.flatDailyCapMinor),
            flatMonthlyCapMinor: Value(scenario.flatMonthlyCapMinor),
            highDayCapMinor: Value(scenario.highDayCapMinor),
            lowDayCapMinor: Value(scenario.lowDayCapMinor),
            highSpendWeekdaysJson: Value(jsonEncode(weekdaysList)),
            weekdayCapsMinorJson: Value(weekdayCapsJson),
            showFixedOnlyCurve: Value(scenario.showFixedOnlyCurve),
            updatedAt: Value(now),
          ),
        );
  }

  @override
  Stream<List<ProjectionAdjustment>> watchAdjustments({
    String scenarioUuid = ProjectionScenario.defaultUuid,
  }) {
    return (db.select(db.projectionAdjustments)
          ..where((t) => t.scenarioUuid.equals(scenarioUuid))
          ..orderBy([
            (t) => OrderingTerm.asc(t.targetDate),
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.title),
          ]))
        .watch()
        .map((rows) => rows.map(_adjFromRow).toList(growable: false));
  }

  @override
  Future<void> upsertAdjustment(ProjectionAdjustment adjustment) async {
    final now = nowEpochMs();
    await db.transaction(() async {
      // Ensure parent scenario row exists for FK constraint.
      final existingScenario = await (db.select(db.projectionScenarios)
            ..where((t) => t.uuid.equals(adjustment.scenarioUuid))
            ..limit(1))
          .getSingleOrNull();
      if (existingScenario == null) {
        await saveScenario(
          ProjectionScenario(uuid: adjustment.scenarioUuid),
        );
      }

      await db.into(db.projectionAdjustments).insertOnConflictUpdate(
            ProjectionAdjustmentsCompanion.insert(
              uuid: adjustment.uuid,
              scenarioUuid: adjustment.scenarioUuid,
              title: adjustment.title,
              direction: Value(adjustment.direction.dbValue),
              targetDate: adjustment.targetDate,
              amountMode: Value(adjustment.amountMode.dbValue),
              amountMinor: Value(adjustment.amountMinor),
              percentBps: Value(adjustment.percentBps),
              enabled: Value(adjustment.enabled),
              notes: Value(adjustment.notes),
              sortOrder: Value(adjustment.sortOrder),
              updatedAt: Value(now),
            ),
          );
    });
  }

  @override
  Future<void> toggleAdjustment(String uuid, bool enabled) async {
    await (db.update(db.projectionAdjustments)
          ..where((t) => t.uuid.equals(uuid)))
        .write(
      ProjectionAdjustmentsCompanion(
        enabled: Value(enabled),
        updatedAt: Value(nowEpochMs()),
      ),
    );
  }

  @override
  Future<void> deleteAdjustment(String uuid) async {
    await (db.delete(db.projectionAdjustments)
          ..where((t) => t.uuid.equals(uuid)))
        .go();
  }

  static ProjectionScenario _scenarioFromRow(ProjectionScenarioRow row) {
    Set<int> weekdays = ProjectionScenario.defaultHighSpendWeekdays;
    try {
      final decoded = jsonDecode(row.highSpendWeekdaysJson);
      if (decoded is List) {
        weekdays = decoded
            .whereType<num>()
            .map((e) => e.toInt())
            .where((d) => d >= 1 && d <= 7)
            .toSet();
      }
    } catch (_) {}

    Map<int, int>? weekdayCapsMinor;
    final rawWeekdayCaps = row.weekdayCapsMinorJson;
    if (rawWeekdayCaps != null && rawWeekdayCaps.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawWeekdayCaps);
        if (decoded is Map) {
          final parsed = <int, int>{};
          for (final entry in decoded.entries) {
            final day = int.tryParse(entry.key.toString());
            final value = entry.value;
            if (day != null && day >= 1 && day <= 7 && value is num) {
              final minor = value.toInt();
              parsed[day] = minor < 0 ? 0 : minor;
            }
          }
          if (parsed.isNotEmpty) {
            weekdayCapsMinor = Map<int, int>.unmodifiable({
              for (var d = DateTime.monday; d <= DateTime.sunday; d++)
                d: parsed[d] ?? 0,
            });
          }
        }
      } catch (_) {}
    }

    return ProjectionScenario(
      uuid: row.uuid,
      name: row.name,
      horizonMonths: row.horizonMonths,
      variableMode: VariableSpendMode.fromDbValue(row.variableMode),
      openingCashOverrideMinor: row.openingCashOverrideMinor,
      netPayPerCutoffOverrideMinor: row.netPayPerCutoffOverrideMinor,
      baseSalaryMonthlyMinor: row.baseSalaryMonthlyMinor,
      firstPaydayDay: row.firstPaydayDay,
      secondPaydayDay: row.secondPaydayDay,
      lookbackDays: row.lookbackDays.clamp(14, 30),
      flatDailyCapMinor: row.flatDailyCapMinor,
      flatMonthlyCapMinor: row.flatMonthlyCapMinor,
      highDayCapMinor: row.highDayCapMinor,
      lowDayCapMinor: row.lowDayCapMinor,
      highSpendWeekdays: weekdays,
      weekdayCapsMinor: weekdayCapsMinor,
      showFixedOnlyCurve: row.showFixedOnlyCurve,
      updatedAt: row.updatedAt,
    );
  }

  static ProjectionAdjustment _adjFromRow(ProjectionAdjustmentRow row) {
    return ProjectionAdjustment(
      uuid: row.uuid,
      scenarioUuid: row.scenarioUuid,
      title: row.title,
      direction: AdjustmentDirection.fromDbValue(row.direction),
      targetDate: row.targetDate,
      amountMode: AdjustmentAmountMode.fromDbValue(row.amountMode),
      amountMinor: row.amountMinor,
      percentBps: row.percentBps,
      enabled: row.enabled,
      notes: row.notes,
      sortOrder: row.sortOrder,
      updatedAt: row.updatedAt,
    );
  }
}
