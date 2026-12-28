// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_web/repos/mock_repos.dart';
import 'package:butterfly_web/sync/web_row_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WebRowCodec daily_budget_days round-trip & sync safety', () {
    test(
      '(b) round-trips daily_budget_days rows losslessly and excludes local-only projection snapshots',
      () async {
        final source = MockButterflyBackend(seedDemoData: false);
        source.currencies['c-php'] = CurrencyRecord(
          uuid: 'c-php',
          code: 'PHP',
          symbol: '₱',
          isDefault: true,
        );

        await source.dailyBudgetRepo.upsertDayBudget(
          isoDate: '2026-12-28',
          currencyCode: 'PHP',
          budgetMinor: 42000,
          userLimitMinor: 50000,
          source: DailyBudgetSource.manualOverride,
          notes: 'Dinner with team',
        );
        await source.dailyBudgetRepo.upsertDayBudget(
          isoDate: '2026-12-29',
          currencyCode: 'PHP',
          budgetMinor: 0,
          userLimitMinor: 0,
          source: DailyBudgetSource.keptUserLimit,
        );

        // Also store local-only projection snapshots: these must NEVER appear
        // in exported LAN Sync rows.
        await source.dailyBudgetRepo.upsertProjectionSnapshots(
          const [
            DailyBudgetProjectionSnapshot(
              date: '2026-12-28',
              currencyCode: 'PHP',
              projectedSpendMinor: 48000,
              projectedEndingCashMinor: 1250000,
            ),
            DailyBudgetProjectionSnapshot(
              date: '2026-12-30',
              currencyCode: 'PHP',
              projectedSpendMinor: 50000,
              projectedEndingCashMinor: 1200000,
            ),
          ],
          activeTodayIso: '2026-12-28',
        );

        final exported = WebRowCodec.exportAllLiveRows(source);
        final exportedBudgetRows = exported.values
            .where((r) => r.table == 'daily_budget_days')
            .toList();
        expect(exportedBudgetRows, hasLength(2));
        expect(
          exported.values.any((r) => r.table == 'daily_projection_snapshots'),
          isFalse,
        );
        expect(kSyncedTablesInInsertOrder, contains('daily_budget_days'));
        expect(
          kSyncedTablesInInsertOrder,
          isNot(contains('daily_projection_snapshots')),
        );

        // Apply exported rows into a clean destination backend.
        final dest = MockButterflyBackend(seedDemoData: false);
        WebRowCodec.applyRows(dest, exported.values.toList());

        final dec28 = await dest.dailyBudgetRepo.getDay(
          '2026-12-28',
          currencyCode: 'PHP',
        );
        expect(dec28, isNotNull);
        expect(dec28!.uuid, '2026-12-28_PHP');
        expect(dec28.date, '2026-12-28');
        expect(dec28.currencyCode, 'PHP');
        expect(dec28.budgetMinor, 42000);
        expect(dec28.userLimitMinor, 50000);
        expect(dec28.budgetSource, DailyBudgetSource.manualOverride);
        expect(dec28.notes, 'Dinner with team');
        expect(dec28.projectedSpendMinor, isNull);

        final dec29 = await dest.dailyBudgetRepo.getDay(
          '2026-12-29',
          currencyCode: 'PHP',
        );
        expect(dec29, isNotNull);
        expect(dec29!.budgetMinor, 0);
        expect(dec29.budgetSource, DailyBudgetSource.keptUserLimit);

        // Soft-delete tombstone removes row cleanly on destination.
        WebRowCodec.applyRows(dest, [
          LanSyncRow(
            table: 'daily_budget_days',
            uuid: '2026-12-28_PHP',
            updatedAt: DateTime.now().millisecondsSinceEpoch + 1000,
            deletedAt: DateTime.now().millisecondsSinceEpoch + 1000,
            syncSeq: 2,
            data: const {
              'uuid': '2026-12-28_PHP',
              'date': '2026-12-28',
              'currency_code': 'PHP',
              'budget_minor': 42000,
              'user_limit_minor': 50000,
              'budget_source': 'manual_override',
            },
          ),
        ]);
        expect(
          await dest.dailyBudgetRepo.getDay('2026-12-28', currencyCode: 'PHP'),
          isNull,
        );
      },
    );
  });
}
