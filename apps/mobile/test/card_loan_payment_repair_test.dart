// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/db/seeder.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftLedgerRepository ledgerRepo;
  late DriftAccountRepository accountRepo;

  setUp(() async {
    db = AppDatabase.inMemory();
    ledgerRepo = DriftLedgerRepository(db);
    accountRepo = DriftAccountRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<LedgerAccount> createLoanAccount(String name) async {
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

  test('postInstallmentSettlement rejects self-transfer on standalone loan', () async {
    final loan = await createLoanAccount('Test Loan');
    await expectLater(
      () => ledgerRepo.postInstallmentSettlement(
        date: '2026-12-24',
        paymentAccountUuid: loan.uuid,
        principalMinor: 100000,
        currencyCode: 'PHP',
        isCreditCardInstallment: false,
        loanLiabilityAccountUuid: loan.uuid,
      ),
      throwsA(isA<InvalidPostingException>()),
    );
  });

  test('repairCardAndLoanPayments fixes schedule templates and self-transfers idempotently', () async {
    final accounts = await accountRepo.watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');
    final bills = accounts.firstWhere((a) => a.name == 'Bills & Utilities');
    final loanA = await createLoanAccount('Maya Loan');
    final loanB = await createLoanAccount('GLoan');

    final now = DateTime.now().millisecondsSinceEpoch;
    final cadences = await db.select(db.scheduleCadences).get();
    final cadenceUuid = cadences.first.uuid;

    // 1. Two installment schedules with paymentOrDepositAccountUuid pointing to themselves.
    final schedAUuid = newUuidV7();
    final schedBUuid = newUuidV7();
    for (final item in [
      (schedAUuid, 'Maya Loan', loanA.uuid, 183389),
      (schedBUuid, 'GLoan', loanB.uuid, 273083),
    ]) {
      await db.into(db.schedules).insert(
            SchedulesCompanion.insert(
              uuid: item.$1,
              name: item.$2,
              kind: ScheduleKind.installment.dbValue,
              timingMode: Value(ScheduleTimingMode.staticTiming.dbValue),
              cadenceUuid: Value(cadenceUuid),
              accountUuid: Value(item.$3),
              nextRunDate: '2026-12-24',
              templateJson: jsonEncode({
                'amountMinor': item.$4,
                'currencyCode': 'PHP',
                'expenseOrIncomeAccountUuid': bills.uuid,
                'paymentOrDepositAccountUuid': item.$3,
                'liabilityAccountUuid': item.$3,
              }),
              updatedAt: now,
            ),
          );
    }

    // 2. Broken self-transfer for Loan A + matching real Asset -> Loan A transfer on same day.
    final badEntryAUuid = newUuidV7();
    await db.into(db.entries).insert(
          EntriesCompanion.insert(
            uuid: badEntryAUuid,
            date: '2026-12-24',
            kind: EntryKind.transfer.dbValue,
            status: const Value('posted'),
            memo: const Value('Maya Loan (#4)'),
            updatedAt: now,
          ),
        );
    await db.batch((b) {
      b.insertAll(db.postings, [
        PostingsCompanion.insert(
          uuid: newUuidV7(),
          entryUuid: badEntryAUuid,
          accountUuid: loanA.uuid,
          debitMinor: const Value(183389),
          creditMinor: const Value(0),
          currencyCode: 'PHP',
          updatedAt: now,
        ),
        PostingsCompanion.insert(
          uuid: newUuidV7(),
          entryUuid: badEntryAUuid,
          accountUuid: loanA.uuid,
          debitMinor: const Value(0),
          creditMinor: const Value(183389),
          currencyCode: 'PHP',
          updatedAt: now,
        ),
      ]);
    });

    final realEntryAUuid = await ledgerRepo.postTransfer(
      date: '2026-12-24',
      fromAccountUuid: cash.uuid,
      toAccountUuid: loanA.uuid,
      amountMinor: 183389,
      currencyCode: 'PHP',
      memo: 'Maya Loan (#4)',
    );

    final occAUuid = newUuidV7();
    await db.into(db.scheduleOccurrences).insert(
          ScheduleOccurrencesCompanion.insert(
            uuid: occAUuid,
            scheduleUuid: schedAUuid,
            sequence: const Value(4),
            dueDate: '2026-12-24',
            amountMinor: 183389,
            currencyCode: 'PHP',
            status: const Value('paid'),
            paidDate: const Value('2026-12-24'),
            linkedEntryUuid: Value(badEntryAUuid),
            updatedAt: now,
          ),
        );

    // 3. Broken self-transfer for Loan B with NO matching real transfer.
    final badEntryBUuid = newUuidV7();
    await db.into(db.entries).insert(
          EntriesCompanion.insert(
            uuid: badEntryBUuid,
            date: '2026-12-24',
            kind: EntryKind.transfer.dbValue,
            status: const Value('posted'),
            memo: const Value('GLoan (#3)'),
            updatedAt: now,
          ),
        );
    await db.batch((b) {
      b.insertAll(db.postings, [
        PostingsCompanion.insert(
          uuid: newUuidV7(),
          entryUuid: badEntryBUuid,
          accountUuid: loanB.uuid,
          debitMinor: const Value(273083),
          creditMinor: const Value(0),
          currencyCode: 'PHP',
          updatedAt: now,
        ),
        PostingsCompanion.insert(
          uuid: newUuidV7(),
          entryUuid: badEntryBUuid,
          accountUuid: loanB.uuid,
          debitMinor: const Value(0),
          creditMinor: const Value(273083),
          currencyCode: 'PHP',
          updatedAt: now,
        ),
      ]);
    });

    final occBUuid = newUuidV7();
    await db.into(db.scheduleOccurrences).insert(
          ScheduleOccurrencesCompanion.insert(
            uuid: occBUuid,
            scheduleUuid: schedBUuid,
            sequence: const Value(3),
            dueDate: '2026-12-24',
            amountMinor: 273083,
            currencyCode: 'PHP',
            status: const Value('paid'),
            paidDate: const Value('2026-12-24'),
            linkedEntryUuid: Value(badEntryBUuid),
            updatedAt: now,
          ),
        );

    // Run migration.
    final res = await repairCardAndLoanPayments(db);
    expect(res.schedulesRepaired, 2);
    expect(res.duplicatesRelinked, 1);
    expect(res.unmatchedReset, 1);

    // Verify schedules no longer have paymentOrDepositAccountUuid pointing to liability.
    final schedA = await (db.select(db.schedules)
          ..where((t) => t.uuid.equals(schedAUuid)))
        .getSingle();
    final tplA = jsonDecode(schedA.templateJson) as Map<String, dynamic>;
    expect(tplA['paymentOrDepositAccountUuid'], isNull);
    expect(tplA['liabilityAccountUuid'], loanA.uuid);

    // Verify Loan A occurrence re-linked to realEntryAUuid & bad entry soft-deleted.
    final occA = await (db.select(db.scheduleOccurrences)
          ..where((t) => t.uuid.equals(occAUuid)))
        .getSingle();
    expect(occA.status, 'paid');
    expect(occA.linkedEntryUuid, realEntryAUuid);

    final badA = await (db.select(db.entries)
          ..where((t) => t.uuid.equals(badEntryAUuid)))
        .getSingle();
    expect(badA.deletedAt, isNotNull);

    // Verify Loan B occurrence reset to unpaid & bad entry soft-deleted.
    final occB = await (db.select(db.scheduleOccurrences)
          ..where((t) => t.uuid.equals(occBUuid)))
        .getSingle();
    expect(occB.status, ScheduleOccurrenceStatus.unpaid.dbValue);
    expect(occB.paidDate, isNull);
    expect(occB.linkedEntryUuid, isNull);

    // Verify legacy 'pending' status rows are also healed to 'unpaid'.
    await db.customStatement(
      "UPDATE schedule_occurrences SET status = 'pending' WHERE uuid = ?",
      [occBUuid],
    );
    await repairCardAndLoanPayments(db);
    final healedOccB = await (db.select(db.scheduleOccurrences)
          ..where((t) => t.uuid.equals(occBUuid)))
        .getSingle();
    expect(healedOccB.status, ScheduleOccurrenceStatus.unpaid.dbValue);

    final badB = await (db.select(db.entries)
          ..where((t) => t.uuid.equals(badEntryBUuid)))
        .getSingle();
    expect(badB.deletedAt, isNotNull);

    // Verify realEntryAUuid is still intact and identified as a debt payment.
    final realDetails = await ledgerRepo.watchEntryDetails(realEntryAUuid).first;
    final allAccs = await accountRepo.watchAll().first;
    final accById = {for (final a in allAccs) a.uuid: a};
    expect(realDetails, isNotNull);
    expect(realDetails!.isDebtPayment(accById), isTrue);

    // Idempotent on second run.
    final res2 = await repairCardAndLoanPayments(db);
    expect(res2.schedulesRepaired, 0);
    expect(res2.duplicatesRelinked, 0);
    expect(res2.unmatchedReset, 0);
  });
}
