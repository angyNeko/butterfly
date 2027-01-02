// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:riverpod/riverpod.dart';

import '../cards/credit_card_cycle_calculator.dart';
import '../cards/credit_payment_allocator.dart';
import '../cards/credit_payment_reconciler.dart';
import '../forecast/cash_flow_projector.dart';
import '../forecast/daily_budget_advisor.dart';
import '../forecast/granular_cash_forecast_projector.dart';
import '../models/ai_models.dart';
import '../models/daily_budget_models.dart';
import '../models/derived_models.dart';
import '../models/entity_models.dart';
import '../models/enums.dart';
import '../models/forecast_models.dart';
import '../models/granular_forecast_models.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../models/payslip_models.dart';
import '../models/report_models.dart';
import '../money/currency_converter.dart';
import '../reports/report_calculator.dart';
import '../sync/capabilities.dart';
import '../sync/lan_sync_bridge.dart';
import '../sync/lan_sync_protocol.dart';
import '../sync/sync_driver.dart';
import '../utils/schedule_template.dart';
import 'repositories.dart';

Never _unimplemented(String providerName) => throw UnimplementedError(
      '$providerName must be overridden in ProviderScope by the host app.',
    );

// ---------------------------------------------------------------------------
// Platform & Sync Providers
// ---------------------------------------------------------------------------

final platformCapabilitiesProvider = Provider<PlatformCapabilities>(
  (ref) => _unimplemented('platformCapabilitiesProvider'),
);

final syncDriverProvider = Provider<SyncDriver>(
  (ref) => const NoopSyncDriver(),
);

final syncSnapshotProvider = StreamProvider<SyncSnapshot>(
  (ref) => ref.watch(syncDriverProvider).watchStatus(),
);

final lanSyncBridgeProvider = Provider<LanSyncBridge>(
  (ref) => const UnsupportedLanSyncBridge(),
);

final lanSyncStateProvider = StreamProvider<LanSyncUiState>(
  (ref) => ref.watch(lanSyncBridgeProvider).watchLanSyncState(),
);

// ---------------------------------------------------------------------------
// Repository Contract Providers (overridden by apps/mobile or apps/web)
// ---------------------------------------------------------------------------

final currencyRepositoryProvider = Provider<CurrencyRepository>(
  (ref) => _unimplemented('currencyRepositoryProvider'),
);

final accountGroupRepositoryProvider = Provider<AccountGroupRepository>(
  (ref) => _unimplemented('accountGroupRepositoryProvider'),
);

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => _unimplemented('accountRepositoryProvider'),
);

final ledgerTagRepositoryProvider = Provider<LedgerTagRepository>(
  (ref) => _unimplemented('ledgerTagRepositoryProvider'),
);

final scheduleCadenceRepositoryProvider = Provider<ScheduleCadenceRepository>(
  (ref) => _unimplemented('scheduleCadenceRepositoryProvider'),
);

final personRepositoryProvider = Provider<PersonRepository>(
  (ref) => _unimplemented('personRepositoryProvider'),
);

final providerRepositoryProvider = Provider<ProviderRepository>(
  (ref) => _unimplemented('providerRepositoryProvider'),
);

final merchantRepositoryProvider = Provider<MerchantRepository>(
  (ref) => _unimplemented('merchantRepositoryProvider'),
);

final scheduleRepositoryProvider = Provider<ScheduleRepository>(
  (ref) => _unimplemented('scheduleRepositoryProvider'),
);

final stagedEventRepositoryProvider = Provider<StagedEventRepository>(
  (ref) => _unimplemented('stagedEventRepositoryProvider'),
);

final attachmentRepositoryProvider = Provider<AttachmentRepository>(
  (ref) => _unimplemented('attachmentRepositoryProvider'),
);

final appPreferencesRepositoryProvider = Provider<AppPreferencesRepository>(
  (ref) => _unimplemented('appPreferencesRepositoryProvider'),
);

final ledgerRepositoryProvider = Provider<LedgerRepository>(
  (ref) => _unimplemented('ledgerRepositoryProvider'),
);

final payslipRepositoryProvider = Provider<PayslipRepository>(
  (ref) => _unimplemented('payslipRepositoryProvider'),
);

final aiConfigRepositoryProvider = Provider<AiConfigRepository>(
  (ref) => const UnsupportedAiConfigRepository(),
);

final forecastRepositoryProvider = Provider<ForecastRepository>(
  (ref) => _unimplemented('forecastRepositoryProvider'),
);

final dailyBudgetRepositoryProvider = Provider<DailyBudgetRepository>(
  (ref) => const NoopDailyBudgetRepository(),
);

// ---------------------------------------------------------------------------
// Reactive Stream Providers (shared by Compact & Wide UI packages)
// ---------------------------------------------------------------------------

final aiProvidersProvider = StreamProvider<List<AiProviderRecord>>(
  (ref) => ref.watch(aiConfigRepositoryProvider).watchProviders(),
);

final aiModelsProvider = StreamProvider<List<AiModelRecord>>(
  (ref) => ref.watch(aiConfigRepositoryProvider).watchModels(),
);

final aiReceiptPipelineProvider = StreamProvider<List<AiPipelineStepWithModel>>(
  (ref) => ref
      .watch(aiConfigRepositoryProvider)
      .watchPipeline(taskType: AiTaskType.receiptOcr),
);

