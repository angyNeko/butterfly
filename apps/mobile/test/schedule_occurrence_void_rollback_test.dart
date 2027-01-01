// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:butterfly_mobile/repos/payslip_repo.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftLedgerRepository ledgerRepo;
  late DriftAccountRepository accountRepo;
  late DriftScheduleRepository scheduleRepo;
  late DriftStagedEventRepository stagedRepo;
  late EntryActions entryActions;

  setUp(() async {
    db = AppDatabase.inMemory();
    ledgerRepo = DriftLedgerRepository(db);
    accountRepo = DriftAccountRepository(db);
    scheduleRepo = DriftScheduleRepository(db);
    stagedRepo = DriftStagedEventRepository(db);
    entryActions = EntryActions(
      ledger: ledgerRepo,
      stagedEvents: stagedRepo,
      payslips: DriftPayslipRepository(db: db, ledgerRepo: ledgerRepo),
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<LedgerAccount> createLiabilityAccount(String name) async {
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

  Future<LedgerAccount> createAssetWallet(String name) async {
    final groups = await db.select(db.accountGroups).get();
    final assetGroup = groups.firstWhere(
      (g) => g.nature == AccountNature.asset.dbValue && g.deletedAt == null,
    );
    final acc = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: assetGroup.uuid,
      currencyCode: 'PHP',
      name: name,
      nature: AccountNature.asset,
    );
    await accountRepo.upsert(acc);
    return acc;
  }

  test('full void reverts occurrence and reactivates Paid Off parent schedule', () async {
    final accounts = await accountRepo.watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');
    final loan = await createLiabilityAccount('BillEase');

    final scheduleUuid = newUuidV7();
    final tpl = ScheduleTemplate(
      amountMinor: 103804,
      currencyCode: 'PHP',
      liabilityAccountUuid: loan.uuid,
    );
    await scheduleRepo.upsertWithOccurrences(
      LedgerSchedule(
        uuid: scheduleUuid,
        name: 'BillEase Loan',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        accountUuid: loan.uuid,
        nextRunDate: '2027-01-15',
        remainingCycles: 1,
        templateJson: tpl.toJsonString(),
      ),
      const [
        ScheduleOccurrenceDraft(
          sequence: 1,
          dueDate: '2027-01-15',
          amountMinor: 103804,
          currencyCode: 'PHP',
        ),
      ],
    );

    final occ = (await scheduleRepo.watchOccurrences(scheduleUuid).first).single;
    final payEntryUuid = await ledgerRepo.postInstallmentSettlement(
      date: '2027-01-15',
      paymentAccountUuid: cash.uuid,
      principalMinor: 103804,
      currencyCode: 'PHP',
      isCreditCardInstallment: false,
      loanLiabilityAccountUuid: loan.uuid,
      memo: 'BillEase (#1)',
    );
    await scheduleRepo.markOccurrencePaid(
      occ.uuid,
      paidDate: '2027-01-15',
      linkedEntryUuid: payEntryUuid,
      paidAmountMinor: 103804,
    );

    final paidRow = await (db.select(db.scheduleOccurrences)
          ..where((t) => t.uuid.equals(occ.uuid)))
        .getSingle();
    final paidSched = await scheduleRepo.getByUuid(scheduleUuid);
    expect(paidRow.status, ScheduleOccurrenceStatus.paid.dbValue);
    expect(paidSched!.active, isFalse);
    expect(paidSched.remainingCycles, 0);

    await entryActions.voidEntry(payEntryUuid);

    final revertedRow = await (db.select(db.scheduleOccurrences)
          ..where((t) => t.uuid.equals(occ.uuid)))
        .getSingle();
    final reactivatedSched = await scheduleRepo.getByUuid(scheduleUuid);
    expect(revertedRow.status, ScheduleOccurrenceStatus.unpaid.dbValue);
    expect(revertedRow.paidDate, isNull);
    expect(revertedRow.linkedEntryUuid, isNull);
    expect(revertedRow.updatedAt, greaterThan(paidRow.updatedAt));
    expect(reactivatedSched!.active, isTrue);
    expect(reactivatedSched.remainingCycles, 1);
    expect(reactivatedSched.nextRunDate, '2027-01-15');
  });

  test('voiding partial payment merges principal/interest/fee into unpaid sibling and soft-deletes slice', () async {
    final accounts = await accountRepo.watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');
    final loan = await createLiabilityAccount('LazPayLater');

    final scheduleUuid = newUuidV7();
    final tpl = ScheduleTemplate(
      amountMinor: 100000,
      currencyCode: 'PHP',
      liabilityAccountUuid: loan.uuid,
    );
    await scheduleRepo.upsertWithOccurrences(
      LedgerSchedule(
        uuid: scheduleUuid,
        name: 'LazPayLater',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        accountUuid: loan.uuid,
        nextRunDate: '2027-01-16',
        remainingCycles: 1,
        templateJson: tpl.toJsonString(),
      ),
      const [
        ScheduleOccurrenceDraft(
          sequence: 1,
          dueDate: '2027-01-16',
          amountMinor: 100000,
          principalMinor: 80000,
          interestMinor: 15000,
          feeMinor: 5000,
          currencyCode: 'PHP',
          memo: 'LazPayLater (#1/3)',
        ),
      ],
    );

    final occ = (await scheduleRepo.watchOccurrences(scheduleUuid).first).single;
    final partialEntryUuid = await ledgerRepo.postInstallmentSettlement(
      date: '2027-01-10',
      paymentAccountUuid: cash.uuid,
      principalMinor: 40000,
      currencyCode: 'PHP',
      isCreditCardInstallment: false,
      loanLiabilityAccountUuid: loan.uuid,
      memo: 'Partial LazPayLater',
    );
    final remUuid = await scheduleRepo.recordPartialOccurrencePayment(
      occ.uuid,
      paidDate: '2027-01-10',
      linkedEntryUuid: partialEntryUuid,
      paidAmountMinor: 40000,
      remainingAmountMinor: 60000,
      remainingDueDate: '2027-01-25',
    );
    expect(remUuid, isNotNull);

    final beforeSlice = await (db.select(db.scheduleOccurrences)
          ..where((t) => t.uuid.equals(occ.uuid)))
        .getSingle();

    await entryActions.voidEntry(partialEntryUuid);

    // Tombstone check directly in SQLite: soft-deleted, NOT hard-deleted.
    final tombstoneRow = await (db.select(db.scheduleOccurrences)
          ..where((t) => t.uuid.equals(occ.uuid)))
        .getSingleOrNull();
    expect(tombstoneRow, isNotNull);
    expect(tombstoneRow!.deletedAt, isNotNull);
    expect(tombstoneRow.linkedEntryUuid, isNull);
    expect(tombstoneRow.updatedAt, greaterThan(beforeSlice.updatedAt));

    // Only the merged unpaid sibling remains live.
    final liveOccs = await scheduleRepo.watchOccurrences(scheduleUuid).first;
    expect(liveOccs, hasLength(1));
    final merged = liveOccs.single;
    expect(merged.uuid, remUuid);
    expect(merged.status, ScheduleOccurrenceStatus.unpaid);
    expect(merged.amountMinor, 100000);
    expect(merged.principalMinor, 80000);
    expect(merged.interestMinor, 15000);
    expect(merged.feeMinor, 5000);
    expect(merged.memo, 'LazPayLater (#1/3)');
  });

  test('voiding partial slice when sibling remainder is already paid reverts only voided slice', () async {
    final accounts = await accountRepo.watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');
    final loan = await createLiabilityAccount('Atome');

    final scheduleUuid = newUuidV7();
    final tpl = ScheduleTemplate(
      amountMinor: 100000,
      currencyCode: 'PHP',
      liabilityAccountUuid: loan.uuid,
    );
    await scheduleRepo.upsertWithOccurrences(
      LedgerSchedule(
        uuid: scheduleUuid,
        name: 'Atome',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        accountUuid: loan.uuid,
        nextRunDate: '2027-01-16',
        remainingCycles: 1,
        templateJson: tpl.toJsonString(),
      ),
      const [
        ScheduleOccurrenceDraft(
          sequence: 1,
          dueDate: '2027-01-16',
          amountMinor: 100000,
          currencyCode: 'PHP',
        ),
      ],
    );

    final occ = (await scheduleRepo.watchOccurrences(scheduleUuid).first).single;
    final firstEntryUuid = await ledgerRepo.postInstallmentSettlement(
      date: '2027-01-10',
      paymentAccountUuid: cash.uuid,
      principalMinor: 40000,
      currencyCode: 'PHP',
      isCreditCardInstallment: false,
      loanLiabilityAccountUuid: loan.uuid,
    );
    final remUuid = await scheduleRepo.recordPartialOccurrencePayment(
      occ.uuid,
      paidDate: '2027-01-10',
      linkedEntryUuid: firstEntryUuid,
      paidAmountMinor: 40000,
      remainingAmountMinor: 60000,
    );
    final secondEntryUuid = await ledgerRepo.postInstallmentSettlement(
      date: '2027-01-16',
      paymentAccountUuid: cash.uuid,
      principalMinor: 60000,
      currencyCode: 'PHP',
      isCreditCardInstallment: false,
      loanLiabilityAccountUuid: loan.uuid,
    );
    await scheduleRepo.markOccurrencePaid(
      remUuid!,
      paidDate: '2027-01-16',
      linkedEntryUuid: secondEntryUuid,
      paidAmountMinor: 60000,
    );

    await entryActions.voidEntry(firstEntryUuid);

    final liveOccs = await scheduleRepo.watchOccurrences(scheduleUuid).first;
    expect(liveOccs, hasLength(2));
    final first = liveOccs.firstWhere((o) => o.uuid == occ.uuid);
    final second = liveOccs.firstWhere((o) => o.uuid == remUuid);
    expect(first.status, ScheduleOccurrenceStatus.unpaid);
    expect(first.linkedEntryUuid, isNull);
    expect(first.amountMinor, 40000);
    expect(second.status, ScheduleOccurrenceStatus.paid);
    expect(second.linkedEntryUuid, secondEntryUuid);
    expect(second.amountMinor, 60000);

    final sched = await scheduleRepo.getByUuid(scheduleUuid);
    expect(sched!.active, isTrue);
    expect(sched.remainingCycles, 1);
  });

  test('edit/repost and repairSysRoundingLoanEntries relink UUID; changing liability rolls back', () async {
    final accounts = await accountRepo.watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');
    final maya = await createAssetWallet('Maya Wallet');
    final sysRounding = accounts
        .firstWhere((a) => a.code == SystemAccountCodes.roundingVariance);
    final openingEquity = accounts
        .firstWhere((a) => a.code == SystemAccountCodes.openingBalanceEquity);
    final loanA = await createLiabilityAccount('Home Credit');
    final loanB = await createLiabilityAccount('GLoan');

    final scheduleUuid = newUuidV7();
    final tpl = ScheduleTemplate(
      amountMinor: 291100,
      currencyCode: 'PHP',
      liabilityAccountUuid: loanA.uuid,
    );
    await scheduleRepo.upsertWithOccurrences(
      LedgerSchedule(
        uuid: scheduleUuid,
        name: 'Home Credit',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        accountUuid: loanA.uuid,
        nextRunDate: '2027-01-21',
        remainingCycles: 1,
        templateJson: tpl.toJsonString(),
      ),
      const [
        ScheduleOccurrenceDraft(
          sequence: 1,
          dueDate: '2027-01-21',
          amountMinor: 291100,
          currencyCode: 'PHP',
        ),
      ],
    );

    final occ = (await scheduleRepo.watchOccurrences(scheduleUuid).first).single;
    final origUuid = await ledgerRepo.postInstallmentSettlement(
      date: '2027-01-20',
      paymentAccountUuid: cash.uuid,
      principalMinor: 291100,
      currencyCode: 'PHP',
      isCreditCardInstallment: false,
      loanLiabilityAccountUuid: loanA.uuid,
      memo: 'Original memo',
    );
    await scheduleRepo.markOccurrencePaid(
      occ.uuid,
      paidDate: '2027-01-20',
      linkedEntryUuid: origUuid,
      paidAmountMinor: 291100,
    );

    // 1. Edit memo/date/wallet keeping same liability -> relinks cleanly.
    final editedUuid = await ledgerRepo.voidAndRepost(
      origUuid,
      replacement: EntryDraft(
        date: '2027-01-21',
        kind: EntryKind.transfer,
        memo: 'Edited via Maya',
        postings: [
          PostingDraft.debit(
            accountUuid: loanA.uuid,
            amountMinor: 291100,
            currencyCode: 'PHP',
          ),
          PostingDraft.credit(
            accountUuid: maya.uuid,
            amountMinor: 291100,
            currencyCode: 'PHP',
          ),
        ],
      ),
    );
    var updatedOcc =
        (await scheduleRepo.watchOccurrences(scheduleUuid).first).single;
    expect(updatedOcc.status, ScheduleOccurrenceStatus.paid);
    expect(updatedOcc.linkedEntryUuid, editedUuid);
    expect(updatedOcc.paidDate, '2027-01-21');

    // 2. repairSysRoundingLoanEntries keeps DR Home Credit -> relinks cleanly.
    final badRoundingUuid = newUuidV7();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.into(db.entries).insert(
          EntriesCompanion.insert(
            uuid: badRoundingUuid,
            date: '2027-01-21',
            kind: EntryKind.transfer.dbValue,
            status: const Value('posted'),
            memo: const Value('Bad rounding loan'),
            updatedAt: now,
          ),
        );
    await db.batch((b) {
      b.insertAll(db.postings, [
        PostingsCompanion.insert(
          uuid: newUuidV7(),
          entryUuid: badRoundingUuid,
          accountUuid: loanA.uuid,
          debitMinor: const Value(291100),
          creditMinor: const Value(0),
          currencyCode: 'PHP',
          updatedAt: now,
        ),
        PostingsCompanion.insert(
          uuid: newUuidV7(),
          entryUuid: badRoundingUuid,
          accountUuid: sysRounding.uuid,
          debitMinor: const Value(0),
          creditMinor: const Value(291100),
          currencyCode: 'PHP',
          updatedAt: now,
        ),
      ]);
    });
    await scheduleRepo.markOccurrencePaid(
      occ.uuid,
      paidDate: '2027-01-21',
      linkedEntryUuid: badRoundingUuid,
      paidAmountMinor: 291100,
    );
    final repairRes = await ledgerRepo.repairSysRoundingLoanEntries(
      overrideCounterAccountUuid: openingEquity.uuid,
      dryRun: false,
    );
    expect(repairRes.replacementEntryUuids, hasLength(1));
    updatedOcc =
        (await scheduleRepo.watchOccurrences(scheduleUuid).first).single;
    expect(updatedOcc.status, ScheduleOccurrenceStatus.paid);
    expect(updatedOcc.linkedEntryUuid, repairRes.replacementEntryUuids.single);

    // 3. Changing liability net-debit amount on the same liability rolls back.
    await ledgerRepo.voidAndRepost(
      repairRes.replacementEntryUuids.single,
      replacement: EntryDraft(
        date: '2027-01-21',
        kind: EntryKind.transfer,
        memo: 'Edited amount',
        postings: [
          PostingDraft.debit(
            accountUuid: loanA.uuid,
            amountMinor: 200000,
            currencyCode: 'PHP',
          ),
          PostingDraft.credit(
            accountUuid: cash.uuid,
            amountMinor: 200000,
            currencyCode: 'PHP',
          ),
        ],
      ),
    );
    updatedOcc =
        (await scheduleRepo.watchOccurrences(scheduleUuid).first).single;
    expect(updatedOcc.status, ScheduleOccurrenceStatus.unpaid);
    expect(updatedOcc.linkedEntryUuid, isNull);
    expect((await scheduleRepo.getByUuid(scheduleUuid))!.active, isTrue);

    // 4. Changing liability to loanB also falls back to rollback.
    final rePaidUuid = await ledgerRepo.postInstallmentSettlement(
      date: '2027-01-21',
      paymentAccountUuid: cash.uuid,
      principalMinor: 291100,
      currencyCode: 'PHP',
      isCreditCardInstallment: false,
      loanLiabilityAccountUuid: loanA.uuid,
    );
    await scheduleRepo.markOccurrencePaid(
      occ.uuid,
      paidDate: '2027-01-21',
      linkedEntryUuid: rePaidUuid,
      paidAmountMinor: 291100,
    );
    await ledgerRepo.voidAndRepost(
      rePaidUuid,
      replacement: EntryDraft(
        date: '2027-01-21',
        kind: EntryKind.transfer,
        postings: [
          PostingDraft.debit(
            accountUuid: loanB.uuid,
            amountMinor: 291100,
            currencyCode: 'PHP',
          ),
          PostingDraft.credit(
            accountUuid: cash.uuid,
            amountMinor: 291100,
            currencyCode: 'PHP',
          ),
        ],
      ),
    );
    updatedOcc =
        (await scheduleRepo.watchOccurrences(scheduleUuid).first).single;
    expect(updatedOcc.status, ScheduleOccurrenceStatus.unpaid);
    expect(updatedOcc.linkedEntryUuid, isNull);
    final schedAfter = await scheduleRepo.getByUuid(scheduleUuid);
    expect(schedAfter!.active, isTrue);
  });
}
