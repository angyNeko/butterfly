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
  });
}
