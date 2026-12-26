// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_web/repos/mock_repos.dart';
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
}
