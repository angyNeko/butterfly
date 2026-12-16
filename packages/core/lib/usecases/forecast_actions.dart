// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/forecast_models.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';

/// Shared use-case actions for updating Cash Flow Forecast scenarios and
/// What-If adjustments from UI widgets without reading
/// [forecastRepositoryProvider] directly.
class ForecastActions {
  final ForecastRepository forecast;

  const ForecastActions({required this.forecast});

  Future<void> saveScenario(ProjectionScenario scenario) =>
      forecast.saveScenario(scenario);

  Future<void> upsertAdjustment(ProjectionAdjustment adjustment) =>
      forecast.upsertAdjustment(adjustment);

  Future<void> toggleAdjustment(String uuid, bool enabled) =>
      forecast.toggleAdjustment(uuid, enabled);

  Future<void> deleteAdjustment(String uuid) => forecast.deleteAdjustment(uuid);
}

final forecastActionsProvider = Provider<ForecastActions>(
  (ref) => ForecastActions(
    forecast: ref.watch(forecastRepositoryProvider),
  ),
);
