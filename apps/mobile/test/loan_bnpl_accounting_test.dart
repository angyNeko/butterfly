// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:drift/drift.dart' show Variable;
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
    await db.customSelect('SELECT 1').get(); // triggers onCreate + seed
  });

  tearDown(() async {
    await db.close();
  });

  Future<LedgerAccount> createLiabilityAccount({
    required String name,
    required String groupName,
    int? creditLimitMinor,
  }) async {
    final groups = await db.select(db.accountGroups).get();
    final grp = groups.firstWhere(
      (g) => g.name.toLowerCase() == groupName.toLowerCase(),
    );
    final acc = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: grp.uuid,
      currencyCode: 'PHP',
      name: name,
      nature: AccountNature.liability,
      creditLimitMinor: creditLimitMinor,
    );
    await accountRepo.upsert(acc);
    return acc;
  }

  Future<int> balanceOf(String accountUuid) async {
    final balances = await ledgerRepo.watchAccountBalances().first;
    return balances.firstWhere((b) => b.account.uuid == accountUuid).balanceMinor;
  }

  group('Drift v12 ScheduleOccurrence split & persistence', () {
    test('persists principalMinor, interestMinor, feeMinor and rejects invalid split', () async {
      final sched = LedgerSchedule(
        uuid: newUuidV7(),
        name: 'BillEase Laptop',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        nextRunDate: '2026-12-25',
        templateJson: const ScheduleTemplate(amountMinor: 275000).toJsonString(),
      );

      await scheduleRepo.upsertWithOccurrences(sched, const [
        ScheduleOccurrenceDraft(
          sequence: 1,
          dueDate: '2026-12-25',
          amountMinor: 275000,
          principalMinor: 250000,
          interestMinor: 20000,
          feeMinor: 5000,
          currencyCode: 'PHP',
        ),
        ScheduleOccurrenceDraft(
          sequence: 2,
          dueDate: '2027-01-25',
          amountMinor: 250000, // 0% / unspecified split
          currencyCode: 'PHP',
        ),
      ]);

      final stored = await scheduleRepo.watchOccurrences(sched.uuid).first;
      expect(stored, hasLength(2));
      expect(stored[0].principalMinor, 250000);
      expect(stored[0].interestMinor, 20000);
      expect(stored[0].feeMinor, 5000);
      expect(stored[1].principalMinor, isNull);
      expect(stored[1].effectivePrincipalMinor, 250000);
      expect(stored[1].effectiveFinanceChargeMinor, 0);

      // Invalid split must throw InvalidPostingException
      await expectLater(
        scheduleRepo.upsertWithOccurrences(sched, const [
          ScheduleOccurrenceDraft(
            sequence: 1,
            dueDate: '2026-12-25',
            amountMinor: 275000,
            principalMinor: 200000,
            interestMinor: 10000,
            feeMinor: 0,
            currencyCode: 'PHP',
          ),
        ]),
        throwsA(isA<InvalidPostingException>()),
      );
    });
  });

  group('Standalone Loan / BNPL vs. Credit Card Installments', () {
    test('pre-existing loan setup books principal only against SYS_OPENING_EQUITY (never SYS_ROUNDING)', () async {
      final loanAcc = await createLiabilityAccount(
        name: 'BillEase',
        groupName: 'BNPL & Loans',
      );
      final cash = (await accountRepo.getByCode('1000'))!;
      final sysRounding =
          (await accountRepo.getByCode(SystemAccountCodes.roundingVariance))!;
      final sysEquity =
          (await accountRepo.getByCode(SystemAccountCodes.openingBalanceEquity))!;
      final interestExp = (await accountRepo.watchAll().first)
          .firstWhere((a) => a.nature == AccountNature.expense && !a.isSystem);

      // Fund cash so we can settle an installment
      await ledgerRepo.reconcileAccountBalance(
        accountUuid: cash.uuid,
        targetBalanceMinor: 5000000,
        currencyCode: 'PHP',
        date: '2026-12-01',
        reason: BalanceReconciliationReason.startingBalance,
      );

      // Book pre-existing ₱10,000 unpaid principal (ignoring ₱1,000 future interest)
      await ledgerRepo.postLoanOpeningBalance(
        date: '2026-12-01',
        loanLiabilityAccountUuid: loanAcc.uuid,
        unpaidPrincipalMinor: 1000000,
        currencyCode: 'PHP',
      );

      expect(await balanceOf(loanAcc.uuid), 1000000);
      expect(await balanceOf(sysRounding.uuid), 0);
      expect(await balanceOf(sysEquity.uuid), 5000000 - 1000000);

      // Settle installment #1: ₱2,500 principal + ₱200 interest + ₱50 fee = ₱2,750
      await ledgerRepo.postInstallmentSettlement(
        date: '2026-12-15',
        paymentAccountUuid: cash.uuid,
        principalMinor: 250000,
        interestMinor: 20000,
        feeMinor: 5000,
        currencyCode: 'PHP',
        isCreditCardInstallment: false,
        loanLiabilityAccountUuid: loanAcc.uuid,
        interestExpenseAccountUuid: interestExp.uuid,
        memo: 'BillEase #1',
      );

      expect(await balanceOf(loanAcc.uuid), 750000); // ₱7,500 remaining principal
      expect(await balanceOf(interestExp.uuid), 25000); // ₱250 interest + fee
      expect(await balanceOf(cash.uuid), 5000000 - 275000);
      expect(await balanceOf(sysRounding.uuid), 0);
    });

    test('new BNPL purchase books principal against Expense, not SYS_ROUNDING', () async {
      final loanAcc = await createLiabilityAccount(
        name: 'SPayLater',
        groupName: 'BNPL & Loans',
      );
      final shoppingExp = (await accountRepo.watchAll().first)
          .firstWhere((a) => a.nature == AccountNature.expense && !a.isSystem);
      final sysRounding =
          (await accountRepo.getByCode(SystemAccountCodes.roundingVariance))!;

      await ledgerRepo.postLoanPurchase(
        date: '2026-12-10',
        loanLiabilityAccountUuid: loanAcc.uuid,
        counterAccountUuid: shoppingExp.uuid,
        principalMinor: 600000,
        currencyCode: 'PHP',
        memo: 'Headphones BNPL',
      );

      expect(await balanceOf(loanAcc.uuid), 600000);
      expect(await balanceOf(shoppingExp.uuid), 600000);
      expect(await balanceOf(sysRounding.uuid), 0);
    });

    test('CC-linked converted installment settles DR Credit Card + DR Interest / CR Wallet without double-logging Expense', () async {
      final ccAcc = await createLiabilityAccount(
        name: 'BPI Visa',
        groupName: 'Credit Card',
        creditLimitMinor: 10000000,
      );
      final cash = (await accountRepo.getByCode('1000'))!;
      await ledgerRepo.reconcileAccountBalance(
        accountUuid: cash.uuid,
        targetBalanceMinor: 1000000,
        currencyCode: 'PHP',
        date: '2026-12-01',
        reason: BalanceReconciliationReason.startingBalance,
      );
      final expenses = (await accountRepo.watchAll().first)
          .where((a) => a.nature == AccountNature.expense && !a.isSystem)
          .toList();
      final shoppingExp = expenses.first;
      final interestExp = expenses.length > 1 ? expenses[1] : expenses.first;

      // 1. Original purchase already posted on credit card (`DR Expense / CR Credit Card`).
      await ledgerRepo.postExpense(
        date: '2026-12-05',
        expenseAccountUuid: shoppingExp.uuid,
        paymentAccountUuid: ccAcc.uuid,
        amountMinor: 600000,
        currencyCode: 'PHP',
        memo: 'Phone Purchase',
      );
      expect(await balanceOf(ccAcc.uuid), 600000);
      expect(await balanceOf(shoppingExp.uuid), 600000);

      // 2. Monthly installment settlement from cash wallet: ₱2,000 principal + ₱100 interest.
      final entryUuid = await ledgerRepo.postInstallmentSettlement(
        date: '2026-12-15',
        paymentAccountUuid: cash.uuid,
        principalMinor: 200000,
        interestMinor: 10000,
        currencyCode: 'PHP',
        isCreditCardInstallment: true,
        loanLiabilityAccountUuid: ccAcc.uuid,
        interestExpenseAccountUuid: interestExp.uuid,
        memo: 'Phone Installment #1',
      );

      final details = await ledgerRepo.watchEntryDetails(entryUuid).first;
      expect(details?.entry.kind, EntryKind.transfer);
      // CC balance drops strictly by ₱2,000 principal -> ₱4,000 remaining!
      expect(await balanceOf(ccAcc.uuid), 400000);
      // Wallet cash drops by ₱2,100 (principal + interest)
      expect(await balanceOf(cash.uuid), 1000000 - 210000);
      // Original Shopping expense is NOT doubled!
      if (interestExp.uuid != shoppingExp.uuid) {
        expect(await balanceOf(shoppingExp.uuid), 600000);
        expect(await balanceOf(interestExp.uuid), 10000);
      } else {
        expect(await balanceOf(shoppingExp.uuid), 610000);
      }
    });
  });

  group('Liability reconciliation & SYS_ROUNDING repair', () {
    test('reconcileAccountBalance rejects SYS_ROUNDING fallback on liability accounts', () async {
      final loanAcc = await createLiabilityAccount(
        name: 'Home Credit',
        groupName: 'BNPL & Loans',
      );

      await expectLater(
        ledgerRepo.reconcileAccountBalance(
          accountUuid: loanAcc.uuid,
          targetBalanceMinor: 500000,
          currencyCode: 'PHP',
          date: '2026-12-10',
          reason: BalanceReconciliationReason.unloggedItems,
        ),
        throwsA(isA<InvalidPostingException>()),
      );

      await expectLater(
        ledgerRepo.reconcileAccountBalance(
          accountUuid: loanAcc.uuid,
          targetBalanceMinor: 500000,
          currencyCode: 'PHP',
          date: '2026-12-10',
          reason: BalanceReconciliationReason.interest,
        ),
        throwsA(isA<InvalidPostingException>()),
      );

      // startingBalance works cleanly against SYS_OPENING_EQUITY
      await ledgerRepo.reconcileAccountBalance(
        accountUuid: loanAcc.uuid,
        targetBalanceMinor: 500000,
        currencyCode: 'PHP',
        date: '2026-12-10',
        reason: BalanceReconciliationReason.startingBalance,
      );
      expect(await balanceOf(loanAcc.uuid), 500000);
    });

    test('repairSysRoundingLoanEntries previews in dryRun, skips <= 100 minor & voided entries, and repairs via voidAndRepost', () async {
      final loanAcc = await createLiabilityAccount(
        name: 'Legacy BNPL',
        groupName: 'BNPL & Loans',
      );
      final sysRounding =
          (await accountRepo.getByCode(SystemAccountCodes.roundingVariance))!;
      final sysEquity =
          (await accountRepo.getByCode(SystemAccountCodes.openingBalanceEquity))!;

      // 1. Legacy polluted loan lock: ₱12,000 against SYS_ROUNDING (MUST be repaired)
      final legacyUuid = await ledgerRepo.postEntry(
        EntryDraft(
          date: '2026-11-01',
          kind: EntryKind.adjustment,
          memo: 'Legacy BNPL lock',
          postings: [
            PostingDraft.debit(
              accountUuid: sysRounding.uuid,
              amountMinor: 1200000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: loanAcc.uuid,
              amountMinor: 1200000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );

      // 2. Tiny rounding difference: ₱0.50 (50 minor <= 100) — MUST be skipped
      await ledgerRepo.postEntry(
        EntryDraft(
          date: '2026-11-02',
          kind: EntryKind.adjustment,
          memo: 'Centavo rounding',
          postings: [
            PostingDraft.debit(
              accountUuid: sysRounding.uuid,
              amountMinor: 50,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: loanAcc.uuid,
              amountMinor: 50,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );

      // 3. Already-voided polluted entry — MUST be skipped
      final voidedUuid = await ledgerRepo.postEntry(
        EntryDraft(
          date: '2026-11-03',
          kind: EntryKind.adjustment,
          memo: 'Voided legacy lock',
          postings: [
            PostingDraft.debit(
              accountUuid: sysRounding.uuid,
              amountMinor: 800000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: loanAcc.uuid,
              amountMinor: 800000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );
      await ledgerRepo.voidAndRepost(voidedUuid);

      // Dry-run preview
      final preview = await ledgerRepo.repairSysRoundingLoanEntries(
        dryRun: true,
      );
      expect(preview.dryRun, isTrue);
      expect(preview.candidateCount, 1);
      expect(preview.candidates.single.entryUuid, legacyUuid);
      expect(preview.candidates.single.amountMinor, 1200000);
      expect(preview.repairedCount, 0);

      // Commit repair
      final repaired = await ledgerRepo.repairSysRoundingLoanEntries(
        dryRun: false,
      );
      expect(repaired.dryRun, isFalse);
      expect(repaired.repairedCount, 1);
      expect(repaired.repairedEntryUuids, [legacyUuid]);
      expect(repaired.replacementEntryUuids, hasLength(1));

      // Verify old entry is voided (not mutated in place)
      final oldRow = await db.customSelect(
        'SELECT status FROM entries WHERE uuid = ?',
        variables: [Variable.withString(legacyUuid)],
      ).getSingle();
      expect(oldRow.read<String>('status'), EntryStatus.voided.dbValue);

      // Balances: loan still ₱12,000.50, SYS_ROUNDING down to ₱0.50, SYS_OPENING_EQUITY absorbs ₱12,000
      expect(await balanceOf(loanAcc.uuid), 1200050);
      expect(await balanceOf(sysRounding.uuid), 50);
      expect(await balanceOf(sysEquity.uuid), -1200000);

      // Idempotent on re-run
      final secondRun = await ledgerRepo.repairSysRoundingLoanEntries(
        dryRun: true,
      );
      expect(secondRun.candidateCount, 0);
    });
  });
}