final appPreferencesProvider = StreamProvider<AppPreferences>(
  (ref) => ref.watch(appPreferencesRepositoryProvider).watch(),
);

final currenciesProvider = StreamProvider<List<CurrencyRecord>>(
  (ref) => ref.watch(currencyRepositoryProvider).watchAll(),
);

final defaultCurrencyProvider = StreamProvider<CurrencyRecord?>(
  (ref) => ref.watch(currencyRepositoryProvider).watchDefault(),
);

final accountGroupsProvider = StreamProvider<List<AccountGroup>>(
  (ref) => ref.watch(accountGroupRepositoryProvider).watchAll(),
);

final accountsProvider = StreamProvider<List<LedgerAccount>>(
  (ref) => ref.watch(accountRepositoryProvider).watchAll(),
);

final homeAccountsProvider = StreamProvider<List<LedgerAccount>>(
  (ref) => ref.watch(accountRepositoryProvider).watchHomeAccounts(),
);

/// Lazily loads a single wallet's base64 QR image from `account_qr_images` so
/// [accountsProvider] and [homeAccountsProvider] never carry image blobs.
/// Auto-disposes when the QR screen or receipt sheet closes so image strings
/// aren't retained in memory.
final accountQrImageProvider =
    StreamProvider.autoDispose.family<String?, String>(
  (ref, accountUuid) =>
      ref.watch(accountRepositoryProvider).watchQrImage(accountUuid),
);

final accountBalancesProvider = StreamProvider<List<AccountBalance>>(
  (ref) => ref.watch(ledgerRepositoryProvider).watchAccountBalances(),
);

final ledgerTagsProvider = StreamProvider<List<LedgerTag>>(
  (ref) => ref.watch(ledgerTagRepositoryProvider).watchAll(),
);

final scheduleCadencesProvider = StreamProvider<List<ScheduleCadence>>(
  (ref) => ref.watch(scheduleCadenceRepositoryProvider).watchAll(),
);

final peopleProvider = StreamProvider<List<Person>>(
  (ref) => ref.watch(personRepositoryProvider).watchAll(),
);

final peopleWithDetailsProvider = StreamProvider<List<PersonWithDetails>>(
  (ref) => ref.watch(personRepositoryProvider).watchWithDetails(),
);

final peopleBalancesProvider = StreamProvider<List<PersonBalance>>(
  (ref) => ref.watch(ledgerRepositoryProvider).watchPeopleBalances(),
);

final openReceivablesProvider =
    StreamProvider.autoDispose.family<List<OpenReceivablePosting>, String>(
  (ref, personUuid) => ref
      .watch(ledgerRepositoryProvider)
      .watchOpenReceivablesForPerson(personUuid),
);

final providersListProvider = StreamProvider<List<FinancialProvider>>(
  (ref) => ref.watch(providerRepositoryProvider).watchAll(),
);

final providerPackagesProvider =
    StreamProvider.autoDispose.family<List<ProviderPackage>, String?>(
  (ref, providerUuid) => ref
      .watch(providerRepositoryProvider)
      .watchPackages(providerUuid: providerUuid),
);

final merchantsProvider = StreamProvider<List<Merchant>>(
  (ref) => ref.watch(merchantRepositoryProvider).watchAll(),
);

final merchantAliasesProvider =
    StreamProvider.autoDispose.family<List<MerchantAlias>, String?>(
  (ref, merchantUuid) => ref
      .watch(merchantRepositoryProvider)
      .watchAliases(merchantUuid: merchantUuid),
);

final schedulesProvider = StreamProvider<List<LedgerSchedule>>(
  (ref) => ref.watch(scheduleRepositoryProvider).watchAll(),
);

final allSchedulesProvider = StreamProvider<List<LedgerSchedule>>(
  (ref) =>
      ref.watch(scheduleRepositoryProvider).watchAll(includeArchived: true),
);

final scheduleOccurrencesProvider =
    StreamProvider.autoDispose.family<List<ScheduleOccurrence>, String>(
  (ref, scheduleUuid) =>
      ref.watch(scheduleRepositoryProvider).watchOccurrences(scheduleUuid),
);

final allScheduleOccurrencesProvider =
    StreamProvider<List<ScheduleOccurrence>>(
  (ref) => ref.watch(scheduleRepositoryProvider).watchAllOccurrences(),
);

final stagedEventsProvider =
    StreamProvider.autoDispose.family<List<StagedEvent>, StagedEventStatus?>(
  (ref, status) =>
      ref.watch(stagedEventRepositoryProvider).watchAll(status: status),
);

final stagedEventsForEntryProvider =
    StreamProvider.autoDispose.family<List<StagedEvent>, String>(
  (ref, entryUuid) =>
      ref.watch(stagedEventRepositoryProvider).watchByLinkedEntry(entryUuid),
);

final pendingStagedCountProvider = StreamProvider<int>(
  (ref) => ref.watch(stagedEventRepositoryProvider).watchPendingCount(),
);

final dailySpendProvider =
    StreamProvider.family<DailySpendSummary, DateRange>(
  (ref, range) {
    final scope = ref.watch(
      appPreferencesProvider.select(
        (a) => a.asData?.value.dailySpendScope ?? DailySpendScope.all,
      ),
    );
    return ref.watch(ledgerRepositoryProvider).watchDailySpend(
          range,
          scope: scope,
        );
  },
);

