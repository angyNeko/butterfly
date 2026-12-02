// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

void main() {
  group('UUIDv7 helper', () {
    test('generates unique valid UUIDv7 strings', () {
      final first = newUuidV7();
      final second = newUuidV7();

      expect(first, isNot(equals(second)));
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(first),
        isTrue,
      );
    });
  });

  group('Enums DB round-trip', () {
    test('every enum round-trips cleanly via dbValue', () {
      for (final value in AccountNature.values) {
        expect(AccountNature.fromDbValue(value.dbValue), value);
      }
      for (final value in TaxTag.values) {
        expect(TaxTag.fromDbValue(value.dbValue), value);
      }
      for (final value in TagScope.values) {
        expect(TagScope.fromDbValue(value.dbValue), value);
      }
      for (final value in CadenceIntervalUnit.values) {
        expect(CadenceIntervalUnit.fromDbValue(value.dbValue), value);
      }
      for (final value in EntryKind.values) {
        expect(EntryKind.fromDbValue(value.dbValue), value);
      }
      for (final value in EntryStatus.values) {
        expect(EntryStatus.fromDbValue(value.dbValue), value);
      }
      for (final value in ScheduleKind.values) {
        expect(ScheduleKind.fromDbValue(value.dbValue), value);
      }
      for (final value in StagedEventStatus.values) {
        expect(StagedEventStatus.fromDbValue(value.dbValue), value);
      }
      for (final value in SyncScope.values) {
        expect(SyncScope.fromDbValue(value.dbValue), value);
      }
      for (final value in AppThemePreference.values) {
        expect(AppThemePreference.fromStorageValue(value.storageValue), value);
      }
    });

    test('AccountNature normal balance flags match double-entry accounting', () {
      expect(AccountNature.asset.isDebitNormal, isTrue);
      expect(AccountNature.expense.isDebitNormal, isTrue);
      expect(AccountNature.liability.isDebitNormal, isFalse);
      expect(AccountNature.equity.isDebitNormal, isFalse);
      expect(AccountNature.income.isDebitNormal, isFalse);
    });
  });

  group('Derived model getters', () {
    test('AccountBalance computes credit card available limit only for liabilities', () {
      const cc = LedgerAccount(
        uuid: 'cc-1',
        accountGroupUuid: 'grp-cc',
        currencyCode: 'PHP',
        name: 'Maya Landers CC',
        nature: AccountNature.liability,
        creditLimitMinor: 5000000,
      );
      const balance = AccountBalance(account: cc, balanceMinor: 1200000);
      expect(balance.availableCreditMinor, 3800000);

      const wallet = LedgerAccount(
        uuid: 'w-1',
        accountGroupUuid: 'grp-ewallet',
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
      );
      const walletBal = AccountBalance(account: wallet, balanceMinor: 500000);
      expect(walletBal.availableCreditMinor, isNull);
    });

    test('PersonBalance, OpenReceivablePosting, and TaxYtdSummary rollups', () {
      const alice = Person(uuid: 'p-1', name: 'Alice');
      const pb = PersonBalance(
        person: alice,
        currencyCode: 'PHP',
        receivableMinor: 12000,
        payableMinor: 2000,
      );
      expect(pb.netMinor, 10000);

      const open = OpenReceivablePosting(
        postingUuid: 'post-1',
        entryUuid: 'ent-1',
        entryDate: '2026-12-01',
        personUuid: 'p-1',
        accountUuid: 'acc-ar',
        isReceivable: true,
        originalMinor: 12000,
        reconciledMinor: 10000,
        currencyCode: 'PHP',
      );
      expect(open.remainingMinor, 2000);

      const tax = TaxYtdSummary(
        year: 2026,
        currencyCode: 'PHP',
        taxableIncomeMinor: 4000000,
        nonTaxableIncomeMinor: 200000,
        withholdingTaxMinor: 350000,
        statutoryDeductionsMinor: 190000,
      );
      expect(tax.grossIncomeMinor, 4200000);
      expect(tax.totalDeductionsMinor, 540000);
      expect(tax.netTakeHomeMinor, 3660000);
    });
  });

  group('Capabilities, SyncDriver, and pure-Dart Riverpod providers', () {
    test('PlatformCapabilities presets isolate Web from Android features', () {
      expect(PlatformCapabilities.web.supportsNotificationCapture, isFalse);
      expect(PlatformCapabilities.web.supportsLocalSqliteBackup, isFalse);
      expect(
        PlatformCapabilities.mobileStandard.supportsNotificationCapture,
        isFalse,
      );
      expect(PlatformCapabilities.mobileStandard.supportsGeminiOcr, isTrue);
      expect(
        PlatformCapabilities.mobileAuto.supportsNotificationCapture,
        isTrue,
      );
    });

    test('NoopSyncDriver reports disabled status and completes silently', () async {
      const driver = NoopSyncDriver();
      final snapshot = await driver.watchStatus().first;
      expect(snapshot.state, SyncState.disabled);
      await driver.pushPending();
      await driver.pullChanges();
      await driver.resetCursor();
    });

    test('ProviderContainer resolves defaults and overrides without Flutter', () {
      final container = ProviderContainer(
        overrides: [
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.web,
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(platformCapabilitiesProvider),
        PlatformCapabilities.web,
      );
      expect(container.read(syncDriverProvider), isA<NoopSyncDriver>());
      expect(
        () => container.read(ledgerRepositoryProvider),
        throwsA(isA<Object>()),
      );
    });
  });
}
