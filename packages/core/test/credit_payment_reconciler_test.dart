// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

class _FakeScheduleRepo implements ScheduleRepository {
  final List<({String occUuid, String paidDate, String? entryUuid, int? amount})>
      markedPaid = [];
  final List<
      ({
        String occUuid,
        String paidDate,
        String entryUuid,
        int paidAmount,
        int remAmount,
        String? remDueDate,
      })> partialSplits = [];
  final List<({String schedUuid, String dueDate, int amount, String entryUuid})>
      staticPaid = [];

  @override
  Future<void> markOccurrencePaid(
    String occurrenceUuid, {
    required String paidDate,
    String? linkedEntryUuid,
    int? paidAmountMinor,
  }) async {
    markedPaid.add((
      occUuid: occurrenceUuid,
      paidDate: paidDate,
      entryUuid: linkedEntryUuid,
      amount: paidAmountMinor,
    ));
  }

  @override
  Future<String?> recordPartialOccurrencePayment(
    String occurrenceUuid, {
    required String paidDate,
    required String linkedEntryUuid,
    required int paidAmountMinor,
    required int remainingAmountMinor,
    String? remainingDueDate,
    String? remainingMemo,
  }) async {
    partialSplits.add((
      occUuid: occurrenceUuid,
      paidDate: paidDate,
      entryUuid: linkedEntryUuid,
      paidAmount: paidAmountMinor,
      remAmount: remainingAmountMinor,
      remDueDate: remainingDueDate,
    ));
    return 'occ-rem-1';
  }