final monthlyDuesProvider =
    StreamProvider.family<List<MonthlyDueItem>, ({int year, int month})>(
  (ref, ym) =>
      ref.watch(ledgerRepositoryProvider).watchMonthlyDues(ym.year, ym.month),
);

final taxYtdProvider = StreamProvider.autoDispose.family<TaxYtdSummary, int>(
  (ref, year) => ref.watch(ledgerRepositoryProvider).watchTaxYtd(year),
);

final payslipsProvider = StreamProvider<List<PayslipRecord>>(
  (ref) => ref.watch(payslipRepositoryProvider).watchAll(),
);

final pendingPayslipsProvider = Provider<List<PayslipRecord>>((ref) {
  final all = ref.watch(payslipsProvider).asData?.value ?? const [];
  return all.where((p) => p.isPending).toList(growable: false);
});

final payrollProfilesProvider = StreamProvider<List<PayrollProfile>>(
  (ref) => ref.watch(payslipRepositoryProvider).watchProfiles(),
);

final defaultPayrollProfileProvider = Provider<PayrollProfile?>((ref) {
  final profiles =
      ref.watch(payrollProfilesProvider).asData?.value ?? const [];
  return profiles.firstOrNull;
});

final salaryHistoryProvider = StreamProvider<List<SalaryHistoryEntry>>(
  (ref) => ref.watch(payslipRepositoryProvider).watchSalaryHistory(),
);

final activityFeedProvider =
    StreamProvider.family<List<EntryWithDetails>, ActivityFilter>(
  (ref, filter) =>
      ref.watch(ledgerRepositoryProvider).watchActivityFeed(filter),
);

final entryDetailsProvider =
    StreamProvider.autoDispose.family<EntryWithDetails?, String>(
  (ref, entryUuid) =>
      ref.watch(ledgerRepositoryProvider).watchEntryDetails(entryUuid),
);

/// Reactive stream of daily ledger rollup buckets for [range], backed by the
/// local materialized daily cache for completed past days (`date < today`).
final dailyRollupsProvider =
    StreamProvider.autoDispose.family<List<DailyRollupBucket>, DateRange>(
  (ref, range) => ref.watch(ledgerRepositoryProvider).watchDailyRollups(range),
);

/// Reactive stream of per-day [DailyBudgetDay] records for [range] scoped to
/// the active display currency (`AppPreferences.activeCurrencyCode`).
final dailyBudgetDaysProvider =
    StreamProvider.autoDispose.family<List<DailyBudgetDay>, DateRange>(
  (ref, range) {
    final activeCcy = ref
            .watch(appPreferencesProvider)
            .asData
            ?.value
            .activeCurrencyCode
            .trim()
            .toUpperCase() ??
        'PHP';
    return ref
        .watch(dailyBudgetRepositoryProvider)
        .watchRange(range, currencyCode: activeCcy)
        .map(
          (rows) => rows
              .where((r) => r.currencyCode.trim().toUpperCase() == activeCcy)
              .toList(growable: false),
        );
  },
);

/// Active-currency map of `YYYY-MM-DD` -> [DailyBudgetDay] for [range].
final dailyBudgetMapProvider =
    Provider.autoDispose.family<AsyncValue<Map<String, DailyBudgetDay>>, DateRange>(
  (ref, range) {
    final activeCcy = ref
            .watch(appPreferencesProvider)
            .asData
            ?.value
            .activeCurrencyCode
            .trim()
            .toUpperCase() ??
        'PHP';
    return ref.watch(dailyBudgetDaysProvider(range)).whenData(
          (rows) => Map<String, DailyBudgetDay>.unmodifiable({
            for (final r in rows)
              if (r.currencyCode.trim().toUpperCase() == activeCcy)
                DailyBudgetDateKey.normalizeIso(r.date): r,
          }),
        );
  },
);

/// Tracks the current local calendar date (`YYYY-MM-DD`) so dashboard screens
/// and home-screen widget sync providers automatically re-evaluate when
/// midnight passes or when the app resumes on a new day.
class CurrentLocalDateNotifier extends Notifier<String> {
  static String formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  String build() => formatDate(DateTime.now());

  /// Updates state if the local calendar date has changed since last check.
  bool refreshIfChanged([DateTime? now]) {
    final latest = formatDate(now ?? DateTime.now());
    if (latest != state) {
      state = latest;
      return true;
    }
    return false;
  }
}

final currentLocalDateProvider =
    NotifierProvider<CurrentLocalDateNotifier, String>(
  CurrentLocalDateNotifier.new,
);

/// Tracks the current local budget-cycle date (`YYYY-MM-DD`) offset by the
/// user's configured [AppPreferences.dailyLimitResetHour] (default `5` = 5:00 AM)
/// so the daily limit check-in flips right at 5:00 AM instead of midnight.
class CurrentBudgetCycleDateNotifier extends Notifier<String> {
  @override
  String build() {
    final resetHour =
        ref.watch(appPreferencesProvider).asData?.value.dailyLimitResetHour ??
            5;
    return DailyBudgetAdvisor.budgetCycleIsoDate(
      DateTime.now(),
      resetHour: resetHour,
    );
  }

  bool refreshIfChanged([DateTime? now]) {
    final resetHour =
        ref.read(appPreferencesProvider).asData?.value.dailyLimitResetHour ?? 5;
    final latest = DailyBudgetAdvisor.budgetCycleIsoDate(
      now ?? DateTime.now(),
      resetHour: resetHour,
    );
    if (latest != state) {
      state = latest;
      return true;
    }
    return false;
  }
}

