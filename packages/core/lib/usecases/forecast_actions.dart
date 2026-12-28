// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../forecast/cash_flow_projector.dart';
import '../forecast/cash_forecast_excel_exporter.dart';
import '../forecast/daily_budget_advisor.dart';
import '../forecast/granular_cash_forecast_projector.dart';
import '../models/daily_budget_models.dart';
import '../models/derived_models.dart';
import '../models/entity_models.dart';
import '../models/forecast_models.dart';
import '../models/granular_forecast_models.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../models/payslip_models.dart';
import '../money/currency_converter.dart';
import '../native/platform_bridges.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';
import '../utils/schedule_template.dart';

/// Shared use-case actions for updating Cash Flow Forecast scenarios,
/// What-If adjustments, and exporting the forecast audit workbook from UI
/// widgets without reading `*RepositoryProvider` directly.
class ForecastActions {
  /// Default forward horizon (days after today) snapshotted into local-only
  /// `daily_projection_snapshots`.
  static const int kProjectionSnapshotHorizonDays = 90;

  final ForecastRepository forecast;
  final DailyBudgetRepository dailyBudget;
  final BackupBridge backup;
  final Future<CashForecastExportData> Function(DateTime exportedAt)?
      loadExportData;
  final Future<void> Function({DateTime? nowOverride})? onSnapshotProjection;

  const ForecastActions({
    required this.forecast,
    this.dailyBudget = const NoopDailyBudgetRepository(),
    this.backup = const UnsupportedBackupBridge(),
    this.loadExportData,
    this.onSnapshotProjection,
  });

  /// Persists the scenario and, when [snapshotProjection] is true (explicit
  /// saves — NOT speculative slider drags), snapshots `today + next 90 days`
  /// into local-only `daily_projection_snapshots`.
  Future<void> saveScenario(
    ProjectionScenario scenario, {
    bool snapshotProjection = true,
  }) async {
    await forecast.saveScenario(scenario);
    if (snapshotProjection) {
      await snapshotCurrentProjection();
    }
  }

  /// Explicitly snapshots `today + next 90 days` of the current projection
  /// into local-only `daily_projection_snapshots`.
  ///
  /// Invoke only on initial load, 5:00 AM cycle reset, or explicit scenario
  /// save — never on speculative slider drags.
  Future<void> snapshotCurrentProjection({DateTime? nowOverride}) async {
    final handler = onSnapshotProjection;
    if (handler != null) {
      await handler(nowOverride: nowOverride);
    }
  }

