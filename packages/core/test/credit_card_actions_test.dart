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
  Object? throwOnNext;

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    if (throwOnNext != null) {
      final err = throwOnNext!;
      throwOnNext = null;
      return Future<String>.error(err);
    }
    if (i.memberName == #postCardPayment || i.memberName == #postTransfer) {
      return Future<String>.value('cc-entry-1');
    }
    return Future<void>.value();
  }
}

class _AccountRepo implements AccountRepository {
  final List<LedgerAccount> seeded = [];
  final List<LedgerAccount> upserted = [];

  @override
  Stream<List<LedgerAccount>> watchAll({bool includeArchived = false}) =>
      Stream.value(seeded);

  @override
  Future<void> upsert(LedgerAccount account) async {
    upserted.add(account);
  }

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

LedgerAccount _card({int? interestRateBps = 300}) => LedgerAccount(
      uuid: 'card-1',
      accountGroupUuid: 'g-cc',
      currencyCode: 'PHP',
      name: 'BPI Visa',
      nature: AccountNature.liability,
      colorHex: '#DC2626',
      interestRateBps: interestRateBps,
    );

void main() {
  late _LedgerRepo ledger;
  late _AccountRepo accounts;
  late CreditCardActions actions;

  setUp(() {
    ledger = _LedgerRepo();
    accounts = _AccountRepo();
    actions = CreditCardActions(ledger: ledger, accounts: accounts);
  });

  group('payCard', () {
    test('rejects invalid principal, negative fee, missing fee category, or missing wallet',
        () async {
      final card = _card();
      final badPrincipal = await actions.payCard(
        card: card,
        spec: CurrencySpec.php,
        date: '2026-04-15',
        fromWalletUuid: 'w-1',
        principalText: '0',
      );
      expect(badPrincipal.isSuccess, isFalse);

      final negFee = await actions.payCard(
        card: card,
        spec: CurrencySpec.php,
        date: '2026-04-15',
        fromWalletUuid: 'w-1',
        principalText: '100',
        feeText: '-5',
      );
      expect(negFee.isSuccess, isFalse);

      final noFeeCat = await actions.payCard(
        card: card,
        spec: CurrencySpec.php,
        date: '2026-04-15',
        fromWalletUuid: 'w-1',
        principalText: '100',
        feeText: '10',
      );
      expect(noFeeCat.isSuccess, isFalse);

      final noWallet = await actions.payCard(
        card: card,
        spec: CurrencySpec.php,
        date: '2026-04-15',
        fromWalletUuid: null,
        principalText: '100',
      );
      expect(noWallet.isSuccess, isFalse);
      expect(ledger.calls, isEmpty);
    });

    test('posts payment with default memo and updates card interest rate when requested',
        () async {
      final result = await actions.payCard(
        card: _card(interestRateBps: 300),
        spec: CurrencySpec.php,
        date: '2026-04-15',
        fromWalletUuid: 'w-1',
        principalText: '10,000.00',
        feeText: '250.50',
        interestExpenseAccountUuid: 'exp-interest',
        updateCardDefaultRate: true,
        newInterestRateBps: 350,
      );
      expect(result.isSuccess, isTrue, reason: result.error);
      expect(result.entryUuid, 'cc-entry-1');

      final call = ledger.calls.single;
      expect(call.name, #postCardPayment);
      expect(call.named[#principalMinor], 1000000);
      expect(call.named[#interestFeeMinor], 25050);
      expect(call.named[#interestExpenseAccountUuid], 'exp-interest');
      expect(call.named[#memo], 'Payment to BPI Visa');

      expect(accounts.upserted, hasLength(1));
      expect(accounts.upserted.single.interestRateBps, 350);
    });

    test('does not upsert card when interest rate is unchanged or flag is false',
        () async {
      final result = await actions.payCard(
        card: _card(interestRateBps: 300),
        spec: CurrencySpec.php,
        date: '2026-04-15',
        fromWalletUuid: 'w-1',
        principalText: '500',
        memoText: '  April bill  ',
        updateCardDefaultRate: true,
        newInterestRateBps: 300,
      );
      expect(result.isSuccess, isTrue);
      expect(ledger.calls.single.named[#memo], 'April bill');
      expect(ledger.calls.single.named[#interestExpenseAccountUuid], isNull);
      expect(accounts.upserted, isEmpty);
    });
  });

  group('drawToWallet', () {
    test('rejects invalid amount or missing wallet', () async {
      final card = _card();
      final badAmt = await actions.drawToWallet(
        card: card,
        spec: CurrencySpec.php,
        date: '2026-04-15',
        toWalletUuid: 'w-1',
        amountText: '',
      );
      expect(badAmt.isSuccess, isFalse);

      final noWallet = await actions.drawToWallet(
        card: card,
        spec: CurrencySpec.php,
        date: '2026-04-15',
        toWalletUuid: null,
        amountText: '500',
      );
      expect(noWallet.isSuccess, isFalse);
      expect(ledger.calls, isEmpty);
    });

    test('posts transfer from card to wallet and clears card rate when set to null',
        () async {
      final result = await actions.drawToWallet(
        card: _card(interestRateBps: 300),
        spec: CurrencySpec.php,
        date: '2026-04-15',
        toWalletUuid: 'w-1',
        amountText: '2,500',
        updateCardDefaultRate: true,
        newInterestRateBps: null,
      );
      expect(result.isSuccess, isTrue, reason: result.error);
      final call = ledger.calls.single;
      expect(call.name, #postTransfer);
      expect(call.named[#fromAccountUuid], 'card-1');
      expect(call.named[#toAccountUuid], 'w-1');
      expect(call.named[#amountMinor], 250000);
      expect(call.named[#memo], 'Draw from BPI Visa');

      expect(accounts.upserted, hasLength(1));
      expect(accounts.upserted.single.interestRateBps, isNull);
    });
  });
}