final currentBudgetCycleDateProvider =
    NotifierProvider<CurrentBudgetCycleDateNotifier, String>(
  CurrentBudgetCycleDateNotifier.new,
);

// ---------------------------------------------------------------------------
// Cash Flow Forecast Providers (shared by Compact & Wide UI packages)
// ---------------------------------------------------------------------------

final projectionScenarioProvider = StreamProvider<ProjectionScenario>(
  (ref) => ref.watch(forecastRepositoryProvider).watchScenario(),
);

final projectionAdjustmentsProvider =
    StreamProvider<List<ProjectionAdjustment>>(
  (ref) => ref.watch(forecastRepositoryProvider).watchAdjustments(),
);

final variableSpendRunRateProvider =
    StreamProvider.family<VariableSpendRunRate, int>(
  (ref, lookbackDays) {
    final prefs = ref.watch(appPreferencesProvider).asData?.value;
    return ref.watch(ledgerRepositoryProvider).watchVariableSpendRunRate(
          lookbackDays: lookbackDays,
          currencyCode: prefs?.activeCurrencyCode,
        );
  },
);

/// Synchronous [ForecastInputSnapshot] gated on ALL required ledger, schedule,
/// scenario, and card-cycle streams so neither the Forecast UI nor cold-start
/// projection snapshotting ever evaluates a partial/empty dataset.
final forecastInputSnapshotProvider =
    Provider<AsyncValue<ForecastInputSnapshot>>((ref) {
  final balancesAsync = ref.watch(accountBalancesProvider);
  final groupsAsync = ref.watch(accountGroupsProvider);
  final currenciesAsync = ref.watch(currenciesProvider);
  final prefsAsync = ref.watch(appPreferencesProvider);
  final payslipsAsync = ref.watch(payslipsProvider);
  final profilesAsync = ref.watch(payrollProfilesProvider);
  final schedulesAsync = ref.watch(schedulesProvider);
  final cadencesAsync = ref.watch(scheduleCadencesProvider);
  final occurrencesAsync = ref.watch(allScheduleOccurrencesProvider);
  final scenarioAsync = ref.watch(projectionScenarioProvider);
  final adjustmentsAsync = ref.watch(projectionAdjustmentsProvider);

  final scenario =
      scenarioAsync.asData?.value ?? const ProjectionScenario();
  final runRateAsync = ref.watch(
    variableSpendRunRateProvider(scenario.lookbackDays),
  );
  final todayIso = ref.watch(currentLocalDateProvider);
  final cycleIso = ref.watch(currentBudgetCycleDateProvider);

  final coreInputs = <AsyncValue<Object?>>[
    balancesAsync,
    groupsAsync,
    currenciesAsync,
    prefsAsync,
    payslipsAsync,
    profilesAsync,
    schedulesAsync,
    cadencesAsync,
    occurrencesAsync,
    scenarioAsync,
    adjustmentsAsync,
    runRateAsync,
  ];
  for (final input in coreInputs) {
    if (input.hasError) {
      return AsyncValue.error(
        input.error!,
        input.stackTrace ?? StackTrace.current,
      );
    }
  }
  if (coreInputs.any((input) => input.isLoading && !input.hasValue)) {
    return const AsyncValue.loading();
  }

  final balances = balancesAsync.asData?.value ?? const <AccountBalance>[];
  final groups = groupsAsync.asData?.value ?? const <AccountGroup>[];
  final currencies = currenciesAsync.asData?.value ?? const <CurrencyRecord>[];
  final prefs = prefsAsync.asData?.value ?? const AppPreferences();
  final payslips = payslipsAsync.asData?.value ?? const <PayslipRecord>[];
  final profiles = profilesAsync.asData?.value ?? const <PayrollProfile>[];
  final schedules = schedulesAsync.asData?.value ?? const <LedgerSchedule>[];
  final cadences = cadencesAsync.asData?.value ?? const <ScheduleCadence>[];
  final occurrences =
      occurrencesAsync.asData?.value ?? const <ScheduleOccurrence>[];
  final adjustments =
      adjustmentsAsync.asData?.value ?? const <ProjectionAdjustment>[];
  final runRate = runRateAsync.asData?.value ?? VariableSpendRunRate.empty;

  final targetSpec =
      CurrencyConverter.specForCode(prefs.activeCurrencyCode, currencies);
  final groupById = {for (final g in groups) g.uuid: g};

  var liquidCashMinor = 0;
  for (final bal in balances) {
    if (!isLiquidMoneyAccount(bal.account, groupById)) continue;
    liquidCashMinor += ForecastResult.convertToTargetMinor(
      sourceMinor: bal.balanceMinor,
      sourceCurrencyCode: bal.account.currencyCode,
      targetSpec: targetSpec,
      currencies: currencies,
      fxRates: prefs.fxRates,
    );
  }

  // Latest completed payslip (sorted by paydayDate DESC).
  PayslipRecord? latestCompleted;
  for (final p in payslips) {
    if (p.isCompleted) {
      if (latestCompleted == null ||
          p.paydayDate.compareTo(latestCompleted.paydayDate) > 0) {
        latestCompleted = p;
      }
    }
  }
  final latestCompletedNetMinor = latestCompleted != null
      ? ForecastResult.convertToTargetMinor(
          sourceMinor: latestCompleted.netPayMinor,
          sourceCurrencyCode: latestCompleted.currencyCode,
          targetSpec: targetSpec,
          currencies: currencies,
          fxRates: prefs.fxRates,
        )
      : null;

  final asOfDate =
      parseIsoDate(cycleIso) ?? parseIsoDate(todayIso) ?? DateTime.now();
  final asOfIso = DailyBudgetDateKey.calendarIso(asOfDate);
  final horizonCount =
      ForecastHorizon.fromMonths(scenario.horizonMonths).months;
  final uiHorizonEnd = DateTime(
    asOfDate.year,
    asOfDate.month + horizonCount,
    0,
  );
  final snapshotHorizonEnd = addCalendarDays(asOfDate, 90);
  final horizonEnd = uiHorizonEnd.isAfter(snapshotHorizonEnd)
      ? uiHorizonEnd
      : snapshotHorizonEnd;
  final futureStartIso =
      DailyBudgetDateKey.calendarIso(addCalendarDays(asOfDate, 1));
  final horizonEndIso = DailyBudgetDateKey.calendarIso(horizonEnd);
  final futureDailyBudgetsAsync = !addCalendarDays(asOfDate, 1).isAfter(horizonEnd)
      ? ref.watch(
          dailyBudgetMapProvider(
            DateRange(startDate: futureStartIso, endDate: horizonEndIso),
          ),
        )
      : const AsyncValue<Map<String, DailyBudgetDay>>.data(
          <String, DailyBudgetDay>{},
        );
  if (futureDailyBudgetsAsync.isLoading && !futureDailyBudgetsAsync.hasValue) {
    return const AsyncValue.loading();
  }
  final futureDailyBudgets =
      futureDailyBudgetsAsync.asData?.value ?? const <String, DailyBudgetDay>{};
  // Only pass rows with `isExplicitOverride == true` and strictly `date > asOfIso`
  // so template-seeded rows never lock scenario sliders and `today` is never
  // double-counted.
  final dailyBudgetOverridesMinor = <String, int>{
    for (final entry in futureDailyBudgets.entries)
      if (entry.value.isExplicitOverride &&
          entry.value.budgetMinor != null &&
          entry.key.compareTo(asOfIso) > 0)
        entry.key: entry.value.budgetMinor!,
  };

  final creditProfiles =
      ref.watch(creditProfilesProvider).asData?.value ?? const <CreditProfile>[];
  final profileByAccount = {
    for (final p in creditProfiles) p.accountUuid: p,
  };
  final allocations = ref.watch(occurrenceAllocationsProvider).asData?.value ??
      const <OccurrenceAllocation>[];

  // Build one-off existing posted balance obligations for:
  // 1) Revolving credit cards / hybrid facilities (deducting unpaid converted
  //    installment principal so it is never double-counted with
  //    `loansInstallmentsMinor`).
  // 2) Unscheduled BNPL / Loan accounts with `balanceMinor > 0` and zero active
  //    unpaid scheduled occurrences (projected on `dueDay`, fallback month-end).
  // Active installment schedules are NEVER silently capped to ledger balance.
  final existingCardBalancesDue = <ExistingCardBalanceDue>[];
  final allBalanceAccounts = <LedgerAccount>[
    for (final b in balances) b.account,
  ];
  final todayMidnight = DateTime(asOfDate.year, asOfDate.month, asOfDate.day);
  final currentMonthEndIso = formatIsoDate(
    DateTime(asOfDate.year, asOfDate.month + 1, 0),
  );
  final cardCycleWindowStartIso =
      formatIsoDate(addCalendarDays(asOfDate, -75));
  for (final bal in balances) {
    if (bal.balanceMinor <= 0) continue;
    final profile = profileByAccount[bal.account.uuid];
    final isScheduleOnly =
        profile?.repaymentMode == CreditRepaymentMode.scheduleOnly;
    final isRevolvingCc = !isScheduleOnly &&
        isRevolvingCreditCardAccount(bal.account, groupById);
    final isBnplLoan =
        !isRevolvingCc && isBnplOrLoanAccount(bal.account, groupById);
    if (!isRevolvingCc && !isBnplLoan) continue;

    if (isBnplLoan) {
      final hasScheduledDues =
          CreditPaymentReconciler.hasActiveUnpaidOccurrencesForLiability(
        liability: bal.account,
        allAccounts: allBalanceAccounts,
        schedules: schedules,
        occurrences: occurrences,
      );
      if (hasScheduledDues) continue;
      final dueDay = profile?.dueDay ?? bal.account.dueDay;
      String dueIso = currentMonthEndIso;
      if (dueDay != null && dueDay >= 1 && dueDay <= 31) {
        final thisMonthDue =
            clampCalendarDate(todayMidnight.year, todayMidnight.month, dueDay);
        final nextDue = thisMonthDue.isBefore(todayMidnight)
            ? clampCalendarDate(
                todayMidnight.year,
                todayMidnight.month + 1,
                dueDay,
              )
            : thisMonthDue;
        dueIso = formatIsoDate(nextDue);
      }
      existingCardBalancesDue.add(
        ExistingCardBalanceDue(
          accountUuid: bal.account.uuid,
          accountName: bal.account.name,
          dueDate: dueIso,
          amountMinor: bal.balanceMinor,
          currencyCode: bal.account.currencyCode,
          subtitle: 'Unscheduled BNPL / loan balance',
        ),
      );
      continue;
    }

    final unpaidConvertedPrincipal =
        CreditCardCycleCalculator.computeUnbilledInstallmentPrincipal(
      cardAccountUuid: bal.account.uuid,
      currencyCode: bal.account.currencyCode,
      schedules: schedules,
      occurrences: occurrences,
    );
    final revolvingPostedMinor =
        math.max(0, bal.balanceMinor - unpaidConvertedPrincipal);
    if (revolvingPostedMinor <= 0) continue;

    final cardEntriesAsync = ref.watch(
      activityFeedProvider(
        ActivityFilter(
          accountUuid: bal.account.uuid,
          startDate: cardCycleWindowStartIso,
        ),
      ),
    );
    if (cardEntriesAsync.isLoading && !cardEntriesAsync.hasValue) {
      return const AsyncValue.loading();
    }
    final cardEntries =
        cardEntriesAsync.asData?.value ?? const <EntryWithDetails>[];
    final summary = CreditCardCycleCalculator.compute(
      account: bal.account,
      currentBalanceMinor: bal.balanceMinor,
      entries: cardEntries,
      schedules: schedules,
      occurrences: occurrences,
      today: asOfDate,
    );
    if (summary.hasStatementCycle && summary.hasDueDate) {
      final stmtDue =
          math.min(summary.remainingStatementDueMinor, revolvingPostedMinor);
      if (stmtDue > 0) {
        existingCardBalancesDue.add(
          ExistingCardBalanceDue(
            accountUuid: bal.account.uuid,
            accountName: bal.account.name,
            dueDate: summary.dueDate!,
            amountMinor: stmtDue,
            currencyCode: bal.account.currencyCode,
            subtitle: 'Current statement due',
          ),
        );
      }
      final unbilledPortion = revolvingPostedMinor - stmtDue;
      if (unbilledPortion > 0) {
        existingCardBalancesDue.add(
          ExistingCardBalanceDue(
            accountUuid: bal.account.uuid,
            accountName: bal.account.name,
            dueDate: summary.nextCycleDueDate ??
                summary.dueDate ??
                currentMonthEndIso,
            amountMinor: unbilledPortion,
            currencyCode: bal.account.currencyCode,
            subtitle: 'Unbilled charges (next cycle)',
          ),
        );
      }
    } else {
      existingCardBalancesDue.add(
        ExistingCardBalanceDue(
          accountUuid: bal.account.uuid,
          accountName: bal.account.name,
          dueDate: summary.dueDate ?? currentMonthEndIso,
          amountMinor: revolvingPostedMinor,
          currencyCode: bal.account.currencyCode,
          subtitle: 'Existing card balance',
        ),
      );
    }
  }

  final receivedPaydayDates = <String>{
    for (final p in payslips)
      if (p.paydayDate.isNotEmpty) p.paydayDate,
  };

  final effectiveOccurrences = allocations.isEmpty
      ? occurrences
      : [
          for (final occ in occurrences)
            if (occ.status == ScheduleOccurrenceStatus.unpaid)
              () {
                final rem = CreditFacilityCalculator.remainingOccurrenceMinor(
                  occ,
                  allocations,
                );
                if (rem == occ.amountMinor) return occ;
                return occ.copyWith(
                  amountMinor: rem,
                  status: rem == 0
                      ? ScheduleOccurrenceStatus.paid
                      : ScheduleOccurrenceStatus.unpaid,
                );
              }()
            else
              occ,
        ];

  return AsyncValue.data(
    ForecastInputSnapshot(
      asOfDate: asOfDate,
      currencySpec: targetSpec,
      currencies: currencies,
      fxRates: prefs.fxRates,
      ledgerLiquidCashMinor: liquidCashMinor,
      latestCompletedPayslipNetMinor: latestCompletedNetMinor,
      payrollProfile: profiles.firstOrNull,
      activeSchedules: schedules,
      cadences: cadences,
      occurrences: effectiveOccurrences,
      existingCardBalancesDue: existingCardBalancesDue,
      runRate: runRate,
      scenario: scenario,
      adjustments: adjustments,
      receivedPaydayDates: receivedPaydayDates,
      dailyBudgetOverridesMinor: dailyBudgetOverridesMinor,
    ),
  );
});

