// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

EntryWithDetails _makeCardEntry({
  required String uuid,
  required String date,
  required String cardUuid,
  int debitMinor = 0,
  int creditMinor = 0,
  String currencyCode = 'PHP',
  EntryKind kind = EntryKind.expense,
  EntryStatus status = EntryStatus.posted,
  String? reversedEntryUuid,
}) {
  return EntryWithDetails(
    entry: LedgerEntry(
      uuid: uuid,
      date: date,
      kind: kind,
      status: status,
      reversedEntryUuid: reversedEntryUuid,
    ),
    postings: [
      LedgerPosting(
        uuid: '$uuid-p1',
        entryUuid: uuid,
        accountUuid: cardUuid,
        debitMinor: debitMinor,
        creditMinor: creditMinor,
        currencyCode: currencyCode,
      ),
    ],
  );
}

void main() {
  const mayaCard = LedgerAccount(
    uuid: 'cc-maya',
    accountGroupUuid: 'grp-cc',
    currencyCode: 'PHP',
    name: 'Maya Landers',
    nature: AccountNature.liability,
    creditLimitMinor: 5000000, // ₱50,000.00
    statementDay: 15,
    dueDay: 5,
  );

  group('CreditCardCycleCalculator', () {
    test('tracks statement due, partial payment, unbilled spend, and remaining limit', () {
      // Today is Dec 22, 2026 -> last statement closed Dec 15, 2026, due Jan 5, 2027.
      final entries = [
        // Charge before statement cutoff: ₱8,000.00
        _makeCardEntry(
          uuid: 'e1',
          date: '2026-12-10',
          cardUuid: mayaCard.uuid,
          creditMinor: 800000,
        ),
        // Unbilled charge after statement cutoff: ₱2,000.00
        _makeCardEntry(
          uuid: 'e2',
          date: '2026-12-18',
          cardUuid: mayaCard.uuid,
          creditMinor: 200000,
        ),
        // Partial payment after statement cutoff: ₱5,000.00
        _makeCardEntry(
          uuid: 'e3',
          date: '2026-12-20',
          cardUuid: mayaCard.uuid,
          debitMinor: 500000,
          kind: EntryKind.transfer,
        ),
      ];

      final summary = CreditCardCycleCalculator.compute(
        account: mayaCard,
        currentBalanceMinor: 500000, // 8k + 2k - 5k = 5k owed
        entries: entries,
        today: DateTime(2026, 12, 22),
      );

      expect(summary.lastStatementDate, '2026-12-15');
      expect(summary.nextStatementDate, '2027-01-15');
      expect(summary.dueDate, '2027-01-05');
      expect(summary.daysUntilDue, 14);
      expect(summary.statementBalanceMinor, 800000);
      expect(summary.paymentsSinceStatementMinor, 500000);
      expect(summary.remainingStatementDueMinor, 300000); // 8k - 5k = 3k due
      expect(summary.unbilledChargesMinor, 200000);
      expect(summary.availableCreditMinor, 4500000); // 50k - 5k = 45k left
      expect(summary.isStatementPaid, isFalse);
      expect(summary.isOverdue, isFalse);
      expect(summary.isOverpaid, isFalse);
      expect(summary.suggestedPaymentMinor, 300000);
    });

    test('marks statement paid in full while keeping unbilled charges visible', () {
      final entries = [
        _makeCardEntry(
          uuid: 'e1',
          date: '2026-12-10',
          cardUuid: mayaCard.uuid,
          creditMinor: 800000,
        ),
        _makeCardEntry(
          uuid: 'e2',
          date: '2026-12-18',
          cardUuid: mayaCard.uuid,
          creditMinor: 200000,
        ),
        _makeCardEntry(
          uuid: 'e3',
          date: '2026-12-20',
          cardUuid: mayaCard.uuid,
          debitMinor: 800000,
          kind: EntryKind.transfer,
        ),
      ];

      final summary = CreditCardCycleCalculator.compute(
        account: mayaCard,
        currentBalanceMinor: 200000,
        entries: entries,
        today: DateTime(2026, 12, 22),
      );

      expect(summary.isStatementPaid, isTrue);
      expect(summary.remainingStatementDueMinor, 0);
      expect(summary.unbilledChargesMinor, 200000);
      expect(summary.availableCreditMinor, 4800000);
      expect(summary.suggestedPaymentMinor, 200000);
    });

    test('handles overpayment (credit balance > limit) and ignores voided entries', () {
      final entries = [
        _makeCardEntry(
          uuid: 'e1',
          date: '2026-12-10',
          cardUuid: mayaCard.uuid,
          creditMinor: 300000,
        ),
        _makeCardEntry(
          uuid: 'e-void',
          date: '2026-12-12',
          cardUuid: mayaCard.uuid,
          creditMinor: 999900,
          status: EntryStatus.voided,
        ),
        _makeCardEntry(
          uuid: 'e2',
          date: '2026-12-18',
          cardUuid: mayaCard.uuid,
          debitMinor: 350000,
          kind: EntryKind.transfer,
        ),
      ];

      final summary = CreditCardCycleCalculator.compute(
        account: mayaCard,
        currentBalanceMinor: -50000, // overpaid ₱500.00
        entries: entries,
        today: DateTime(2026, 12, 22),
      );

      expect(summary.statementBalanceMinor, 300000);
      expect(summary.remainingStatementDueMinor, 0);
      expect(summary.isOverpaid, isTrue);
      expect(summary.overpaidCreditMinor, 50000);
      expect(summary.availableCreditMinor, 5050000); // ₱50,500.00
      expect(summary.utilizationPercent, 0);
    });

    test('detects overdue unpaid statement and rolls due date forward once paid', () {
      // Today is Jan 8, 2027 (past Jan 5 due date, before Jan 15 next statement).
      final unpaidEntries = [
        _makeCardEntry(
          uuid: 'e1',
          date: '2026-12-10',
          cardUuid: mayaCard.uuid,
          creditMinor: 400000,
        ),
      ];
      final overdue = CreditCardCycleCalculator.compute(
        account: mayaCard,
        currentBalanceMinor: 400000,
        entries: unpaidEntries,
        today: DateTime(2027, 1, 8),
      );
      expect(overdue.dueDate, '2027-01-05');
      expect(overdue.daysUntilDue, -3);
      expect(overdue.isOverdue, isTrue);

      final paidEntries = [
        ...unpaidEntries,
        _makeCardEntry(
          uuid: 'e2',
          date: '2027-01-04',
          cardUuid: mayaCard.uuid,
          debitMinor: 400000,
          kind: EntryKind.transfer,
        ),
      ];
      final paid = CreditCardCycleCalculator.compute(
        account: mayaCard,
        currentBalanceMinor: 0,
        entries: paidEntries,
        today: DateTime(2027, 1, 8),
      );
      expect(paid.isOverdue, isFalse);
      expect(paid.isStatementPaid, isTrue);
      // Rolls forward to next cycle's due date (Feb 5, 2027).
      expect(paid.dueDate, '2027-02-05');
    });

    test('handles same-month dueDay > statementDay and February month-end clamping', () {
      const monthEndCard = LedgerAccount(
        uuid: 'cc-eom',
        accountGroupUuid: 'grp-cc',
        currencyCode: 'PHP',
        name: 'EOM Card',
        nature: AccountNature.liability,
        creditLimitMinor: 2000000,
        statementDay: 5,
        dueDay: 31,
      );

      final summary = CreditCardCycleCalculator.compute(
        account: monthEndCard,
        currentBalanceMinor: 100000,
        entries: [
          _makeCardEntry(
            uuid: 'e1',
            date: '2026-02-03',
            cardUuid: monthEndCard.uuid,
            creditMinor: 100000,
          ),
        ],
        today: DateTime(2026, 2, 10),
      );

      expect(summary.lastStatementDate, '2026-02-05');
      expect(summary.nextStatementDate, '2026-03-05');
      // Feb 2026 has 28 days, so dueDay 31 clamps cleanly to 2026-02-28.
      expect(summary.dueDate, '2026-02-28');
      expect(summary.daysUntilDue, 18);
    });

    test('Maya Easy Credit interest helpers & remaining credit reflects principal only', () {
      // Rate parsing & formatting
      expect(CreditCardCycleCalculator.parseInterestRateBps('5'), 500);
      expect(CreditCardCycleCalculator.parseInterestRateBps('6.99%'), 699);
      expect(CreditCardCycleCalculator.parseInterestRateBps('5.50'), 550);
      expect(CreditCardCycleCalculator.parseInterestRateBps(''), isNull);
      expect(CreditCardCycleCalculator.parseInterestRateBps('-2'), isNull);

      expect(CreditCardCycleCalculator.formatInterestRatePercent(500), '5');
      expect(CreditCardCycleCalculator.formatInterestRatePercent(550), '5.5');
      expect(CreditCardCycleCalculator.formatInterestRatePercent(699), '6.99');

      // ₱10,000 principal @ 5% = ₱500 fee
      expect(
        CreditCardCycleCalculator.computeInterestMinor(1000000, 500),
        50000,
      );
      expect(
        CreditCardCycleCalculator.impliedInterestRateBps(
          principalMinor: 1000000,
          feeMinor: 69900,
        ),
        699,
      );

      // Gross payment ₱10,500 @ 5% splits back into ₱10,000 principal + ₱500 fee
      final split = CreditCardCycleCalculator.splitGrossPayment(
        grossMinor: 1050000,
        rateBps: 500,
      );
      expect(split.principalMinor, 1000000);
      expect(split.feeMinor, 50000);

      // Maya Easy Credit: ₱15,000 limit, 5% fixed fee, ₱10,000 drawn
      const mayaEasyCredit = LedgerAccount(
        uuid: 'cc-maya-ec',
        accountGroupUuid: 'grp-cc',
        currencyCode: 'PHP',
        name: 'Maya Easy Credit',
        nature: AccountNature.liability,
        creditLimitMinor: 1500000, // ₱15,000
        interestRateBps: 500, // 5%
      );

      final summary = CreditCardCycleCalculator.compute(
        account: mayaEasyCredit,
        currentBalanceMinor: 1000000, // ₱10,000 principal drawn
        entries: const [],
        today: DateTime(2026, 12, 8),
      );

      // Remaining credit MUST be ₱5,000 (15k - 10k), NOT 15k - 10.5k!
      expect(summary.availableCreditMinor, 500000);
      expect(summary.hasInterestRate, isTrue);
      expect(summary.estimatedInterestMinor, 50000); // ₱500
      expect(summary.estimatedTotalPayoffMinor, 1050000); // ₱10,500
    });

    test('unbilled CC installment principal locks credit limit without inflating statement due', () {
      // BPI Card: ₱100,000 limit, statement day 15, due day 5.
      // Posted statement balance as of Dec 15 = ₱10,000 (billed).
      // Plus an active 0%/interest CC installment schedule with 3 occurrences:
      //   #1 paid (₱5,000 principal) — must NOT be counted as unbilled
      //   #2 unpaid (₱5,000 principal + ₱500 interest = ₱5,500) — only ₱5,000 principal locked
      //   #3 unpaid (₱5,000 principal + ₱500 interest = ₱5,500) — only ₱5,000 principal locked
      //   #4 skipped (₱5,000) — must NOT be counted
      const bpiCard = LedgerAccount(
        uuid: 'cc-bpi',
        accountGroupUuid: 'grp-cc',
        currencyCode: 'PHP',
        name: 'BPI Visa',
        nature: AccountNature.liability,
        creditLimitMinor: 10000000, // ₱100,000
        statementDay: 15,
        dueDay: 5,
      );

      final stmtCharge = EntryWithDetails(
        entry: const LedgerEntry(
          uuid: 'e-stmt-1',
          date: '2026-12-10',
          kind: EntryKind.expense,
          status: EntryStatus.posted,
        ),
        postings: const [
          LedgerPosting(
            uuid: 'p-1',
            entryUuid: 'e-stmt-1',
            accountUuid: 'exp-food',
            debitMinor: 1000000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'p-2',
            entryUuid: 'e-stmt-1',
            accountUuid: 'cc-bpi',
            creditMinor: 1000000,
            currencyCode: 'PHP',
          ),
        ],
      );

      final ccInstallment = LedgerSchedule(
        uuid: 'sched-cc-inst',
        name: 'Phone 0% Installment',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        nextRunDate: '2027-01-15',
        templateJson: const ScheduleTemplate(
          amountMinor: 550000,
          currencyCode: 'PHP',
          liabilityAccountUuid: 'cc-bpi',
        ).toJsonString(),
      );

      final otherLoan = LedgerSchedule(
        uuid: 'sched-other-loan',
        name: 'BillEase Loan',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        nextRunDate: '2027-01-15',
        templateJson: const ScheduleTemplate(
          amountMinor: 300000,
          currencyCode: 'PHP',
          liabilityAccountUuid: 'loan-billease',
        ).toJsonString(),
      );

      final occurrences = const [
        ScheduleOccurrence(
          uuid: 'occ-1',
          scheduleUuid: 'sched-cc-inst',
          sequence: 1,
          dueDate: '2026-12-15',
          amountMinor: 550000,
          principalMinor: 500000,
          interestMinor: 50000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.paid,
          linkedEntryUuid: 'e-paid-1',
        ),
        ScheduleOccurrence(
          uuid: 'occ-2',
          scheduleUuid: 'sched-cc-inst',
          sequence: 2,
          dueDate: '2027-01-15',
          amountMinor: 550000,
          principalMinor: 500000,
          interestMinor: 50000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        ),
        ScheduleOccurrence(
          uuid: 'occ-3',
          scheduleUuid: 'sched-cc-inst',
          sequence: 3,
          dueDate: '2027-02-15',
          amountMinor: 550000,
          principalMinor: 500000,
          interestMinor: 50000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        ),
        ScheduleOccurrence(
          uuid: 'occ-4',
          scheduleUuid: 'sched-cc-inst',
          sequence: 4,
          dueDate: '2027-03-15',
          amountMinor: 500000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.skipped,
        ),
        ScheduleOccurrence(
          uuid: 'occ-other',
          scheduleUuid: 'sched-other-loan',
          sequence: 1,
          dueDate: '2027-01-15',
          amountMinor: 300000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        ),
      ];

      final convertedPurchase = EntryWithDetails(
        entry: const LedgerEntry(
          uuid: 'e-phone-conv',
          date: '2026-12-12',
          kind: EntryKind.expense,
          status: EntryStatus.posted,
        ),
        postings: const [
          LedgerPosting(
            uuid: 'p-pc-1',
            entryUuid: 'e-phone-conv',
            accountUuid: 'exp-shop',
            debitMinor: 1000000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'p-pc-2',
            entryUuid: 'e-phone-conv',
            accountUuid: 'cc-bpi',
            creditMinor: 1000000,
            currencyCode: 'PHP',
          ),
        ],
      );

      final summary = CreditCardCycleCalculator.compute(
        account: bpiCard,
        currentBalanceMinor: 2000000, // ₱10k revolving + ₱10k converted unpaid installments already posted
        entries: [stmtCharge, convertedPurchase],
        schedules: [ccInstallment, otherLoan],
        occurrences: occurrences,
        today: DateTime(2026, 12, 20),
      );

      // Statement balance & remaining due stay strictly on billed/posted ₱10,000!
      expect(summary.statementBalanceMinor, 1000000);
      expect(summary.remainingStatementDueMinor, 1000000);
      // Unbilled installment principal = ₱5,000 + ₱5,000 = ₱10,000 (not ₱11,000 with interest!)
      expect(summary.unbilledInstallmentPrincipalMinor, 1000000);
      // Decision #3: totalCreditLockedMinor does NOT add converted installment principal on top of currentBalanceMinor!
      expect(summary.totalCreditLockedMinor, 2000000);
      expect(summary.availableCreditMinor, 8000000); // ₱80,000
      expect(summary.utilizationPercent, 20);
      expect(summary.dueDate, '2027-01-05');
      expect(summary.nextCycleDueDate, '2027-02-05');
    });

    test('paying a converted CC installment after statement close does not mark revolving statement spend paid', () {
      const bpiCard = LedgerAccount(
        uuid: 'cc-bpi',
        accountGroupUuid: 'grp-cc',
        currencyCode: 'PHP',
        name: 'BPI Visa',
        nature: AccountNature.liability,
        creditLimitMinor: 10000000,
        statementDay: 15,
        dueDay: 5,
      );
      final entries = [
        // Revolving grocery swipe before Dec 15 close: ₱4,000
        const EntryWithDetails(
          entry: LedgerEntry(
            uuid: 'e-groc',
            date: '2026-12-05',
            kind: EntryKind.expense,
            status: EntryStatus.posted,
          ),
          postings: [
            LedgerPosting(
              uuid: 'p-g1',
              entryUuid: 'e-groc',
              accountUuid: 'exp-food',
              debitMinor: 400000,
              currencyCode: 'PHP',
            ),
            LedgerPosting(
              uuid: 'p-g2',
              entryUuid: 'e-groc',
              accountUuid: 'cc-bpi',
              creditMinor: 400000,
              currencyCode: 'PHP',
            ),
          ],
        ),
        // Original phone purchase converted to installment before close: ₱12,000
        const EntryWithDetails(
          entry: LedgerEntry(
            uuid: 'e-phone',
            date: '2026-12-10',
            kind: EntryKind.expense,
            status: EntryStatus.posted,
          ),
          postings: [
            LedgerPosting(
              uuid: 'p-ph1',
              entryUuid: 'e-phone',
              accountUuid: 'exp-shop',
              debitMinor: 1200000,
              currencyCode: 'PHP',
            ),
            LedgerPosting(
              uuid: 'p-ph2',
              entryUuid: 'e-phone',
              accountUuid: 'cc-bpi',
              creditMinor: 1200000,
              currencyCode: 'PHP',
            ),
          ],
        ),
        // Installment #1 settled after Dec 15 close: ₱4,000
        const EntryWithDetails(
          entry: LedgerEntry(
            uuid: 'e-inst-pay-1',
            date: '2026-12-18',
            kind: EntryKind.transfer,
            status: EntryStatus.posted,
          ),
          postings: [
            LedgerPosting(
              uuid: 'p-ip1',
              entryUuid: 'e-inst-pay-1',
              accountUuid: 'cc-bpi',
              debitMinor: 400000,
              currencyCode: 'PHP',
            ),
            LedgerPosting(
              uuid: 'p-ip2',
              entryUuid: 'e-inst-pay-1',
              accountUuid: 'w-bank',
              creditMinor: 400000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      ];
      final ccInst = LedgerSchedule(
        uuid: 's-phone',
        name: 'Phone 3m',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        nextRunDate: '2027-01-05',
        templateJson: const ScheduleTemplate(
          amountMinor: 400000,
          currencyCode: 'PHP',
          liabilityAccountUuid: 'cc-bpi',
          sourceEntryUuid: 'e-phone',
          sourceEntryDate: '2026-12-10',
        ).toJsonString(),
      );
      const occs = [
        ScheduleOccurrence(
          uuid: 'o-1',
          scheduleUuid: 's-phone',
          sequence: 1,
          dueDate: '2027-01-05',
          amountMinor: 400000,
          principalMinor: 400000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.paid,
          paidDate: '2026-12-18',
          linkedEntryUuid: 'e-inst-pay-1',
        ),
        ScheduleOccurrence(
          uuid: 'o-2',
          scheduleUuid: 's-phone',
          sequence: 2,
          dueDate: '2027-02-05',
          amountMinor: 400000,
          principalMinor: 400000,
          currencyCode: 'PHP',
        ),
        ScheduleOccurrence(
          uuid: 'o-3',
          scheduleUuid: 's-phone',
          sequence: 3,
          dueDate: '2027-03-05',
          amountMinor: 400000,
          principalMinor: 400000,
          currencyCode: 'PHP',
        ),
      ];

      final summary = CreditCardCycleCalculator.compute(
        account: bpiCard,
        currentBalanceMinor: 1200000, // ₱4k groceries + ₱8k remaining phone principal
        entries: entries,
        schedules: [ccInst],
        occurrences: occs,
        today: DateTime(2026, 12, 20),
      );

      expect(summary.totalCreditLockedMinor, 1200000);
      expect(summary.unbilledInstallmentPrincipalMinor, 800000);
      expect(summary.statementBalanceMinor, 400000);
      expect(summary.paymentsSinceStatementMinor, 0);
      expect(summary.remainingStatementDueMinor, 400000);
    });

    test(
      'statement balance conversion (sourceEntryUuid == null): full & partial ₱5,000 / 6 rounding and cycle math',
      () {
        const bpiCard = LedgerAccount(
          uuid: 'card-bpi',
          accountGroupUuid: 'grp-cc',
          currencyCode: 'PHP',
          name: 'BPI Blue',
          nature: AccountNature.liability,
          creditLimitMinor: 5000000,
          statementDay: 10,
          dueDay: 5,
        );

        // Multiple swipes totaling ₱5,000.00 before statement close (2026-12-10).
        final entries = [
          const EntryWithDetails(
            entry: LedgerEntry(
              uuid: 'e-swipe-1',
              date: '2026-12-01',
              kind: EntryKind.expense,
              status: EntryStatus.posted,
            ),
            postings: [
              LedgerPosting(
                uuid: 'p-s1',
                entryUuid: 'e-swipe-1',
                accountUuid: 'card-bpi',
                creditMinor: 320000,
                currencyCode: 'PHP',
              ),
            ],
          ),
          const EntryWithDetails(
            entry: LedgerEntry(
              uuid: 'e-swipe-2',
              date: '2026-12-06',
              kind: EntryKind.expense,
              status: EntryStatus.posted,
            ),
            postings: [
              LedgerPosting(
                uuid: 'p-s2',
                entryUuid: 'e-swipe-2',
                accountUuid: 'card-bpi',
                creditMinor: 180000,
                currencyCode: 'PHP',
              ),
            ],
          ),
        ];

        // Full ₱5,000.00 converted into 6 monthly installments with interest:
        // 500000 ~/ 6 = 83333 for months 1..5, last month absorbs +2 -> 83335.
        final fullSched = LedgerSchedule(
          uuid: 's-bal-full',
          name: 'BPI Blue Balance Installment',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: 'card-bpi',
          nextRunDate: '2027-01-05',
          remainingCycles: 6,
          templateJson: const ScheduleTemplate(
            amountMinor: 88333,
            currencyCode: 'PHP',
            liabilityAccountUuid: 'card-bpi',
            sourceEntryUuid: null,
            sourceEntryDate: '2026-12-10',
          ).toJsonString(),
        );
        final fullOccs = List.generate(6, (i) {
          final principal = i == 5 ? 83335 : 83333;
          const interest = 5000;
          return ScheduleOccurrence(
            uuid: 'o-full-${i + 1}',
            scheduleUuid: 's-bal-full',
            sequence: i + 1,
            dueDate: '2027-0${i + 1}-05',
            amountMinor: principal + interest,
            principalMinor: principal,
            interestMinor: interest,
            currencyCode: 'PHP',
          );
        });

        expect(
          fullOccs.fold<int>(0, (s, o) => s + o.effectivePrincipalMinor),
          500000,
        );

        final fullSummary = CreditCardCycleCalculator.compute(
          account: bpiCard,
          currentBalanceMinor: 500000,
          entries: entries,
          schedules: [fullSched],
          occurrences: fullOccs,
          today: DateTime(2026, 12, 15),
        );
        expect(fullSummary.totalCreditLockedMinor, 500000);
        expect(fullSummary.unbilledInstallmentPrincipalMinor, 500000);
        expect(fullSummary.remainingStatementDueMinor, 0);

        // Partial conversion: ₱3,000.00 of ₱5,000.00 converted -> ₱2,000.00 remains due now.
        final partialSched = LedgerSchedule(
          uuid: 's-bal-partial',
          name: 'BPI Blue Partial Balance',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: 'card-bpi',
          nextRunDate: '2027-01-05',
          remainingCycles: 3,
          templateJson: const ScheduleTemplate(
            amountMinor: 105000,
            currencyCode: 'PHP',
            liabilityAccountUuid: 'card-bpi',
            sourceEntryUuid: null,
            sourceEntryDate: '2026-12-10',
          ).toJsonString(),
        );
        final partialOccs = List.generate(
          3,
          (i) => ScheduleOccurrence(
            uuid: 'o-part-${i + 1}',
            scheduleUuid: 's-bal-partial',
            sequence: i + 1,
            dueDate: '2027-0${i + 1}-05',
            amountMinor: 105000,
            principalMinor: 100000,
            interestMinor: 5000,
            currencyCode: 'PHP',
          ),
        );

        final partialSummary = CreditCardCycleCalculator.compute(
          account: bpiCard,
          currentBalanceMinor: 500000,
          entries: entries,
          schedules: [partialSched],
          occurrences: partialOccs,
          today: DateTime(2026, 12, 15),
        );
        expect(partialSummary.totalCreditLockedMinor, 500000);
        expect(partialSummary.unbilledInstallmentPrincipalMinor, 300000);
        expect(partialSummary.statementBalanceMinor, 200000);
        expect(partialSummary.remainingStatementDueMinor, 200000);
      },
    );
  });
}
