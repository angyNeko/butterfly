// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

class _Call {
  final Symbol name;
  final List<Object?> positional;
  final Map<Symbol, Object?> named;
  _Call(this.name, this.positional, this.named);
}

class _LedgerRepo implements LedgerRepository {
  final List<_Call> calls = [];
  String nextUuid = 'entry-1';
  Object? throwOnNext;
  List<EntryWithDetails> activityFeed = const [];
  final Map<String, EntryWithDetails?> detailsByUuid = {};

  @override
  Stream<List<EntryWithDetails>> watchActivityFeed(ActivityFilter filter) =>
      Stream.value(activityFeed);

  @override
  Stream<EntryWithDetails?> watchEntryDetails(String entryUuid) =>
      Stream.value(detailsByUuid[entryUuid]);

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    if (throwOnNext != null) {
      final err = throwOnNext!;
      throwOnNext = null;
      return Future<String>.error(err);
    }
    if (i.memberName == #postExpense ||
        i.memberName == #postPayslip ||
        i.memberName == #postTransfer ||
        i.memberName == #postEntry ||
        i.memberName == #postOpeningBalance ||
        i.memberName == #voidAndRepost) {
      return Future<String>.value(nextUuid);
    }
    return Future<void>.value();
  }
}

class _StagedRepo implements StagedEventRepository {
  final List<_Call> calls = [];
  List<StagedEvent> events = const [];

  @override
  Stream<List<StagedEvent>> watchAll({StagedEventStatus? status}) =>
      Stream.value(events);

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    return Future<void>.value();
  }
}

class _PayslipRepo implements PayslipRepository {
  final List<_Call> calls = [];

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    return Future<String>.value('payslip-1');
  }
}

LedgerAccount _acc(
  String uuid,
  AccountNature nature, {
  String ccy = 'PHP',
}) =>
    LedgerAccount(
      uuid: uuid,
      accountGroupUuid: 'g1',
      currencyCode: ccy,
      name: uuid,
      nature: nature,
      colorHex: '#2563EB',
    );

