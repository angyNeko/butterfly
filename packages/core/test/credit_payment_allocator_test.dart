// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('CreditFacilityCalculator & CreditPaymentAllocator', () {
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
    const card = LedgerAccount(
      uuid: 'cc-1',
      accountGroupUuid: 'g-cc',
      currencyCode: 'PHP',
      name: 'Maya Landers',
      nature: AccountNature.liability,
      accountSubtype: AccountSubtype.creditCard,
      creditLimitMinor: 5000000,
      statementDay: 10,
      dueDay: 25,
    );

    test(
      'stacks multiple installments + straight usage with exact currentDueMinor and totalCreditLockedMinor',
      () {
        final s1 = LedgerSchedule(
          uuid: 's-1',
          name: 'Phone 6m',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: card.uuid,
          nextRunDate: '2027-01-25',
          remainingCycles: 2,
          templateJson: const ScheduleTemplate(
            amountMinor: 100000,
            currencyCode: 'PHP',
            liabilityAccountUuid: 'cc-1',
            sourceEntryDate: '2026-12-01',
          ).toJsonString(),
        );
        final s2 = LedgerSchedule(
          uuid: 's-2',
          name: 'Laptop 6m',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: card.uuid,
          nextRunDate: '2027-01-25',
          remainingCycles: 2,
          templateJson: const ScheduleTemplate(
            amountMinor: 200000,
            currencyCode: 'PHP',
            liabilityAccountUuid: 'cc-1',
            sourceEntryDate: '2026-12-05',
          ).toJsonString(),
        );

        const occs = [
          // Overdue
          ScheduleOccurrence(
            uuid: 'o-1',
            scheduleUuid: 's-1',
            sequence: 1,
            dueDate: '2026-12-25',
            amountMinor: 100000,
            principalMinor: 90000,
            interestMinor: 10000,
            currencyCode: 'PHP',
          ),
          // Current cycle
          ScheduleOccurrence(
            uuid: 'o-2',
            scheduleUuid: 's-2',
            sequence: 1,
            dueDate: '2027-01-25',
            amountMinor: 200000,
            principalMinor: 180000,
            interestMinor: 20000,
            currencyCode: 'PHP',
          ),
          // Future month
          ScheduleOccurrence(
            uuid: 'o-3',
            scheduleUuid: 's-2',
            sequence: 2,
            dueDate: '2027-02-25',
            amountMinor: 200000,
            principalMinor: 180000,
            interestMinor: 20000,
            currencyCode: 'PHP',
          ),
        ];

        // Partial allocation already applied to o-1 (₱400 of ₱1,000)
        const allocs = [
          OccurrenceAllocation(
            uuid: 'a-1',
            occurrenceUuid: 'o-1',
            entryUuid: 'e-prev',
            principalMinor: 36000,
            interestMinor: 4000,
            allocatedAt: '2027-01-01',
          ),
        ];

        final summary = CreditFacilityCalculator.compute(
          account: card,
          currentBalanceMinor: 800000,
          entries: const [],
          schedules: [s1, s2],
          occurrences: occs,
          allocations: allocs,
          today: DateTime(2027, 1, 15),
        );

        expect(summary.totalCreditLockedMinor, 800000);
        expect(summary.pastDueMinor, 60000); // 100000 - 40000
        expect(summary.currentCycleInstallmentsDueMinor, 200000);
        expect(summary.currentDueMinor, 260000);
        expect(summary.installmentPlans, hasLength(2));

        // Waterfall: ₱3,000 payment spans overdue o-1 (₱600) + current o-2 (₱2,000)
        // + overflow ₱400 to unbilled usage (does NOT prepay future o-3!).
        final plan = CreditPaymentAllocator.planWaterfall(
          paymentMinor: 300000,
          summary: summary,
          schedules: [s1, s2],
          occurrences: occs,
          existingAllocations: allocs,
          prepayFutureInstallments: false,
          today: DateTime(2027, 1, 15),
        );
        expect(plan.occurrenceAllocations, hasLength(2));
        expect(plan.occurrenceAllocations[0].occurrence.uuid, 'o-1');
        expect(plan.occurrenceAllocations[0].totalMinor, 60000);
        expect(plan.occurrenceAllocations[1].occurrence.uuid, 'o-2');
        expect(plan.occurrenceAllocations[1].totalMinor, 200000);
        expect(plan.unbilledUsageOverflowMinor, 40000);

        // Opt-in prepayFutureInstallments allocates overflow to o-3!
        final prepayPlan = CreditPaymentAllocator.planWaterfall(
          paymentMinor: 300000,
          summary: summary,
          schedules: [s1, s2],
          occurrences: occs,
          existingAllocations: allocs,
          prepayFutureInstallments: true,
          today: DateTime(2027, 1, 15),
        );
        expect(prepayPlan.occurrenceAllocations, hasLength(3));
        expect(prepayPlan.occurrenceAllocations[2].occurrence.uuid, 'o-3');
        expect(prepayPlan.occurrenceAllocations[2].totalMinor, 40000);
        expect(prepayPlan.unbilledUsageOverflowMinor, 0);
      },
    );

    test(
      'moving an account across UI account_groups does not alter engine behavior when accountSubtype is set',
      () {
        const movedCard = LedgerAccount(
          uuid: 'cc-moved',
          accountGroupUuid: 'g-bnpl', // Moved into BNPL UI group!
          currencyCode: 'PHP',
          name: 'Atome Card',
          nature: AccountNature.liability,
          accountSubtype: AccountSubtype.creditCard, // Still creditCard!
        );
        final groups = {'g-cc': ccGroup, 'g-bnpl': bnplGroup};
        expect(isRevolvingCreditCardAccount(movedCard, groups), isTrue);
        expect(isBnplOrLoanAccount(movedCard, groups), isFalse);
      },
    );

    test(
      'Maya Landers regression: currentUsageMinor + unpaidBilledRevolvingMinor never exceeds max(0, balance - unpaidInstallmentPrincipal)',
      () {
        final unbilledSwipe = EntryWithDetails(
          entry: const LedgerEntry(
            uuid: 'e-swipe-1',
            date: '2026-12-20',
            kind: EntryKind.expense,
            memo: 'Big purchase',
          ),
          postings: const [
            LedgerPosting(
              uuid: 'p-1',
              entryUuid: 'e-swipe-1',
              accountUuid: 'cc-1',
              creditMinor: 1817357, // CR liability = ₱18,173.57 swipe
              currencyCode: 'PHP',
            ),
            LedgerPosting(
              uuid: 'p-2',
              entryUuid: 'e-swipe-1',
              accountUuid: 'exp-1',
              debitMinor: 1817357,
              currencyCode: 'PHP',
            ),
          ],
        );
        // Suppose the user already paid most of the card off so balance is only ₱1,918.48.
        final summary = CreditFacilityCalculator.compute(
          account: card,
          currentBalanceMinor: 191848,
          entries: [unbilledSwipe],
          schedules: const [],
          occurrences: const [],
          allocations: const [],
          today: DateTime(2027, 1, 2),
        );
        expect(summary.currentUsageMinor, lessThanOrEqualTo(191848));
        expect(
          summary.currentUsageMinor + summary.unpaidBilledRevolvingMinor,
          lessThanOrEqualTo(191848),
        );
      },
    );

    test(
      'Home Credit regression: future due date (2027-01-21 on 2027-01-02) is Current-Cycle Installment, NOT Past Due',
      () {
        const homeCredit = LedgerAccount(
          uuid: 'hc-1',
          accountGroupUuid: 'g-bnpl',
          currencyCode: 'PHP',
          name: 'Home Credit',
          nature: AccountNature.liability,
          accountSubtype: AccountSubtype.installmentLoan,
          dueDay: 21,
        );
        final sched = LedgerSchedule(
          uuid: 's-hc',
          name: 'XIAOMI Loan',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: homeCredit.uuid,
          nextRunDate: '2027-01-21',
          templateJson: ScheduleTemplate(
            amountMinor: 291100,
            currencyCode: 'PHP',
            liabilityAccountUuid: homeCredit.uuid,
          ).toJsonString(),
        );
        const occ = ScheduleOccurrence(
          uuid: 'o-hc-5',
          scheduleUuid: 's-hc',
          sequence: 5,
          dueDate: '2027-01-21',
          amountMinor: 291100,
          principalMinor: 291100,
          currencyCode: 'PHP',
        );
        final summary = CreditFacilityCalculator.compute(
          account: homeCredit,
          profile: const CreditProfile(
            accountUuid: 'hc-1',
            dueDay: 21,
            repaymentMode: CreditRepaymentMode.scheduleOnly,
          ),
          currentBalanceMinor: 0,
          entries: const [],
          schedules: [sched],
          occurrences: const [occ],
          allocations: const [],
          today: DateTime(2027, 1, 2),
        );
        expect(summary.pastDueMinor, 0);
        expect(summary.currentCycleInstallmentsDueMinor, 291100);
        expect(summary.currentDueMinor, 291100);
      },
    );

    test(
      'LazPayLater regression: when statementDay == null, 2027-01-16 due on 2027-01-02 appears in currentCycleInstallmentsDueMinor',
      () {
        const laz = LedgerAccount(
          uuid: 'laz-1',
          accountGroupUuid: 'g-bnpl',
          currencyCode: 'PHP',
          name: 'LazPayLater',
          nature: AccountNature.liability,
          accountSubtype: AccountSubtype.creditLine,
        );
        final sched = LedgerSchedule(
          uuid: 's-laz',
          name: 'LazPayLater',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: laz.uuid,
          nextRunDate: '2027-01-16',
          templateJson: ScheduleTemplate(
            amountMinor: 694253,
            currencyCode: 'PHP',
            liabilityAccountUuid: laz.uuid,
          ).toJsonString(),
        );
        const occ = ScheduleOccurrence(
          uuid: 'o-laz-1',
          scheduleUuid: 's-laz',
          sequence: 1,
          dueDate: '2027-01-16',
          amountMinor: 694253,
          principalMinor: 694253,
          currencyCode: 'PHP',
        );
        final summary = CreditFacilityCalculator.compute(
          account: laz,
          profile: const CreditProfile(
            accountUuid: 'laz-1',
            repaymentMode: CreditRepaymentMode.hybrid,
          ),
          currentBalanceMinor: 798519,
          entries: const [],
          schedules: [sched],
          occurrences: const [occ],
          allocations: const [],
          today: DateTime(2027, 1, 2),
        );
        expect(summary.pastDueMinor, 0);
        expect(summary.currentCycleInstallmentsDueMinor, 694253);
        expect(summary.currentDueMinor, 694253);
      },
    );
  });
}
