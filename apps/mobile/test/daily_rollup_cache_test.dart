// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_queries.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftLedgerRepository ledgerRepo;
  late DriftAccountRepository accountRepo;
  late DriftLedgerTagRepository tagRepo;
  late DriftLedgerQueries queries;

  setUp(() async {
    db = AppDatabase.inMemory();
    ledgerRepo = DriftLedgerRepository(db);
    accountRepo = DriftAccountRepository(db);
    tagRepo = DriftLedgerTagRepository(db);
    queries = DriftLedgerQueries(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('materializes completed past days into daily_ledger_rollups and merges live today', () async {
    final accounts = await accountRepo.watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');
    final food = accounts.firstWhere((a) => a.name == 'Food & Dining');
    final bills = accounts.firstWhere((a) => a.name == 'Bills & Utilities');
    final tags = await tagRepo.watchAll().first;
    final fixedBillTag = tags.firstWhere((t) => t.name == 'Fixed Bill');

    final today = ReportCalculator.dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final twoDaysAgo = today.subtract(const Duration(days: 2));
    final todayIso = formatIsoDate(today);
    final yesterdayIso = formatIsoDate(yesterday);
    final twoDaysAgoIso = formatIsoDate(twoDaysAgo);

    // Post entries across 2 days ago, yesterday, and today
    await ledgerRepo.postExpense(
      date: twoDaysAgoIso,
      expenseAccountUuid: food.uuid,
      paymentAccountUuid: cash.uuid,
      amountMinor: 25000,
      currencyCode: 'PHP',
      memo: 'Lunch 2d ago',
    );
    await ledgerRepo.postExpense(
      date: yesterdayIso,
      expenseAccountUuid: bills.uuid,
      paymentAccountUuid: cash.uuid,
      amountMinor: 150000,
      currencyCode: 'PHP',
      memo: 'Internet bill yesterday',
      tagUuids: [fixedBillTag.uuid],
    );
    await ledgerRepo.postExpense(
      date: todayIso,
      expenseAccountUuid: food.uuid,
      paymentAccountUuid: cash.uuid,
      amountMinor: 18000,
      currencyCode: 'PHP',
      memo: 'Coffee today',
    );

    final rollups = await ledgerRepo
        .watchDailyRollups(DateRange(startDate: twoDaysAgoIso, endDate: todayIso))
        .first;

    expect(rollups.length, 3);

    // Verify completed past days (`<= yesterday`) were physically cached in `daily_ledger_rollups`
    final cachedRows = await db.select(db.dailyLedgerRollups).get();
    expect(cachedRows.any((r) => r.date == twoDaysAgoIso && r.expenseMinor == 25000), isTrue);
    expect(
      cachedRows.any(
        (r) =>
            r.date == yesterdayIso &&
            r.expenseMinor == 150000 &&
            r.excludedFromDaily,
      ),
      isTrue,
    );
    // Today must NOT be frozen in the completed-day cache
    expect(cachedRows.any((r) => r.date == todayIso), isFalse);

    // Watermark should be set to yesterday (day - 1)
    final meta = await db.select(db.dailyRollupMeta).getSingle();
    expect(meta.materializedThroughDate, yesterdayIso);
    expect(meta.needsFullRebuild, isFalse);

    // Verify backdated expense on twoDaysAgo refreshes cached row automatically
    final extraUuid = await ledgerRepo.postExpense(
      date: twoDaysAgoIso,
      expenseAccountUuid: food.uuid,
      paymentAccountUuid: cash.uuid,
      amountMinor: 10000,
      currencyCode: 'PHP',
      memo: 'Late logged snack',
    );

    final updatedCached = await db.select(db.dailyLedgerRollups).get();
    final updatedRow =
        updatedCached.firstWhere((r) => r.date == twoDaysAgoIso);
    expect(updatedRow.expenseMinor, 35000);
    expect(updatedRow.entryCount, 2);

    // Verify voiding that backdated entry immediately removes it from cached rollup
    await ledgerRepo.voidAndRepost(extraUuid);
    final afterVoidRollups = await queries
        .watchDailyRollups(DateRange(startDate: twoDaysAgoIso, endDate: todayIso))
        .first;
    final twoDaysRow =
        afterVoidRollups.firstWhere((r) => r.date == twoDaysAgoIso);
    expect(twoDaysRow.expenseMinor, 25000);
    expect(twoDaysRow.entryCount, 1);
  });

  test('captures debtPaymentMinor for card payments, split wallets, and filters watchDailySpend by DailySpendScope', () async {
    final accounts = await accountRepo.watchAll().first;
    final groups = await DriftAccountGroupRepository(db).watchAll().first;
    final cash = accounts.firstWhere((a) => a.code == '1000');
    final food = accounts.firstWhere((a) => a.name == 'Food & Dining');
    final interestExp = accounts.firstWhere((a) => a.name == 'Bills & Utilities');
    final liabGroup =
        groups.firstWhere((g) => g.nature == AccountNature.liability);
    final assetGroup =
        groups.firstWhere((g) => g.nature == AccountNature.asset);

    final wallet2 = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: assetGroup.uuid,
      currencyCode: 'PHP',
      name: 'Maya Wallet Test',
      nature: AccountNature.asset,
      colorHex: '#0EA5E9',
    );
    final card = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: liabGroup.uuid,
      currencyCode: 'PHP',
      name: 'Maya Landers Test',
      nature: AccountNature.liability,
      creditLimitMinor: 1200000,
      colorHex: '#F59E0B',
    );
    await accountRepo.upsert(wallet2);
    await accountRepo.upsert(card);

    final today = ReportCalculator.dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final todayIso = formatIsoDate(today);
    final yesterdayIso = formatIsoDate(yesterday);

    // 1. Cash lunch ₱250 today
    await ledgerRepo.postExpense(
      date: todayIso,
      expenseAccountUuid: food.uuid,
      paymentAccountUuid: cash.uuid,
      amountMinor: 25000,
      currencyCode: 'PHP',
      memo: 'Cash lunch',
    );
    // 2. Credit card groceries ₱1,500 today
    await ledgerRepo.postExpense(
      date: todayIso,
      expenseAccountUuid: food.uuid,
      paymentAccountUuid: card.uuid,
      amountMinor: 150000,
      currencyCode: 'PHP',
      memo: 'Card groceries',
    );
    // 3. Card payment with interest/fee today (principal ₱9,843.80 + fee ₱100.00)
    await ledgerRepo.postCardPayment(
      date: todayIso,
      fromAccountUuid: wallet2.uuid,
      cardAccountUuid: card.uuid,
      principalMinor: 984380,
      interestFeeMinor: 10000,
      interestExpenseAccountUuid: interestExp.uuid,
      currencyCode: 'PHP',
      memo: 'Pay Maya Landers',
    );
    // 4. Split-wallet payment yesterday: ₱600 cash + ₱400 wallet2 -> card ₱1,000
    await ledgerRepo.postEntry(
      EntryDraft(
        date: yesterdayIso,
        kind: EntryKind.transfer,
        memo: 'Split card payment',
        postings: [
          PostingDraft.debit(
            accountUuid: card.uuid,
            amountMinor: 100000,
            currencyCode: 'PHP',
          ),
          PostingDraft.credit(
            accountUuid: cash.uuid,
            amountMinor: 60000,
            currencyCode: 'PHP',
          ),
          PostingDraft.credit(
            accountUuid: wallet2.uuid,
            amountMinor: 40000,
            currencyCode: 'PHP',
          ),
        ],
      ),
    );

    // Check DailySpendScope.all vs DailySpendScope.liquidOnly on today
    final allScope = await ledgerRepo
        .watchDailySpend(
          DateRange(startDate: todayIso, endDate: todayIso),
          scope: DailySpendScope.all,
        )
        .first;
    expect(allScope.totalMinor, 25000 + 150000 + 10000);
    expect(allScope.creditSpendMinor, 150000);
    expect(allScope.debtPaymentsMinor, 984380);

    final liquidScope = await ledgerRepo
        .watchDailySpend(
          DateRange(startDate: todayIso, endDate: todayIso),
          scope: DailySpendScope.liquidOnly,
        )
        .first;
    expect(liquidScope.totalMinor, 25000 + 10000);
    expect(liquidScope.creditSpendMinor, 150000);
    expect(liquidScope.debtPaymentsMinor, 984380);

    // Check debtPaymentMinor rollups for both cached yesterday (split wallet) and live today (principal only)
    final rollups = await ledgerRepo
        .watchDailyRollups(DateRange(startDate: yesterdayIso, endDate: todayIso))
        .first;

    final todayDebtRows = rollups
        .where((r) => r.date == todayIso && r.debtPaymentMinor > 0)
        .toList();
    expect(todayDebtRows.length, 1);
    expect(todayDebtRows.single.accountUuid, card.uuid);
    expect(todayDebtRows.single.paymentAccountUuid, wallet2.uuid);
    expect(todayDebtRows.single.debtPaymentMinor, 984380);

    final yesterdayDebtRows = rollups
        .where((r) => r.date == yesterdayIso && r.debtPaymentMinor > 0)
        .toList();
    expect(yesterdayDebtRows.length, 2);
    expect(
      yesterdayDebtRows.fold<int>(0, (s, r) => s + r.debtPaymentMinor),
      100000,
    );
    expect(
      yesterdayDebtRows
          .firstWhere((r) => r.paymentAccountUuid == cash.uuid)
          .debtPaymentMinor,
      60000,
    );
    expect(
      yesterdayDebtRows
          .firstWhere((r) => r.paymentAccountUuid == wallet2.uuid)
          .debtPaymentMinor,
      40000,
    );
  });
}
