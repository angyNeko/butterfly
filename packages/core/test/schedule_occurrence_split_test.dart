// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('ScheduleOccurrence principal/interest/fee split', () {
    test('defaults to 100% principal when split fields are null (0% installment)', () {
      const occ = ScheduleOccurrence(
        uuid: 'occ-1',
        scheduleUuid: 'sched-1',
        sequence: 1,
        dueDate: '2026-12-25',
        amountMinor: 250000,
        currencyCode: 'PHP',
      );
      expect(occ.effectivePrincipalMinor, 250000);
      expect(occ.effectiveInterestMinor, 0);
      expect(occ.effectiveFeeMinor, 0);
      expect(occ.effectiveFinanceChargeMinor, 0);
      expect(() => occ.validateSplit(), returnsNormally);
    });

    test('supports explicit principal + interest + fee summing to amountMinor', () {
      const occ = ScheduleOccurrence(
        uuid: 'occ-2',
        scheduleUuid: 'sched-1',
        sequence: 2,
        dueDate: '2027-01-25',
        amountMinor: 275000,
        principalMinor: 250000,
        interestMinor: 20000,
        feeMinor: 5000,
        currencyCode: 'PHP',
      );
      expect(occ.effectivePrincipalMinor, 250000);
      expect(occ.effectiveInterestMinor, 20000);
      expect(occ.effectiveFeeMinor, 5000);
      expect(occ.effectiveFinanceChargeMinor, 25000);
      expect(() => occ.validateSplit(), returnsNormally);
    });

    test('rejects mismatched or negative splits', () {
      const mismatched = ScheduleOccurrenceDraft(
        sequence: 1,
        dueDate: '2026-12-25',
        amountMinor: 275000,
        principalMinor: 250000,
        interestMinor: 10000,
        feeMinor: 5000,
        currencyCode: 'PHP',
      );
      expect(
        () => mismatched.validateSplit(),
        throwsA(isA<InvalidPostingException>()),
      );

      const negativeInterest = ScheduleOccurrenceDraft(
        sequence: 1,
        dueDate: '2026-12-25',
        amountMinor: 250000,
        principalMinor: 260000,
        interestMinor: -10000,
        currencyCode: 'PHP',
      );
      expect(
        () => negativeInterest.validateSplit(),
        throwsA(isA<InvalidPostingException>()),
      );
    });

    test('ScheduleTemplate round-trips liabilityAccountUuid & interestExpenseAccountUuid', () {
      const tpl = ScheduleTemplate(
        amountMinor: 150000,
        currencyCode: 'PHP',
        expenseOrIncomeAccountUuid: 'exp-shop',
        paymentOrDepositAccountUuid: 'bank-bpi',
        liabilityAccountUuid: 'loan-billease',
        interestExpenseAccountUuid: 'exp-interest',
        tagUuids: ['tag-1'],
        memo: 'Laptop BNPL',
      );
      final parsed = ScheduleTemplate.fromJsonString(tpl.toJsonString());
      expect(parsed.amountMinor, 150000);
      expect(parsed.liabilityAccountUuid, 'loan-billease');
      expect(parsed.interestExpenseAccountUuid, 'exp-interest');
      expect(parsed.expenseOrIncomeAccountUuid, 'exp-shop');
      expect(parsed.paymentOrDepositAccountUuid, 'bank-bpi');

      // Backward compatibility with legacy JSON lacking new fields
      final legacy = ScheduleTemplate.fromJsonString(
        '{"amountMinor":50000,"currencyCode":"PHP"}',
      );
      expect(legacy.amountMinor, 50000);
      expect(legacy.liabilityAccountUuid, isNull);
      expect(legacy.interestExpenseAccountUuid, isNull);
    });

    test('isRevolvingCreditCardAccount distinguishes Credit Card from BNPL & Loans', () {
      const ccGrp = AccountGroup(
        uuid: 'g-cc',
        name: 'Credit Card',
        nature: AccountNature.liability,
      );
      const bnplGrp = AccountGroup(
        uuid: 'g-bnpl',
        name: 'BNPL & Loans',
        nature: AccountNature.liability,
      );
      final groups = {'g-cc': ccGrp, 'g-bnpl': bnplGrp};

      const bpiCard = LedgerAccount(
        uuid: 'cc-bpi',
        accountGroupUuid: 'g-cc',
        currencyCode: 'PHP',
        name: 'BPI Amore',
        nature: AccountNature.liability,
      );
      const billease = LedgerAccount(
        uuid: 'loan-be',
        accountGroupUuid: 'g-bnpl',
        currencyCode: 'PHP',
        name: 'BillEase',
        nature: AccountNature.liability,
      );

      expect(isRevolvingCreditCardAccount(bpiCard, groups), isTrue);
      expect(isRevolvingCreditCardAccount(billease, groups), isFalse);
    });
  });
}
