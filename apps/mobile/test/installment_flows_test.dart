// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftLedgerRepository ledgerRepo;
  late DriftAccountRepository accountRepo;
  late DriftScheduleRepository scheduleRepo;

  setUp(() async {
    db = AppDatabase.inMemory();
    ledgerRepo = DriftLedgerRepository(db);
    accountRepo = DriftAccountRepository(db);
    scheduleRepo = DriftScheduleRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<LedgerAccount> createBnplAccount(String name) async {
    final groups = await db.select(db.accountGroups).get();
    final liabGroup = groups.firstWhere(
      (g) => g.nature == AccountNature.liability.dbValue && g.deletedAt == null,
    );
    final acc = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: liabGroup.uuid,
      currencyCode: 'PHP',
      name: name,
      nature: AccountNature.liability,
    );
    await accountRepo.upsert(acc);
    return acc;
  }

  test('recordPartialOccurrencePayment splits occurrence and keeps remaining unpaid', () async {
    final accounts = await accountRepo.watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');
    final lazPay = await createBnplAccount('LazPayLater');

    final scheduleUuid = newUuidV7();
    final tpl = ScheduleTemplate(
      amountMinor: 694253,
      currencyCode: 'PHP',
      liabilityAccountUuid: lazPay.uuid,
      memo: 'LazPayLater',
    );
    await scheduleRepo.upsertWithOccurrences(
      LedgerSchedule(
        uuid: scheduleUuid,
        name: 'LazPayLater',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        accountUuid: lazPay.uuid,
        nextRunDate: '2027-01-16',
        remainingCycles: 1,
        templateJson: tpl.toJsonString(),
      ),
      const [
        ScheduleOccurrenceDraft(
          sequence: 1,
          dueDate: '2027-01-16',
          amountMinor: 694253,
          currencyCode: 'PHP',
        ),
      ],
    );

    final initialOccs = await scheduleRepo.watchOccurrences(scheduleUuid).first;
    expect(initialOccs.length, 1);
    final occ1 = initialOccs.first;

    // 1st cutoff partial payment of ₱3,000.00
    final entryUuid = await ledgerRepo.postInstallmentSettlement(
      date: '2027-01-10',
      paymentAccountUuid: cash.uuid,
      principalMinor: 300000,
      currencyCode: 'PHP',
      isCreditCardInstallment: false,
      loanLiabilityAccountUuid: lazPay.uuid,
      memo: 'LazPayLater (#1 Partial)',
    );

    final remainingUuid = await scheduleRepo.recordPartialOccurrencePayment(
      occ1.uuid,
      paidDate: '2027-01-10',
      linkedEntryUuid: entryUuid,
      paidAmountMinor: 300000,
      remainingAmountMinor: 394253,
      remainingDueDate: '2027-01-25',
    );
    expect(remainingUuid, isNotNull);

    final afterOccs = await scheduleRepo.watchOccurrences(scheduleUuid).first;
    expect(afterOccs.length, 2);

    final paidSlice = afterOccs.firstWhere((o) => o.uuid == occ1.uuid);
    expect(paidSlice.status, ScheduleOccurrenceStatus.paid);
    expect(paidSlice.amountMinor, 300000);
    expect(paidSlice.linkedEntryUuid, entryUuid);
    expect(paidSlice.paidDate, '2027-01-10');

    final unpaidSlice = afterOccs.firstWhere((o) => o.uuid == remainingUuid);
    expect(unpaidSlice.status, ScheduleOccurrenceStatus.unpaid);
    expect(unpaidSlice.amountMinor, 394253);
    expect(unpaidSlice.dueDate, '2027-01-25');
    expect(unpaidSlice.linkedEntryUuid, isNull);

    final sched = await scheduleRepo.getByUuid(scheduleUuid);
    expect(sched, isNotNull);
    expect(sched!.active, isTrue);
    expect(sched.remainingCycles, 1);
    expect(sched.nextRunDate, '2027-01-25');
  });

  test('convertLiabilityChargeToInstallment generates exact principal+interest splits with zero ledger entries', () async {
    final accounts = await accountRepo.watchAll().first;
    final shopping = accounts.firstWhere((a) => a.name == 'Shopping');
    final luvit = await createBnplAccount('Luvit');

    final actions = ScheduleActions(schedules: scheduleRepo);
    final entriesBefore = await db.select(db.entries).get();

    final scheduleUuid = await actions.convertLiabilityChargeToInstallment(
      name: 'Luvit · Lazada',
      liabilityAccountUuid: luvit.uuid,
      totalPrincipalMinor: 612901,
      months: 3,
      monthlyAmountMinor: 220000,
      firstDueDate: '2027-01-30',
      currencyCode: 'PHP',
      expenseCategoryAccountUuid: shopping.uuid,
    );

    // Zero new ledger entries posted.
    final entriesAfter = await db.select(db.entries).get();
    expect(entriesAfter.length, entriesBefore.length);

    final sched = await scheduleRepo.getByUuid(scheduleUuid);
    expect(sched, isNotNull);
    expect(sched!.kind, ScheduleKind.installment);
    expect(sched.remainingCycles, 3);
    final tpl = ScheduleTemplate.fromJsonString(sched.templateJson);
    expect(tpl.liabilityAccountUuid, luvit.uuid);

    final occs = await scheduleRepo.watchOccurrences(scheduleUuid).first;
    expect(occs.length, 3);
    expect(occs.map((o) => o.dueDate).toList(), [
      '2027-01-30',
      '2027-02-28',
      '2027-03-30',
    ]);

    final sumPrincipal =
        occs.fold<int>(0, (s, o) => s + o.effectivePrincipalMinor);
    final sumInterest =
        occs.fold<int>(0, (s, o) => s + o.effectiveInterestMinor);
    final sumTotal = occs.fold<int>(0, (s, o) => s + o.amountMinor);

    expect(sumPrincipal, 612901);
    expect(sumInterest, 220000 * 3 - 612901);
    expect(sumTotal, 220000 * 3);
    for (final o in occs) {
      expect(o.effectivePrincipalMinor + o.effectiveInterestMinor, o.amountMinor);
    }
  });
}
