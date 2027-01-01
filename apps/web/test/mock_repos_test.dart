// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_web/repos/mock_repos.dart';
import 'package:butterfly_web/sync/web_row_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MockButterflyBackend Ledger Invariants', () {
    test('re-saving a draft replaces lines without duplicating postings or items',
        () async {
      final backend = MockButterflyBackend(seedDemoData: true);
      final ledger = backend.ledgerRepo;
      final assetAcc = backend.accounts.values.firstWhere(
        (a) => !a.isSystem && a.nature == AccountNature.asset,
      );
      final expAcc = backend.accounts.values.firstWhere(
        (a) => a.nature == AccountNature.expense,
      );

      final draftId = await ledger.saveDraft(
        EntryDraft(
          date: '2026-05-01',
          kind: EntryKind.expense,
          memo: 'Draft v1',
          postings: [
            PostingDraft.debit(
              accountUuid: expAcc.uuid,
              amountMinor: 1000,
              currencyCode: assetAcc.currencyCode,
            ),
          ],
        ),
      );

      await ledger.saveDraft(
        EntryDraft(
          uuid: draftId,
          date: '2026-05-01',
          kind: EntryKind.expense,
          memo: 'Draft v2',
          postings: [
            PostingDraft.debit(
              accountUuid: expAcc.uuid,
              amountMinor: 2500,
              currencyCode: assetAcc.currencyCode,
            ),
            PostingDraft.credit(
              accountUuid: assetAcc.uuid,
              amountMinor: 2500,
              currencyCode: assetAcc.currencyCode,
            ),
          ],
        ),
      );

      final lines = backend.postings.values
          .where((p) => p.entryUuid == draftId)
          .toList();
      expect(lines, hasLength(2));
      expect(backend.entries[draftId]?.memo, 'Draft v2');

      await ledger.deleteDraft(draftId);
      expect(backend.entries.containsKey(draftId), isFalse);
      expect(
        backend.postings.values.where((p) => p.entryUuid == draftId),
        isEmpty,
      );
    });

    test('rejects mismatched currency postings onto single-currency wallets',
        () async {
      final backend = MockButterflyBackend(seedDemoData: true);
      final ledger = backend.ledgerRepo;
      final phpWallet = backend.accounts.values.firstWhere(
        (a) =>
            !a.isSystem &&
            a.nature == AccountNature.asset &&
            a.currencyCode == 'PHP',
      );
      final expAcc = backend.accounts.values.firstWhere(
        (a) => a.nature == AccountNature.expense,
      );

      await expectLater(
        () => ledger.postEntry(
          EntryDraft(
            date: '2026-05-02',
            kind: EntryKind.expense,
            postings: [
              PostingDraft.debit(
                accountUuid: expAcc.uuid,
                amountMinor: 500,
                currencyCode: 'USD',
              ),
              PostingDraft.credit(
                accountUuid: phpWallet.uuid,
                amountMinor: 500,
                currencyCode: 'USD',
              ),
            ],
          ),
        ),
        throwsA(isA<InvalidPostingException>()),
      );
    });

    test('voidAndRepost validates replacement atomically and clears reconciliations',
        () async {
      final backend = MockButterflyBackend(seedDemoData: true);
      final ledger = backend.ledgerRepo;
      final sysAr = backend.accounts.values.firstWhere(
        (a) => a.isSystem && a.code == SystemAccountCodes.accountsReceivable,
      );
      final wallet = backend.accounts.values.firstWhere(
        (a) =>
            !a.isSystem &&
            a.nature == AccountNature.asset &&
            a.currencyCode == 'PHP',
      );
      final friend = backend.people.values.firstWhere((p) => !p.isSelf);

      final arEntryId = await ledger.postEntry(
        EntryDraft(
          date: '2026-05-03',
          kind: EntryKind.payment,
          postings: [
            PostingDraft.debit(
              accountUuid: sysAr.uuid,
              personUuid: friend.uuid,
              amountMinor: 10000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: wallet.uuid,
              amountMinor: 10000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );
      final settleEntryId = await ledger.postEntry(
        EntryDraft(
          date: '2026-05-04',
          kind: EntryKind.payment,
          postings: [
            PostingDraft.debit(
              accountUuid: wallet.uuid,
              amountMinor: 10000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: sysAr.uuid,
              personUuid: friend.uuid,
              amountMinor: 10000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );

      final drPost = backend.postings.values.firstWhere(
        (p) => p.entryUuid == arEntryId && p.accountUuid == sysAr.uuid,
      );
      final crPost = backend.postings.values.firstWhere(
        (p) => p.entryUuid == settleEntryId && p.accountUuid == sysAr.uuid,
      );

      final recId = await ledger.reconcile(
        ReconciliationRequest(
          debitPostingUuid: drPost.uuid,
          creditPostingUuid: crPost.uuid,
          amountMinor: 10000,
        ),
      );
      expect(backend.reconciliations.containsKey(recId), isTrue);

      // Over-reconciliation is rejected.
      await expectLater(
        () => ledger.reconcile(
          ReconciliationRequest(
            debitPostingUuid: drPost.uuid,
            creditPostingUuid: crPost.uuid,
            amountMinor: 1,
          ),
        ),
        throwsA(isA<OverReconciliationException>()),
      );

      // Invalid replacement leaves original entry posted and reconciliation intact.
      await expectLater(
        () => ledger.voidAndRepost(
          settleEntryId,
          replacement: EntryDraft(
            date: '2026-05-04',
            kind: EntryKind.payment,
            postings: [
              PostingDraft.debit(
                accountUuid: wallet.uuid,
                amountMinor: 5000,
                currencyCode: 'PHP',
              ),
            ],
          ),
        ),
        throwsA(isA<InvalidPostingException>()),
      );
      expect(backend.entries[settleEntryId]?.status, EntryStatus.posted);
      expect(backend.reconciliations.containsKey(recId), isTrue);

      // Valid void removes the attached reconciliation cleanly.
      await ledger.voidAndRepost(settleEntryId);
      expect(backend.entries[settleEntryId]?.status, EntryStatus.voided);
      expect(backend.reconciliations.containsKey(recId), isFalse);
    });
  });

  group('ScheduleOccurrence void rollback & edit-repost relinking', () {
    test(
      'mirrors full rollback, reactivation, partial-split soft-delete merge, paid-sibling safety, and relinking',
      () async {
        final backend = MockButterflyBackend(seedDemoData: true);
        final ledger = backend.ledgerRepo;
        final schedules = backend.scheduleRepo;
        final cash = backend.accounts.values.firstWhere(
          (a) =>
              !a.isSystem &&
              a.nature == AccountNature.asset &&
              a.currencyCode == 'PHP',
        );
        final otherWallet = backend.accounts.values.firstWhere(
          (a) =>
              !a.isSystem &&
              a.nature == AccountNature.asset &&
              a.currencyCode == 'PHP' &&
              a.uuid != cash.uuid,
        );
        final liabGroup = backend.accountGroups.values.firstWhere(
          (g) => g.nature == AccountNature.liability,
        );
        final loanA = LedgerAccount(
          uuid: newUuidV7(),
          accountGroupUuid: liabGroup.uuid,
          currencyCode: 'PHP',
          name: 'BillEase Web',
          nature: AccountNature.liability,
        );
        final loanB = LedgerAccount(
          uuid: newUuidV7(),
          accountGroupUuid: liabGroup.uuid,
          currencyCode: 'PHP',
          name: 'Atome Web',
          nature: AccountNature.liability,
        );
        backend.accounts[loanA.uuid] = loanA;
        backend.accounts[loanB.uuid] = loanB;

        // 1. Full rollback & final-installment Paid Off reactivation.
        final s1 = newUuidV7();
        final tpl1 = ScheduleTemplate(
          amountMinor: 100000,
          currencyCode: 'PHP',
          liabilityAccountUuid: loanA.uuid,
        );
        await schedules.upsertWithOccurrences(
          LedgerSchedule(
            uuid: s1,
            name: 'BillEase Web',
            kind: ScheduleKind.installment,
            timingMode: ScheduleTimingMode.manual,
            accountUuid: loanA.uuid,
            nextRunDate: '2027-01-15',
            remainingCycles: 1,
            templateJson: tpl1.toJsonString(),
          ),
          const [
            ScheduleOccurrenceDraft(
              sequence: 1,
              dueDate: '2027-01-15',
              amountMinor: 100000,
              principalMinor: 80000,
              interestMinor: 15000,
              feeMinor: 5000,
              currencyCode: 'PHP',
              memo: 'BillEase (#1/3)',
            ),
          ],
        );

        final occ1 = (await schedules.watchOccurrences(s1).first).single;
        final fullPay = await ledger.postInstallmentSettlement(
          date: '2027-01-15',
          paymentAccountUuid: cash.uuid,
          principalMinor: 100000,
          currencyCode: 'PHP',
          isCreditCardInstallment: false,
          loanLiabilityAccountUuid: loanA.uuid,
        );
        await schedules.markOccurrencePaid(
          occ1.uuid,
          paidDate: '2027-01-15',
          linkedEntryUuid: fullPay,
          paidAmountMinor: 100000,
        );
        expect(backend.schedules[s1]!.active, isFalse);
        expect(backend.schedules[s1]!.remainingCycles, 0);

        await ledger.voidAndRepost(fullPay);
        final reverted = (await schedules.watchOccurrences(s1).first).single;
        expect(reverted.status, ScheduleOccurrenceStatus.unpaid);
        expect(reverted.linkedEntryUuid, isNull);
        expect(reverted.paidDate, isNull);
        expect(backend.schedules[s1]!.active, isTrue);
        expect(backend.schedules[s1]!.remainingCycles, 1);

        // 2. Partial split -> void merges principal/interest/fee and keeps soft-delete tombstone.
        final p1 = await ledger.postInstallmentSettlement(
          date: '2027-01-10',
          paymentAccountUuid: cash.uuid,
          principalMinor: 40000,
          currencyCode: 'PHP',
          isCreditCardInstallment: false,
          loanLiabilityAccountUuid: loanA.uuid,
        );
        final remUuid = await schedules.recordPartialOccurrencePayment(
          occ1.uuid,
          paidDate: '2027-01-10',
          linkedEntryUuid: p1,
          paidAmountMinor: 40000,
          remainingAmountMinor: 60000,
          remainingDueDate: '2027-01-25',
        );
        expect(remUuid, isNotNull);

        await ledger.voidAndRepost(p1);
        final tombstone = backend.scheduleOccurrences[occ1.uuid];
        expect(tombstone, isNotNull);
        expect(tombstone!.sync.deletedAt, isNotNull);
        expect(tombstone.linkedEntryUuid, isNull);

        final liveAfterMerge = await schedules.watchOccurrences(s1).first;
        expect(liveAfterMerge, hasLength(1));
        expect(liveAfterMerge.single.uuid, remUuid);
        expect(liveAfterMerge.single.amountMinor, 100000);
        expect(liveAfterMerge.single.principalMinor, 80000);
        expect(liveAfterMerge.single.interestMinor, 15000);
        expect(liveAfterMerge.single.feeMinor, 5000);
        expect(liveAfterMerge.single.memo, 'BillEase (#1/3)');

        final exported = WebRowCodec.exportAllLiveRows(backend);
        expect(
          exported.containsKey('schedule_occurrences:${occ1.uuid}'),
          isFalse,
        );
        expect(
          exported.containsKey('schedule_occurrences:$remUuid'),
          isTrue,
        );

        // 3. Paid sibling safety + edit/repost UUID relinking + wrong-liability rollback.
        final pA = await ledger.postInstallmentSettlement(
          date: '2027-01-10',
          paymentAccountUuid: cash.uuid,
          principalMinor: 40000,
          currencyCode: 'PHP',
          isCreditCardInstallment: false,
          loanLiabilityAccountUuid: loanA.uuid,
        );
        final rem2Uuid = await schedules.recordPartialOccurrencePayment(
          remUuid!,
          paidDate: '2027-01-10',
          linkedEntryUuid: pA,
          paidAmountMinor: 40000,
          remainingAmountMinor: 60000,
        );
        final pB = await ledger.postInstallmentSettlement(
          date: '2027-01-25',
          paymentAccountUuid: cash.uuid,
          principalMinor: 60000,
          currencyCode: 'PHP',
          isCreditCardInstallment: false,
          loanLiabilityAccountUuid: loanA.uuid,
        );
        await schedules.markOccurrencePaid(
          rem2Uuid!,
          paidDate: '2027-01-25',
          linkedEntryUuid: pB,
          paidAmountMinor: 60000,
        );

        await ledger.voidAndRepost(pA);
        final sliceA = backend.scheduleOccurrences[remUuid]!;
        final sliceB = backend.scheduleOccurrences[rem2Uuid]!;
        expect(sliceA.status, ScheduleOccurrenceStatus.unpaid);
        expect(sliceA.linkedEntryUuid, isNull);
        expect(sliceB.status, ScheduleOccurrenceStatus.paid);
        expect(sliceB.linkedEntryUuid, pB);

        // Relink when replacement keeps loanA.
        final pBEdited = await ledger.voidAndRepost(
          pB,
          replacement: EntryDraft(
            date: '2027-01-26',
            kind: EntryKind.transfer,
            memo: 'Paid from other wallet',
            postings: [
              PostingDraft.debit(
                accountUuid: loanA.uuid,
                amountMinor: 60000,
                currencyCode: 'PHP',
              ),
              PostingDraft.credit(
                accountUuid: otherWallet.uuid,
                amountMinor: 60000,
                currencyCode: 'PHP',
              ),
            ],
          ),
        );
        expect(backend.scheduleOccurrences[rem2Uuid]!.linkedEntryUuid, pBEdited);
        expect(backend.scheduleOccurrences[rem2Uuid]!.paidDate, '2027-01-26');

        // Fall back to rollback when replacement edits the liability amount
        // (same loanA, changed net debit 60,000 -> 50,000). Because sliceA
        // (remUuid) is an unpaid sibling on the same sequence, sliceB
        // (rem2Uuid) merges back into sliceA and is soft-deleted.
        await ledger.voidAndRepost(
          pBEdited,
          replacement: EntryDraft(
            date: '2027-01-26',
            kind: EntryKind.transfer,
            postings: [
              PostingDraft.debit(
                accountUuid: loanA.uuid,
                amountMinor: 50000,
                currencyCode: 'PHP',
              ),
              PostingDraft.credit(
                accountUuid: otherWallet.uuid,
                amountMinor: 50000,
                currencyCode: 'PHP',
              ),
            ],
          ),
        );
        expect(backend.scheduleOccurrences[rem2Uuid]!.sync.deletedAt, isNotNull);
        expect(backend.scheduleOccurrences[rem2Uuid]!.linkedEntryUuid, isNull);
        final mergedBack = (await schedules.watchOccurrences(s1).first).single;
        expect(mergedBack.uuid, remUuid);
        expect(mergedBack.status, ScheduleOccurrenceStatus.unpaid);
        expect(mergedBack.amountMinor, 100000);
        expect(mergedBack.linkedEntryUuid, isNull);
        expect(backend.schedules[s1]!.active, isTrue);
        expect(backend.schedules[s1]!.remainingCycles, 1);

        // Also verify changing to loanB rolls back a full paid occurrence.
        final fullRepay = await ledger.postInstallmentSettlement(
          date: '2027-01-26',
          paymentAccountUuid: cash.uuid,
          principalMinor: 100000,
          currencyCode: 'PHP',
          isCreditCardInstallment: false,
          loanLiabilityAccountUuid: loanA.uuid,
        );
        await schedules.markOccurrencePaid(
          remUuid,
          paidDate: '2027-01-26',
          linkedEntryUuid: fullRepay,
          paidAmountMinor: 100000,
        );
        await ledger.voidAndRepost(
          fullRepay,
          replacement: EntryDraft(
            date: '2027-01-26',
            kind: EntryKind.transfer,
            postings: [
              PostingDraft.debit(
                accountUuid: loanB.uuid,
                amountMinor: 100000,
                currencyCode: 'PHP',
              ),
              PostingDraft.credit(
                accountUuid: otherWallet.uuid,
                amountMinor: 100000,
                currencyCode: 'PHP',
              ),
            ],
          ),
        );
        final revertedAgain =
            (await schedules.watchOccurrences(s1).first).single;
        expect(revertedAgain.status, ScheduleOccurrenceStatus.unpaid);
        expect(revertedAgain.linkedEntryUuid, isNull);
      },
    );
  });
}