/// Synchronous, side-effect-free Cash Flow Forecast derived from
/// [forecastInputSnapshotProvider].
final cashFlowForecastProvider = Provider<AsyncValue<ForecastResult>>((ref) {
  return ref
      .watch(forecastInputSnapshotProvider)
      .whenData(CashFlowProjector.project);
});

/// Synchronous, side-effect-free Weekly & Daily Cash Forecast derived directly
/// from [cashFlowForecastProvider], [projectionScenarioProvider], and
/// [appPreferencesProvider] so month-end balances reconcile 100% with the
/// monthly Cash Forecast while exposing intra-month dips and true weekly/daily
/// safe limits.
final granularCashForecastProvider =
    Provider<AsyncValue<GranularForecastResult>>((ref) {
  final monthlyAsync = ref.watch(cashFlowForecastProvider);
  final scenario =
      ref.watch(projectionScenarioProvider).asData?.value ??
          const ProjectionScenario();
  final prefs =
      ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

  return monthlyAsync.whenData(
    (monthly) => GranularCashForecastProjector.projectFromMonthly(
      monthly: monthly,
      scenario: scenario,
      weekStartDay: prefs.weekStartDay,
      appDailyLimitMinor: prefs.dailySpendLimitMinor,
    ),
  );
});

/// Projection-based Daily Limit suggestion (recalculated per 5:00 AM budget
/// cycle) plus current Weekly & Monthly projection-derived budget progress.
final dailyBudgetSuggestionProvider =
    Provider<AsyncValue<DailyBudgetSuggestion>>((ref) {
  final granularAsync = ref.watch(granularCashForecastProvider);
  final prefs =
      ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
  ref.watch(currentLocalDateProvider);
  ref.watch(currentBudgetCycleDateProvider);

  final now = DateTime.now();
  final cycleDate = DailyBudgetDateKey.activeDate(
    now,
    resetHour: prefs.dailyLimitResetHour,
  );
  final cycleIso = DailyBudgetDateKey.calendarIso(cycleDate);
  final weekStart = ReportCalculator.startOfWeek(
    cycleDate,
    weekStartDay: prefs.weekStartDay,
  );
  final weekEnd = addCalendarDays(weekStart, 6);
  final monthStart = DateTime(cycleDate.year, cycleDate.month, 1);
  final monthEnd = DateTime(cycleDate.year, cycleDate.month + 1, 0);

  // Use the canonical active cycle spend range `[activeCycleIso .. todayIso]`
  // so expenses logged during 12:00 AM–4:59 AM (posted on calendar `todayIso`)
  // count immediately against `activeCycleIso`'s locked budget without altering
  // posted ledger dates.
  final activeSpendRange = DailyBudgetDateKey.activeSpendRange(
    now,
    resetHour: prefs.dailyLimitResetHour,
  );
  final todaySpend = ref
      .watch(dailySpendProvider(activeSpendRange))
      .asData
      ?.value;
  final todayBudgetRecord = ref
      .watch(
        dailyBudgetMapProvider(
          DateRange(startDate: cycleIso, endDate: cycleIso),
        ),
      )
      .asData
      ?.value[cycleIso];
  final weekSpend = ref
      .watch(
        dailySpendProvider(
          DateRange(
            startDate: formatIsoDate(weekStart),
            endDate: formatIsoDate(weekEnd),
          ),
        ),
      )
      .asData
      ?.value;
  final monthSpend = ref
      .watch(
        dailySpendProvider(
          DateRange(
            startDate: formatIsoDate(monthStart),
            endDate: formatIsoDate(monthEnd),
          ),
        ),
      )
      .asData
      ?.value;

  return granularAsync.whenData(
    (granular) => DailyBudgetAdvisor.compute(
      granular: granular,
      prefs: prefs,
      now: now,
      spentTodayMinor: todaySpend?.totalMinor ?? 0,
      spentThisWeekMinor: weekSpend?.totalMinor ?? 0,
      spentThisMonthMinor: monthSpend?.totalMinor ?? 0,
      todayRecord: todayBudgetRecord,
    ),
  );
});

