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
}
