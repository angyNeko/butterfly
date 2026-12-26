// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

/// Records every call made to an otherwise-unimplemented collaborator.
class _Recorder {
  final List<(Symbol, List<Object?>)> calls = [];

  Object? last(Symbol name) =>
      calls.lastWhere((c) => c.$1 == name).$2.first;

  bool called(Symbol name) => calls.any((c) => c.$1 == name);
}

class _ProviderRepo extends _Recorder implements ProviderRepository {
  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add((i.memberName, i.positionalArguments));
    return Future<void>.value();
  }
}

class _MerchantRepo extends _Recorder implements MerchantRepository {
  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add((i.memberName, i.positionalArguments));
    return Future<void>.value();
  }
}

class _PersonRepo extends _Recorder implements PersonRepository {
  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add((i.memberName, i.positionalArguments));
    return Future<void>.value();
  }
}

class _TagRepo extends _Recorder implements LedgerTagRepository {
  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add((i.memberName, i.positionalArguments));
    return Future<void>.value();
  }
}

class _CurrencyRepo extends _Recorder implements CurrencyRepository {
  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add((i.memberName, i.positionalArguments));
    return Future<void>.value();
  }
}

class _CadenceRepo extends _Recorder implements ScheduleCadenceRepository {
  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add((i.memberName, i.positionalArguments));
    return Future<void>.value();
  }
}

class _Notifications extends _Recorder
    implements NotificationCaptureBridgeContract {
  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add((i.memberName, i.positionalArguments));
    return Future<void>.value();
  }
}