/// Posted, non-reversed debt payment transfers for a liability account that are
/// not yet linked to any `ScheduleOccurrence`.
final unlinkedDebtPaymentsForLiabilityProvider = Provider.family<
    List<UnlinkedPostedDebtPayment>,
    ({
      String liabilityAccountUuid,
      String currencyCode,
      int? targetAmountMinor,
      String? referenceDateIso,
    })>((ref, arg) {
  final accounts =
      ref.watch(accountsProvider).asData?.value ?? const <LedgerAccount>[];
  final occurrences = ref.watch(allScheduleOccurrencesProvider).asData?.value ??
      const <ScheduleOccurrence>[];
  List<EntryWithDetails> entries = const [];
  try {
    entries = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(
                  accountUuid: arg.liabilityAccountUuid,
                  limit: 120,
                ),
              ),
            )
            .asData
            ?.value ??
        const <EntryWithDetails>[];
  } catch (_) {
    entries = const [];
  }
  return CreditPaymentReconciler.findUnlinkedPostedDebtPayments(
    liabilityAccountUuid: arg.liabilityAccountUuid,
    currencyCode: arg.currencyCode,
    allAccounts: accounts,
    entries: entries,
    allOccurrences: occurrences,
    targetAmountMinor: arg.targetAmountMinor,
    referenceDateIso: arg.referenceDateIso,
  );
});

