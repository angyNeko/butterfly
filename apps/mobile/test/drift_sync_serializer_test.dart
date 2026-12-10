// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:butterfly_mobile/sync/drift_sync_serializer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DriftSyncSerializer 2-way SQLite sync', () {
    late AppDatabase dbA;
    late AppDatabase dbB;

    setUp(() {
      dbA = AppDatabase.inMemory();
      dbB = AppDatabase.inMemory();
    });

    tearDown(() async {
      await dbA.close();
      await dbB.close();
    });

    test('Exports postings with tags and merges 2-way updates cleanly',
        () async {
      final serializerA = DriftSyncSerializer(dbA);
      final serializerB = DriftSyncSerializer(dbB);

      final accountRepoA = DriftAccountRepository(dbA);
      final tagRepoA = DriftLedgerTagRepository(dbA);
      final ledgerRepoA = DriftLedgerRepository(dbA);
      final accountsA = await accountRepoA.watchAll().first;
      final cashA = accountsA.firstWhere(
        (a) => a.nature == AccountNature.asset && !a.isSystem,
      );
      final expenseA = accountsA.firstWhere(
        (a) => a.nature == AccountNature.expense && !a.isSystem,
      );

      final tag = LedgerTag(uuid: newUuidV7(), name: 'SyncTag');
      await tagRepoA.upsert(tag);

      final entryUuid = await ledgerRepoA.postEntry(
        EntryDraft(
          date: '2026-12-08',
          kind: EntryKind.expense,
          memo: 'Coffee over LAN',
          postings: [
            PostingDraft.debit(
              accountUuid: expenseA.uuid,
              amountMinor: 18500,
              currencyCode: 'PHP',
              tagUuids: [tag.uuid],
            ),
            PostingDraft.credit(
              accountUuid: cashA.uuid,
              amountMinor: 18500,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );

      // Export all rows from A and apply into B.
      final rowsA = await serializerA.collectDirtyRows(sinceUpdatedAtMs: 0);
      expect(rowsA.any((r) => r.table == 'entries' && r.uuid == entryUuid), isTrue);

      final debitPostingRow = rowsA.firstWhere(
        (r) =>
            r.table == 'postings' &&
            r.data['entry_uuid'] == entryUuid &&
            (r.data['debit_minor'] as num) > 0,
      );
      expect(
        debitPostingRow.data[kSyncPostingTagUuidsKey],
        equals([tag.uuid]),
      );

      final appliedOnB = await serializerB.applyRemoteDelta(
        remoteRows: rowsA,
        pushedRows: const [],
        serverSeq: 10,
      );
      expect(appliedOnB, greaterThan(0));

      final ledgerRepoB = DriftLedgerRepository(dbB);
      final detailB = await ledgerRepoB.watchEntryDetails(entryUuid).first;
      expect(detailB, isNotNull);
      expect(detailB!.entry.memo, 'Coffee over LAN');
      final taggedPostingB = detailB.postings.firstWhere((p) => p.debitMinor > 0);
      expect(taggedPostingB.tagUuids, equals([tag.uuid]));

      // Now edit entry memo on B (simulating Web edit) and sync back to A.
      final newerTs = DateTime.now().millisecondsSinceEpoch + 5000;
      final editedEntryRow = LanSyncRow(
        table: 'entries',
        uuid: entryUuid,
        updatedAt: newerTs,
        syncSeq: 11,
        data: {
          'uuid': entryUuid,
          'owner_id': 'local',
          'sync_seq': 11,
          'updated_at': newerTs,
          'deleted_at': null,
          'sync_scope': 'cloud_private',
          'date': '2026-12-08',
          'kind': 'expense',
          'status': 'posted',
          'merchant_uuid': null,
          'memo': 'Edited from Web!',
          'external_ref': null,
          'reversed_entry_uuid': null,
        },
      );

      final appliedOnA = await serializerA.applyRemoteDelta(
        remoteRows: [editedEntryRow],
        pushedRows: rowsA,
        serverSeq: 11,
      );
      expect(appliedOnA, 1);

      final detailA = await ledgerRepoA.watchEntryDetails(entryUuid).first;
      expect(detailA!.entry.memo, 'Edited from Web!');
    });

    test(
      'Foreign-UUID tombstones and orphaned rows never wipe live currencies or provider_packages on UNIQUE conflict',
      () async {
        final serializerB = DriftSyncSerializer(dbB);
        final providerRepoB = DriftProviderRepository(dbB);
        final currencyRepoB = DriftCurrencyRepository(dbB);

        // Verify dbB starts with live Google Wallet package and live PHP currency.
        final beforeWallet = await providerRepoB.resolveByAndroidPackage(
          'com.google.android.apps.walletnfcrel',
        );
        final beforePhp = await currencyRepoB.getByCode('PHP');
        expect(beforeWallet, isNotNull);
        expect(beforePhp, isNotNull);

        final futureTs = DateTime.now().millisecondsSinceEpoch + 60000;

        // Simulate another device/web pushing soft-deleted tombstones for the
        // same natural UNIQUE keys under different UUIDs, plus an orphaned
        // live provider_package whose provider_uuid does not exist.
        final foreignWalletTombstone = LanSyncRow(
          table: 'provider_packages',
          uuid: newUuidV7(),
          updatedAt: futureTs,
          deletedAt: futureTs,
          syncSeq: 20,
          data: {
            'uuid': newUuidV7(),
            'owner_id': 'remote',
            'sync_seq': 20,
            'updated_at': futureTs,
            'deleted_at': futureTs,
            'sync_scope': 'cloud_private',
            'provider_uuid': newUuidV7(),
            'android_package': 'com.google.android.apps.walletnfcrel',
            'priority': 10,
            'active': 0,
          },
        );
        final foreignPhpTombstone = LanSyncRow(
          table: 'currencies',
          uuid: newUuidV7(),
          updatedAt: futureTs,
          deletedAt: futureTs,
          syncSeq: 21,
          data: {
            'uuid': newUuidV7(),
            'owner_id': 'remote',
            'sync_seq': 21,
            'updated_at': futureTs,
            'deleted_at': futureTs,
            'sync_scope': 'cloud_private',
            'code': 'PHP',
            'symbol': '₱',
            'minor_unit_factor': 100,
            'is_default': 0,
            'active': 0,
          },
        );
        final orphanedMayaLive = LanSyncRow(
          table: 'provider_packages',
          uuid: newUuidV7(),
          updatedAt: futureTs,
          syncSeq: 22,
          data: {
            'uuid': newUuidV7(),
            'owner_id': 'remote',
            'sync_seq': 22,
            'updated_at': futureTs,
            'deleted_at': null,
            'sync_scope': 'cloud_private',
            'provider_uuid': newUuidV7(), // non-existent provider!
            'android_package': 'com.paymaya',
            'priority': 100,
            'active': 1,
          },
        );

        final applied = await serializerB.applyRemoteDelta(
          remoteRows: [
            foreignWalletTombstone,
            foreignPhpTombstone,
            orphanedMayaLive,
          ],
          pushedRows: const [],
          serverSeq: 22,
        );
        expect(applied, 0);

        // All live local rows must survive intact.
        final afterWallet = await providerRepoB.resolveByAndroidPackage(
          'com.google.android.apps.walletnfcrel',
        );
        final afterMaya = await providerRepoB.resolveByAndroidPackage(
          'com.paymaya',
        );
        final afterPhp = await currencyRepoB.getByCode('PHP');
        expect(afterWallet?.uuid, beforeWallet!.uuid);
        expect(afterMaya, isNotNull);
        expect(afterPhp?.uuid, beforePhp!.uuid);
      },
    );
  });
}