  @override
  Future<void> markStaticOccurrencePaid({
    required String scheduleUuid,
    required String dueDate,
    required int amountMinor,
    required String currencyCode,
    required String paidDate,
    required String linkedEntryUuid,
    String? nextRunDate,
    int? remainingCycles,
    String? memo,
  }) async {
    staticPaid.add((
      schedUuid: scheduleUuid,
      dueDate: dueDate,
      amount: amountMinor,
      entryUuid: linkedEntryUuid,
    ));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

void main() {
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
  final groupById = {ccGroup.uuid: ccGroup, bnplGroup.uuid: bnplGroup};

  const wallet = LedgerAccount(
    uuid: 'w-maya',
    accountGroupUuid: 'g-wallet',
    currencyCode: 'PHP',
    name: 'Maya Wallet',
    nature: AccountNature.asset,
  );
  const bpiCard = LedgerAccount(
    uuid: 'cc-bpi',
    accountGroupUuid: 'g-cc',
    currencyCode: 'PHP',
    name: 'Maya Landers',
    nature: AccountNature.liability,
    creditLimitMinor: 5000000,
  );
  const lazPay = LedgerAccount(
    uuid: 'loan-laz',
    accountGroupUuid: 'g-bnpl',
    currencyCode: 'PHP',
    name: 'LazPayLater',
    nature: AccountNature.liability,
  );
  const homeCredit = LedgerAccount(
    uuid: 'loan-hc',
    accountGroupUuid: 'g-bnpl',
    currencyCode: 'PHP',
    name: 'Home Credit',
    nature: AccountNature.liability,
  );
  final allAccounts = [wallet, bpiCard, lazPay, homeCredit];

  group('Decision #1: Default due selection (BNPL/Loan vs Revolving CC)', () {
    test('Loan/BNPL pre-selects earliest unpaid or matching due by default', () {
      final sched = LedgerSchedule(
        uuid: 's-laz',
        name: 'LazPayLater',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        accountUuid: lazPay.uuid,
        nextRunDate: '2027-01-16',
        templateJson: ScheduleTemplate(
          amountMinor: 694253,
          currencyCode: 'PHP',
          liabilityAccountUuid: lazPay.uuid,
        ).toJsonString(),
      );
      final occs = [
        const ScheduleOccurrence(
          uuid: 'occ-1',
          scheduleUuid: 's-laz',
          sequence: 1,
          dueDate: '2027-01-16',
          amountMinor: 694253,
          currencyCode: 'PHP',
        ),
        const ScheduleOccurrence(
          uuid: 'occ-2',
          scheduleUuid: 's-laz',
          sequence: 2,
          dueDate: '2027-02-16',
          amountMinor: 500000,
          currencyCode: 'PHP',
        ),
      ];

      // Partial amount (₱3,000) still pre-selects earliest unpaid due (#1).
      final partialRes = CreditPaymentReconciler.findCandidateDuesForLiability(
        liability: lazPay,
        allAccounts: allAccounts,
        groupById: groupById,
        schedules: [sched],
        occurrences: occs,
        paymentAmountMinor: 300000,
      );
      expect(partialRes.isRevolvingCreditCard, isFalse);
      expect(partialRes.defaultSelected?.occurrenceUuid, 'occ-1');

      // Matching amount (₱5,000) jumps to matching occurrence (#2).
      final exactRes = CreditPaymentReconciler.findCandidateDuesForLiability(
        liability: lazPay,
        allAccounts: allAccounts,
        groupById: groupById,
        schedules: [sched],
        occurrences: occs,
        paymentAmountMinor: 500000,
      );
      expect(exactRes.defaultSelected?.occurrenceUuid, 'occ-2');
      expect(exactRes.defaultSelected?.isCloseAmountMatch, isTrue);
    });

    test('Revolving CC defaults to Balance payment only unless amount matches an unpaid CC installment', () {
      final sched = LedgerSchedule(
        uuid: 's-cc-inst',
        name: 'Phone 0% Installment',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        accountUuid: bpiCard.uuid,
        nextRunDate: '2027-01-20',
        templateJson: ScheduleTemplate(
          amountMinor: 250000,
          currencyCode: 'PHP',
          liabilityAccountUuid: bpiCard.uuid,
        ).toJsonString(),
      );
      const occ = ScheduleOccurrence(
        uuid: 'occ-cc-1',
        scheduleUuid: 's-cc-inst',
        sequence: 1,
        dueDate: '2027-01-20',
        amountMinor: 250000,
        currencyCode: 'PHP',
      );

      // Normal statement payment (₱8,400) does NOT pre-select the ₱2,500 installment.
      final stmtRes = CreditPaymentReconciler.findCandidateDuesForLiability(
        liability: bpiCard,
        allAccounts: allAccounts,
        groupById: groupById,
        schedules: [sched],
        occurrences: const [occ],
        paymentAmountMinor: 840000,
      );
      expect(stmtRes.isRevolvingCreditCard, isTrue);
      expect(stmtRes.candidates, hasLength(1));
      expect(stmtRes.defaultSelected, isNull);

      // Close match (₱2,510 within ±2%) auto-selects the installment.
      final matchRes = CreditPaymentReconciler.findCandidateDuesForLiability(
        liability: bpiCard,
        allAccounts: allAccounts,
        groupById: groupById,
        schedules: [sched],
        occurrences: const [occ],
        paymentAmountMinor: 251000,
      );
      expect(matchRes.defaultSelected?.occurrenceUuid, 'occ-cc-1');
      expect(matchRes.defaultSelected?.isCloseAmountMatch, isTrue);
    });
  });

  group('applyOccurrenceSettlement (partial, fee overpayment, waterfall)', () {
    final sched = LedgerSchedule(
      uuid: 's-laz',
      name: 'LazPayLater',
      kind: ScheduleKind.installment,
      timingMode: ScheduleTimingMode.manual,
      accountUuid: lazPay.uuid,
      nextRunDate: '2027-01-16',
      templateJson: ScheduleTemplate(
        amountMinor: 300000,
        currencyCode: 'PHP',
        liabilityAccountUuid: lazPay.uuid,
      ).toJsonString(),
    );
    const occs = [
      ScheduleOccurrence(
        uuid: 'occ-1',
        scheduleUuid: 's-laz',
        sequence: 1,
        dueDate: '2027-01-16',
        amountMinor: 300000,
        currencyCode: 'PHP',
      ),
      ScheduleOccurrence(
        uuid: 'occ-2',
        scheduleUuid: 's-laz',
        sequence: 2,
        dueDate: '2027-02-16',
        amountMinor: 300000,
        currencyCode: 'PHP',
      ),
    ];

    test('partial payment splits remainder into unpaid occurrence', () async {
      final repo = _FakeScheduleRepo();
      await CreditPaymentReconciler.applyOccurrenceSettlement(
        scheduleRepo: repo,
        schedules: [sched],
        occurrences: occs,
        cadences: const [],
        selection: const CreditDueSettlementSelection(
          scheduleUuid: 's-laz',
          occurrenceUuid: 'occ-1',
          dueDate: '2027-01-16',
          splitRemaining: true,
          remainingDueDate: '2027-01-25',
        ),
        entryUuid: 'e-pay-1',
        paidTotalMinor: 120000,
        paidDate: '2027-01-10',
        currencyCode: 'PHP',
      );
      expect(repo.partialSplits, hasLength(1));
      expect(repo.partialSplits.single.paidAmount, 120000);
      expect(repo.partialSplits.single.remAmount, 180000);
      expect(repo.partialSplits.single.remDueDate, '2027-01-25');
      expect(repo.markedPaid, isEmpty);
    });

    test('small late-fee overpayment settles single occurrence without micro-splitting next month', () async {
      final repo = _FakeScheduleRepo();
      await CreditPaymentReconciler.applyOccurrenceSettlement(
        scheduleRepo: repo,
        schedules: [sched],
        occurrences: occs,
        cadences: const [],
        selection: const CreditDueSettlementSelection(
          scheduleUuid: 's-laz',
          occurrenceUuid: 'occ-1',
          dueDate: '2027-01-16',
        ),
        entryUuid: 'e-pay-fee',
        paidTotalMinor: 315000, // ₱3,000 + ₱150 late fee
        paidDate: '2027-01-17',
        currencyCode: 'PHP',
      );
      expect(repo.markedPaid, hasLength(1));
      expect(repo.markedPaid.single.occUuid, 'occ-1');
      expect(repo.markedPaid.single.amount, 315000);
      expect(repo.partialSplits, isEmpty);
    });

    test('double payment waterfalls across two consecutive occurrences', () async {
      final repo = _FakeScheduleRepo();
      await CreditPaymentReconciler.applyOccurrenceSettlement(
        scheduleRepo: repo,
        schedules: [sched],
        occurrences: occs,
        cadences: const [],
        selection: const CreditDueSettlementSelection(
          scheduleUuid: 's-laz',
          occurrenceUuid: 'occ-1',
          dueDate: '2027-01-16',
        ),
        entryUuid: 'e-pay-2x',
        paidTotalMinor: 600000,
        paidDate: '2027-01-16',
        currencyCode: 'PHP',
      );
      expect(repo.markedPaid.map((m) => m.occUuid).toList(), ['occ-1', 'occ-2']);
      expect(repo.markedPaid.map((m) => m.amount).toList(), [300000, 300000]);
    });
  });

  group('findUnlinkedPostedDebtPayments & detectScheduleLedgerDrift', () {
    test('excludes already-linked and reversed debt payments', () {
      final entries = [
        EntryWithDetails(
          entry: const LedgerEntry(
            uuid: 'e-linked',
            date: '2026-12-24',
            kind: EntryKind.transfer,
            status: EntryStatus.posted,
          ),
          postings: [
            LedgerPosting(
              uuid: 'p1',
              entryUuid: 'e-linked',
              accountUuid: lazPay.uuid,
              debitMinor: 300000,
              currencyCode: 'PHP',
            ),
            LedgerPosting(
              uuid: 'p2',
              entryUuid: 'e-linked',
              accountUuid: wallet.uuid,
              creditMinor: 300000,
              currencyCode: 'PHP',
            ),
          ],
        ),
        EntryWithDetails(
          entry: const LedgerEntry(
            uuid: 'e-unlinked',
            date: '2026-12-24',
            kind: EntryKind.transfer,
            status: EntryStatus.posted,
            memo: 'Lazada payment',
          ),
          postings: [
            LedgerPosting(
              uuid: 'p3',
              entryUuid: 'e-unlinked',
              accountUuid: lazPay.uuid,
              debitMinor: 300000,
              currencyCode: 'PHP',
            ),
            LedgerPosting(
              uuid: 'p4',
              entryUuid: 'e-unlinked',
              accountUuid: wallet.uuid,
              creditMinor: 300000,
              currencyCode: 'PHP',
            ),
          ],
        ),
        EntryWithDetails(
          entry: const LedgerEntry(
            uuid: 'e-reversed',
            date: '2026-12-24',
            kind: EntryKind.transfer,
            status: EntryStatus.posted,
            reversedEntryUuid: 'e-orig',
          ),
          postings: [
            LedgerPosting(
              uuid: 'p5',
              entryUuid: 'e-reversed',
              accountUuid: lazPay.uuid,
              debitMinor: 300000,
              currencyCode: 'PHP',
            ),
            LedgerPosting(
              uuid: 'p6',
              entryUuid: 'e-reversed',
              accountUuid: wallet.uuid,
              creditMinor: 300000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      ];

      final found = CreditPaymentReconciler.findUnlinkedPostedDebtPayments(
        liabilityAccountUuid: lazPay.uuid,
        currencyCode: 'PHP',
        allAccounts: allAccounts,
        entries: entries,
        allOccurrences: const [
          ScheduleOccurrence(
            uuid: 'occ-linked',
            scheduleUuid: 's-laz',
            sequence: 1,
            dueDate: '2026-12-16',
            amountMinor: 300000,
            currencyCode: 'PHP',
            status: ScheduleOccurrenceStatus.paid,
            linkedEntryUuid: 'e-linked',
          ),
        ],
        targetAmountMinor: 300000,
      );

      expect(found.map((f) => f.entryUuid).toList(), ['e-unlinked']);
    });

    test('detects excess scheduled principal (LazPayLater) and missing opening balance (Home Credit) without false positives', () {
      final lazSched = LedgerSchedule(
        uuid: 's-laz',
        name: 'LazPayLater',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        accountUuid: lazPay.uuid,
        nextRunDate: '2027-01-16',
        templateJson: ScheduleTemplate(
          amountMinor: 694253,
          currencyCode: 'PHP',
          liabilityAccountUuid: lazPay.uuid,
        ).toJsonString(),
      );
      final hcSched = LedgerSchedule(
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
      final occs = const [
        ScheduleOccurrence(
          uuid: 'occ-laz-1',
          scheduleUuid: 's-laz',
          sequence: 1,
          dueDate: '2027-01-16',
          amountMinor: 7548273,
          currencyCode: 'PHP',
        ),
        ScheduleOccurrence(
          uuid: 'occ-hc-1',
          scheduleUuid: 's-hc',
          sequence: 1,
          dueDate: '2027-01-21',
          amountMinor: 4075400,
          currencyCode: 'PHP',
        ),
      ];

      final drift = CreditPaymentReconciler.detectScheduleLedgerDrift(
        balances: const [
          AccountBalance(account: lazPay, balanceMinor: 798519),
          AccountBalance(account: homeCredit, balanceMinor: 0),
        ],
        groupById: groupById,
        allAccounts: allAccounts,
        schedules: [lazSched, hcSched],
        occurrences: occs,
        unlinkedPaymentsByLiability: {
          lazPay.uuid: const [
            UnlinkedPostedDebtPayment(
              entryUuid: 'e-u-1',
              date: '2026-12-24',
              principalMinor: 300000,
              totalOutflowMinor: 300000,
              currencyCode: 'PHP',
              fromWalletUuid: 'w-maya',
              fromWalletName: 'Maya Wallet',
              liabilityAccountUuid: 'loan-laz',
            ),
          ],
        },
      );

      expect(drift, hasLength(2));
      final lazDrift = drift.firstWhere((d) => d.liabilityAccountUuid == lazPay.uuid);
      expect(lazDrift.excessScheduledPrincipalMinor, 7548273 - 798519);
      expect(lazDrift.isMissingOpeningBalanceCandidate, isFalse);
      expect(lazDrift.unlinkedPayments, hasLength(1));

      final hcDrift =
          drift.firstWhere((d) => d.liabilityAccountUuid == homeCredit.uuid);
      expect(hcDrift.isMissingOpeningBalanceCandidate, isTrue);
      expect(hcDrift.excessScheduledPrincipalMinor, 4075400);

      // Tiny ₱50 rounding drift must NOT trigger warning.
      final noDrift = CreditPaymentReconciler.detectScheduleLedgerDrift(
        balances: const [
          AccountBalance(account: lazPay, balanceMinor: 7543273),
        ],
        groupById: groupById,
        allAccounts: allAccounts,
        schedules: [lazSched],
        occurrences: [occs.first],
      );
      expect(noDrift, isEmpty);
    });

    test('suggestLiabilityForUnlinkedSchedule matches BNPL aliases and prevents duplicate unscheduled projection', () {
      final unlinkedLazada = LedgerSchedule(
        uuid: 's-laz-unlinked',
        name: 'Lazada Installment',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        nextRunDate: '2027-01-16',
        remainingCycles: 1,
        templateJson: const ScheduleTemplate(
          amountMinor: 694253,
          currencyCode: 'PHP',
        ).toJsonString(),
      );
      const occ = ScheduleOccurrence(
        uuid: 'o-laz-u1',
        scheduleUuid: 's-laz-unlinked',
        sequence: 1,
        dueDate: '2027-01-16',
        amountMinor: 694253,
        principalMinor: 694253,
        currencyCode: 'PHP',
      );

      final suggested =
          CreditPaymentReconciler.suggestLiabilityForUnlinkedSchedule(
        schedule: unlinkedLazada,
        allAccounts: allAccounts,
      );
      expect(suggested?.uuid, lazPay.uuid);

      expect(
        CreditPaymentReconciler.hasActiveUnpaidOccurrencesForLiability(
          liability: lazPay,
          allAccounts: allAccounts,
          schedules: [unlinkedLazada],
          occurrences: const [occ],
        ),
        isTrue,
      );

      final drift = CreditPaymentReconciler.detectScheduleLedgerDrift(
        balances: const [
          AccountBalance(account: lazPay, balanceMinor: 798519),
        ],
        groupById: groupById,
        allAccounts: allAccounts,
        schedules: [unlinkedLazada],
        occurrences: const [occ],
        unlinkedPaymentsByLiability: {
          lazPay.uuid: const [
            UnlinkedPostedDebtPayment(
              entryUuid: 'e-dec24',
              date: '2026-12-24',
              principalMinor: 300000,
              totalOutflowMinor: 300000,
              currencyCode: 'PHP',
              fromWalletUuid: 'w-maya',
              fromWalletName: 'Maya Wallet',
              liabilityAccountUuid: 'loan-laz',
            ),
          ],
        },
      );
      expect(drift, hasLength(1));
      expect(drift.single.isUnlinkedSchedule, isTrue);
      expect(drift.single.suggestedLiabilityAccountUuid, lazPay.uuid);
      expect(drift.single.ledgerBalanceMinor, 798519);
      expect(drift.single.unlinkedPayments, hasLength(1));
    });
  });
}
