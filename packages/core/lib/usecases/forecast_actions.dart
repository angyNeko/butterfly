// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../forecast/cash_forecast_excel_exporter.dart';
import '../models/derived_models.dart';
import '../models/entity_models.dart';
import '../models/forecast_models.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../models/payslip_models.dart';
import '../money/currency_converter.dart';
import '../native/platform_bridges.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';

/// Shared use-case actions for updating Cash Flow Forecast scenarios,
/// What-If adjustments, and exporting the forecast audit workbook from UI
/// widgets without reading `*RepositoryProvider` directly.
class ForecastActions {
  final ForecastRepository forecast;
  final BackupBridge backup;
  final Future<CashForecastExportData> Function(DateTime exportedAt)?
      loadExportData;

  const ForecastActions({
    required this.forecast,
    this.backup = const UnsupportedBackupBridge(),
    this.loadExportData,
  });

  Future<void> saveScenario(ProjectionScenario scenario) =>
      forecast.saveScenario(scenario);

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
    backup: ref.watch(backupBridgeProvider),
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
