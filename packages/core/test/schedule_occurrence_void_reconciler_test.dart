// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  const cash = LedgerAccount(
    uuid: 'cash-1',
    accountGroupUuid: 'g-asset',
    currencyCode: 'PHP',
    name: 'Cash',
    nature: AccountNature.asset,
  );
  const wallet2 = LedgerAccount(
    uuid: 'wallet-2',
    accountGroupUuid: 'g-asset',
    currencyCode: 'PHP',
    name: 'Maya Wallet',
    nature: AccountNature.asset,
  );
  const loanA = LedgerAccount(
    uuid: 'loan-a',
    accountGroupUuid: 'g-bnpl',
    currencyCode: 'PHP',
    name: 'BillEase',
    nature: AccountNature.liability,
  );
  const loanB = LedgerAccount(
    uuid: 'loan-b',
    accountGroupUuid: 'g-bnpl',
    currencyCode: 'PHP',
    name: 'Atome',
    nature: AccountNature.liability,
  );
  const exp = LedgerAccount(
    uuid: 'exp-1',
    accountGroupUuid: 'g-exp',
    currencyCode: 'PHP',
    name: 'Shopping',
    nature: AccountNature.expense,
  );
  const allAccounts = [cash, wallet2, loanA, loanB, exp];

  LedgerSchedule makeInstallmentSchedule({
    required String uuid,
    bool active = true,
    int remainingCycles = 1,
    String nextRunDate = '2027-01-15',
    String? liabilityAccountUuid = 'loan-a',
    int updatedAt = 1000,
    ScheduleTimingMode timingMode = ScheduleTimingMode.manual,
  }) {
    final tpl = ScheduleTemplate(
      amountMinor: 100000,
      currencyCode: 'PHP',
      liabilityAccountUuid: liabilityAccountUuid,
    );
    return LedgerSchedule(
      uuid: uuid,
      name: 'BillEase Loan',
      kind: ScheduleKind.installment,
      timingMode: timingMode,
      accountUuid: liabilityAccountUuid,
      nextRunDate: nextRunDate,
      remainingCycles: remainingCycles,
      templateJson: tpl.toJsonString(),
      active: active,
      sync: SyncMeta(updatedAt: updatedAt),
    );
  }

  List<LedgerPosting> makeLoanPaymentPostings(
    String entryUuid, {
    String liabilityUuid = 'loan-a',
    int amountMinor = 100000,
  }) =>
      [
        LedgerPosting(
          uuid: 'p-dr-$entryUuid',
          entryUuid: entryUuid,
          accountUuid: liabilityUuid,
          debitMinor: amountMinor,
          creditMinor: 0,
          currencyCode: 'PHP',
        ),
        LedgerPosting(
          uuid: 'p-cr-$entryUuid',
          entryUuid: entryUuid,
          accountUuid: cash.uuid,
          debitMinor: 0,
          creditMinor: amountMinor,
          currencyCode: 'PHP',
        ),
      ];

  group('splitPartialOccurrence', () {
    test('returns nulls when occurrence has no split components', () {
      final split = ScheduleOccurrenceVoidReconciler.splitPartialOccurrence(
        totalAmountMinor: 100000,
        paidAmountMinor: 40000,
        remainingAmountMinor: 60000,
      );
      expect(split.paidPrincipalMinor, isNull);
      expect(split.paidInterestMinor, isNull);
      expect(split.paidFeeMinor, isNull);
      expect(split.remainingPrincipalMinor, isNull);
      expect(split.remainingInterestMinor, isNull);
      expect(split.remainingFeeMinor, isNull);
    });

    test('proportionally splits principal, interest, and fee with exact sums', () {
      final split = ScheduleOccurrenceVoidReconciler.splitPartialOccurrence(
        totalAmountMinor: 100000,
        principalMinor: 80000,
        interestMinor: 15000,
        feeMinor: 5000,
        paidAmountMinor: 37500,
        remainingAmountMinor: 62500,
      );
      expect(
        split.paidPrincipalMinor! +
            split.paidInterestMinor! +
            split.paidFeeMinor!,
        37500,
      );
      expect(
        split.remainingPrincipalMinor! +
            split.remainingInterestMinor! +
            split.remainingFeeMinor!,
        62500,
      );
      expect(
        split.paidPrincipalMinor! + split.remainingPrincipalMinor!,
        80000,
      );
      expect(
        split.paidInterestMinor! + split.remainingInterestMinor!,
        15000,
      );
      expect(split.paidFeeMinor! + split.remainingFeeMinor!, 5000);
    });
  });

  group('plan', () {
    test('reverts full occurrence and bumps updated_at monotonically', () {
      final sched = makeInstallmentSchedule(uuid: 's-1', updatedAt: 5000);
      const occ = ScheduleOccurrence(
        uuid: 'o-1',
        scheduleUuid: 's-1',
        sequence: 1,
        dueDate: '2027-01-15',
        amountMinor: 100000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.paid,
        paidDate: '2027-01-14',
        linkedEntryUuid: 'e-1',
        sync: SyncMeta(updatedAt: 5000),
      );

      // Even if caller passes an equal or earlier clock timestamp, output is strictly greater.
      final plan = ScheduleOccurrenceVoidReconciler.plan(
        originalEntryUuid: 'e-1',
        originalEntryDate: '2027-01-14',
        originalPostings: makeLoanPaymentPostings('e-1'),
        schedules: [sched],
        liveOccurrences: const [occ],
        accounts: allAccounts,
        nowEpochMs: 5000,
      );

      expect(plan.softDeletedOccurrences, isEmpty);
      expect(plan.updatedOccurrences, hasLength(1));
      final reverted = plan.updatedOccurrences.single;
      expect(reverted.status, ScheduleOccurrenceStatus.unpaid);
      expect(reverted.paidDate, isNull);
      expect(reverted.linkedEntryUuid, isNull);
      expect(reverted.sync.updatedAt, greaterThan(5000));

      expect(plan.updatedSchedules, hasLength(1));
      expect(plan.updatedSchedules.single.active, isTrue);
      expect(plan.updatedSchedules.single.remainingCycles, 1);
      expect(plan.updatedSchedules.single.nextRunDate, '2027-01-15');
    });

    test('reactivates Paid Off parent schedule but leaves manually paused schedule paused', () {
      final paidOffSched = makeInstallmentSchedule(
        uuid: 's-paid-off',
        active: false,
        remainingCycles: 0,
        nextRunDate: '2027-02-15',
      );
      const paidOffOcc = ScheduleOccurrence(
        uuid: 'o-final',
        scheduleUuid: 's-paid-off',
        sequence: 2,
        dueDate: '2027-02-15',
        amountMinor: 100000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.paid,
        paidDate: '2027-02-15',
        linkedEntryUuid: 'e-final',
        sync: SyncMeta(updatedAt: 2000),
      );

      final reactivatedPlan = ScheduleOccurrenceVoidReconciler.plan(
        originalEntryUuid: 'e-final',
        originalEntryDate: '2027-02-15',
        originalPostings: makeLoanPaymentPostings('e-final'),
        schedules: [paidOffSched],
        liveOccurrences: const [paidOffOcc],
        accounts: allAccounts,
        nowEpochMs: 3000,
      );
      expect(reactivatedPlan.updatedSchedules.single.active, isTrue);
      expect(reactivatedPlan.updatedSchedules.single.remainingCycles, 1);
      expect(reactivatedPlan.updatedSchedules.single.sync.updatedAt, 3000);

      // Manually paused schedule still has an unpaid occurrence (prevUnpaid == 1, remainingCycles == 1).
      final pausedSched = makeInstallmentSchedule(
        uuid: 's-paused',
        active: false,
        remainingCycles: 1,
        nextRunDate: '2027-03-15',
      );
      const pausedPaid = ScheduleOccurrence(
        uuid: 'o-p1',
        scheduleUuid: 's-paused',
        sequence: 1,
        dueDate: '2027-02-15',
        amountMinor: 100000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.paid,
        paidDate: '2027-02-15',
        linkedEntryUuid: 'e-paused',
      );
      const pausedUnpaid = ScheduleOccurrence(
        uuid: 'o-p2',
        scheduleUuid: 's-paused',
        sequence: 2,
        dueDate: '2027-03-15',
        amountMinor: 100000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.unpaid,
      );

      final pausedPlan = ScheduleOccurrenceVoidReconciler.plan(
        originalEntryUuid: 'e-paused',
        originalEntryDate: '2027-02-15',
        originalPostings: makeLoanPaymentPostings('e-paused'),
        schedules: [pausedSched],
        liveOccurrences: const [pausedPaid, pausedUnpaid],
        accounts: allAccounts,
        nowEpochMs: 4000,
      );
      expect(pausedPlan.updatedSchedules.single.active, isFalse);
      expect(pausedPlan.updatedSchedules.single.remainingCycles, 2);
      expect(pausedPlan.updatedSchedules.single.nextRunDate, '2027-02-15');
    });

    test('merges partial split back into unpaid sibling, soft-deletes voided slice, and restores memo', () {
      final sched = makeInstallmentSchedule(uuid: 's-1');
      final split = ScheduleOccurrenceVoidReconciler.splitPartialOccurrence(
        totalAmountMinor: 100000,
        principalMinor: 80000,
        interestMinor: 15000,
        feeMinor: 5000,
        paidAmountMinor: 40000,
        remainingAmountMinor: 60000,
      );
      final paidSlice = ScheduleOccurrence(
        uuid: 'o-1',
        scheduleUuid: 's-1',
        sequence: 1,
        dueDate: '2027-01-15',
        amountMinor: 40000,
        principalMinor: split.paidPrincipalMinor,
        interestMinor: split.paidInterestMinor,
        feeMinor: split.paidFeeMinor,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.paid,
        paidDate: '2027-01-10',
        linkedEntryUuid: 'e-partial',
        memo: 'BillEase (#1/3) (Partial)',
        sync: const SyncMeta(updatedAt: 2000),
      );
      final unpaidRemainder = ScheduleOccurrence(
        uuid: 'o-rem',
        scheduleUuid: 's-1',
        sequence: 1,
        dueDate: '2027-01-25',
        amountMinor: 60000,
        principalMinor: split.remainingPrincipalMinor,
        interestMinor: split.remainingInterestMinor,
        feeMinor: split.remainingFeeMinor,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.unpaid,
        memo: 'Remaining balance (#1)',
        sync: const SyncMeta(updatedAt: 2000),
      );

      final plan = ScheduleOccurrenceVoidReconciler.plan(
        originalEntryUuid: 'e-partial',
        originalEntryDate: '2027-01-10',
        originalPostings: makeLoanPaymentPostings('e-partial', amountMinor: 40000),
        schedules: [sched],
        liveOccurrences: [paidSlice, unpaidRemainder],
        accounts: allAccounts,
        nowEpochMs: 5000,
      );

      expect(plan.softDeletedOccurrences, hasLength(1));
      final tombstone = plan.softDeletedOccurrences.single;
      expect(tombstone.uuid, 'o-1');
      expect(tombstone.linkedEntryUuid, isNull);
      expect(tombstone.sync.deletedAt, 5000);
      expect(tombstone.sync.updatedAt, 5000);

      expect(plan.updatedOccurrences, hasLength(1));
      final merged = plan.updatedOccurrences.single;
      expect(merged.uuid, 'o-rem');
      expect(merged.status, ScheduleOccurrenceStatus.unpaid);
      expect(merged.amountMinor, 100000);
      expect(merged.principalMinor, 80000);
      expect(merged.interestMinor, 15000);
      expect(merged.feeMinor, 5000);
      expect(merged.memo, 'BillEase (#1/3)');
    });

    test('reverts voided slice itself when sibling remainder is already paid', () {
      final sched = makeInstallmentSchedule(
        uuid: 's-1',
        active: false,
        remainingCycles: 0,
      );
      const slice1 = ScheduleOccurrence(
        uuid: 'o-1',
        scheduleUuid: 's-1',
        sequence: 1,
        dueDate: '2027-01-15',
        amountMinor: 40000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.paid,
        paidDate: '2027-01-10',
        linkedEntryUuid: 'e-1',
        memo: 'BillEase (#1/3) (Partial)',
      );
      const slice2Paid = ScheduleOccurrence(
        uuid: 'o-rem',
        scheduleUuid: 's-1',
        sequence: 1,
        dueDate: '2027-01-25',
        amountMinor: 60000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.paid,
        paidDate: '2027-01-20',
        linkedEntryUuid: 'e-2',
        memo: 'Remaining balance (#1)',
      );

      final plan = ScheduleOccurrenceVoidReconciler.plan(
        originalEntryUuid: 'e-1',
        originalEntryDate: '2027-01-10',
        originalPostings: makeLoanPaymentPostings('e-1', amountMinor: 40000),
        schedules: [sched],
        liveOccurrences: const [slice1, slice2Paid],
        accounts: allAccounts,
        nowEpochMs: 6000,
      );

      expect(plan.softDeletedOccurrences, isEmpty);
      expect(plan.updatedOccurrences, hasLength(1));
      expect(plan.updatedOccurrences.single.uuid, 'o-1');
      expect(
        plan.updatedOccurrences.single.status,
        ScheduleOccurrenceStatus.unpaid,
      );
      expect(plan.updatedOccurrences.single.linkedEntryUuid, isNull);
      expect(plan.updatedSchedules.single.active, isTrue);
      expect(plan.updatedSchedules.single.remainingCycles, 1);
    });

    test('re-links replacement when liability still matches and rolls back otherwise', () {
      final sched = makeInstallmentSchedule(uuid: 's-1');
      const occ = ScheduleOccurrence(
        uuid: 'o-1',
        scheduleUuid: 's-1',
        sequence: 1,
        dueDate: '2027-01-15',
        amountMinor: 100000,
        currencyCode: 'PHP',
        status: ScheduleOccurrenceStatus.paid,
        paidDate: '2027-01-14',
        linkedEntryUuid: 'e-orig',
      );

      final sameLiabPlan = ScheduleOccurrenceVoidReconciler.plan(
        originalEntryUuid: 'e-orig',
        originalEntryDate: '2027-01-14',
        originalPostings: makeLoanPaymentPostings('e-orig'),
        replacement: EntryDraft(
          date: '2027-01-15',
          kind: EntryKind.transfer,
          memo: 'Edited wallet & date',
          postings: [
            PostingDraft.debit(
              accountUuid: loanA.uuid,
              amountMinor: 100000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: wallet2.uuid,
              amountMinor: 100000,
              currencyCode: 'PHP',
            ),
          ],
        ),
        replacementEntryUuid: 'e-new',
        schedules: [sched],
        liveOccurrences: const [occ],
        accounts: allAccounts,
        nowEpochMs: 7000,
      );
      expect(sameLiabPlan.softDeletedOccurrences, isEmpty);
      expect(sameLiabPlan.updatedSchedules, isEmpty);
      expect(sameLiabPlan.updatedOccurrences.single.linkedEntryUuid, 'e-new');
      expect(sameLiabPlan.updatedOccurrences.single.paidDate, '2027-01-15');
      expect(
        sameLiabPlan.updatedOccurrences.single.status,
        ScheduleOccurrenceStatus.paid,
      );

      final wrongLiabPlan = ScheduleOccurrenceVoidReconciler.plan(
        originalEntryUuid: 'e-orig',
        originalEntryDate: '2027-01-14',
        originalPostings: makeLoanPaymentPostings('e-orig'),
        replacement: EntryDraft(
          date: '2027-01-15',
          kind: EntryKind.transfer,
          postings: [
            PostingDraft.debit(
              accountUuid: loanB.uuid,
              amountMinor: 100000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: cash.uuid,
              amountMinor: 100000,
              currencyCode: 'PHP',
            ),
          ],
        ),
        replacementEntryUuid: 'e-wrong',
        schedules: [sched],
        liveOccurrences: const [occ],
        accounts: allAccounts,
        nowEpochMs: 8000,
      );
      expect(
        wrongLiabPlan.updatedOccurrences.single.status,
        ScheduleOccurrenceStatus.unpaid,
      );
      expect(wrongLiabPlan.updatedOccurrences.single.linkedEntryUuid, isNull);

      // Same liability but changed net debit amount -> must roll back (not relink).
      final changedAmountPlan = ScheduleOccurrenceVoidReconciler.plan(
        originalEntryUuid: 'e-orig',
        originalEntryDate: '2027-01-14',
        originalPostings: makeLoanPaymentPostings('e-orig', amountMinor: 100000),
        replacement: EntryDraft(
          date: '2027-01-14',
          kind: EntryKind.transfer,
          memo: 'Edited amount',
          postings: [
            PostingDraft.debit(
              accountUuid: loanA.uuid,
              amountMinor: 80000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: cash.uuid,
              amountMinor: 80000,
              currencyCode: 'PHP',
            ),
          ],
        ),
        replacementEntryUuid: 'e-changed-amt',
        schedules: [sched],
        liveOccurrences: const [occ],
        accounts: allAccounts,
        nowEpochMs: 9000,
      );
      expect(
        changedAmountPlan.updatedOccurrences.single.status,
        ScheduleOccurrenceStatus.unpaid,
      );
      expect(
        changedAmountPlan.updatedOccurrences.single.linkedEntryUuid,
        isNull,
      );
      expect(changedAmountPlan.updatedSchedules.single.active, isTrue);
    });
  });
}