void main() {
  late _ProviderRepo providers;
  late _MerchantRepo merchants;
  late _PersonRepo people;
  late _TagRepo tags;
  late _CurrencyRepo currencies;
  late _CadenceRepo cadences;
  late _Notifications notifications;
  late MasterDataActions actions;

  setUp(() {
    providers = _ProviderRepo();
    merchants = _MerchantRepo();
    people = _PersonRepo();
    tags = _TagRepo();
    currencies = _CurrencyRepo();
    cadences = _CadenceRepo();
    notifications = _Notifications();
    actions = MasterDataActions(
      providers: providers,
      merchants: merchants,
      people: people,
      tags: tags,
      currencies: currencies,
      cadences: cadences,
      notifications: notifications,
    );
  });

  group('providers', () {
    test('blank name is rejected without writing', () async {
      final ok = await actions.saveProvider(name: '   ', colorHex: '#000000');
      expect(ok, isFalse);
      expect(providers.calls, isEmpty);
    });

    test('trims name and generates uuid for new provider', () async {
      final ok = await actions.saveProvider(
        name: '  Maya ',
        colorHex: '#00B14F',
      );
      expect(ok, isTrue);
      final saved = providers.last(#upsert) as FinancialProvider;
      expect(saved.name, 'Maya');
      expect(saved.uuid, isNotEmpty);
    });

    test('package route trims, defaults priority and syncs native packages',
        () async {
      final provider = FinancialProvider(
        uuid: 'p1',
        name: 'Maya',
        colorHex: '#00B14F',
      );
      final ok = await actions.saveProviderPackage(
        provider: provider,
        androidPackage: ' com.paymaya ',
        priorityText: 'abc',
      );
      expect(ok, isTrue);
      final saved = providers.last(#upsertPackage) as ProviderPackage;
      expect(saved.androidPackage, 'com.paymaya');
      expect(saved.priority, 100);
      expect(saved.providerUuid, 'p1');
      expect(notifications.called(#syncMonitoredPackagesFromDb), isTrue);
    });

    test('empty package is rejected and does not sync', () async {
      final provider = FinancialProvider(
        uuid: 'p1',
        name: 'Maya',
        colorHex: '#00B14F',
      );
      final ok = await actions.saveProviderPackage(
        provider: provider,
        androidPackage: ' ',
        priorityText: '100',
      );
      expect(ok, isFalse);
      expect(providers.calls, isEmpty);
      expect(notifications.calls, isEmpty);
    });
  });

  group('people', () {
    test('self person never keeps a default collection wallet', () async {
      final self = Person(
        uuid: 's',
        name: 'Me',
        isSelf: true,
        avatarColor: '#EC4899',
      );
      await actions.savePerson(
        existing: self,
        name: 'Me',
        avatarColor: '#EC4899',
        defaultCollectionAccountUuid: 'wallet-1',
      );
      final saved = people.last(#upsert) as Person;
      expect(saved.isSelf, isTrue);
      expect(saved.defaultCollectionAccountUuid, isNull);
    });

    test('contact blank phone/email become null', () async {
      final person = Person(
        uuid: 'p',
        name: 'Betty',
        isSelf: false,
        avatarColor: '#EC4899',
      );
      final ok = await actions.savePersonContact(
        person: person,
        label: 'Mobile',
        phone: '  ',
        email: '',
      );
      expect(ok, isTrue);
      final saved = people.last(#upsertContact) as PersonContact;
      expect(saved.phone, isNull);
      expect(saved.email, isNull);
      expect(saved.isPrimary, isTrue);
    });

    test('channel requires an account number', () async {
      final person = Person(
        uuid: 'p',
        name: 'Betty',
        isSelf: false,
        avatarColor: '#EC4899',
      );
      final ok = await actions.savePersonChannel(
        person: person,
        providerUuid: 'prov',
        accountNumber: ' ',
      );
      expect(ok, isFalse);
      expect(people.calls, isEmpty);
    });
  });

  group('currencies & cadences', () {
    test('currency requires 3+ char code and a symbol, uppercases code',
        () async {
      expect(
        await actions.saveCurrency(
          code: 'jp',
          symbol: '¥',
          minorUnitFactorText: '1',
        ),
        isFalse,
      );
      expect(
        await actions.saveCurrency(
          code: 'jpy',
          symbol: '',
          minorUnitFactorText: '1',
        ),
        isFalse,
      );
      expect(currencies.calls, isEmpty);

      expect(
        await actions.saveCurrency(
          code: ' jpy ',
          symbol: '¥',
          minorUnitFactorText: 'x',
        ),
        isTrue,
      );
      final saved = currencies.last(#upsert) as CurrencyRecord;
      expect(saved.code, 'JPY');
      expect(saved.minorUnitFactor, 100);
      expect(saved.isDefault, isFalse);

      // Rejects non-positive minorUnitFactor (0 or negative).
      expect(
        await actions.saveCurrency(
          code: 'USD',
          symbol: r'$',
          minorUnitFactorText: '0',
        ),
        isFalse,
      );
      expect(
        await actions.saveCurrency(
          code: 'USD',
          symbol: r'$',
          minorUnitFactorText: '-100',
        ),
        isFalse,
      );
    });

    test('cadence defaults interval count and nulls blank spec', () async {
      final ok = await actions.saveScheduleCadence(
        name: 'Quarterly',
        intervalUnit: CadenceIntervalUnit.month,
        intervalCountText: '',
        dayOfMonthSpec: '  ',
      );
      expect(ok, isTrue);
      final saved = cadences.last(#upsert) as ScheduleCadence;
      expect(saved.intervalCount, 1);
      expect(saved.dayOfMonthSpec, isNull);
    });
  });

  group('merchants & tags', () {
    test('alias inherits merchant default expense account', () async {
      final merchant = Merchant(
        uuid: 'm1',
        name: '7-Eleven',
        defaultExpenseAccountUuid: 'exp-1',
      );
      await actions.saveMerchantAlias(
        merchant: merchant,
        rawPattern: ' SEVEN ELEVEN BGC ',
      );
      final saved = merchants.last(#upsertAlias) as MerchantAlias;
      expect(saved.rawPattern, 'SEVEN ELEVEN BGC');
      expect(saved.defaultAccountUuid, 'exp-1');
    });

    test('tag keeps flags and rejects blank name', () async {
      expect(
        await actions.saveLedgerTag(
          name: ' ',
          colorHex: '#6366F1',
          excludeFromDailyGauge: false,
          isTaxDeductible: false,
        ),
        isFalse,
      );
      expect(tags.calls, isEmpty);

      await actions.saveLedgerTag(
        name: 'Medical',
        colorHex: '#6366F1',
        excludeFromDailyGauge: true,
        isTaxDeductible: true,
      );
      final saved = tags.last(#upsert) as LedgerTag;
      expect(saved.excludeFromDailyGauge, isTrue);
      expect(saved.isTaxDeductible, isTrue);
    });
  });
}
