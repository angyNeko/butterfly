// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:butterfly_core/core.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

class _CapturingDailyBudgetRepo extends NoopDailyBudgetRepository {
  List<DailyBudgetProjectionSnapshot> lastSnapshots = const [];
  String? lastActiveTodayIso;

  @override
  Future<void> upsertProjectionSnapshots(
    List<DailyBudgetProjectionSnapshot> snapshots, {
    required String activeTodayIso,
  }) async {
    lastSnapshots = List<DailyBudgetProjectionSnapshot>.unmodifiable(snapshots);
    lastActiveTodayIso = activeTodayIso;
  }
}

class _StubForecastRepo implements ForecastRepository {
  ProjectionScenario _scenario;
  int saveCount = 0;

  _StubForecastRepo(this._scenario);

  @override
  Stream<ProjectionScenario> watchScenario() => Stream.value(_scenario);

  @override
  Future<void> saveScenario(ProjectionScenario scenario) async {
    _scenario = scenario;
    saveCount++;
  }

  @override
  Stream<List<ProjectionAdjustment>> watchAdjustments({
    String scenarioUuid = ProjectionScenario.defaultUuid,
  }) =>
      Stream.value(const <ProjectionAdjustment>[]);

  @override
  Future<void> upsertAdjustment(ProjectionAdjustment adjustment) async {}

  @override
  Future<void> toggleAdjustment(String uuid, bool enabled) async {}

  @override
  Future<void> deleteAdjustment(String uuid) async {}
}