  /// Builds `today + next [horizonDays]` [DailyBudgetProjectionSnapshot] DTOs
  /// from [granular] and [suggestion] (pure helper shared by mobile/web/tests).
  static List<DailyBudgetProjectionSnapshot> buildProjectionSnapshots({
    required GranularForecastResult granular,
    required AppPreferences prefs,
    DailyBudgetSuggestion? suggestion,
    DateTime? now,
    int horizonDays = kProjectionSnapshotHorizonDays,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final activeDate = DailyBudgetDateKey.activeDate(
      effectiveNow,
      resetHour: prefs.dailyLimitResetHour,
    );
    final activeIso = DailyBudgetDateKey.calendarIso(activeDate);
    final maxDate = addCalendarDays(activeDate, horizonDays);
    final maxIso = DailyBudgetDateKey.calendarIso(maxDate);
    final ccy = granular.currencySpec.code.trim().toUpperCase();

    final snapshots = <DailyBudgetProjectionSnapshot>[];

    // Day 0 = active cycle today: use today's explicit override if confirmed,
    // otherwise align with the scenario's weekday target (`plannedTodayMinor`)
    // so Day 0 matches Days 1..N instead of diverging to a flat baseline.
    final todayPlanned = suggestion == null
        ? prefs.userDailyLimitForDate(activeDate)
        : (suggestion.hasApprovedLimitForToday
            ? suggestion.actualTodayLimitMinor
            : suggestion.plannedTodayMinor);
    final remainingToday = todayPlanned - (suggestion?.spentTodayMinor ?? 0);
    final todayEndingCash = suggestion != null
        ? granular.openingCashMinor - (remainingToday > 0 ? remainingToday : 0)
        : granular.openingCashMinor;
    snapshots.add(
      DailyBudgetProjectionSnapshot(
        date: activeIso,
        currencyCode: ccy,
        projectedSpendMinor: todayPlanned < 0 ? 0 : todayPlanned,
        projectedEndingCashMinor: todayEndingCash,
      ),
    );

    // Days 1..horizonDays from granular forecast.
    for (final day in granular.days) {
      if (day.isoDate.compareTo(activeIso) <= 0) continue;
      if (day.isoDate.compareTo(maxIso) > 0) break;
      snapshots.add(
        DailyBudgetProjectionSnapshot(
          date: day.isoDate,
          currencyCode: ccy,
          projectedSpendMinor:
              day.plannedVariableSpendMinor < 0 ? 0 : day.plannedVariableSpendMinor,
          projectedEndingCashMinor: day.endingCashMinor,
        ),
      );
    }

    return snapshots;
  }

  Future<void> upsertAdjustment(ProjectionAdjustment adjustment) =>
      forecast.upsertAdjustment(adjustment);

  Future<void> toggleAdjustment(String uuid, bool enabled) =>
      forecast.toggleAdjustment(uuid, enabled);

  Future<void> deleteAdjustment(String uuid) => forecast.deleteAdjustment(uuid);

  /// Generates the 3-sheet Cash Forecast `.xlsx` audit workbook and saves/shares
  /// it via the active platform [BackupBridge] flow. Returns the saved filename
  /// or `null` if cancelled by the user.
  Future<String?> exportForecastExcel({DateTime? exportedAt}) async {
    final loader = loadExportData;
    if (loader == null) {
      throw StateError('Forecast export data loader is not configured.');
    }
    final now = exportedAt ?? DateTime.now();
    final exportData = await loader(now);
    final bytes = CashForecastExcelExporter.buildWorkbookBytes(exportData);
    return backup.saveBinaryFile(
      bytes: bytes,
      suggestedName: CashForecastExcelExporter.suggestedFileName(now),
      mimeType: CashForecastExcelExporter.xlsxMimeType,
    );
  }
}

Future<T> _readStreamOrFallback<T>(
  Ref ref,
  StreamProvider<T> provider,
  T fallback,
) async {
  final cached = ref.read(provider).asData;
  if (cached != null) return cached.value;
  try {
    return await ref.read(provider.future);
  } catch (_) {
    return fallback;
  }
}

final forecastActionsProvider = Provider<ForecastActions>(
  (ref) => ForecastActions(
    forecast: ref.watch(forecastRepositoryProvider),
    dailyBudget: ref.watch(dailyBudgetRepositoryProvider),
    backup: ref.watch(backupBridgeProvider),
    onSnapshotProjection: ({DateTime? nowOverride}) async {
      final baseGranular = ref.read(granularCashForecastProvider).asData?.value;
      if (baseGranular == null) return;
      final prefs =
          ref.read(appPreferencesProvider).asData?.value ?? const AppPreferences();
      final suggestion = ref.read(dailyBudgetSuggestionProvider).asData?.value;
      final effectiveNow = nowOverride ?? DateTime.now();
      final activeDate = DailyBudgetDateKey.activeDate(
        effectiveNow,
        resetHour: prefs.dailyLimitResetHour,
      );
      final activeIso = DailyBudgetDateKey.calendarIso(activeDate);
      final requiredEndIso = DailyBudgetDateKey.calendarIso(
        addCalendarDays(
          activeDate,
          ForecastActions.kProjectionSnapshotHorizonDays,
        ),
      );

      // Ensure the snapshot always covers the full `today + 90 days` horizon
      // even when the user's UI scenario is set to 3M near month-end (in-memory
      // projection only — never mutates the saved scenario).
      var granularForSnapshot = baseGranular;
      final lastProjectedIso =
          baseGranular.days.isEmpty ? '' : baseGranular.days.last.isoDate;
      if (lastProjectedIso.compareTo(requiredEndIso) < 0) {
        final input = ref.read(forecastInputSnapshotProvider).asData?.value;
        if (input != null) {
          final extendedScenario = input.scenario.copyWith(
            horizonMonths: input.scenario.horizonMonths < 6
                ? 6
                : input.scenario.horizonMonths,
          );
          final extendedMonthly = CashFlowProjector.project(
            ForecastInputSnapshot(
              asOfDate: input.asOfDate,
              currencySpec: input.currencySpec,
              currencies: input.currencies,
              fxRates: input.fxRates,
              ledgerLiquidCashMinor: input.ledgerLiquidCashMinor,
              latestCompletedPayslipNetMinor:
                  input.latestCompletedPayslipNetMinor,
              payrollProfile: input.payrollProfile,
              activeSchedules: input.activeSchedules,
              cadences: input.cadences,
              occurrences: input.occurrences,
              existingCardBalancesDue: input.existingCardBalancesDue,
              runRate: input.runRate,
              scenario: extendedScenario,
              adjustments: input.adjustments,
              receivedPaydayDates: input.receivedPaydayDates,
              dailyBudgetOverridesMinor: input.dailyBudgetOverridesMinor,
            ),
          );
          granularForSnapshot =
              GranularCashForecastProjector.projectFromMonthly(
            monthly: extendedMonthly,
            scenario: extendedScenario,
            weekStartDay: prefs.weekStartDay,
            appDailyLimitMinor: prefs.dailySpendLimitMinor,
          );
        }
      }

      final snapshots = ForecastActions.buildProjectionSnapshots(
        granular: granularForSnapshot,
        prefs: prefs,
        suggestion: suggestion,
        now: effectiveNow,
      );
      await ref.read(dailyBudgetRepositoryProvider).upsertProjectionSnapshots(
            snapshots,
            activeTodayIso: activeIso,
          );
    },
    loadExportData: (exportedAt) async {
      final forecastAsync = ref.read(cashFlowForecastProvider);
      final result = forecastAsync.asData?.value;
      if (result == null) {
        throw StateError('Cash forecast is still loading.');
      }

      final scenario = ref.read(projectionScenarioProvider).asData?.value ??
          const ProjectionScenario();
      final adjustments =
          ref.read(projectionAdjustmentsProvider).asData?.value ??
              const <ProjectionAdjustment>[];
      final runRate = ref
              .read(variableSpendRunRateProvider(scenario.lookbackDays))
              .asData
              ?.value ??
          VariableSpendRunRate.empty;

      final balances = await _readStreamOrFallback<List<AccountBalance>>(
        ref,
        accountBalancesProvider,
        const <AccountBalance>[],
      );
      final groups = await _readStreamOrFallback<List<AccountGroup>>(
        ref,
        accountGroupsProvider,
        const <AccountGroup>[],
      );
      final accounts = await _readStreamOrFallback<List<LedgerAccount>>(
        ref,
        accountsProvider,
        const <LedgerAccount>[],
      );
      final providers = await _readStreamOrFallback<List<FinancialProvider>>(
        ref,
        providersListProvider,
        const <FinancialProvider>[],
      );
      final merchants = await _readStreamOrFallback<List<Merchant>>(
        ref,
        merchantsProvider,
        const <Merchant>[],
      );
      final schedules = await _readStreamOrFallback<List<LedgerSchedule>>(
        ref,
        schedulesProvider,
        const <LedgerSchedule>[],
      );
      final cadences = await _readStreamOrFallback<List<ScheduleCadence>>(
        ref,
        scheduleCadencesProvider,
        const <ScheduleCadence>[],
      );
      final occurrences = await _readStreamOrFallback<List<ScheduleOccurrence>>(
        ref,
        allScheduleOccurrencesProvider,
        const <ScheduleOccurrence>[],
      );
      final profiles = await _readStreamOrFallback<List<PayrollProfile>>(
        ref,
        payrollProfilesProvider,
        const <PayrollProfile>[],
      );
      final currencies = await _readStreamOrFallback<List<CurrencyRecord>>(
        ref,
        currenciesProvider,
        const <CurrencyRecord>[],
      );
      final prefs = await _readStreamOrFallback<AppPreferences>(
        ref,
        appPreferencesProvider,
        const AppPreferences(),
      );

      final groupById = {for (final g in groups) g.uuid: g};
      final targetSpec =
          CurrencyConverter.specForCode(prefs.activeCurrencyCode, currencies);
      final includedLiquidAccounts = <AccountBalance>[];
      var ledgerLiquidCashMinor = 0;
      for (final bal in balances) {
        if (!isLiquidMoneyAccount(bal.account, groupById)) continue;
        includedLiquidAccounts.add(bal);
        ledgerLiquidCashMinor += ForecastResult.convertToTargetMinor(
          sourceMinor: bal.balanceMinor,
          sourceCurrencyCode: bal.account.currencyCode,
          targetSpec: targetSpec,
          currencies: currencies,
          fxRates: prefs.fxRates,
        );
      }

      final accountsByUuid = <String, LedgerAccount>{
        for (final bal in balances) bal.account.uuid: bal.account,
        for (final acc in accounts) acc.uuid: acc,
      };

      return CashForecastExportData(
        result: result,
        scenario: scenario,
        runRate: runRate,
        ledgerLiquidCashMinor: ledgerLiquidCashMinor,
        includedLiquidAccounts: includedLiquidAccounts,
        payrollProfile: profiles.firstOrNull,
        accountsByUuid: accountsByUuid,
        providersByUuid: {for (final p in providers) p.uuid: p},
        merchantsByUuid: {for (final m in merchants) m.uuid: m},
        schedulesByUuid: {for (final s in schedules) s.uuid: s},
        cadencesByUuid: {for (final c in cadences) c.uuid: c},
        occurrences: occurrences,
        adjustmentsByUuid: {for (final a in adjustments) a.uuid: a},
        currencies: currencies,
        fxRates: prefs.fxRates,
        exportedAt: exportedAt,
      );
    },
  ),
);