/// Surfaces active `ScheduleKind.installment` schedules whose unpaid principal
/// exceeds the linked liability account's actual posted ledger balance (or
/// active installment schedules not yet linked to a liability account), without
/// silently capping projected outflows in Cash Forecast.
final creditScheduleDriftProvider = Provider<List<CreditScheduleDriftItem>>(
  (ref) {
    final balances = ref.watch(accountBalancesProvider).asData?.value ??
        const <AccountBalance>[];
    final groups =
        ref.watch(accountGroupsProvider).asData?.value ?? const <AccountGroup>[];
    final accounts =
        ref.watch(accountsProvider).asData?.value ?? const <LedgerAccount>[];
    final schedules =
        ref.watch(schedulesProvider).asData?.value ?? const <LedgerSchedule>[];
    final occurrences = ref.watch(allScheduleOccurrencesProvider).asData?.value ??
        const <ScheduleOccurrence>[];
    if (schedules.isEmpty || occurrences.isEmpty) return const [];

    final groupById = {for (final g in groups) g.uuid: g};
    final effectiveAccounts = accounts.isNotEmpty
        ? accounts
        : <LedgerAccount>[for (final b in balances) b.account];
    final initialDrift = CreditPaymentReconciler.detectScheduleLedgerDrift(
      balances: balances,
      groupById: groupById,
      allAccounts: effectiveAccounts,
      schedules: schedules,
      occurrences: occurrences,
    );
    if (initialDrift.isEmpty) return const [];

    final unlinkedByLiability = <String, List<UnlinkedPostedDebtPayment>>{};
    for (final item in initialDrift) {
      final liabUuid =
          item.liabilityAccountUuid ?? item.suggestedLiabilityAccountUuid;
      if (liabUuid == null || unlinkedByLiability.containsKey(liabUuid)) {
        continue;
      }
      List<EntryWithDetails> entries = const [];
      try {
        entries = ref
                .watch(
                  activityFeedProvider(
                    ActivityFilter(
                      accountUuid: liabUuid,
                      limit: 120,
                    ),
                  ),
                )
                .asData
                ?.value ??
            const <EntryWithDetails>[];
      } catch (_) {
        entries = const [];
      }
      final unlinked = CreditPaymentReconciler.findUnlinkedPostedDebtPayments(
        liabilityAccountUuid: liabUuid,
        currencyCode: item.currencyCode,
        allAccounts: effectiveAccounts,
        entries: entries,
        allOccurrences: occurrences,
        targetAmountMinor: item.unpaidOccurrences.firstOrNull?.amountMinor,
        referenceDateIso: item.unpaidOccurrences.firstOrNull?.dueDate,
      );
      if (unlinked.isNotEmpty) {
        unlinkedByLiability[liabUuid] = unlinked;
      }
    }

    return CreditPaymentReconciler.detectScheduleLedgerDrift(
      balances: balances,
      groupById: groupById,
      allAccounts: effectiveAccounts,
      schedules: schedules,
      occurrences: occurrences,
      unlinkedPaymentsByLiability: unlinkedByLiability,
    );
  },
);