void main() {
  group('Forecast snapshot cold-start gate, Day-0 parity & 90-day horizon', () {
    test(
      'Regression #1: cashFlowForecastProvider stays AsyncLoading until schedules & occurrences streams emit (prevents partial cold-start snapshots)',
      () async {
        final balancesCtrl = StreamController<List<AccountBalance>>.broadcast();
        final schedulesCtrl = StreamController<List<LedgerSchedule>>.broadcast();
        final occurrencesCtrl =
            StreamController<List<ScheduleOccurrence>>.broadcast();
        addTearDown(() async {
          await balancesCtrl.close();
          await schedulesCtrl.close();
          await occurrencesCtrl.close();
        });

        const cashGroup = AccountGroup(
          uuid: 'grp-cash',
          name: 'Cash',
          nature: AccountNature.asset,
        );
        const cashAcc = LedgerAccount(
          uuid: 'acc-cash',
          accountGroupUuid: 'grp-cash',
          name: 'Cash',
          nature: AccountNature.asset,
          currencyCode: 'PHP',
        );
        const scenario = ProjectionScenario(
          horizonMonths: 3,
          variableMode: VariableSpendMode.flatDaily,
          flatDailyCapMinor: 50000,
        );

        final billDueDate = formatIsoDate(addCalendarDays(DateTime.now(), 15));

        final container = ProviderContainer(
          overrides: [
            accountBalancesProvider.overrideWith((ref) => balancesCtrl.stream),
            accountGroupsProvider.overrideWith(
              (ref) => Stream.value(const [cashGroup]),
            ),
            currenciesProvider.overrideWith(
              (ref) => Stream.value(const [
                CurrencyRecord(
                  uuid: 'c-php',
                  code: 'PHP',
                  symbol: '₱',
                  isDefault: true,
                ),
              ]),
            ),
            appPreferencesProvider.overrideWith(
              (ref) => Stream.value(const AppPreferences()),
            ),
            payslipsProvider.overrideWith((ref) => Stream.value(const [])),
            payrollProfilesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            schedulesProvider.overrideWith((ref) => schedulesCtrl.stream),
            scheduleCadencesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            allScheduleOccurrencesProvider.overrideWith(
              (ref) => occurrencesCtrl.stream,
            ),
            projectionScenarioProvider.overrideWith(
              (ref) => Stream.value(scenario),
            ),
            projectionAdjustmentsProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            variableSpendRunRateProvider(scenario.lookbackDays).overrideWith(
              (ref) => Stream.value(VariableSpendRunRate.empty),
            ),
          ],
        );
        addTearDown(container.dispose);

        final dataCompleter = Completer<ForecastResult>();
        final sub = container.listen(cashFlowForecastProvider, (_, next) {
          if (next is AsyncData<ForecastResult> && !dataCompleter.isCompleted) {
            dataCompleter.complete(next.value);
          }
        });
        addTearDown(sub.close);

        // Emit balances FIRST while schedules & occurrences are still loading.
        balancesCtrl.add(const [
          AccountBalance(account: cashAcc, balanceMinor: 5000000),
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // MUST remain loading so cold-start snapshotting cannot capture a
        // partial forecast missing bills/schedules!
        expect(container.read(cashFlowForecastProvider).isLoading, isTrue);
        expect(dataCompleter.isCompleted, isFalse);

        // Now resolve schedules & occurrences with a ₱25,825.43 unpaid bill.
        schedulesCtrl.add([
          LedgerSchedule(
            uuid: 'sched-bill',
            name: 'Big Bill',
            kind: ScheduleKind.bill,
            timingMode: ScheduleTimingMode.oneTime,
            nextRunDate: billDueDate,
            templateJson: '{"kind":"bill","amountMinor":2582543}',
            active: true,
          ),
        ]);
        occurrencesCtrl.add([
          ScheduleOccurrence(
            uuid: 'occ-bill',
            scheduleUuid: 'sched-bill',
            sequence: 1,
            dueDate: billDueDate,
            amountMinor: 2582543,
            currencyCode: 'PHP',
            status: ScheduleOccurrenceStatus.unpaid,
          ),
        ]);

        final result = await dataCompleter.future.timeout(
          const Duration(seconds: 2),
        );
        final totalFixedBills = result.buckets.fold<int>(
          0,
          (sum, b) => sum + b.fixedBillsMinor,
        );
        expect(totalFixedBills, 2582543);
      },
    );

    test(
      'Regression #2: Day-0 projection snapshot uses scenario weekday rate when unconfirmed and explicit budget once confirmed',
      () {
        final monDec28 = DateTime(2026, 12, 28, 12, 0); // Monday (quiet day)
        const scenario = ProjectionScenario(
          horizonMonths: 3,
          variableMode: VariableSpendMode.weekdaySplit,
          highDayCapMinor: 70000,
          lowDayCapMinor: 20000,
          highSpendWeekdays: {2, 3, 4, 5}, // Tue-Fri busy; Sat-Mon quiet
        );
        final monthly = CashFlowProjector.project(
          ForecastInputSnapshot(
            asOfDate: monDec28,
            ledgerLiquidCashMinor: 4411321,
            scenario: scenario,
          ),
        );
        final granular = GranularCashForecastProjector.projectFromMonthly(
          monthly: monthly,
          scenario: scenario,
        );
        // Flat AppPreferences.dailySpendLimitMinor = ₱700, no weekday caps set.
        const unconfirmedPrefs = AppPreferences(
          dailySpendLimitMinor: 70000,
          dailyLimitResetHour: 5,
        );

        final unconfirmedSuggestion = DailyBudgetAdvisor.compute(
          granular: granular,
          prefs: unconfirmedPrefs,
          now: monDec28,
          spentTodayMinor: 0,
          spentThisWeekMinor: 0,
          spentThisMonthMinor: 0,
        );
        final unconfirmedSnaps = ForecastActions.buildProjectionSnapshots(
          granular: granular,
          prefs: unconfirmedPrefs,
          suggestion: unconfirmedSuggestion,
          now: monDec28,
        );
        // Unconfirmed quiet Monday Day-0 projection aligns with scenario (₱200),
        // matching all future quiet days instead of diverging to flat ₱700.
        expect(unconfirmedSnaps.first.date, '2026-12-28');
        expect(unconfirmedSnaps.first.projectedSpendMinor, 20000);

        // Once today is explicitly overridden to ₱350, Day-0 uses ₱350.
        final confirmedRecord = DailyBudgetDay(
          uuid: '2026-12-28_PHP',
          date: '2026-12-28',
          currencyCode: 'PHP',
          budgetMinor: 35000,
          userLimitMinor: 70000,
          budgetSource: DailyBudgetSource.manualOverride,
        );
        final confirmedSuggestion = DailyBudgetAdvisor.compute(
          granular: granular,
          prefs: unconfirmedPrefs,
          now: monDec28,
          spentTodayMinor: 0,
          spentThisWeekMinor: 0,
          spentThisMonthMinor: 0,
          todayRecord: confirmedRecord,
        );
        final confirmedSnaps = ForecastActions.buildProjectionSnapshots(
          granular: granular,
          prefs: unconfirmedPrefs,
          suggestion: confirmedSuggestion,
          now: monDec28,
        );
        expect(confirmedSnaps.first.projectedSpendMinor, 35000);
      },
    );

    test(
      'Regression #3: snapshotCurrentProjection under 3M scenario near month-end snapshots full today + 90 days (91 rows) without mutating saved 3M scenario',
      () async {
        final dec28 = DateTime(2026, 12, 28, 12, 0);
        const threeMonthScenario = ProjectionScenario(
          horizonMonths: 3, // Dec, Jan, Feb -> only 63 days from Dec 28!
          variableMode: VariableSpendMode.flatDaily,
          flatDailyCapMinor: 50000,
        );
        final forecastRepo = _StubForecastRepo(threeMonthScenario);
        final capturingBudgetRepo = _CapturingDailyBudgetRepo();

        const cashGroup = AccountGroup(
          uuid: 'grp-cash',
          name: 'Cash',
          nature: AccountNature.asset,
        );
        const cashAcc = LedgerAccount(
          uuid: 'acc-cash',
          accountGroupUuid: 'grp-cash',
          name: 'Cash',
          nature: AccountNature.asset,
          currencyCode: 'PHP',
        );

        final container = ProviderContainer(
          overrides: [
            forecastRepositoryProvider.overrideWithValue(forecastRepo),
            dailyBudgetRepositoryProvider.overrideWithValue(capturingBudgetRepo),
            accountBalancesProvider.overrideWith(
              (ref) => Stream.value(const [
                AccountBalance(account: cashAcc, balanceMinor: 5000000),
              ]),
            ),
            accountGroupsProvider.overrideWith(
              (ref) => Stream.value(const [cashGroup]),
            ),
            currenciesProvider.overrideWith(
              (ref) => Stream.value(const [
                CurrencyRecord(
                  uuid: 'c-php',
                  code: 'PHP',
                  symbol: '₱',
                  isDefault: true,
                ),
              ]),
            ),
            appPreferencesProvider.overrideWith(
              (ref) => Stream.value(const AppPreferences()),
            ),
            payslipsProvider.overrideWith((ref) => Stream.value(const [])),
            payrollProfilesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            schedulesProvider.overrideWith((ref) => Stream.value(const [])),
            scheduleCadencesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            allScheduleOccurrencesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            projectionAdjustmentsProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            variableSpendRunRateProvider(threeMonthScenario.lookbackDays)
                .overrideWith(
              (ref) => Stream.value(VariableSpendRunRate.empty),
            ),
            currentLocalDateProvider.overrideWith(
              () => _FixedDateNotifier('2026-12-28'),
            ),
            currentBudgetCycleDateProvider.overrideWith(
              () => _FixedBudgetCycleNotifier('2026-12-28'),
            ),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(granularCashForecastProvider, (_, _) {});
        addTearDown(sub.close);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // UI granular forecast still respects 3M (ends 2027-02-28 = 62 future days).
        final uiGranular = container.read(granularCashForecastProvider).value!;
        expect(uiGranular.days.last.isoDate, '2027-02-28');

        // Snapshot covers FULL today + 90 days (91 rows: 2026-12-28 .. 2027-03-28)!
        await container
            .read(forecastActionsProvider)
            .snapshotCurrentProjection(nowOverride: dec28);

        expect(capturingBudgetRepo.lastActiveTodayIso, '2026-12-28');
        expect(capturingBudgetRepo.lastSnapshots, hasLength(91));
        expect(capturingBudgetRepo.lastSnapshots.first.date, '2026-12-28');
        expect(capturingBudgetRepo.lastSnapshots.last.date, '2027-03-28');
        // Saved 3M scenario was NEVER mutated.
        expect(forecastRepo.saveCount, 0);
      },
    );

    test(
      'Decision #2 & #3: unscheduled BNPL projects, excess schedules stay un-capped with drift warning, and converted CC installments are not double-counted',
      () async {
        const cashGroup = AccountGroup(
          uuid: 'g-cash',
          name: 'Cash',
          nature: AccountNature.asset,
        );
        const ccGroup = AccountGroup(
          uuid: 'g-cc',
          name: 'Credit Card',
          nature: AccountNature.liability,
        );
        const bnplGroup = AccountGroup(
          uuid: 'g-bnpl',
          name: 'BNPL & Loans',
          nature: AccountNature.liability,
        );
        const cashAcc = LedgerAccount(
          uuid: 'acc-cash',
          accountGroupUuid: 'g-cash',
          name: 'Cash',
          nature: AccountNature.asset,
          currencyCode: 'PHP',
        );
        const luvit = LedgerAccount(
          uuid: 'acc-luvit',
          accountGroupUuid: 'g-bnpl',
          name: 'Luvit',
          nature: AccountNature.liability,
          currencyCode: 'PHP',
          dueDay: 15,
        );
        const lazPay = LedgerAccount(
          uuid: 'acc-laz',
          accountGroupUuid: 'g-bnpl',
          name: 'LazPayLater',
          nature: AccountNature.liability,
          currencyCode: 'PHP',
        );
        const cc = LedgerAccount(
          uuid: 'acc-cc',
          accountGroupUuid: 'g-cc',
          name: 'BPI Visa',
          nature: AccountNature.liability,
          currencyCode: 'PHP',
          creditLimitMinor: 10000000,
        );
        final lazSched = LedgerSchedule(
          uuid: 's-laz',
          name: 'LazPayLater',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: lazPay.uuid,
          nextRunDate: '2027-01-16',
          templateJson: ScheduleTemplate(
            amountMinor: 1000000,
            currencyCode: 'PHP',
            liabilityAccountUuid: lazPay.uuid,
          ).toJsonString(),
        );
        final ccSched = LedgerSchedule(
          uuid: 's-cc',
          name: 'Phone Installment',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: cc.uuid,
          nextRunDate: '2027-01-20',
          templateJson: ScheduleTemplate(
            amountMinor: 400000,
            currencyCode: 'PHP',
            liabilityAccountUuid: cc.uuid,
          ).toJsonString(),
        );
        const occs = [
          // LazPayLater schedule (₱10,000) exceeds ledger balance (₱2,000) — must stay un-capped!
          ScheduleOccurrence(
            uuid: 'o-laz',
            scheduleUuid: 's-laz',
            sequence: 1,
            dueDate: '2027-01-16',
            amountMinor: 1000000,
            currencyCode: 'PHP',
          ),
          // CC converted installment (₱4,000 unpaid) out of ₱10,000 posted CC balance
          ScheduleOccurrence(
            uuid: 'o-cc',
            scheduleUuid: 's-cc',
            sequence: 1,
            dueDate: '2027-01-20',
            amountMinor: 400000,
            principalMinor: 400000,
            currencyCode: 'PHP',
          ),
        ];
        final balances = const [
          AccountBalance(account: cashAcc, balanceMinor: 5000000),
          AccountBalance(account: luvit, balanceMinor: 612901),
          AccountBalance(account: lazPay, balanceMinor: 200000),
          AccountBalance(account: cc, balanceMinor: 1000000),
        ];

        final container = ProviderContainer(
          overrides: [
            accountBalancesProvider.overrideWith((ref) => Stream.value(balances)),
            accountGroupsProvider.overrideWith(
              (ref) => Stream.value(const [cashGroup, ccGroup, bnplGroup]),
            ),
            accountsProvider.overrideWith(
              (ref) => Stream.value(const [cashAcc, luvit, lazPay, cc]),
            ),
            currenciesProvider.overrideWith(
              (ref) => Stream.value(const [
                CurrencyRecord(
                  uuid: 'c-php',
                  code: 'PHP',
                  symbol: '₱',
                  isDefault: true,
                ),
              ]),
            ),
            appPreferencesProvider.overrideWith(
              (ref) => Stream.value(const AppPreferences()),
            ),
            payslipsProvider.overrideWith((ref) => Stream.value(const [])),
            payrollProfilesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            schedulesProvider.overrideWith(
              (ref) => Stream.value([lazSched, ccSched]),
            ),
            scheduleCadencesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            allScheduleOccurrencesProvider.overrideWith(
              (ref) => Stream.value(occs),
            ),
            projectionScenarioProvider.overrideWith(
              (ref) => Stream.value(const ProjectionScenario(horizonMonths: 3)),
            ),
            projectionAdjustmentsProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            variableSpendRunRateProvider(30).overrideWith(
              (ref) => Stream.value(VariableSpendRunRate.empty),
            ),
            activityFeedProvider(
              const ActivityFilter(
                accountUuid: 'acc-cc',
                startDate: '2026-10-18',
              ),
            ).overrideWith((ref) => Stream.value(const [])),
            activityFeedProvider(
              const ActivityFilter(
                accountUuid: 'acc-laz',
                limit: 120,
              ),
            ).overrideWith((ref) => Stream.value(const [])),
            currentLocalDateProvider.overrideWith(
              () => _FixedDateNotifier('2027-01-01'),
            ),
            currentBudgetCycleDateProvider.overrideWith(
              () => _FixedBudgetCycleNotifier('2027-01-01'),
            ),
          ],
        );
        addTearDown(container.dispose);

        final snapCompleter = Completer<ForecastInputSnapshot>();
        final sub = container.listen(forecastInputSnapshotProvider, (_, next) {
          if (next is AsyncData<ForecastInputSnapshot> &&
              !snapCompleter.isCompleted) {
            snapCompleter.complete(next.value);
          }
        });
        addTearDown(sub.close);
        final snap = await snapCompleter.future.timeout(
          const Duration(seconds: 2),
        );

        // Decision #2a: Unscheduled Luvit (₱6,129.01) projects on dueDay 2027-01-15.
        final luvitDue = snap.existingCardBalancesDue
            .where((d) => d.accountUuid == luvit.uuid)
            .single;
        expect(luvitDue.amountMinor, 612901);
        expect(luvitDue.dueDate, '2027-01-15');

        // Scheduled LazPayLater must NOT also appear in existingCardBalancesDue.
        expect(
          snap.existingCardBalancesDue.where((d) => d.accountUuid == lazPay.uuid),
          isEmpty,
        );

        // Decision #3: CC existingCardBalancesDue deducts ₱4,000 unpaid converted installment principal -> ₱6,000.
        final ccDue = snap.existingCardBalancesDue
            .where((d) => d.accountUuid == cc.uuid)
            .single;
        expect(ccDue.amountMinor, 600000);

        // Decision #2b: Drift provider surfaces LazPayLater mismatch without capping forecast.
        final drift = container.read(creditScheduleDriftProvider);
        expect(drift, hasLength(1));
        expect(drift.single.liabilityAccountUuid, lazPay.uuid);
        expect(drift.single.excessScheduledPrincipalMinor, 800000);
      },
    );

    test(
      'unlinked installment schedule matching a BNPL account is NOT double-counted as unscheduled balance while staying in drift provider',
      () async {
        const cashGroup = AccountGroup(
          uuid: 'g-cash',
          name: 'Cash',
          nature: AccountNature.asset,
        );
        const bnplGroup = AccountGroup(
          uuid: 'g-bnpl',
          name: 'BNPL & Loans',
          nature: AccountNature.liability,
        );
        const cash = LedgerAccount(
          uuid: 'a-cash',
          accountGroupUuid: 'g-cash',
          currencyCode: 'PHP',
          name: 'Cash',
          nature: AccountNature.asset,
        );
        const lazPay = LedgerAccount(
          uuid: 'a-laz',
          accountGroupUuid: 'g-bnpl',
          currencyCode: 'PHP',
          name: 'LazPayLater',
          nature: AccountNature.liability,
        );
        const luvit = LedgerAccount(
          uuid: 'a-luvit',
          accountGroupUuid: 'g-bnpl',
          currencyCode: 'PHP',
          name: 'Luvit',
          nature: AccountNature.liability,
          dueDay: 30,
        );

        // Unlinked LazPayLater schedule (liabilityAccountUuid == null, accountUuid == null).
        final unlinkedLazSched = LedgerSchedule(
          uuid: 's-laz-unlinked',
          name: 'LazPayLater',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          nextRunDate: '2027-01-16',
          remainingCycles: 1,
          templateJson: const ScheduleTemplate(
            amountMinor: 694253,
            currencyCode: 'PHP',
          ).toJsonString(),
        );
        const lazOcc = ScheduleOccurrence(
          uuid: 'occ-laz-unlinked',
          scheduleUuid: 's-laz-unlinked',
          sequence: 1,
          dueDate: '2027-01-16',
          amountMinor: 694253,
          principalMinor: 694253,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        );

        final container = ProviderContainer(
          overrides: [
            accountBalancesProvider.overrideWith(
              (ref) => Stream.value(const [
                AccountBalance(account: cash, balanceMinor: 4213424),
                AccountBalance(account: lazPay, balanceMinor: 798519),
                AccountBalance(account: luvit, balanceMinor: 612901),
              ]),
            ),
            accountsProvider.overrideWith(
              (ref) => Stream.value(const [cash, lazPay, luvit]),
            ),
            accountGroupsProvider.overrideWith(
              (ref) => Stream.value(const [cashGroup, bnplGroup]),
            ),
            currenciesProvider.overrideWith(
              (ref) => Stream.value(const [
                CurrencyRecord(
                  uuid: 'c-php',
                  code: 'PHP',
                  symbol: '₱',
                  isDefault: true,
                ),
              ]),
            ),
            appPreferencesProvider.overrideWith(
              (ref) => Stream.value(const AppPreferences()),
            ),
            payslipsProvider.overrideWith((ref) => Stream.value(const [])),
            payrollProfilesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            schedulesProvider.overrideWith(
              (ref) => Stream.value([unlinkedLazSched]),
            ),
            allScheduleOccurrencesProvider.overrideWith(
              (ref) => Stream.value(const [lazOcc]),
            ),
            scheduleCadencesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            projectionScenarioProvider.overrideWith(
              (ref) => Stream.value(const ProjectionScenario()),
            ),
            projectionAdjustmentsProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            variableSpendRunRateProvider(30).overrideWith(
              (ref) => Stream.value(VariableSpendRunRate.empty),
            ),
            activityFeedProvider(
              const ActivityFilter(
                accountUuid: 'a-laz',
                limit: 120,
              ),
            ).overrideWith((ref) => Stream.value(const [])),
            currentLocalDateProvider.overrideWith(
              () => _FixedDateNotifier('2027-01-02'),
            ),
            currentBudgetCycleDateProvider.overrideWith(
              () => _FixedBudgetCycleNotifier('2027-01-02'),
            ),
          ],
        );
        addTearDown(container.dispose);

        final snapCompleter = Completer<ForecastInputSnapshot>();
        final sub = container.listen(forecastInputSnapshotProvider, (_, next) {
          if (next is AsyncData<ForecastInputSnapshot> &&
              !snapCompleter.isCompleted) {
            snapCompleter.complete(next.value);
          }
        });
        addTearDown(sub.close);
        final snap = await snapCompleter.future.timeout(
          const Duration(seconds: 2),
        );

        // LazPayLater must NOT be double-counted as an unscheduled BNPL balance.
        expect(
          snap.existingCardBalancesDue.where((d) => d.accountUuid == lazPay.uuid),
          isEmpty,
        );
        // Luvit still has no matching schedule, so it stays projected.
        final luvitDue = snap.existingCardBalancesDue
            .where((d) => d.accountUuid == luvit.uuid)
            .single;
        expect(luvitDue.amountMinor, 612901);

        // Drift provider still flags the unlinked LazPayLater schedule with suggested account.
        final drift = container.read(creditScheduleDriftProvider);
        expect(drift, hasLength(1));
        expect(drift.single.isUnlinkedSchedule, isTrue);
        expect(drift.single.suggestedLiabilityAccountUuid, lazPay.uuid);
        expect(drift.single.suggestedLiabilityAccountName, 'LazPayLater');
        expect(drift.single.ledgerBalanceMinor, 798519);
      },
    );

    test(
      'reclassifying a BNPL & Loans account with active schedules to Credit Card preserves forecast math without double-counting',
      () async {
        const ccGroup = AccountGroup(
          uuid: 'grp-cc',
          name: 'Credit Card',
          nature: AccountNature.liability,
        );
        // Previously BNPL & Loans (no statementDay, only dueDay: 11), now moved to Credit Card.
        const atomeAsCard = LedgerAccount(
          uuid: 'liab-atome',
          accountGroupUuid: 'grp-cc',
          currencyCode: 'PHP',
          name: 'Atome',
          nature: AccountNature.liability,
          dueDay: 11,
        );
        const wallet = LedgerAccount(
          uuid: 'asset-maya',
          accountGroupUuid: 'grp-ewallet',
          currencyCode: 'PHP',
          name: 'Maya Wallet',
          nature: AccountNature.asset,
        );

        final sched = LedgerSchedule(
          uuid: 's-atome',
          name: 'Atome Auto Installment',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: atomeAsCard.uuid,
          nextRunDate: '2027-02-11',
          remainingCycles: 1,
          templateJson: ScheduleTemplate(
            amountMinor: 200000,
            currencyCode: 'PHP',
            liabilityAccountUuid: atomeAsCard.uuid,
          ).toJsonString(),
        );
        const occ = ScheduleOccurrence(
          uuid: 'o-atome-1',
          scheduleUuid: 's-atome',
          sequence: 1,
          dueDate: '2027-02-11',
          amountMinor: 200000,
          principalMinor: 200000,
          currencyCode: 'PHP',
        );

        final container = ProviderContainer(
          overrides: [
            currentLocalDateProvider.overrideWith(
              () => _FixedDateNotifier('2027-01-02'),
            ),
            currentBudgetCycleDateProvider.overrideWith(
              () => _FixedBudgetCycleNotifier('2027-01-02'),
            ),
            accountGroupsProvider.overrideWith(
              (ref) => Stream.value(const [ccGroup]),
            ),
            accountBalancesProvider.overrideWith(
              (ref) => Stream.value(const [
                AccountBalance(account: wallet, balanceMinor: 1000000),
                // Total owed ₱3,500.00: ₱2,000.00 in active installment + ₱1,500.00 revolving
                AccountBalance(account: atomeAsCard, balanceMinor: 350000),
              ]),
            ),
            accountsProvider.overrideWith(
              (ref) => Stream.value(const [wallet, atomeAsCard]),
            ),
            currenciesProvider.overrideWith(
              (ref) => Stream.value(const [
                CurrencyRecord(
                  uuid: 'c-php',
                  code: 'PHP',
                  symbol: '₱',
                  isDefault: true,
                ),
              ]),
            ),
            appPreferencesProvider.overrideWith(
              (ref) => Stream.value(const AppPreferences()),
            ),
            payslipsProvider.overrideWith((ref) => Stream.value(const [])),
            payrollProfilesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            schedulesProvider.overrideWith((ref) => Stream.value([sched])),
            allScheduleOccurrencesProvider.overrideWith(
              (ref) => Stream.value(const [occ]),
            ),
            scheduleCadencesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            projectionScenarioProvider.overrideWith(
              (ref) => Stream.value(const ProjectionScenario()),
            ),
            projectionAdjustmentsProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            variableSpendRunRateProvider(30).overrideWith(
              (ref) => Stream.value(VariableSpendRunRate.empty),
            ),
            activityFeedProvider.overrideWith(
              (ref, _) => Stream.value(const <EntryWithDetails>[]),
            ),
          ],
        );
        addTearDown(container.dispose);

        final snapCompleter = Completer<ForecastInputSnapshot>();
        final sub = container.listen(forecastInputSnapshotProvider, (_, next) {
          if (next is AsyncData<ForecastInputSnapshot> &&
              !snapCompleter.isCompleted) {
            snapCompleter.complete(next.value);
          }
        });
        addTearDown(sub.close);
        final snap = await snapCompleter.future.timeout(
          const Duration(seconds: 2),
        );
        // Only the unconverted revolving portion (₱3,500 - ₱2,000 = ₱1,500) is emitted in existingCardBalancesDue.
        final atomeDue = snap.existingCardBalancesDue
            .where((d) => d.accountUuid == atomeAsCard.uuid)
            .single;
        expect(atomeDue.amountMinor, 150000);
        expect(atomeDue.dueDate, '2027-01-11');
      },
    );

    test(
      'forecastInputSnapshotProvider deducts partial occurrence_allocations and honors CreditProfile.repaymentMode',
      () async {
        const cashGroup = AccountGroup(
          uuid: 'grp-cash',
          name: 'Cash',
          nature: AccountNature.asset,
        );
        const liabGroup = AccountGroup(
          uuid: 'grp-liab',
          name: 'Liabilities',
          nature: AccountNature.liability,
        );
        const wallet = LedgerAccount(
          uuid: 'a-cash',
          accountGroupUuid: 'grp-cash',
          currencyCode: 'PHP',
          name: 'Cash',
          nature: AccountNature.asset,
          accountSubtype: AccountSubtype.cash,
        );
        const scheduleOnlyLoan = LedgerAccount(
          uuid: 'a-loan',
          accountGroupUuid: 'grp-liab',
          currencyCode: 'PHP',
          name: 'Fixed Loan',
          nature: AccountNature.liability,
          accountSubtype: AccountSubtype.installmentLoan,
          dueDay: 20,
        );
        const hybridCard = LedgerAccount(
          uuid: 'a-card',
          accountGroupUuid: 'grp-liab',
          currencyCode: 'PHP',
          name: 'Hybrid Card',
          nature: AccountNature.liability,
          accountSubtype: AccountSubtype.creditCard,
          dueDay: 25,
        );
        final loanSched = LedgerSchedule(
          uuid: 's-loan',
          name: 'Fixed Loan Plan',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: scheduleOnlyLoan.uuid,
          nextRunDate: '2027-01-20',
          templateJson: ScheduleTemplate(
            amountMinor: 500000,
            currencyCode: 'PHP',
            liabilityAccountUuid: scheduleOnlyLoan.uuid,
          ).toJsonString(),
        );
        const loanOcc = ScheduleOccurrence(
          uuid: 'o-loan-1',
          scheduleUuid: 's-loan',
          sequence: 1,
          dueDate: '2027-01-20',
          amountMinor: 500000,
          principalMinor: 500000,
          currencyCode: 'PHP',
        );
        // Partial allocation of ₱2,000 already paid on o-loan-1 -> only ₱3,000 remains!
        const partialAlloc = OccurrenceAllocation(
          uuid: 'alloc-1',
          occurrenceUuid: 'o-loan-1',
          entryUuid: 'e-part-1',
          principalMinor: 200000,
          allocatedAt: '2027-01-01',
        );

        final container = ProviderContainer(
          overrides: [
            currentLocalDateProvider.overrideWith(
              () => _FixedDateNotifier('2027-01-02'),
            ),
            currentBudgetCycleDateProvider.overrideWith(
              () => _FixedBudgetCycleNotifier('2027-01-02'),
            ),
            accountGroupsProvider.overrideWith(
              (ref) => Stream.value(const [cashGroup, liabGroup]),
            ),
            accountBalancesProvider.overrideWith(
              (ref) => Stream.value(const [
                AccountBalance(account: wallet, balanceMinor: 2000000),
                AccountBalance(account: scheduleOnlyLoan, balanceMinor: 900000),
                AccountBalance(account: hybridCard, balanceMinor: 400000),
              ]),
            ),
            accountsProvider.overrideWith(
              (ref) => Stream.value(
                const [wallet, scheduleOnlyLoan, hybridCard],
              ),
            ),
            creditProfilesProvider.overrideWith(
              (ref) => Stream.value(const [
                CreditProfile(
                  accountUuid: 'a-loan',
                  dueDay: 20,
                  repaymentMode: CreditRepaymentMode.scheduleOnly,
                ),
                CreditProfile(
                  accountUuid: 'a-card',
                  dueDay: 25,
                  repaymentMode: CreditRepaymentMode.hybrid,
                ),
              ]),
            ),
            occurrenceAllocationsProvider.overrideWith(
              (ref) => Stream.value(const [partialAlloc]),
            ),
            currenciesProvider.overrideWith(
              (ref) => Stream.value(const [
                CurrencyRecord(
                  uuid: 'c-php',
                  code: 'PHP',
                  symbol: '₱',
                  isDefault: true,
                ),
              ]),
            ),
            appPreferencesProvider.overrideWith(
              (ref) => Stream.value(const AppPreferences()),
            ),
            payslipsProvider.overrideWith((ref) => Stream.value(const [])),
            payrollProfilesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            schedulesProvider.overrideWith((ref) => Stream.value([loanSched])),
            allScheduleOccurrencesProvider.overrideWith(
              (ref) => Stream.value(const [loanOcc]),
            ),
            scheduleCadencesProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            projectionScenarioProvider.overrideWith(
              (ref) => Stream.value(const ProjectionScenario()),
            ),
            projectionAdjustmentsProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            variableSpendRunRateProvider(30).overrideWith(
              (ref) => Stream.value(VariableSpendRunRate.empty),
            ),
            activityFeedProvider.overrideWith(
              (ref, _) => Stream.value(const <EntryWithDetails>[]),
            ),
          ],
        );
        addTearDown(container.dispose);

        final snapCompleter = Completer<ForecastInputSnapshot>();
        final sub = container.listen(forecastInputSnapshotProvider, (_, next) {
          if (next is AsyncData<ForecastInputSnapshot> &&
              !snapCompleter.isCompleted) {
            snapCompleter.complete(next.value);
          }
        });
        addTearDown(sub.close);
        final snap = await snapCompleter.future.timeout(
          const Duration(seconds: 2),
        );

        // Partial allocation reduced o-loan-1 remaining due from ₱5,000 to ₱3,000!
        expect(snap.occurrences.single.amountMinor, 300000);
        // scheduleOnly loan with active schedule must NOT emit revolving balance fallback.
        expect(
          snap.existingCardBalancesDue
              .where((d) => d.accountUuid == scheduleOnlyLoan.uuid),
          isEmpty,
        );
        // hybrid card with ₱4,000 unconverted balance emits ₱4,000 on 2027-01-25.
        final cardDue = snap.existingCardBalancesDue
            .where((d) => d.accountUuid == hybridCard.uuid)
            .single;
        expect(cardDue.amountMinor, 400000);
        expect(cardDue.dueDate, '2027-01-25');
      },
    );
  });
}

class _FixedDateNotifier extends CurrentLocalDateNotifier {
  final String fixed;
  _FixedDateNotifier(this.fixed);
  @override
  String build() => fixed;
}

class _FixedBudgetCycleNotifier extends CurrentBudgetCycleDateNotifier {
  final String fixed;
  _FixedBudgetCycleNotifier(this.fixed);
  @override
  String build() => fixed;
}
