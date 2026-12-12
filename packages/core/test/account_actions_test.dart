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

class _AccountRepo implements AccountRepository {
  final List<_Call> calls = [];

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    return Future<void>.value();
  }
}

class _LedgerRepo implements LedgerRepository {
  final List<_Call> calls = [];
  Object? throwOnReconcile;

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    if (i.memberName == #reconcileAccountBalance && throwOnReconcile != null) {
      return Future<String>.error(throwOnReconcile!);
    }
    if (i.memberName == #postOpeningBalance ||
        i.memberName == #reconcileAccountBalance) {
      return Future<String>.value('entry-1');
    }
    return Future<void>.value();
  }
}

CurrencySpec get _php => CurrencySpec.php;

LedgerAccount _account({String uuid = 'a1', String name = 'Cash'}) =>
    LedgerAccount(
      uuid: uuid,
      accountGroupUuid: 'g1',
      currencyCode: 'PHP',
      name: name,
      nature: AccountNature.asset,
      colorHex: '#2563EB',
    );

void main() {
  late _AccountRepo accounts;
  late _LedgerRepo ledger;
  late AccountActions actions;

  setUp(() {
    accounts = _AccountRepo();
    ledger = _LedgerRepo();
    actions = AccountActions(accounts: accounts, ledger: ledger);
  });

  group('saveAccount', () {
    final group = AccountGroup(
      uuid: 'g-liab',
      name: 'Credit Cards',
      nature: AccountNature.liability,
    );

    test('parses and trims form text into a LedgerAccount', () async {
      final saved = await actions.saveAccount(
        AccountDraft(
          group: group,
          currencyCode: 'PHP',
          colorHex: '#111111',
          name: '  BPI Card ',
          code: ' ',
          creditLimit: '50,000.00',
          statementDay: '5',
          dueDay: 'x',
          lastFour: ' 1234 ',
          keywords: ' bpi , ,card ',
        ),
        const [],
      );
      expect(accounts.calls.single.name, #upsert);
      expect(saved.name, 'BPI Card');
      expect(saved.code, isNull);
      expect(saved.nature, AccountNature.liability);
      expect(saved.accountGroupUuid, 'g-liab');
      expect(saved.statementDay, 5);
      expect(saved.dueDay, isNull);
      expect(saved.lastFourDigits, '1234');
      expect(saved.matchKeywords, ['bpi', 'card']);
      expect(saved.sortOrder, 100);
      expect(saved.uuid, isNotEmpty);
    });

    test('preserves identity and QR fields when editing', () async {
      final existing = LedgerAccount(
        uuid: 'keep-me',
        accountGroupUuid: 'g-liab',
        currencyCode: 'PHP',
        name: 'Old',
        nature: AccountNature.liability,
        colorHex: '#000000',
        hasQrImage: true,
        qrPayload: 'payload',
        sortOrder: 7,
        isSystem: true,
        archived: true,
      );
      final saved = await actions.saveAccount(
        AccountDraft(
          existing: existing,
          group: group,
          currencyCode: 'PHP',
          colorHex: '#222222',
          name: 'New',
        ),
        const [],
      );
      expect(saved.uuid, 'keep-me');
      expect(saved.hasQrImage, isTrue);
      expect(saved.qrPayload, 'payload');
      expect(saved.sortOrder, 7);
      expect(saved.isSystem, isTrue);
      expect(saved.archived, isTrue);
      expect(saved.name, 'New');
    });
  });

  group('postOpeningBalance', () {
    test('rejects blank, unparsable and zero amounts', () async {
      for (final text in ['', 'abc', '0', '0.00']) {
        final r = await actions.postOpeningBalance(
          account: _account(),
          spec: _php,
          amountText: text,
          dateText: '2026-01-01',
        );
        expect(r.isSuccess, isFalse, reason: 'amount "$text"');
        expect(r.error, 'Enter a non-zero amount');
      }
      expect(ledger.calls, isEmpty);
    });

    test('posts parsed amount with trimmed date', () async {
      final r = await actions.postOpeningBalance(
        account: _account(),
        spec: _php,
        amountText: '1,000.50',
        dateText: ' 2026-02-03 ',
      );
      expect(r.isSuccess, isTrue);
      final call = ledger.calls.single;
      expect(call.named[#accountUuid], 'a1');
      expect(call.named[#amountMinor], 100050);
      expect(call.named[#date], '2026-02-03');
    });

    test('blank date falls back to today', () async {
      await actions.postOpeningBalance(
        account: _account(),
        spec: _php,
        amountText: '10',
        dateText: '  ',
        now: DateTime(2026, 3, 9),
      );
      expect(ledger.calls.single.named[#date], '2026-03-09');
    });
  });

  group('reconcile', () {
    Future<ReconcileOutcome> run({
      int current = 100000,
      int? target = 150000,
      BalanceReconciliationReason reason =
          BalanceReconciliationReason.unloggedItems,
      Set<String> legs = const {},
      Map<String, String> legText = const {},
      String? counter = 'income-1',
      String? memo,
    }) =>
        actions.reconcile(
          account: _account(),
          spec: _php,
          currentBalanceMinor: current,
          targetBalanceMinor: target,
          dateIso: '2026-01-01',
          reason: reason,
          resolvedCounterUuid: counter,
          selectedLegIds: legs,
          legAmountTextFor: (id) => legText[id] ?? '',
          memo: memo,
        );

    test('requires a target amount', () async {
      final r = await run(target: null);
      expect(r.error, 'Enter the actual amount from your bank or wallet');
      expect(ledger.calls, isEmpty);
    });

    test('rejects no-op adjustments', () async {
      final r = await run(current: 5000, target: 5000);
      expect(r.error, startsWith('Already matches'));
      expect(ledger.calls, isEmpty);
    });

    test('transfer requires at least one wallet', () async {
      final r = await run(reason: BalanceReconciliationReason.transfer);
      expect(r.error, 'Select at least one wallet or bank');
      expect(ledger.calls, isEmpty);
    });

    test('transfer legs must sum to the delta', () async {
      final r = await run(
        reason: BalanceReconciliationReason.transfer,
        legs: {'w1', 'w2'},
        legText: {'w1': '100.00', 'w2': '100.00'},
      );
      expect(r.error, startsWith('Selected wallet amounts'));
      expect(ledger.calls, isEmpty);
    });

    test('single transfer wallet defaults to the whole delta', () async {
      final r = await run(
        reason: BalanceReconciliationReason.transfer,
        legs: {'w1'},
      );
      expect(r.isSuccess, isTrue);
      final call = ledger.calls.single;
      final legs = call.named[#transferLegs] as List<ReconciliationTransferLeg>;
      expect(legs.single.accountUuid, 'w1');
      expect(legs.single.amountMinor, 50000);
      expect(call.named[#counterAccountUuid], isNull);
    });

    test('non-transfer passes counter account and trimmed memo', () async {
      final r = await run(memo: '  fees ');
      expect(r.isSuccess, isTrue);
      final call = ledger.calls.single;
      expect(call.named[#counterAccountUuid], 'income-1');
      expect(call.named[#memo], 'fees');
      expect(call.named[#targetBalanceMinor], 150000);
    });

    test('starting balance never sends a counter account', () async {
      await run(reason: BalanceReconciliationReason.startingBalance);
      expect(ledger.calls.single.named[#counterAccountUuid], isNull);
    });

    test('ledger exceptions become failure outcomes', () async {
      ledger.throwOnReconcile = StateError('boom');
      final r = await run();
      expect(r.isSuccess, isFalse);
      expect(r.error, contains('boom'));
    });
  });

  group('static helpers', () {
    test('buildTransferLegs ignores non-positive amounts for multiple wallets',
        () {
      final legs = AccountActions.buildTransferLegs(
        selectedIds: ['a', 'b', 'c'],
        amountTextFor: (id) => {'a': '10', 'b': '0', 'c': '5.50'}[id] ?? '',
        absDeltaMinor: 1550,
        spec: _php,
      );
      expect(legs.map((l) => l.accountUuid), ['a', 'c']);
      expect(legs.map((l) => l.amountMinor), [1000, 550]);
    });

    test('remainingForLeg subtracts other wallets and floors at zero', () {
      int remaining(String target, int delta) => AccountActions.remainingForLeg(
            accountUuid: target,
            selectedIds: ['a', 'b'],
            amountTextFor: (id) => {'a': '30', 'b': '999'}[id] ?? '',
            absDeltaMinor: delta,
            spec: _php,
          );
      expect(remaining('a', 10000), 0); // b already exceeds the delta
      expect(remaining('b', 10000), 7000); // 100.00 - 30.00
    });

    test('defaultCounterFor prefers interest, then other, then first income',
        () {
      LedgerAccount income(String uuid, String name) => LedgerAccount(
            uuid: uuid,
            accountGroupUuid: 'g',
            currencyCode: 'PHP',
            name: name,
            nature: AccountNature.income,
            colorHex: '#000000',
          );
      final list = [income('i1', 'Salary'), income('i2', 'Other Income')];
      String? pick(
        List<LedgerAccount> a, {
        BalanceReconciliationReason r = BalanceReconciliationReason.interest,
        bool inflow = true,
      }) =>
          AccountActions.defaultCounterFor(
            reason: r,
            isInflow: inflow,
            incomeAccounts: a,
          );

      expect(pick(list), 'i2');
      expect(pick([income('i0', 'Interest Earned'), ...list]), 'i0');
      expect(pick([income('i1', 'Salary')]), 'i1');
      expect(pick(const []), isNull);
      expect(pick(list, inflow: false), isNull);
      expect(
        pick(list, r: BalanceReconciliationReason.unloggedItems),
        isNull,
      );
    });
  });
}