void main() {
  late _LedgerRepo ledger;
  late _StagedRepo staged;
  late _PayslipRepo payslips;
  late EntryActions actions;

  final accounts = [
    _acc('wallet-1', AccountNature.asset),
    _acc('wallet-2', AccountNature.asset),
    _acc('exp-food', AccountNature.expense),
    _acc('inc-salary', AccountNature.income),
    _acc('ded-tax', AccountNature.expense),
  ];

  final currencies = [
    const CurrencyRecord(
      uuid: 'ccy-php',
      code: 'PHP',
      symbol: '₱',
      minorUnitFactor: 100,
    ),
    const CurrencyRecord(
      uuid: 'ccy-usd',
      code: 'USD',
      symbol: r'$',
      minorUnitFactor: 100,
    ),
  ];

  final tags = [
    const LedgerTag(
      uuid: 'tag-stat',
      name: 'Statutory',
      colorHex: '#EF4444',
    ),
    const LedgerTag(
      uuid: 'tag-custom',
      name: 'Reimbursable',
      colorHex: '#10B981',
    ),
  ];

  setUp(() {
    ledger = _LedgerRepo();
    staged = _StagedRepo();
    payslips = _PayslipRepo();
    actions = EntryActions(
      ledger: ledger,
      stagedEvents: staged,
      payslips: payslips,
    );
  });

  group('submitManualEntry', () {
    test('posts expense with foreign-currency note and replaces with voidAndRepost',
        () async {
      final created = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.expense,
          date: '2026-04-15',
          paymentAccountUuid: 'wallet-1',
          expenseAccountUuid: 'exp-food',
          amountText: '560.00',
          memo: 'Airport meal',
          tagUuids: ['tag-custom'],
          foreignCurrency: ForeignCurrencyNoteInput(
            foreignCurrencyCode: 'USD',
            foreignAmountText: '10.00',
            fxRateText: '56',
          ),
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(created.isSuccess, isTrue, reason: created.error);
      expect(ledger.calls.single.name, #postExpense);
      expect(ledger.calls.single.named[#amountMinor], 56000);
      expect(
        ledger.calls.single.named[#memo] as String,
        allOf(contains('Airport meal'), contains(r'$10.00')),
      );

      ledger.calls.clear();
      final replaced = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.expense,
          date: '2026-04-15',
          replaceEntryUuid: 'old-1',
          preservedExternalRef: 'notif:ev-1',
          paymentAccountUuid: 'wallet-1',
          expenseAccountUuid: 'exp-food',
          amountText: '200.00',
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(replaced.isSuccess, isTrue, reason: replaced.error);
      expect(ledger.calls.single.name, #voidAndRepost);
      final draft = ledger.calls.single.named[#replacement] as EntryDraft;
      expect(draft.externalRef, 'notif:ev-1');
      expect(draft.postings, hasLength(2));
    });

    test('validates payslip gross > deductions and auto-attaches statutory tag',
        () async {
      final invalid = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.payslip,
          date: '2026-04-15',
          paymentAccountUuid: 'wallet-1',
          incomeLines: [
            EntryAmountLine(accountUuid: 'inc-salary', amountText: '100'),
          ],
          deductionLines: [
            EntryAmountLine(accountUuid: 'ded-tax', amountText: '100'),
          ],
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(invalid.isSuccess, isFalse);

      final ok = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.payslip,
          date: '2026-04-15',
          paymentAccountUuid: 'wallet-1',
          tagUuids: ['tag-custom'],
          incomeLines: [
            EntryAmountLine(accountUuid: 'inc-salary', amountText: '50,000'),
          ],
          deductionLines: [
            EntryAmountLine(accountUuid: 'ded-tax', amountText: '5,000'),
          ],
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(ok.isSuccess, isTrue, reason: ok.error);
      final call = ledger.calls.single;
      expect(call.name, #postPayslip);
      expect(call.named[#netDepositMinor], 4500000);
      expect(call.named[#memo], 'Payslip');
      expect(call.named[#deductionTagUuids],
          containsAll(['tag-custom', 'tag-stat']));
    });

    test('posts simple Cash In income, supports FX note, and replaces via voidAndRepost',
        () async {
      final missingCategory = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.income,
          date: '2026-12-17',
          paymentAccountUuid: 'wallet-1',
          amountText: '500',
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(missingCategory.isSuccess, isFalse);

      final created = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.income,
          date: '2026-12-17',
          paymentAccountUuid: 'wallet-1',
          incomeAccountUuid: 'inc-salary',
          amountText: '5,000.00',
          memo: 'Christmas Raffle Prize',
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(created.isSuccess, isTrue, reason: created.error);
      expect(ledger.calls.single.name, #postEntry);
      final draft = ledger.calls.single.positional.single as EntryDraft;
      expect(draft.kind, EntryKind.income);
      expect(draft.memo, 'Christmas Raffle Prize');
      expect(draft.postings, hasLength(2));
      expect(draft.postings[0].accountUuid, 'wallet-1');
      expect(draft.postings[0].debitMinor, 500000);
      expect(draft.postings[1].accountUuid, 'inc-salary');
      expect(draft.postings[1].creditMinor, 500000);

      ledger.calls.clear();
      final replaced = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.income,
          date: '2026-12-17',
          replaceEntryUuid: 'inc-old',
          preservedExternalRef: 'notif:ev-9',
          paymentAccountUuid: 'wallet-2',
          incomeAccountUuid: 'inc-salary',
          amountText: '2800.00',
          foreignCurrency: ForeignCurrencyNoteInput(
            foreignCurrencyCode: 'USD',
            foreignAmountText: '50.00',
            fxRateText: '56',
          ),
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(replaced.isSuccess, isTrue, reason: replaced.error);
      expect(ledger.calls.single.name, #voidAndRepost);
      final repDraft = ledger.calls.single.named[#replacement] as EntryDraft;
      expect(repDraft.kind, EntryKind.income);
      expect(repDraft.externalRef, 'notif:ev-9');
      expect(
        repDraft.memo,
        allOf(contains('Cash In'), contains(r'$50.00')),
      );
    });

    test('isMultiLineIncomeEntry distinguishes simple Cash In from multi-line Payslip',
        () {
      final accById = {for (final a in accounts) a.uuid: a};
      final simple = EntryWithDetails(
        entry: const LedgerEntry(
          uuid: 'e-simple',
          date: '2026-12-17',
          kind: EntryKind.income,
          status: EntryStatus.posted,
        ),
        postings: const [
          LedgerPosting(
            uuid: 'p1',
            entryUuid: 'e-simple',
            accountUuid: 'wallet-1',
            debitMinor: 100000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'p2',
            entryUuid: 'e-simple',
            accountUuid: 'inc-salary',
            creditMinor: 100000,
            currencyCode: 'PHP',
          ),
        ],
      );
      expect(EntryActions.isMultiLineIncomeEntry(simple, accById), isFalse);

      final withDeduction = EntryWithDetails(
        entry: simple.entry,
        postings: const [
          LedgerPosting(
            uuid: 'p1',
            entryUuid: 'e-simple',
            accountUuid: 'wallet-1',
            debitMinor: 90000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'p2',
            entryUuid: 'e-simple',
            accountUuid: 'ded-tax',
            debitMinor: 10000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'p3',
            entryUuid: 'e-simple',
            accountUuid: 'inc-salary',
            creditMinor: 100000,
            currencyCode: 'PHP',
          ),
        ],
      );
      expect(
        EntryActions.isMultiLineIncomeEntry(withDeduction, accById),
        isTrue,
      );

      final multiIncome = EntryWithDetails(
        entry: simple.entry,
        postings: const [
          LedgerPosting(
            uuid: 'p1',
            entryUuid: 'e-simple',
            accountUuid: 'wallet-1',
            debitMinor: 150000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'p2',
            entryUuid: 'e-simple',
            accountUuid: 'inc-salary',
            creditMinor: 100000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'p3',
            entryUuid: 'e-simple',
            accountUuid: 'inc-salary',
            creditMinor: 50000,
            currencyCode: 'PHP',
          ),
        ],
      );
      expect(
        EntryActions.isMultiLineIncomeEntry(multiIncome, accById),
        isTrue,
      );
    });

    test('rejects transfer to same account and posts valid refund', () async {
      final badTransfer = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.transfer,
          date: '2026-04-15',
          fromAccountUuid: 'wallet-1',
          toAccountUuid: 'wallet-1',
          amountText: '100',
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(badTransfer.isSuccess, isFalse);

      final refund = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.refund,
          date: '2026-04-15',
          paymentAccountUuid: 'wallet-1',
          expenseAccountUuid: 'exp-food',
          amountText: '125.50',
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(refund.isSuccess, isTrue, reason: refund.error);
      final draft = ledger.calls.single.positional.single as EntryDraft;
      expect(draft.kind, EntryKind.refund);
      expect(draft.memo, 'Refund');
      expect(draft.postings.first.debitMinor, 12550);
    });

    test('opening balance replacement voids old, posts new, and relinks staged events',
        () async {
      ledger.nextUuid = 'open-new';
      final result = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.opening,
          date: '2026-04-01',
          replaceEntryUuid: 'open-old',
          openingAccountUuid: 'wallet-1',
          amountText: '1,000.00',
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(result.isSuccess, isTrue, reason: result.error);
      expect(result.entryUuid, 'open-new');
      expect(
        ledger.calls.map((c) => c.name).toList(),
        [#voidAndRepost, #postOpeningBalance],
      );
      expect(staged.calls.single.name, #relinkEntry);
      expect(staged.calls.single.positional, ['open-old', 'open-new']);
    });

    test('posts transfer with fee and replaces transfer with 3 postings',
        () async {
      final feeAcc = _acc('exp-fees', AccountNature.expense);
      final customAcc = LedgerAccount(
        uuid: 'exp-bank-fee',
        accountGroupUuid: 'g1',
        currencyCode: 'PHP',
        name: 'Bank & Transaction Fees',
        nature: AccountNature.expense,
        colorHex: '#F59E0B',
      );
      final withFees = [...accounts, customAcc, feeAcc];

      expect(
        EntryActions.pickDefaultFeeExpenseUuid(withFees),
        'exp-bank-fee',
      );

      final created = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.transfer,
          date: '2026-04-15',
          fromAccountUuid: 'wallet-1',
          toAccountUuid: 'wallet-2',
          amountText: '1,000.00',
          feeAmountText: '15.00',
          memo: 'ATM Withdrawal',
        ),
        accounts: withFees,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(created.isSuccess, isTrue, reason: created.error);
      expect(ledger.calls.single.name, #postTransfer);
      expect(ledger.calls.single.named[#amountMinor], 100000);
      expect(ledger.calls.single.named[#feeMinor], 1500);
      expect(ledger.calls.single.named[#feeExpenseAccountUuid], 'exp-bank-fee');

      ledger.calls.clear();
      final replaced = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.transfer,
          date: '2026-04-15',
          replaceEntryUuid: 'tr-1',
          fromAccountUuid: 'wallet-1',
          toAccountUuid: 'wallet-2',
          amountText: '500.00',
          feeAmountText: '18.00',
          feeAccountUuid: 'exp-food',
        ),
        accounts: withFees,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(replaced.isSuccess, isTrue, reason: replaced.error);
      expect(ledger.calls.single.name, #voidAndRepost);
      final draft = ledger.calls.single.named[#replacement] as EntryDraft;
      expect(draft.postings, hasLength(3));
      expect(draft.postings[0].debitMinor, 50000);
      expect(draft.postings[0].accountUuid, 'wallet-2');
      expect(draft.postings[1].debitMinor, 1800);
      expect(draft.postings[1].accountUuid, 'exp-food');
      expect(draft.postings[2].creditMinor, 51800);
      expect(draft.postings[2].accountUuid, 'wallet-1');
    });

    test('posts expense with fee, replaces with 3 postings, and rejects negative fee',
        () async {
      final invalid = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.expense,
          date: '2026-04-15',
          paymentAccountUuid: 'wallet-1',
          expenseAccountUuid: 'exp-food',
          amountText: '200.00',
          feeAmountText: '-10.00',
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(invalid.isSuccess, isFalse);

      final created = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.expense,
          date: '2026-04-15',
          paymentAccountUuid: 'wallet-1',
          expenseAccountUuid: 'exp-food',
          amountText: '200.00',
          feeAmountText: '25.00',
          feeAccountUuid: 'ded-tax',
          tagUuids: ['tag-custom'],
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(created.isSuccess, isTrue, reason: created.error);
      expect(ledger.calls.single.name, #postExpense);
      expect(ledger.calls.single.named[#amountMinor], 20000);
      expect(ledger.calls.single.named[#feeMinor], 2500);
      expect(ledger.calls.single.named[#feeExpenseAccountUuid], 'ded-tax');

      ledger.calls.clear();
      final replaced = await actions.submitManualEntry(
        const ManualEntrySubmission(
          kind: ManualEntryKind.expense,
          date: '2026-04-15',
          replaceEntryUuid: 'exp-old',
          paymentAccountUuid: 'wallet-1',
          expenseAccountUuid: 'exp-food',
          amountText: '300.00',
          feeAmountText: '15.00',
          feeAccountUuid: 'ded-tax',
          tagUuids: ['tag-custom'],
        ),
        accounts: accounts,
        currencies: currencies,
        tags: tags,
        defaultCurrency: 'PHP',
      );
      expect(replaced.isSuccess, isTrue, reason: replaced.error);
      expect(ledger.calls.single.name, #voidAndRepost);
      final draft = ledger.calls.single.named[#replacement] as EntryDraft;
      expect(draft.postings, hasLength(3));
      expect(draft.postings[0].debitMinor, 30000);
      expect(draft.postings[1].debitMinor, 1500);
      expect(draft.postings[1].accountUuid, 'ded-tax');
      expect(draft.postings[2].creditMinor, 31500);
    });
  });

  group('detail & staged-event actions', () {
    test('mergeDuplicateEntryInto relinks before voiding duplicate', () async {
      await actions.mergeDuplicateEntryInto(
        duplicateEntryUuid: 'dup-1',
        targetEntryUuid: 'rcpt-1',
      );
      expect(staged.calls.single.name, #relinkEntry);
      expect(staged.calls.single.positional, ['dup-1', 'rcpt-1']);
      expect(ledger.calls.single.name, #voidAndRepost);
      expect(ledger.calls.single.positional, ['dup-1']);
    });

    test('linkStagedEventToEntry and unlinkStagedEvent update status cleanly',
        () async {
      await actions.linkStagedEventToEntry(
        stagedEventUuid: 'ev-1',
        targetEntryUuid: 'entry-9',
      );
      await actions.unlinkStagedEvent('ev-1');
      expect(staged.calls, hasLength(2));
      expect(staged.calls[0].positional, ['ev-1', StagedEventStatus.confirmed]);
      expect(staged.calls[0].named[#linkedEntryUuid], 'entry-9');
      expect(staged.calls[1].positional, ['ev-1', StagedEventStatus.pending]);
      expect(staged.calls[1].named[#linkedEntryUuid], isNull);
    });

    test('markIncomeAsPendingPayslip delegates with suggested period label',
        () async {
      await actions.markIncomeAsPendingPayslip(
        paydayDate: '2026-04-15',
        depositAccountUuid: 'wallet-1',
        netPayMinor: 2500000,
        currencyCode: 'PHP',
        existingEntryUuid: 'inc-1',
        employerName: 'Acme Corp',
      );
      expect(payslips.calls.single.name, #recordProvisionalSalary);
      expect(payslips.calls.single.named[#existingEntryUuid], 'inc-1');
      expect(payslips.calls.single.named[#employerName], 'Acme Corp');
      expect(payslips.calls.single.named[#periodLabel], isNotEmpty);
    });
  });
}