/// Repository provider for `credit_profiles` (overridden by mobile & web).
final creditProfileRepositoryProvider = Provider<CreditProfileRepository>(
  (ref) => const NoopCreditProfileRepository(),
);

/// Repository provider for `occurrence_allocations` (overridden by mobile & web).
final occurrenceAllocationRepositoryProvider =
    Provider<OccurrenceAllocationRepository>(
  (ref) => const NoopOccurrenceAllocationRepository(),
);

/// Repository provider for `credit_limit_history` (overridden by mobile & web).
final creditLimitHistoryRepositoryProvider =
    Provider<CreditLimitHistoryRepository>(
  (ref) => const NoopCreditLimitHistoryRepository(),
);

/// Live stream of credit limit adjustment history for a single liability account.
final creditLimitHistoryProvider =
    StreamProvider.family<List<CreditLimitHistoryEntry>, String>(
  (ref, accountUuid) =>
      ref.watch(creditLimitHistoryRepositoryProvider).watchForAccount(accountUuid),
);

/// Live stream of all active `credit_profiles`.
final creditProfilesProvider = StreamProvider<List<CreditProfile>>(
  (ref) => ref.watch(creditProfileRepositoryProvider).watchAll(),
);

/// Live stream of all active `occurrence_allocations`.
final occurrenceAllocationsProvider =
    StreamProvider<List<OccurrenceAllocation>>(
  (ref) => ref.watch(occurrenceAllocationRepositoryProvider).watchAll(),
);

/// Dynamically derived [CreditFacilitySummary] for a single liability account.
final creditFacilitySummaryProvider =
    Provider.family<CreditFacilitySummary?, String>((ref, accountUuid) {
  final balances = ref.watch(accountBalancesProvider).asData?.value;
  if (balances == null) return null;
  final bal =
      balances.where((b) => b.account.uuid == accountUuid).firstOrNull;
  if (bal == null || bal.account.nature != AccountNature.liability) {
    return null;
  }
  final profiles =
      ref.watch(creditProfilesProvider).asData?.value ?? const <CreditProfile>[];
  final profile =
      profiles.where((p) => p.accountUuid == accountUuid).firstOrNull;
  final schedules =
      ref.watch(schedulesProvider).asData?.value ?? const <LedgerSchedule>[];
  final occurrences =
      ref.watch(allScheduleOccurrencesProvider).asData?.value ??
          const <ScheduleOccurrence>[];
  final allocations = ref.watch(occurrenceAllocationsProvider).asData?.value ??
      const <OccurrenceAllocation>[];
  final todayIso = ref.watch(currentLocalDateProvider);
  final today = parseIsoDate(todayIso) ?? DateTime.now();
  final windowStart =
      formatIsoDate(DateTime(today.year, today.month - 2, today.day));
  final entries = ref
          .watch(
            activityFeedProvider(
              ActivityFilter(accountUuid: accountUuid, startDate: windowStart),
            ),
          )
          .asData
          ?.value ??
      const <EntryWithDetails>[];

  return CreditFacilityCalculator.compute(
    account: bal.account,
    profile: profile,
    currentBalanceMinor: bal.balanceMinor,
    entries: entries,
    schedules: schedules,
    occurrences: occurrences,
    allocations: allocations,
    today: today,
  );
});
