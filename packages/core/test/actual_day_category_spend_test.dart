// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  const selfUuid = 'person-self';
  const bettyUuid = 'person-betty';
  const lanceUuid = 'person-lance';

  const gcashAcc = LedgerAccount(
    uuid: 'acc-gcash',
    accountGroupUuid: 'grp-wallet',
    currencyCode: 'PHP',
    name: 'Gcash',
    nature: AccountNature.asset,
  );
  const foodAcc = LedgerAccount(
    uuid: 'acc-food',
    accountGroupUuid: 'grp-exp',
    currencyCode: 'PHP',
    name: 'Food & Dining',
    nature: AccountNature.expense,
  );
  const coffeeAcc = LedgerAccount(
    uuid: 'acc-coffee',
    accountGroupUuid: 'grp-exp',
    currencyCode: 'PHP',
    name: 'Coffee & Snacks',
    nature: AccountNature.expense,
  );
  const transportAcc = LedgerAccount(
    uuid: 'acc-transport',
    accountGroupUuid: 'grp-exp',
    currencyCode: 'PHP',
    name: 'Transport',
    nature: AccountNature.expense,
  );
  const arAcc = LedgerAccount(
    uuid: 'acc-sys-ar',
    accountGroupUuid: 'grp-sys',
    currencyCode: 'PHP',
    name: 'Accounts Receivable',
    nature: AccountNature.asset,
    code: SystemAccountCodes.accountsReceivable,
    isSystem: true,
  );
  const apAcc = LedgerAccount(
    uuid: 'acc-sys-ap',
    accountGroupUuid: 'grp-sys',
    currencyCode: 'PHP',
    name: 'Accounts Payable',
    nature: AccountNature.liability,
    code: SystemAccountCodes.accountsPayable,
    isSystem: true,
  );
  const roundingAcc = LedgerAccount(
    uuid: 'acc-sys-rounding',
    accountGroupUuid: 'grp-sys',
    currencyCode: 'PHP',
    name: 'Rounding Variance',
    nature: AccountNature.expense,
    code: SystemAccountCodes.roundingVariance,
    isSystem: true,
  );
  const taxAcc = LedgerAccount(
    uuid: 'acc-tax',
    accountGroupUuid: 'grp-exp',
    currencyCode: 'PHP',
    name: 'Withholding Tax',
    nature: AccountNature.expense,
    taxTag: TaxTag.withholdingTax,
  );

  final accountsByUuid = <String, LedgerAccount>{
    for (final a in [
      gcashAcc,
      foodAcc,
      coffeeAcc,
      transportAcc,
      arAcc,
      apAcc,
      roundingAcc,
      taxAcc,
    ])
      a.uuid: a,
  };

  EntryWithDetails makeExpense({
    required String id,
    required String categoryUuid,
    required int amountMinor,
    String date = '2026-12-09',
    String currency = 'PHP',
    EntryStatus status = EntryStatus.posted,
  }) {
    return EntryWithDetails(
      entry: LedgerEntry(
        uuid: id,
        date: date,
        kind: EntryKind.expense,
        status: status,
      ),
      postings: [
        LedgerPosting(
          uuid: '$id-dr',
          entryUuid: id,
          accountUuid: categoryUuid,
          debitMinor: amountMinor,
          currencyCode: currency,
        ),
        LedgerPosting(
          uuid: '$id-cr',
          entryUuid: id,
          accountUuid: gcashAcc.uuid,
          creditMinor: amountMinor,
          currencyCode: currency,
        ),
      ],
    );
  }

  EntryWithDetails makeSplitReceipt({
    required String id,
    required List<ReceiptItem> items,
    required Map<String, int> myExpensesByCat,
    required Map<String, int> arByPerson,
    String date = '2026-12-09',
    String currency = 'PHP',
    EntryStatus status = EntryStatus.posted,
    String? reversedEntryUuid,
  }) {
    final total = myExpensesByCat.values.fold<int>(0, (s, v) => s + v) +
        arByPerson.values.fold<int>(0, (s, v) => s + v);
    var idx = 0;
    return EntryWithDetails(
      entry: LedgerEntry(
        uuid: id,
        date: date,
        kind: EntryKind.receipt,
        status: status,
        reversedEntryUuid: reversedEntryUuid,
      ),
      postings: [
        for (final e in myExpensesByCat.entries)
          LedgerPosting(
            uuid: '$id-exp-${idx++}',
            entryUuid: id,
            accountUuid: e.key,
            debitMinor: e.value,
            currencyCode: currency,
          ),
        for (final e in arByPerson.entries)
          LedgerPosting(
            uuid: '$id-ar-${idx++}',
            entryUuid: id,
            accountUuid: arAcc.uuid,
            personUuid: e.key,
            debitMinor: e.value,
            currencyCode: currency,
          ),
        LedgerPosting(
          uuid: '$id-cr',
          entryUuid: id,
          accountUuid: gcashAcc.uuid,
          creditMinor: total,
          currencyCode: currency,
        ),
      ],
      receiptItems: items,
    );
  }

  EntryWithDetails makeRepayment({
    required String id,
    required String personUuid,
    required int amountMinor,
    String date = '2026-12-09',
    String currency = 'PHP',
    EntryStatus status = EntryStatus.posted,
  }) {
    return EntryWithDetails(
      entry: LedgerEntry(
        uuid: id,
        date: date,
        kind: EntryKind.payment,
        status: status,
      ),
      postings: [
        LedgerPosting(
          uuid: '$id-dr',
          entryUuid: id,
          accountUuid: gcashAcc.uuid,
          debitMinor: amountMinor,
          currencyCode: currency,
        ),
        LedgerPosting(
          uuid: '$id-cr',
          entryUuid: id,
          accountUuid: arAcc.uuid,
          personUuid: personUuid,
          creditMinor: amountMinor,
          currencyCode: currency,
        ),
      ],
    );
  }

  group('computeActualDayCategorySpend', () {
    test('includes unpaid split bill shares in Actual category totals', () {
      // Mirrors Dec 9 live scenario:
      // Krieger's ₱310 (Me ₱165 + Betty ₱145 Food & Dining) + Coffee ₱140 + Transport ₱45
      final kriegers = makeSplitReceipt(
        id: 'e-kriegers',
        myExpensesByCat: {foodAcc.uuid: 16500},
        arByPerson: {bettyUuid: 14500},
        items: const [
          ReceiptItem(
            uuid: 'ri-1',
            entryUuid: 'e-kriegers',
            name: 'Meal Me',
            unitPriceMinor: 16500,
            lineTotalMinor: 16500,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [selfUuid],
          ),
          ReceiptItem(
            uuid: 'ri-2',
            entryUuid: 'e-kriegers',
            name: 'Meal Betty',
            unitPriceMinor: 14500,
            lineTotalMinor: 14500,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [bettyUuid],
          ),
        ],
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [
          kriegers,
          makeExpense(id: 'e-c1', categoryUuid: coffeeAcc.uuid, amountMinor: 4100),
          makeExpense(id: 'e-c2', categoryUuid: coffeeAcc.uuid, amountMinor: 9900),
          makeExpense(id: 'e-t1', categoryUuid: transportAcc.uuid, amountMinor: 1000),
          makeExpense(id: 'e-t2', categoryUuid: transportAcc.uuid, amountMinor: 3500),
        ],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, {
        foodAcc.uuid: 31000,
        coffeeAcc.uuid: 14000,
        transportAcc.uuid: 4500,
      });
      expect(result.unpaidSplitMinor, 14500);
      expect(result.totalMinor, 49500);
    });

    test('excludes split share when friend pays in full on the same day (Option A)', () {
      final kriegers = makeSplitReceipt(
        id: 'e-kriegers',
        myExpensesByCat: {foodAcc.uuid: 16500},
        arByPerson: {bettyUuid: 14500},
        items: const [
          ReceiptItem(
            uuid: 'ri-1',
            entryUuid: 'e-kriegers',
            name: 'Shared Meal',
            unitPriceMinor: 31000,
            lineTotalMinor: 31000,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [selfUuid, bettyUuid],
          ),
        ],
      );
      final sameDayRepayment = makeRepayment(
        id: 'e-pay-betty',
        personUuid: bettyUuid,
        amountMinor: 14500,
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [kriegers, sameDayRepayment],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, {foodAcc.uuid: 16500});
      expect(result.unpaidSplitMinor, 0);
      expect(result.totalMinor, 16500);
    });

    test('caps same-day repayment at person split total when paying older debt too', () {
      final receipt = makeSplitReceipt(
        id: 'e-r1',
        myExpensesByCat: {foodAcc.uuid: 16500},
        arByPerson: {bettyUuid: 14500},
        items: const [
          ReceiptItem(
            uuid: 'ri-1',
            entryUuid: 'e-r1',
            name: 'Betty Meal',
            unitPriceMinor: 14500,
            lineTotalMinor: 14500,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [bettyUuid],
          ),
        ],
      );
      // Betty pays ₱500 today (covers today's ₱145 + ₱355 older debt).
      final largeRepayment = makeRepayment(
        id: 'e-pay-large',
        personUuid: bettyUuid,
        amountMinor: 50000,
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [receipt, largeRepayment],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      // Excess ₱355 does not turn into negative spend or reduce Me's ₱165.
      expect(result.byCategoryUuidMinor, {foodAcc.uuid: 16500});
      expect(result.unpaidSplitMinor, 0);
    });

    test('reduces multi-category split proportionally on partial same-day payment', () {
      // Betty owes ₱100 Food + ₱50 Coffee = ₱150 total; pays ₱60 today -> ₱90 unpaid
      // Expected unpaid split: Food ₱60 + Coffee ₱30 = ₱90.
      final receipt = makeSplitReceipt(
        id: 'e-multi',
        myExpensesByCat: {foodAcc.uuid: 20000},
        arByPerson: {bettyUuid: 15000},
        items: const [
          ReceiptItem(
            uuid: 'ri-me',
            entryUuid: 'e-multi',
            name: 'My Lunch',
            unitPriceMinor: 20000,
            lineTotalMinor: 20000,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [selfUuid],
          ),
          ReceiptItem(
            uuid: 'ri-bf',
            entryUuid: 'e-multi',
            name: 'Betty Food',
            unitPriceMinor: 10000,
            lineTotalMinor: 10000,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [bettyUuid],
          ),
          ReceiptItem(
            uuid: 'ri-bc',
            entryUuid: 'e-multi',
            name: 'Betty Coffee',
            unitPriceMinor: 5000,
            lineTotalMinor: 5000,
            expenseAccountUuid: 'acc-coffee',
            assigneePersonUuids: [bettyUuid],
          ),
        ],
      );
      final partialPay = makeRepayment(
        id: 'e-pay-partial',
        personUuid: bettyUuid,
        amountMinor: 6000,
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [receipt, partialPay],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, {
        foodAcc.uuid: 26000, // 20000 personal + 6000 unpaid split
        coffeeAcc.uuid: 3000, // 3000 unpaid split
      });
      expect(result.unpaidSplitMinor, 9000);
      expect(result.totalMinor, 29000);
    });

    test('handles 100% friend-only receipt paid by Me (zero personal items)', () {
      final friendOnly = makeSplitReceipt(
        id: 'e-friend-only',
        myExpensesByCat: const {},
        arByPerson: {lanceUuid: 25000},
        items: const [
          ReceiptItem(
            uuid: 'ri-l',
            entryUuid: 'e-friend-only',
            name: 'Lance Coffee',
            unitPriceMinor: 25000,
            lineTotalMinor: 25000,
            expenseAccountUuid: 'acc-coffee',
            assigneePersonUuids: [lanceUuid],
          ),
        ],
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [friendOnly],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, {coffeeAcc.uuid: 25000});
      expect(result.unpaidSplitMinor, 25000);
    });

    test('matches postReceipt odd-centavo Money.splitEvenly assignment', () {
      // ₱1.01 (101 minor) split between self and Betty:
      // self gets 51, Betty gets 50.
      final oddSplit = makeSplitReceipt(
        id: 'e-odd',
        myExpensesByCat: {foodAcc.uuid: 51},
        arByPerson: {bettyUuid: 50},
        items: const [
          ReceiptItem(
            uuid: 'ri-odd',
            entryUuid: 'e-odd',
            name: 'Snack',
            unitPriceMinor: 101,
            lineTotalMinor: 101,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [bettyUuid, selfUuid],
          ),
        ],
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [oddSplit],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, {foodAcc.uuid: 101});
      expect(result.unpaidSplitMinor, 50);
    });

    test('ignores pure cash loan / IOU with no receipt items or expense postings', () {
      final loanEntry = EntryWithDetails(
        entry: const LedgerEntry(
          uuid: 'e-loan',
          date: '2026-12-09',
          kind: EntryKind.transfer,
          status: EntryStatus.posted,
        ),
        postings: [
          LedgerPosting(
            uuid: 'e-loan-dr',
            entryUuid: 'e-loan',
            accountUuid: arAcc.uuid,
            personUuid: lanceUuid,
            debitMinor: 50000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'e-loan-cr',
            entryUuid: 'e-loan',
            accountUuid: gcashAcc.uuid,
            creditMinor: 50000,
            currencyCode: 'PHP',
          ),
        ],
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [loanEntry],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, isEmpty);
      expect(result.unpaidSplitMinor, 0);
    });

    test('receipt paid by someone else only counts Me expense share (no AR)', () {
      final paidByFriend = EntryWithDetails(
        entry: const LedgerEntry(
          uuid: 'e-ap',
          date: '2026-12-09',
          kind: EntryKind.receipt,
          status: EntryStatus.posted,
        ),
        postings: [
          LedgerPosting(
            uuid: 'e-ap-dr',
            entryUuid: 'e-ap',
            accountUuid: foodAcc.uuid,
            debitMinor: 18000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'e-ap-cr',
            entryUuid: 'e-ap',
            accountUuid: apAcc.uuid,
            personUuid: bettyUuid,
            creditMinor: 18000,
            currencyCode: 'PHP',
          ),
        ],
        receiptItems: const [
          ReceiptItem(
            uuid: 'ri-ap',
            entryUuid: 'e-ap',
            name: 'Dinner',
            unitPriceMinor: 36000,
            lineTotalMinor: 36000,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [selfUuid, bettyUuid],
          ),
        ],
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [paidByFriend],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, {foodAcc.uuid: 18000});
      expect(result.unpaidSplitMinor, 0);
    });

    test('ignores voided settlements, voided receipts, tax, rounding, and other currencies', () {
      final receipt = makeSplitReceipt(
        id: 'e-r',
        myExpensesByCat: {foodAcc.uuid: 10000},
        arByPerson: {bettyUuid: 10000},
        items: const [
          ReceiptItem(
            uuid: 'ri-1',
            entryUuid: 'e-r',
            name: 'Lunch',
            unitPriceMinor: 20000,
            lineTotalMinor: 20000,
            expenseAccountUuid: 'acc-food',
            assigneePersonUuids: [selfUuid, bettyUuid],
          ),
        ],
      );
      final voidedPayment = makeRepayment(
        id: 'e-void-pay',
        personUuid: bettyUuid,
        amountMinor: 10000,
        status: EntryStatus.voided,
      );
      final usdExpense = makeExpense(
        id: 'e-usd',
        categoryUuid: coffeeAcc.uuid,
        amountMinor: 500,
        currency: 'USD',
      );
      final taxExpense = makeExpense(
        id: 'e-tax',
        categoryUuid: taxAcc.uuid,
        amountMinor: 5000,
      );
      final roundingExpense = makeExpense(
        id: 'e-round',
        categoryUuid: roundingAcc.uuid,
        amountMinor: 10,
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [
          receipt,
          voidedPayment,
          usdExpense,
          taxExpense,
          roundingExpense,
        ],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, {foodAcc.uuid: 20000});
      expect(result.unpaidSplitMinor, 10000);
    });

    test('falls back cleanly to entry expense category when AR entry has no receiptItems', () {
      final manualSplit = EntryWithDetails(
        entry: const LedgerEntry(
          uuid: 'e-manual',
          date: '2026-12-09',
          kind: EntryKind.expense,
          status: EntryStatus.posted,
        ),
        postings: [
          LedgerPosting(
            uuid: 'e-m-exp',
            entryUuid: 'e-manual',
            accountUuid: transportAcc.uuid,
            debitMinor: 12000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'e-m-ar',
            entryUuid: 'e-manual',
            accountUuid: arAcc.uuid,
            personUuid: lanceUuid,
            debitMinor: 12000,
            currencyCode: 'PHP',
          ),
          LedgerPosting(
            uuid: 'e-m-cr',
            entryUuid: 'e-manual',
            accountUuid: gcashAcc.uuid,
            creditMinor: 24000,
            currencyCode: 'PHP',
          ),
        ],
      );

      final result = computeActualDayCategorySpend(
        dayEntries: [manualSplit],
        accountsByUuid: accountsByUuid,
        currencyCode: 'PHP',
        selfPersonUuid: selfUuid,
      );

      expect(result.byCategoryUuidMinor, {transportAcc.uuid: 24000});
      expect(result.unpaidSplitMinor, 12000);
    });
  });
}
