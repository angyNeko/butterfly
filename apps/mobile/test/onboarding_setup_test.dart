// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/db/seeder.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late DriftLedgerRepository ledgerRepo;
  late DriftAccountRepository accountRepo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.inMemory();
    ledgerRepo = DriftLedgerRepository(db);
    accountRepo = DriftAccountRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('fresh install defaults hasCompletedOnboarding=false and hasExistingUserData=false', () async {
    final sp = await SharedPreferences.getInstance();
    final prefsRepo = SharedPrefsAppPreferencesRepository(sp);

    final initial = await prefsRepo.load();
    expect(initial.hasCompletedOnboarding, isFalse);

    // Ensure DB tables are initialized (only default seeded Cash '1000' exists).
    await accountRepo.watchAll().first;
    expect(await hasExistingUserData(db), isFalse);
  });

  test('hasExistingUserData returns true once user adds a wallet or posts an entry', () async {
    final accounts = await accountRepo.watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');

    expect(await hasExistingUserData(db), isFalse);

    await ledgerRepo.postOpeningBalance(
      accountUuid: cash.uuid,
      amountMinor: 500000,
      currencyCode: 'PHP',
      date: '2026-12-24',
    );
    expect(await hasExistingUserData(db), isTrue);
  });

  test('PreferencesActions.completeOnboarding persists settings and seeds dailyLimitHistory', () async {
    final sp = await SharedPreferences.getInstance();
    final prefsRepo = SharedPrefsAppPreferencesRepository(sp);
    final actions = PreferencesActions(preferences: prefsRepo);

    final updated = await actions.completeOnboarding(
      appDisplayName: 'My Wallet',
      themeMode: AppThemePreference.oled,
      activeCurrencyCode: 'USD',
      dailySpendLimitMinor: 7500,
      dailySpendScope: DailySpendScope.liquidOnly,
      notificationCaptureEnabled: false,
      effectiveDate: DateTime(2026, 12, 24),
    );

    expect(updated.hasCompletedOnboarding, isTrue);
    expect(updated.appDisplayName, 'My Wallet');
    expect(updated.themeMode, AppThemePreference.oled);
    expect(updated.activeCurrencyCode, 'USD');
    expect(updated.dailySpendLimitMinor, 7500);
    expect(updated.dailyLimitHistory['2026-12-24'], 7500);
    expect(updated.dailySpendScope, DailySpendScope.liquidOnly);
    expect(updated.notificationCaptureEnabled, isFalse);

    // Reload from SharedPreferences to verify durability.
    final reloaded = await prefsRepo.load();
    expect(reloaded, updated);

    // Resetting onboarding preserves user settings while re-enabling setup.
    final reset = await actions.resetOnboarding();
    expect(reset.hasCompletedOnboarding, isFalse);
    expect(reset.appDisplayName, 'My Wallet');
  });
}
