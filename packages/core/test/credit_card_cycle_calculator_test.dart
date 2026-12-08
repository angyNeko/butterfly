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
  });
}
