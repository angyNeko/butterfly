// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';
import '../db/syncable.dart';
import 'ledger_queries.dart';

/// Single atomic double-entry gatekeeper for all accounting mutations and
/// derived ledger streams in `apps/mobile`.
class DriftLedgerRepository implements LedgerRepository {
  final AppDatabase db;
  final DriftLedgerQueries _queries;

  DriftLedgerRepository(
    this.db, {
    int Function()? readBudgetResetHour,
    DailySpendScope Function()? readDailySpendScope,
  }) : _queries = DriftLedgerQueries(
          db,
          readBudgetResetHour: readBudgetResetHour,
          readDailySpendScope: readDailySpendScope,
        );

  // -------------------------------------------------------------------------
  // Core Double-Entry Gatekeeper Operations
  // -------------------------------------------------------------------------

  @override
  Future<String> postEntry(EntryDraft draft) {
    return db.transaction(() => _postEntryInTx(draft));
  }

  @override
  Future<String> saveDraft(EntryDraft draft) {
    return db.transaction(() => _saveDraftInTx(draft));
  }

  @override
  Future<void> deleteDraft(String entryUuid) {
    return db.transaction(() async {
      final existing = await (db.select(db.entries)
            ..where((t) => t.uuid.equals(entryUuid) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (existing == null) return;
      if (existing.status != EntryStatus.draft.dbValue) {
        throw ImmutablePostedEntryException(entryUuid);
      }
      final hasSyncedPostings = await (db.select(db.postings)
            ..where(
              (t) =>
                  t.entryUuid.equals(entryUuid) &
                  t.syncSeq.isBiggerThanValue(0),
            ))
          .get();
      final hasSyncedItems = await (db.select(db.receiptItems)
            ..where(
              (t) =>
                  t.entryUuid.equals(entryUuid) &
                  t.syncSeq.isBiggerThanValue(0),
            ))
          .get();
      if (existing.syncSeq > 0 ||
          hasSyncedPostings.isNotEmpty ||
          hasSyncedItems.isNotEmpty) {
        // Emit soft-delete tombstones so LAN sync removes the draft on paired devices.
        final now = nowEpochMs();
        await (db.update(db.postings)
              ..where((t) => t.entryUuid.equals(entryUuid) & t.deletedAt.isNull()))
            .write(
          PostingsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        await (db.update(db.receiptItems)
              ..where((t) => t.entryUuid.equals(entryUuid) & t.deletedAt.isNull()))
            .write(
          ReceiptItemsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        await (db.update(db.entries)..where((t) => t.uuid.equals(entryUuid)))
            .write(
          EntriesCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      } else {
        await (db.delete(db.entries)..where((t) => t.uuid.equals(entryUuid)))
            .go();
      }
    });
  }

  @override
  Future<String> voidAndRepost(
    String originalEntryUuid, {
    EntryDraft? replacement,
  }) {
    return db.transaction(() async {
      final now = nowEpochMs();
      final original = await (db.select(db.entries)
            ..where(
              (t) => t.uuid.equals(originalEntryUuid) & t.deletedAt.isNull(),
            ))
          .getSingleOrNull();

      if (original == null) {
        throw InvalidPostingException(
          'Entry $originalEntryUuid does not exist.',
        );
      }
      if (original.status != EntryStatus.posted.dbValue) {
        throw ImmutablePostedEntryException(originalEntryUuid);
      }

      final originalPostings = await (db.select(db.postings)
            ..where(
              (t) =>
                  t.entryUuid.equals(originalEntryUuid) & t.deletedAt.isNull(),
            ))
          .get();

      final originalPostingIds =
          originalPostings.map((p) => p.uuid).toList(growable: false);

      // Soft-delete any reconciliation links attached to the voided entry's
      // postings so paired open AR/AP items revert cleanly.
      if (originalPostingIds.isNotEmpty) {
        await (db.update(db.reconciliations)
              ..where(
                (t) =>
                    t.deletedAt.isNull() &
                    (t.debitPostingUuid.isIn(originalPostingIds) |
                        t.creditPostingUuid.isIn(originalPostingIds)),
              ))
            .write(
          ReconciliationsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }

      // 1. Mark original entry as `void` (never hard-delete).
      await (db.update(db.entries)
            ..where((t) => t.uuid.equals(originalEntryUuid)))
          .write(
        EntriesCompanion(
          status: Value(EntryStatus.voided.dbValue),
          updatedAt: Value(now),
        ),
      );

      // 2. Post exact counter-entry linked via `reversed_entry_uuid`.
      final reversalUuid = newUuidV7();
      await db.into(db.entries).insert(
            EntriesCompanion.insert(
              uuid: reversalUuid,
              date: original.date,
              kind: original.kind,
              status: Value(EntryStatus.posted.dbValue),
              merchantUuid: Value(original.merchantUuid),
              memo: Value(
                original.memo == null
                    ? 'Reversal'
                    : 'Reversal: ${original.memo}',
              ),
              externalRef: Value(original.externalRef),
              reversedEntryUuid: Value(originalEntryUuid),
              updatedAt: now,
            ),
          );

      final tagsByPosting = <String, List<String>>{};
      if (originalPostingIds.isNotEmpty) {
        final ptRows = await (db.select(db.postingTags)
              ..where((t) => t.postingUuid.isIn(originalPostingIds)))
            .get();
        for (final pt in ptRows) {
          tagsByPosting.putIfAbsent(pt.postingUuid, () => []).add(pt.tagUuid);
        }
      }

      for (final p in originalPostings) {
        final revPostingUuid = newUuidV7();
        await db.into(db.postings).insert(
              PostingsCompanion.insert(
                uuid: revPostingUuid,
                entryUuid: reversalUuid,
                accountUuid: p.accountUuid,
                personUuid: Value(p.personUuid),
                debitMinor: Value(p.creditMinor),
                creditMinor: Value(p.debitMinor),
                currencyCode: p.currencyCode,
                dueDate: Value(p.dueDate),
                updatedAt: now,
              ),
            );
        final tags = tagsByPosting[p.uuid];
        if (tags != null && tags.isNotEmpty) {
          for (final tagUuid in tags) {
            await db.into(db.postingTags).insert(
                  PostingTagsCompanion.insert(
                    postingUuid: revPostingUuid,
                    tagUuid: tagUuid,
                  ),
                );
          }
        }
      }

      // 3. Optionally post replacement entry inside the same transaction and
      // re-point any linked staged notification events to the replacement.
      if (replacement != null) {
        final newUuid = await _postEntryInTx(replacement);
        await (db.update(db.stagedEvents)
              ..where((t) => t.linkedEntryUuid.equals(originalEntryUuid)))
            .write(StagedEventsCompanion(linkedEntryUuid: Value(newUuid)));
        await _reconcileScheduleOccurrencesOnVoidInTx(
          original: original,
          originalPostings: originalPostings,
          replacement: replacement,
          replacementEntryUuid: newUuid,
          now: now,
        );
        await _queries.refreshDailyRollupDateInTx(original.date);
        return newUuid;
      }
      await _reconcileScheduleOccurrencesOnVoidInTx(
        original: original,
        originalPostings: originalPostings,
        now: now,
      );
      await _queries.refreshDailyRollupDateInTx(original.date);
      return reversalUuid;
    });
  }

  Future<void> _reconcileScheduleOccurrencesOnVoidInTx({
    required EntryRow original,
    required List<PostingRow> originalPostings,
    EntryDraft? replacement,
    String? replacementEntryUuid,
    required int now,
  }) async {
    final allocRows = await (db.select(db.occurrenceAllocations)
          ..where(
            (t) => t.entryUuid.equals(original.uuid) & t.deletedAt.isNull(),
          ))
        .get();
    final linkedRows = await (db.select(db.scheduleOccurrences)
          ..where(
            (t) =>
                t.linkedEntryUuid.equals(original.uuid) & t.deletedAt.isNull(),
          ))
        .get();
    if (allocRows.isEmpty && linkedRows.isEmpty) return;

    // Allocation-first path: drive relink/soft-delete directly from active
    // `occurrence_allocations` rows (even when another payment overwrote
    // `schedule_occurrences.linked_entry_uuid`).
    if (allocRows.isNotEmpty) {
      final accountRows =
          await (db.select(db.accounts)..where((t) => t.deletedAt.isNull()))
              .get();
      final liabUuids = {
        for (final a in accountRows)
          if (a.nature == 'liability') a.uuid,
      };
      final origLiabNet = <String, int>{};
      for (final p in originalPostings) {
        if (liabUuids.contains(p.accountUuid)) {
          origLiabNet[p.accountUuid] =
              (origLiabNet[p.accountUuid] ?? 0) + (p.debitMinor - p.creditMinor);
        }
      }
      final replLiabNet = <String, int>{};
      if (replacement != null) {
        for (final p in replacement.postings) {
          if (liabUuids.contains(p.accountUuid)) {
            replLiabNet[p.accountUuid] = (replLiabNet[p.accountUuid] ?? 0) +
                (p.debitMinor - p.creditMinor);
          }
        }
      }
      final sameLiabilityAndAmount = replacement != null &&
          replacementEntryUuid != null &&
          origLiabNet.isNotEmpty &&
          origLiabNet.length == replLiabNet.length &&
          origLiabNet.entries.every((e) => replLiabNet[e.key] == e.value);

      if (sameLiabilityAndAmount) {
        await (db.update(db.occurrenceAllocations)
              ..where(
                (t) =>
                    t.entryUuid.equals(original.uuid) & t.deletedAt.isNull(),
              ))
            .write(
          OccurrenceAllocationsCompanion(
            entryUuid: Value(replacementEntryUuid),
            updatedAt: Value(now),
          ),
        );
        if (linkedRows.isNotEmpty) {
          await (db.update(db.scheduleOccurrences)
                ..where(
                  (t) =>
                      t.linkedEntryUuid.equals(original.uuid) &
                      t.deletedAt.isNull(),
                ))
              .write(
            ScheduleOccurrencesCompanion(
              linkedEntryUuid: Value(replacementEntryUuid),
              updatedAt: Value(now),
            ),
          );
        }
      } else {
        // Pure void OR changed-amount/liability edit: soft-delete allocations
        // (LWW tombstone) and recompute affected occurrence status + parent
        // schedule active flag from remaining active allocations.
        await (db.update(db.occurrenceAllocations)
              ..where(
                (t) =>
                    t.entryUuid.equals(original.uuid) & t.deletedAt.isNull(),
              ))
            .write(
          OccurrenceAllocationsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        final affectedOccUuids = <String>{
          for (final a in allocRows) a.occurrenceUuid,
          for (final r in linkedRows) r.uuid,
        };
        final affectedOccRows = await (db.select(db.scheduleOccurrences)
              ..where(
                (t) => t.uuid.isIn(affectedOccUuids) & t.deletedAt.isNull(),
              ))
            .get();
        final remainingAllocs = await (db.select(db.occurrenceAllocations)
              ..where(
                (t) =>
                    t.occurrenceUuid.isIn(affectedOccUuids) &
                    t.deletedAt.isNull(),
              ))
            .get();
        final allocatedByOcc = <String, int>{};
        final latestEntryByOcc = <String, String?>{};
        for (final a in remainingAllocs) {
          allocatedByOcc[a.occurrenceUuid] =
              (allocatedByOcc[a.occurrenceUuid] ?? 0) +
                  a.principalMinor +
                  a.interestMinor +
                  a.feeMinor;
          if (a.entryUuid != null) {
            latestEntryByOcc[a.occurrenceUuid] = a.entryUuid;
          }
        }
        final schedulesToReactivate = <String>{};
        for (final occ in affectedOccRows) {
          final allocSum = allocatedByOcc[occ.uuid] ?? 0;
          final isNowPaid = allocSum >= occ.amountMinor;
          if (!isNowPaid) {
            await (db.update(db.scheduleOccurrences)
                  ..where((t) => t.uuid.equals(occ.uuid)))
                .write(
              ScheduleOccurrencesCompanion(
                status: const Value('unpaid'),
                paidDate: const Value(null),
                linkedEntryUuid: const Value(null),
                updatedAt: Value(now),
              ),
            );
            schedulesToReactivate.add(occ.scheduleUuid);
          } else if (occ.linkedEntryUuid == original.uuid) {
            await (db.update(db.scheduleOccurrences)
                  ..where((t) => t.uuid.equals(occ.uuid)))
                .write(
              ScheduleOccurrencesCompanion(
                linkedEntryUuid: Value(latestEntryByOcc[occ.uuid]),
                updatedAt: Value(now),
              ),
            );
          }
        }
        if (schedulesToReactivate.isNotEmpty) {
          await (db.update(db.schedules)
                ..where(
                  (t) =>
                      t.uuid.isIn(schedulesToReactivate) &
                      t.deletedAt.isNull(),
                ))
              .write(
            SchedulesCompanion(
              active: const Value(true),
              updatedAt: Value(now),
            ),
          );
        }
      }
      return;
    }

    // Legacy fallback for rows without `occurrence_allocations`.
    final scheduleUuids = linkedRows.map((r) => r.scheduleUuid).toSet();
    final schedRows = await (db.select(db.schedules)
          ..where(
            (t) => t.uuid.isIn(scheduleUuids) & t.deletedAt.isNull(),
          ))
        .get();
    final occRows = await (db.select(db.scheduleOccurrences)
          ..where(
            (t) => t.scheduleUuid.isIn(scheduleUuids) & t.deletedAt.isNull(),
          ))
        .get();
    final accountRows = replacement != null
        ? await (db.select(db.accounts)..where((t) => t.deletedAt.isNull()))
            .get()
        : const <AccountRow>[];

    final plan = ScheduleOccurrenceVoidReconciler.plan(
      originalEntryUuid: original.uuid,
      originalEntryDate: original.date,
      originalPostings: [
        for (final p in originalPostings)
          LedgerPosting(
            uuid: p.uuid,
            entryUuid: p.entryUuid,
            accountUuid: p.accountUuid,
            personUuid: p.personUuid,
            debitMinor: p.debitMinor,
            creditMinor: p.creditMinor,
            currencyCode: p.currencyCode,
            dueDate: p.dueDate,
            sync: syncMetaFromColumns(
              ownerId: p.ownerId,
              syncSeq: p.syncSeq,
              updatedAt: p.updatedAt,
              deletedAt: p.deletedAt,
              syncScope: p.syncScope,
            ),
          ),
      ],
      replacement: replacement,
      replacementEntryUuid: replacementEntryUuid,
      schedules: [
        for (final s in schedRows)
          LedgerSchedule(
            uuid: s.uuid,
            name: s.name,
            kind: ScheduleKind.fromDbValue(s.kind),
            timingMode: ScheduleTimingMode.fromDbValue(s.timingMode),
            cadenceUuid: s.cadenceUuid,
            providerUuid: s.providerUuid,
            merchantUuid: s.merchantUuid,
            accountUuid: s.accountUuid,
            nextRunDate: s.nextRunDate,
            remainingCycles: s.remainingCycles,
            templateJson: s.templateJson,
            active: s.active,
            sync: syncMetaFromColumns(
              ownerId: s.ownerId,
              syncSeq: s.syncSeq,
              updatedAt: s.updatedAt,
              deletedAt: s.deletedAt,
              syncScope: s.syncScope,
            ),
          ),
      ],
      liveOccurrences: [
        for (final o in occRows)
          ScheduleOccurrence(
            uuid: o.uuid,
            scheduleUuid: o.scheduleUuid,
            sequence: o.sequence,
            dueDate: o.dueDate,
            amountMinor: o.amountMinor,
            principalMinor: o.principalMinor,
            interestMinor: o.interestMinor,
            feeMinor: o.feeMinor,
            currencyCode: o.currencyCode,
            status: ScheduleOccurrenceStatus.fromDbValue(o.status),
            paidDate: o.paidDate,
            linkedEntryUuid: o.linkedEntryUuid,
            memo: o.memo,
            sync: syncMetaFromColumns(
              ownerId: o.ownerId,
              syncSeq: o.syncSeq,
              updatedAt: o.updatedAt,
              deletedAt: o.deletedAt,
              syncScope: o.syncScope,
            ),
          ),
      ],
      accounts: [
        for (final a in accountRows)
          LedgerAccount(
            uuid: a.uuid,
            accountGroupUuid: a.accountGroupUuid,
            currencyCode: a.currencyCode,
            name: a.name,
            nature: AccountNature.fromDbValue(a.nature),
            providerUuid: a.providerUuid,
            isSystem: a.isSystem,
            archived: a.archived,
            sync: syncMetaFromColumns(
              ownerId: a.ownerId,
              syncSeq: a.syncSeq,
              updatedAt: a.updatedAt,
              deletedAt: a.deletedAt,
              syncScope: a.syncScope,
            ),
          ),
      ],
      nowEpochMs: now,
    );

    // Soft-delete voided partial slices (never hard-delete) for LAN sync LWW safety.
    for (final delOcc in plan.softDeletedOccurrences) {
      await (db.update(db.scheduleOccurrences)
            ..where((t) => t.uuid.equals(delOcc.uuid)))
          .write(
        ScheduleOccurrencesCompanion(
          linkedEntryUuid: const Value(null),
          deletedAt: Value(delOcc.sync.deletedAt),
          updatedAt: Value(delOcc.sync.updatedAt),
        ),
      );
    }

    for (final updOcc in plan.updatedOccurrences) {
      await (db.update(db.scheduleOccurrences)
            ..where((t) => t.uuid.equals(updOcc.uuid)))
          .write(
        ScheduleOccurrencesCompanion(
          dueDate: Value(updOcc.dueDate),
          amountMinor: Value(updOcc.amountMinor),
          principalMinor: Value(updOcc.principalMinor),
          interestMinor: Value(updOcc.interestMinor),
          feeMinor: Value(updOcc.feeMinor),
          status: Value(updOcc.status.dbValue),
          paidDate: Value(updOcc.paidDate),
          linkedEntryUuid: Value(updOcc.linkedEntryUuid),
          memo: Value(updOcc.memo),
          updatedAt: Value(updOcc.sync.updatedAt),
        ),
      );
    }

    for (final updSched in plan.updatedSchedules) {
      await (db.update(db.schedules)
            ..where((t) => t.uuid.equals(updSched.uuid)))
          .write(
        SchedulesCompanion(
          nextRunDate: Value(updSched.nextRunDate),
          remainingCycles: Value(updSched.remainingCycles),
          active: Value(updSched.active),
          updatedAt: Value(updSched.sync.updatedAt),
        ),
      );
    }
  }

  @override
  Future<String> reconcile(ReconciliationRequest request) {
    return db.transaction(() => _reconcileInTx(request));
  }

  // -------------------------------------------------------------------------
  // High-Level Accounting Template Helpers (Section 5.2)
  // -------------------------------------------------------------------------

  @override
  Future<String> postOpeningBalance({
    required String accountUuid,
    required int amountMinor,
    required String currencyCode,
    required String date,
    String? memo,
  }) {
    return db.transaction(() async {
      if (amountMinor == 0) {
        throw const InvalidPostingException(
          'Opening balance amount must be non-zero.',
        );
      }

      final account = await _requireAccountByUuid(accountUuid);
      final equity = await _requireSystemAccount(
        SystemAccountCodes.openingBalanceEquity,
      );
      final nature = AccountNature.fromDbValue(account.nature);
      final absAmount = amountMinor.abs();
      final currency = currencyCode.toUpperCase();

      // Debit-normal positive -> DR account / CR equity.
      // Credit-normal positive (e.g., CC balance owed) -> DR equity / CR account.
      final debitTargetAccount =
          (nature.isDebitNormal && amountMinor > 0) ||
              (!nature.isDebitNormal && amountMinor < 0);

      final postings = debitTargetAccount
          ? [
              PostingDraft.debit(
                accountUuid: accountUuid,
                amountMinor: absAmount,
                currencyCode: currency,
              ),
              PostingDraft.credit(
                accountUuid: equity.uuid,
                amountMinor: absAmount,
                currencyCode: currency,
              ),
            ]
          : [
              PostingDraft.debit(
                accountUuid: equity.uuid,
                amountMinor: absAmount,
                currencyCode: currency,
              ),
              PostingDraft.credit(
                accountUuid: accountUuid,
                amountMinor: absAmount,
                currencyCode: currency,
              ),
            ];

      return _postEntryInTx(
        EntryDraft(
          date: date,
          kind: EntryKind.opening,
          memo: memo ?? 'Opening Balance (${account.name})',
          postings: postings,
        ),
      );
    });
  }

  @override
  Future<String> reconcileAccountBalance({
    required String accountUuid,
    required int targetBalanceMinor,
    required String currencyCode,
    required String date,
    BalanceReconciliationReason reason =
        BalanceReconciliationReason.unloggedItems,
    String? counterAccountUuid,
    List<ReconciliationTransferLeg> transferLegs = const [],
    String? memo,
  }) {
    return db.transaction(() async {
      final account = await _requireAccountByUuid(accountUuid);
      if (account.isSystem) {
        throw const InvalidPostingException(
          'System accounts cannot be reconciled directly.',
        );
      }
      final nature = AccountNature.fromDbValue(account.nature);
      if (nature != AccountNature.asset && nature != AccountNature.liability) {
        throw const InvalidPostingException(
          'Only asset and liability accounts can be reconciled.',
        );
      }

      final currency = currencyCode.toUpperCase();
      final balanceRow = await db.customSelect(
        '''
        SELECT COALESCE(SUM(
                 CASE
                   WHEN a.nature IN ('asset', 'expense')
                     THEN p.debit_minor - p.credit_minor
                   ELSE p.credit_minor - p.debit_minor
                 END
               ), 0) AS balance_minor
        FROM postings p
        INNER JOIN entries e
          ON e.uuid = p.entry_uuid
         AND e.status IN ('posted', 'void')
         AND e.deleted_at IS NULL
        INNER JOIN accounts a
          ON a.uuid = p.account_uuid
        WHERE p.deleted_at IS NULL
          AND p.account_uuid = ?
          AND UPPER(p.currency_code) = ?
        ''',
        variables: [
          Variable.withString(accountUuid),
          Variable.withString(currency),
        ],
      ).getSingle();

      final currentBalanceMinor = balanceRow.read<int>('balance_minor');
      final deltaMinor = targetBalanceMinor - currentBalanceMinor;
      if (deltaMinor == 0) {
        throw const InvalidPostingException(
          'Account balance already matches the target balance.',
        );
      }

      final absDelta = deltaMinor.abs();
      final debitTargetAccount =
          (nature.isDebitNormal && deltaMinor > 0) ||
              (!nature.isDebitNormal && deltaMinor < 0);

      if (reason == BalanceReconciliationReason.transfer) {
        if (transferLegs.isEmpty) {
          throw const InvalidPostingException(
            'Select at least one wallet or bank for transfer reconciliation.',
          );
        }
        var totalLegMinor = 0;
        for (final leg in transferLegs) {
          if (leg.amountMinor <= 0) {
            throw const InvalidPostingException(
              'Each transfer leg amount must be positive.',
            );
          }
          if (leg.accountUuid == accountUuid) {
            throw const InvalidPostingException(
              'Transfer account must differ from the account being reconciled.',
            );
          }
          totalLegMinor += leg.amountMinor;
        }
        if (totalLegMinor != absDelta) {
          throw InvalidPostingException(
            'Transfer leg amounts ($totalLegMinor) must equal the variance ($absDelta).',
          );
        }

        final trimmedMemo = memo?.trim();
        late String lastUuid;
        for (final leg in transferLegs) {
          final otherAcc = await _requireAccountByUuid(leg.accountUuid);
          final defaultLegMemo = debitTargetAccount
              ? (nature == AccountNature.liability
                  ? 'Payment to ${account.name} from ${otherAcc.name}'
                  : 'Transfer from ${otherAcc.name} to ${account.name}')
              : 'Transfer from ${account.name} to ${otherAcc.name}';
          lastUuid = await _postEntryInTx(
            EntryDraft(
              date: date,
              kind: EntryKind.transfer,
              memo: (trimmedMemo != null && trimmedMemo.isNotEmpty)
                  ? trimmedMemo
                  : defaultLegMemo,
              postings: debitTargetAccount
                  ? [
                      PostingDraft.debit(
                        accountUuid: accountUuid,
                        amountMinor: leg.amountMinor,
                        currencyCode: currency,
                      ),
                      PostingDraft.credit(
                        accountUuid: leg.accountUuid,
                        amountMinor: leg.amountMinor,
                        currencyCode: currency,
                      ),
                    ]
                  : [
                      PostingDraft.debit(
                        accountUuid: leg.accountUuid,
                        amountMinor: leg.amountMinor,
                        currencyCode: currency,
                      ),
                      PostingDraft.credit(
                        accountUuid: accountUuid,
                        amountMinor: leg.amountMinor,
                        currencyCode: currency,
                      ),
                    ],
            ),
          );
        }
        return lastUuid;
      }

      final String resolvedCounterUuid;
      final EntryKind kind;
      final String defaultMemo;

      switch (reason) {
        case BalanceReconciliationReason.transfer:
          throw StateError('Handled above');
        case BalanceReconciliationReason.startingBalance:
          final equity = await _requireSystemAccount(
            SystemAccountCodes.openingBalanceEquity,
          );
          resolvedCounterUuid = equity.uuid;
          kind = EntryKind.opening;
          defaultMemo =
              'Balance Reconciliation · Starting balance (${account.name})';
        case BalanceReconciliationReason.interest:
          final hasCustomCounter =
              counterAccountUuid != null && counterAccountUuid.isNotEmpty;
          if (hasCustomCounter) {
            if (counterAccountUuid == accountUuid) {
              throw const InvalidPostingException(
                'Counter account must differ from the account being reconciled.',
              );
            }
            await _requireAccountByUuid(counterAccountUuid);
            resolvedCounterUuid = counterAccountUuid;
          } else if (nature == AccountNature.liability) {
            throw const InvalidPostingException(
              'Select an expense or income category for liability interest/fee reconciliation (SYS_ROUNDING cannot be used for liabilities).',
            );
          } else {
            final variance = await _requireSystemAccount(
              SystemAccountCodes.roundingVariance,
            );
            resolvedCounterUuid = variance.uuid;
          }
          if (debitTargetAccount) {
            kind = hasCustomCounter
                ? (nature.isDebitNormal ? EntryKind.income : EntryKind.refund)
                : EntryKind.adjustment;
            defaultMemo = nature.isDebitNormal
                ? 'Balance Reconciliation · Bank / wallet interest (${account.name})'
                : 'Balance Reconciliation · Interest / fee reversal (${account.name})';
          } else {
            kind = hasCustomCounter ? EntryKind.expense : EntryKind.adjustment;
            defaultMemo =
                'Balance Reconciliation · Interest / finance charge (${account.name})';
          }
        case BalanceReconciliationReason.unloggedItems:
          final hasCustomCounter =
              counterAccountUuid != null && counterAccountUuid.isNotEmpty;
          if (hasCustomCounter) {
            if (counterAccountUuid == accountUuid) {
              throw const InvalidPostingException(
                'Counter account must differ from the account being reconciled.',
              );
            }
            await _requireAccountByUuid(counterAccountUuid);
            resolvedCounterUuid = counterAccountUuid;
            kind = debitTargetAccount
                ? (nature.isDebitNormal ? EntryKind.income : EntryKind.refund)
                : EntryKind.expense;
          } else if (nature == AccountNature.liability) {
            throw const InvalidPostingException(
              'Select an expense or income category for unlogged liability items, or choose Starting Balance (SYS_ROUNDING cannot be used for liabilities).',
            );
          } else {
            final variance = await _requireSystemAccount(
              SystemAccountCodes.roundingVariance,
            );
            resolvedCounterUuid = variance.uuid;
            kind = EntryKind.adjustment;
          }
          defaultMemo =
              'Balance Reconciliation · Unlogged items (${account.name})';
      }

      final postings = debitTargetAccount
          ? [
              PostingDraft.debit(
                accountUuid: accountUuid,
                amountMinor: absDelta,
                currencyCode: currency,
              ),
              PostingDraft.credit(
                accountUuid: resolvedCounterUuid,
                amountMinor: absDelta,
                currencyCode: currency,
              ),
            ]
          : [
              PostingDraft.debit(
                accountUuid: resolvedCounterUuid,
                amountMinor: absDelta,
                currencyCode: currency,
              ),
              PostingDraft.credit(
                accountUuid: accountUuid,
                amountMinor: absDelta,
                currencyCode: currency,
              ),
            ];

      return _postEntryInTx(
        EntryDraft(
          date: date,
          kind: kind,
          memo: (memo != null && memo.trim().isNotEmpty)
              ? memo.trim()
              : defaultMemo,
          postings: postings,
        ),
      );
    });
  }

  @override
  Future<String> postExpense({
    required String date,
    required String expenseAccountUuid,
    required String paymentAccountUuid,
    required int amountMinor,
    int feeMinor = 0,
    String? feeExpenseAccountUuid,
    required String currencyCode,
    String? merchantUuid,
    String? memo,
    String? externalRef,
    List<String> tagUuids = const [],
  }) {
    if (amountMinor <= 0) {
      return Future.error(
        const InvalidPostingException('Expense amount must be positive.'),
      );
    }
    if (feeMinor < 0) {
      return Future.error(
        const InvalidPostingException('Transaction fee must be non-negative.'),
      );
    }
    if (feeMinor > 0 &&
        (feeExpenseAccountUuid == null || feeExpenseAccountUuid.isEmpty)) {
      return Future.error(
        const InvalidPostingException(
          'Select an expense category for the transaction fee.',
        ),
      );
    }
    final currency = currencyCode.toUpperCase();
    return postEntry(
      EntryDraft(
        date: date,
        kind: EntryKind.expense,
        merchantUuid: merchantUuid,
        memo: memo,
        externalRef: externalRef,
        postings: [
          PostingDraft.debit(
            accountUuid: expenseAccountUuid,
            amountMinor: amountMinor,
            currencyCode: currency,
            tagUuids: tagUuids,
          ),
          if (feeMinor > 0)
            PostingDraft.debit(
              accountUuid: feeExpenseAccountUuid!,
              amountMinor: feeMinor,
              currencyCode: currency,
              tagUuids: tagUuids,
            ),
          PostingDraft.credit(
            accountUuid: paymentAccountUuid,
            amountMinor: amountMinor + feeMinor,
            currencyCode: currency,
          ),
        ],
      ),
    );
  }

  @override
  Future<String> postTransfer({
    required String date,
    required String fromAccountUuid,
    required String toAccountUuid,
    required int amountMinor,
    int feeMinor = 0,
    String? feeExpenseAccountUuid,
    required String currencyCode,
    String? memo,
    String? externalRef,
  }) {
    if (amountMinor <= 0) {
      return Future.error(
        const InvalidPostingException('Transfer amount must be positive.'),
      );
    }
    if (feeMinor < 0) {
      return Future.error(
        const InvalidPostingException('Transaction fee must be non-negative.'),
      );
    }
    if (feeMinor > 0 &&
        (feeExpenseAccountUuid == null || feeExpenseAccountUuid.isEmpty)) {
      return Future.error(
        const InvalidPostingException(
          'Select an expense category for the transaction fee.',
        ),
      );
    }
    if (fromAccountUuid == toAccountUuid) {
      return Future.error(
        const InvalidPostingException(
          'Transfer source and destination accounts must differ.',
        ),
      );
    }
    final currency = currencyCode.toUpperCase();
    return postEntry(
      EntryDraft(
        date: date,
        kind: EntryKind.transfer,
        memo: memo,
        externalRef: externalRef,
        postings: [
          PostingDraft.debit(
            accountUuid: toAccountUuid,
            amountMinor: amountMinor,
            currencyCode: currency,
          ),
          if (feeMinor > 0)
            PostingDraft.debit(
              accountUuid: feeExpenseAccountUuid!,
              amountMinor: feeMinor,
              currencyCode: currency,
            ),
          PostingDraft.credit(
            accountUuid: fromAccountUuid,
            amountMinor: amountMinor + feeMinor,
            currencyCode: currency,
          ),
        ],
      ),
    );
  }

  @override
  Future<String> postCardPayment({
    required String date,
    required String fromAccountUuid,
    required String cardAccountUuid,
    required int principalMinor,
    int interestFeeMinor = 0,
    String? interestExpenseAccountUuid,
    required String currencyCode,
    String? memo,
    String? externalRef,
  }) {
    if (principalMinor < 0 || interestFeeMinor < 0) {
      return Future.error(
        const InvalidPostingException(
          'Principal and interest/fee amounts must be non-negative.',
        ),
      );
    }
    final totalOutflowMinor = principalMinor + interestFeeMinor;
    if (totalOutflowMinor <= 0) {
      return Future.error(
        const InvalidPostingException('Card payment amount must be positive.'),
      );
    }
    if (fromAccountUuid == cardAccountUuid) {
      return Future.error(
        const InvalidPostingException(
          'Paying wallet and credit card accounts must differ.',
        ),
      );
    }
    if (interestFeeMinor > 0 &&
        (interestExpenseAccountUuid == null ||
            interestExpenseAccountUuid.isEmpty)) {
      return Future.error(
        const InvalidPostingException(
          'Select an expense category for the interest/fee portion.',
        ),
      );
    }
    final currency = currencyCode.toUpperCase();
    final postings = <PostingDraft>[
      if (principalMinor > 0)
        PostingDraft.debit(
          accountUuid: cardAccountUuid,
          amountMinor: principalMinor,
          currencyCode: currency,
        ),
      if (interestFeeMinor > 0)
        PostingDraft.debit(
          accountUuid: interestExpenseAccountUuid!,
          amountMinor: interestFeeMinor,
          currencyCode: currency,
        ),
      PostingDraft.credit(
        accountUuid: fromAccountUuid,
        amountMinor: totalOutflowMinor,
        currencyCode: currency,
      ),
    ];
    return postEntry(
      EntryDraft(
        date: date,
        kind: EntryKind.transfer,
        memo: memo,
        externalRef: externalRef,
        postings: postings,
      ),
    );
  }

  @override
  Future<String> postLoanOpeningBalance({
    required String date,
    required String loanLiabilityAccountUuid,
    required int unpaidPrincipalMinor,
    required String currencyCode,
    String? memo,
    String? externalRef,
  }) {
    return db.transaction(() async {
      if (unpaidPrincipalMinor <= 0) {
        throw const InvalidPostingException(
          'Unpaid loan principal must be positive.',
        );
      }
      final loanAcc = await _requireAccountByUuid(loanLiabilityAccountUuid);
      if (AccountNature.fromDbValue(loanAcc.nature) !=
          AccountNature.liability) {
        throw const InvalidPostingException(
          'Loan opening balance target must be a liability account.',
        );
      }
      final equity = await _requireSystemAccount(
        SystemAccountCodes.openingBalanceEquity,
      );
      final currency = currencyCode.toUpperCase();
      return postEntry(
        EntryDraft(
          date: date,
          kind: EntryKind.opening,
          memo: (memo != null && memo.trim().isNotEmpty)
              ? memo.trim()
              : 'Loan Opening Principal (${loanAcc.name})',
          externalRef: externalRef,
          postings: [
            PostingDraft.debit(
              accountUuid: equity.uuid,
              amountMinor: unpaidPrincipalMinor,
              currencyCode: currency,
            ),
            PostingDraft.credit(
              accountUuid: loanLiabilityAccountUuid,
              amountMinor: unpaidPrincipalMinor,
              currencyCode: currency,
            ),
          ],
        ),
      );
    });
  }

  @override
  Future<String> postLoanPurchase({
    required String date,
    required String loanLiabilityAccountUuid,
    required String counterAccountUuid,
    required int principalMinor,
    required String currencyCode,
    String? merchantUuid,
    String? memo,
    String? externalRef,
    List<String> tagUuids = const [],
  }) {
    return db.transaction(() async {
      if (principalMinor <= 0) {
        throw const InvalidPostingException(
          'Loan purchase principal must be positive.',
        );
      }
      if (loanLiabilityAccountUuid == counterAccountUuid) {
        throw const InvalidPostingException(
          'Loan liability and purchase counter-account must differ.',
        );
      }
      final loanAcc = await _requireAccountByUuid(loanLiabilityAccountUuid);
      if (AccountNature.fromDbValue(loanAcc.nature) !=
          AccountNature.liability) {
        throw const InvalidPostingException(
          'Loan purchase target must be a liability account.',
        );
      }
      final counterAcc = await _requireAccountByUuid(counterAccountUuid);
      final counterNature = AccountNature.fromDbValue(counterAcc.nature);
      if (counterNature != AccountNature.expense &&
          counterNature != AccountNature.asset) {
        throw const InvalidPostingException(
          'Loan purchase counter-account must be an expense or asset account.',
        );
      }
      final currency = currencyCode.toUpperCase();
      return postEntry(
        EntryDraft(
          date: date,
          kind: counterNature == AccountNature.expense
              ? EntryKind.expense
              : EntryKind.transfer,
          merchantUuid: merchantUuid,
          memo: memo,
          externalRef: externalRef,
          postings: [
            PostingDraft.debit(
              accountUuid: counterAccountUuid,
              amountMinor: principalMinor,
              currencyCode: currency,
              tagUuids: tagUuids,
            ),
            PostingDraft.credit(
              accountUuid: loanLiabilityAccountUuid,
              amountMinor: principalMinor,
              currencyCode: currency,
            ),
          ],
        ),
      );
    });
  }

  @override
  Future<String> postInstallmentSettlement({
    required String date,
    required String paymentAccountUuid,
    required int principalMinor,
    int interestMinor = 0,
    int feeMinor = 0,
    required String currencyCode,
    required bool isCreditCardInstallment,
    String? loanLiabilityAccountUuid,
    String? expenseAccountUuid,
    String? interestExpenseAccountUuid,
    String? merchantUuid,
    String? memo,
    String? externalRef,
    List<String> tagUuids = const [],
  }) {
    return db.transaction(() async {
      final totalMinor = principalMinor + interestMinor + feeMinor;
      validateOccurrenceSplit(
        amountMinor: totalMinor,
        principalMinor: principalMinor,
        interestMinor: interestMinor,
        feeMinor: feeMinor,
      );
      final financeChargeMinor = interestMinor + feeMinor;
      if (financeChargeMinor > 0 &&
          (interestExpenseAccountUuid == null ||
              interestExpenseAccountUuid.isEmpty)) {
        throw const InvalidPostingException(
          'Select an Interest / Finance Charges expense category for the interest/fee portion.',
        );
      }
      final currency = currencyCode.toUpperCase();
      // Both standalone Loan/BNPL installments AND converted revolving credit-
      // card installments settle against the linked liability account as an
      // `EntryKind.transfer` (`DR Liability principal + DR Interest/Fee /
      // CR Payment Account`), never posting a second `DR Expense`.
      if (principalMinor > 0 &&
          (loanLiabilityAccountUuid == null ||
              loanLiabilityAccountUuid.isEmpty)) {
        throw const InvalidPostingException(
          'Select a Credit Card, Loan, or BNPL liability account for installment settlement.',
        );
      }
      if (loanLiabilityAccountUuid != null &&
          loanLiabilityAccountUuid.isNotEmpty) {
        if (paymentAccountUuid == loanLiabilityAccountUuid) {
          throw const InvalidPostingException(
            'Paying wallet and liability account must differ.',
          );
        }
        final loanAcc = await _requireAccountByUuid(loanLiabilityAccountUuid);
        if (AccountNature.fromDbValue(loanAcc.nature) !=
            AccountNature.liability) {
          throw const InvalidPostingException(
            'Installment settlement target must be a liability account.',
          );
        }
      }
      final postings = <PostingDraft>[
        if (principalMinor > 0)
          PostingDraft.debit(
            accountUuid: loanLiabilityAccountUuid!,
            amountMinor: principalMinor,
            currencyCode: currency,
            tagUuids: tagUuids,
          ),
        if (financeChargeMinor > 0)
          PostingDraft.debit(
            accountUuid: interestExpenseAccountUuid!,
            amountMinor: financeChargeMinor,
            currencyCode: currency,
          ),
        PostingDraft.credit(
          accountUuid: paymentAccountUuid,
          amountMinor: totalMinor,
          currencyCode: currency,
        ),
      ];

      return postEntry(
        EntryDraft(
          date: date,
          kind: EntryKind.transfer,
          merchantUuid: merchantUuid,
          memo: memo,
          externalRef: externalRef,
          postings: postings,
        ),
      );
    });
  }

  @override
  Future<SysRoundingLoanRepairResult> repairSysRoundingLoanEntries({
    bool dryRun = true,
    String? overrideCounterAccountUuid,
    int minAmountMinor = 101,
  }) async {
    final sysRounding = await _requireSystemAccount(
      SystemAccountCodes.roundingVariance,
    );
    final targetCounterUuid =
        (overrideCounterAccountUuid != null &&
                overrideCounterAccountUuid.isNotEmpty)
            ? (await _requireAccountByUuid(overrideCounterAccountUuid)).uuid
            : (await _requireSystemAccount(
                SystemAccountCodes.openingBalanceEquity,
              ))
                .uuid;
    final targetCounterAcc = await _requireAccountByUuid(targetCounterUuid);
    final targetCounterNature = AccountNature.fromDbValue(
      targetCounterAcc.nature,
    );

    final allAccounts = await db.select(db.accounts).get();
    final accById = {for (final a in allAccounts) a.uuid: a};

    // Only inspect active, posted, non-reversal entries.
    final entryRows = await (db.select(db.entries)
          ..where(
            (t) =>
                t.deletedAt.isNull() &
                t.status.equals(EntryStatus.posted.dbValue) &
                t.reversedEntryUuid.isNull(),
          ))
        .get();

    final candidates = <SysRoundingLoanRepairCandidate>[];
    final candidateEntries = <({EntryRow entry, List<PostingRow> postings})>[];

    for (final entry in entryRows) {
      final pRows = await (db.select(db.postings)
            ..where(
              (t) => t.entryUuid.equals(entry.uuid) & t.deletedAt.isNull(),
            ))
          .get();
      final roundingPosting = pRows
          .where((p) => p.accountUuid == sysRounding.uuid)
          .firstOrNull;
      if (roundingPosting == null) continue;
      final roundingAmt = roundingPosting.debitMinor > 0
          ? roundingPosting.debitMinor
          : roundingPosting.creditMinor;
      if (roundingAmt < minAmountMinor) continue;

      final liabilityPosting = pRows.where((p) {
        final a = accById[p.accountUuid];
        return a != null &&
            AccountNature.fromDbValue(a.nature) == AccountNature.liability;
      }).firstOrNull;
      if (liabilityPosting == null) continue;

      final liabAcc = accById[liabilityPosting.accountUuid]!;
      candidates.add(
        SysRoundingLoanRepairCandidate(
          entryUuid: entry.uuid,
          date: entry.date,
          liabilityAccountUuid: liabAcc.uuid,
          liabilityAccountName: liabAcc.name,
          amountMinor: roundingAmt,
          currencyCode: roundingPosting.currencyCode,
          memo: entry.memo,
        ),
      );
      candidateEntries.add((entry: entry, postings: pRows));
    }

    if (dryRun || candidateEntries.isEmpty) {
      return SysRoundingLoanRepairResult(
        dryRun: dryRun,
        candidates: candidates,
      );
    }

    final repairedUuids = <String>[];
    final replacementUuids = <String>[];
    final replacementKind = targetCounterNature == AccountNature.equity
        ? EntryKind.opening
        : (targetCounterNature == AccountNature.expense
            ? EntryKind.expense
            : EntryKind.transfer);

    for (final item in candidateEntries) {
      final newPostings = <PostingDraft>[];
      for (final p in item.postings) {
        final accUuid =
            p.accountUuid == sysRounding.uuid ? targetCounterUuid : p.accountUuid;
        newPostings.add(
          PostingDraft(
            accountUuid: accUuid,
            personUuid: p.personUuid,
            debitMinor: p.debitMinor,
            creditMinor: p.creditMinor,
            currencyCode: p.currencyCode,
          ),
        );
      }
      final newUuid = await voidAndRepost(
        item.entry.uuid,
        replacement: EntryDraft(
          date: item.entry.date,
          kind: replacementKind,
          merchantUuid: item.entry.merchantUuid,
          memo: item.entry.memo,
          externalRef: item.entry.externalRef,
          postings: newPostings,
        ),
      );
      repairedUuids.add(item.entry.uuid);
      replacementUuids.add(newUuid);
    }

    return SysRoundingLoanRepairResult(
      dryRun: false,
      candidates: candidates,
      repairedEntryUuids: repairedUuids,
      replacementEntryUuids: replacementUuids,
    );
  }

  @override
  Future<String> postReceipt({
    required String date,
    required String payerPersonUuid,
    String? paymentAccountUuid,
    required String currencyCode,
    required List<ReceiptItemDraft> items,
    String? merchantUuid,
    String? memo,
    String? externalRef,
  }) {
    return db.transaction(() async {
      if (items.isEmpty) {
        throw const InvalidPostingException(
          'Receipt must contain at least one item.',
        );
      }

      final self = await _requireSelfPerson();
      final sysAr = await _requireSystemAccount(
        SystemAccountCodes.accountsReceivable,
      );
      final sysAp = await _requireSystemAccount(
        SystemAccountCodes.accountsPayable,
      );
      final currency = currencyCode.toUpperCase();

      final myExpenseByAccount = <String, int>{};
      final arByPerson = <String, int>{};
      var grandTotal = 0;

      for (final item in items) {
        if (item.lineTotalMinor <= 0) {
          throw InvalidPostingException(
            'Receipt item "${item.name}" must have a positive lineTotalMinor.',
          );
        }
        if (item.assigneePersonUuids.isEmpty) {
          throw InvalidPostingException(
            'Receipt item "${item.name}" must have at least one assignee.',
          );
        }

        // Deterministic ordering: self first (if present), then sorted UUIDs
        // so odd-centavo remainders are assigned consistently.
        final orderedAssignees = List<String>.from(item.assigneePersonUuids)
          ..sort((a, b) {
            if (a == self.uuid && b != self.uuid) return -1;
            if (b == self.uuid && a != self.uuid) return 1;
            return a.compareTo(b);
          });

        final shares = Money.splitEvenly(
          item.lineTotalMinor,
          orderedAssignees.length,
        );
        grandTotal += item.lineTotalMinor;

        for (var i = 0; i < orderedAssignees.length; i++) {
          final assigneeUuid = orderedAssignees[i];
          final share = shares[i];
          if (share == 0) continue;
          if (assigneeUuid == self.uuid) {
            myExpenseByAccount[item.expenseAccountUuid] =
                (myExpenseByAccount[item.expenseAccountUuid] ?? 0) + share;
          } else {
            arByPerson[assigneeUuid] = (arByPerson[assigneeUuid] ?? 0) + share;
          }
        }
      }

      final postings = <PostingDraft>[];
      if (payerPersonUuid == self.uuid) {
        if (paymentAccountUuid == null || paymentAccountUuid.isEmpty) {
          throw const InvalidPostingException(
            'paymentAccountUuid is required when paid by Me.',
          );
        }
        for (final entry in myExpenseByAccount.entries) {
          postings.add(
            PostingDraft.debit(
              accountUuid: entry.key,
              amountMinor: entry.value,
              currencyCode: currency,
            ),
          );
        }
        for (final entry in arByPerson.entries) {
          postings.add(
            PostingDraft.debit(
              accountUuid: sysAr.uuid,
              personUuid: entry.key,
              amountMinor: entry.value,
              currencyCode: currency,
            ),
          );
        }
        postings.add(
          PostingDraft.credit(
            accountUuid: paymentAccountUuid,
            amountMinor: grandTotal,
            currencyCode: currency,
          ),
        );
      } else {
        // Paid by someone else: record Me's own expense share against SYS_AP.
        final myTotal =
            myExpenseByAccount.values.fold<int>(0, (sum, v) => sum + v);
        if (myTotal <= 0) {
          throw const InvalidPostingException(
            'A receipt paid by someone else must assign at least one share to Me.',
          );
        }
        for (final entry in myExpenseByAccount.entries) {
          postings.add(
            PostingDraft.debit(
              accountUuid: entry.key,
              amountMinor: entry.value,
              currencyCode: currency,
            ),
          );
        }
        postings.add(
          PostingDraft.credit(
            accountUuid: sysAp.uuid,
            personUuid: payerPersonUuid,
            amountMinor: myTotal,
            currencyCode: currency,
          ),
        );
      }

      return _postEntryInTx(
        EntryDraft(
          date: date,
          kind: EntryKind.receipt,
          merchantUuid: merchantUuid,
          memo: memo,
          externalRef: externalRef,
          postings: postings,
          receiptItems: items,
        ),
      );
    });
  }

  @override
  Future<String> postFriendPayment({
    required String date,
    required String personUuid,
    required String accountUuid,
    required int amountMinor,
    required String currencyCode,
    required bool isReceivingFromFriend,
    int roundingWriteOffMinor = 0,
    String? targetPostingUuid,
    String? memo,
    String? externalRef,
  }) {
    return db.transaction(() async {
      if (amountMinor <= 0) {
        throw const InvalidPostingException(
          'Payment amount must be positive.',
        );
      }
      final currency = currencyCode.toUpperCase();
      final totalSettled = amountMinor + roundingWriteOffMinor;
      if (totalSettled <= 0) {
        throw const InvalidPostingException(
          'Net settled amount after rounding adjustment must be positive.',
        );
      }
      final sysAr = await _requireSystemAccount(
        SystemAccountCodes.accountsReceivable,
      );
      final sysAp = await _requireSystemAccount(
        SystemAccountCodes.accountsPayable,
      );
      final sysRounding = roundingWriteOffMinor != 0
          ? await _requireSystemAccount(SystemAccountCodes.roundingVariance)
          : null;

      final postings = <PostingDraft>[];
      if (isReceivingFromFriend) {
        postings.add(
          PostingDraft.debit(
            accountUuid: accountUuid,
            amountMinor: amountMinor,
            currencyCode: currency,
          ),
        );
        if (roundingWriteOffMinor > 0) {
          postings.add(
            PostingDraft.debit(
              accountUuid: sysRounding!.uuid,
              amountMinor: roundingWriteOffMinor,
              currencyCode: currency,
            ),
          );
        } else if (roundingWriteOffMinor < 0) {
          postings.add(
            PostingDraft.credit(
              accountUuid: sysRounding!.uuid,
              amountMinor: -roundingWriteOffMinor,
              currencyCode: currency,
            ),
          );
        }
        postings.add(
          PostingDraft.credit(
            accountUuid: sysAr.uuid,
            personUuid: personUuid,
            amountMinor: totalSettled,
            currencyCode: currency,
          ),
        );
      } else {
        postings.add(
          PostingDraft.debit(
            accountUuid: sysAp.uuid,
            personUuid: personUuid,
            amountMinor: totalSettled,
            currencyCode: currency,
          ),
        );
        if (roundingWriteOffMinor < 0) {
          postings.add(
            PostingDraft.debit(
              accountUuid: sysRounding!.uuid,
              amountMinor: -roundingWriteOffMinor,
              currencyCode: currency,
            ),
          );
        }
        postings.add(
          PostingDraft.credit(
            accountUuid: accountUuid,
            amountMinor: amountMinor,
            currencyCode: currency,
          ),
        );
        if (roundingWriteOffMinor > 0) {
          postings.add(
            PostingDraft.credit(
              accountUuid: sysRounding!.uuid,
              amountMinor: roundingWriteOffMinor,
              currencyCode: currency,
            ),
          );
        }
      }

      final entryUuid = await _postEntryInTx(
        EntryDraft(
          date: date,
          kind: EntryKind.payment,
          memo: memo,
          externalRef: externalRef,
          postings: postings,
        ),
      );

      // Locate the newly created AR/AP settlement posting.
      final targetAccountUuid = isReceivingFromFriend ? sysAr.uuid : sysAp.uuid;
      final settlementPosting = await (db.select(db.postings)
            ..where(
              (t) =>
                  t.entryUuid.equals(entryUuid) &
                  t.accountUuid.equals(targetAccountUuid) &
                  t.personUuid.equals(personUuid),
            )
            ..limit(1))
          .getSingle();

      if (targetPostingUuid != null) {
        await _reconcileInTx(
          ReconciliationRequest(
            debitPostingUuid: isReceivingFromFriend
                ? targetPostingUuid
                : settlementPosting.uuid,
            creditPostingUuid: isReceivingFromFriend
                ? settlementPosting.uuid
                : targetPostingUuid,
            amountMinor: totalSettled,
          ),
        );
      } else {
        // FIFO reconciliation across open AR/AP postings for this person.
        var unallocated = totalSettled;
        final openRows = await _findOpenPostingsInTx(
          personUuid: personUuid,
          accountUuid: targetAccountUuid,
          currencyCode: currency,
          isReceivable: isReceivingFromFriend,
        );

        for (final open in openRows) {
          if (unallocated <= 0) break;
          final allocate =
              unallocated < open.remainingMinor ? unallocated : open.remainingMinor;
          if (allocate <= 0) continue;

          await _reconcileInTx(
            ReconciliationRequest(
              debitPostingUuid: isReceivingFromFriend
                  ? open.postingUuid
                  : settlementPosting.uuid,
              creditPostingUuid: isReceivingFromFriend
                  ? settlementPosting.uuid
                  : open.postingUuid,
              amountMinor: allocate,
            ),
          );
          unallocated -= allocate;
        }
      }

      return entryUuid;
    });
  }

  @override
  Future<String> postPayslip({
    required String date,
    required String depositAccountUuid,
    required int netDepositMinor,
    required String currencyCode,
    required Map<String, int> incomeByAccountUuid,
    required Map<String, int> deductionsByAccountUuid,
    String? merchantUuid,
    String? memo,
    List<String> deductionTagUuids = const [],
  }) {
    if (netDepositMinor <= 0) {
      return Future.error(
        const InvalidPostingException('Net payslip deposit must be positive.'),
      );
    }
    if (incomeByAccountUuid.isEmpty) {
      return Future.error(
        const InvalidPostingException(
          'Payslip must include at least one income account.',
        ),
      );
    }

    final currency = currencyCode.toUpperCase();
    final postings = <PostingDraft>[
      PostingDraft.debit(
        accountUuid: depositAccountUuid,
        amountMinor: netDepositMinor,
        currencyCode: currency,
      ),
      for (final ded in deductionsByAccountUuid.entries)
        if (ded.value > 0)
          PostingDraft.debit(
            accountUuid: ded.key,
            amountMinor: ded.value,
            currencyCode: currency,
            tagUuids: deductionTagUuids,
          ),
      for (final inc in incomeByAccountUuid.entries)
        if (inc.value > 0)
          PostingDraft.credit(
            accountUuid: inc.key,
            amountMinor: inc.value,
            currencyCode: currency,
          ),
    ];

    return postEntry(
      EntryDraft(
        date: date,
        kind: EntryKind.income,
        merchantUuid: merchantUuid,
        memo: memo ?? 'Payslip',
        postings: postings,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Reactive Derived Queries (delegated to DriftLedgerQueries)
  // -------------------------------------------------------------------------

  @override
  Stream<List<AccountBalance>> watchAccountBalances({
    bool includeArchived = false,
  }) =>
      _queries.watchAccountBalances(includeArchived: includeArchived);

  @override
  Stream<DailySpendSummary> watchDailySpend(
    DateRange range, {
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  }) =>
      _queries.watchDailySpend(
        range,
        currencyCode: currencyCode,
        scope: scope,
      );

  @override
  Stream<List<PersonBalance>> watchPeopleBalances({String? currencyCode}) =>
      _queries.watchPeopleBalances(currencyCode: currencyCode);

  @override
  Stream<List<OpenReceivablePosting>> watchOpenReceivablesForPerson(
    String personUuid,
  ) =>
      _queries.watchOpenReceivablesForPerson(personUuid);

  @override
  Stream<List<MonthlyDueItem>> watchMonthlyDues(int year, int month) =>
      _queries.watchMonthlyDues(year, month);

  @override
  Stream<TaxYtdSummary> watchTaxYtd(int year, {String? currencyCode}) =>
      _queries.watchTaxYtd(year, currencyCode: currencyCode);

  @override
  Stream<List<EntryWithDetails>> watchActivityFeed(ActivityFilter filter) =>
      _queries.watchActivityFeed(filter);

  @override
  Stream<EntryWithDetails?> watchEntryDetails(String entryUuid) =>
      _queries.watchEntryDetails(entryUuid);

  @override
  Stream<List<DailyRollupBucket>> watchDailyRollups(
    DateRange range, {
    String? currencyCode,
  }) =>
      _queries.watchDailyRollups(range, currencyCode: currencyCode);

  @override
  Stream<VariableSpendRunRate> watchVariableSpendRunRate({
    required int lookbackDays,
    String? currencyCode,
  }) =>
      _queries.watchVariableSpendRunRate(
        lookbackDays: lookbackDays,
        currencyCode: currencyCode,
      );

  // -------------------------------------------------------------------------
  // Internal Transactional Helpers
  // -------------------------------------------------------------------------

  Future<String> _postEntryInTx(EntryDraft draft) async {
    if (draft.postings.length < 2) {
      throw const InvalidPostingException(
        'A posted journal entry must have at least 2 postings.',
      );
    }

    final debitTotals = <String, int>{};
    final creditTotals = <String, int>{};
    final accountIds = <String>{};

    for (final p in draft.postings) {
      if (p.debitMinor < 0 || p.creditMinor < 0) {
        throw const InvalidPostingException(
          'Posting amounts cannot be negative.',
        );
      }
      if (p.debitMinor > 0 && p.creditMinor > 0) {
        throw const InvalidPostingException(
          'A posting cannot have both debit and credit > 0.',
        );
      }
      if (p.debitMinor == 0 && p.creditMinor == 0) {
        throw const InvalidPostingException(
          'A posting must have either debitMinor > 0 or creditMinor > 0.',
        );
      }

      final ccy = p.currencyCode.toUpperCase();
      debitTotals[ccy] = (debitTotals[ccy] ?? 0) + p.debitMinor;
      creditTotals[ccy] = (creditTotals[ccy] ?? 0) + p.creditMinor;
      accountIds.add(p.accountUuid);
    }

    for (final ccy in {...debitTotals.keys, ...creditTotals.keys}) {
      final dr = debitTotals[ccy] ?? 0;
      final cr = creditTotals[ccy] ?? 0;
      if (dr != cr) {
        throw UnbalancedEntryException(
          currencyCode: ccy,
          totalDebitMinor: dr,
          totalCreditMinor: cr,
        );
      }
    }

    final accountRows = await (db.select(db.accounts)
          ..where((t) => t.uuid.isIn(accountIds.toList()) & t.deletedAt.isNull()))
        .get();
    final accountsById = {for (final a in accountRows) a.uuid: a};

    final self = await _requireSelfPerson();
    for (final p in draft.postings) {
      final account = accountsById[p.accountUuid];
      if (account == null) {
        throw InvalidPostingException(
          'Account ${p.accountUuid} does not exist.',
        );
      }
      final isSingleCurrencyBalanceAccount = !account.isSystem &&
          (account.nature == AccountNature.asset.dbValue ||
              account.nature == AccountNature.liability.dbValue);
      if (isSingleCurrencyBalanceAccount &&
          account.currencyCode.toUpperCase() != p.currencyCode.toUpperCase()) {
        throw InvalidPostingException(
          'Posting currency (${p.currencyCode.toUpperCase()}) does not match '
          'account "${account.name}" currency (${account.currencyCode.toUpperCase()}).',
        );
      }
      final isArAp = account.code == SystemAccountCodes.accountsReceivable ||
          account.code == SystemAccountCodes.accountsPayable;
      if (isArAp) {
        if (p.personUuid == null || p.personUuid!.isEmpty) {
          throw InvalidPostingException(
            'Posting to ${account.code} requires a non-null personUuid.',
          );
        }
        if (p.personUuid == self.uuid) {
          throw InvalidPostingException(
            'Posting to ${account.code} cannot target Me (${self.uuid}).',
          );
        }
      }
    }

    final persistedUuid = await _persistEntryInTx(
      draft,
      status: EntryStatus.posted,
    );
    await _queries.refreshDailyRollupDateInTx(draft.date);
    return persistedUuid;
  }

  Future<String> _saveDraftInTx(EntryDraft draft) async {
    for (final p in draft.postings) {
      if (p.debitMinor < 0 || p.creditMinor < 0) {
        throw const InvalidPostingException(
          'Draft posting amounts cannot be negative.',
        );
      }
      if (p.debitMinor > 0 && p.creditMinor > 0) {
        throw const InvalidPostingException(
          'Draft posting cannot have both debit and credit > 0.',
        );
      }
    }
    return _persistEntryInTx(draft, status: EntryStatus.draft);
  }

  Future<String> _persistEntryInTx(
    EntryDraft draft, {
    required EntryStatus status,
  }) async {
    final now = nowEpochMs();
    final entryUuid = draft.uuid ?? newUuidV7();

    if (draft.uuid != null) {
      final existing = await (db.select(db.entries)
            ..where((t) => t.uuid.equals(entryUuid)))
          .getSingleOrNull();
      if (existing != null) {
        if (existing.deletedAt == null &&
            existing.status != EntryStatus.draft.dbValue) {
          throw ImmutablePostedEntryException(entryUuid);
        }
        // Soft-delete already-synced draft lines so remote peers receive
        // tombstones; hard-delete unsynced local draft lines.
        await (db.update(db.postings)
              ..where(
                (t) =>
                    t.entryUuid.equals(entryUuid) &
                    t.syncSeq.isBiggerThanValue(0) &
                    t.deletedAt.isNull(),
              ))
            .write(
          PostingsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        await (db.delete(db.postings)
              ..where(
                (t) =>
                    t.entryUuid.equals(entryUuid) & t.syncSeq.equals(0),
              ))
            .go();
        await (db.update(db.receiptItems)
              ..where(
                (t) =>
                    t.entryUuid.equals(entryUuid) &
                    t.syncSeq.isBiggerThanValue(0) &
                    t.deletedAt.isNull(),
              ))
            .write(
          ReceiptItemsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        await (db.delete(db.receiptItems)
              ..where(
                (t) =>
                    t.entryUuid.equals(entryUuid) & t.syncSeq.equals(0),
              ))
            .go();
      }
    }

    await db.into(db.entries).insertOnConflictUpdate(
          EntriesCompanion.insert(
            uuid: entryUuid,
            date: draft.date,
            kind: draft.kind.dbValue,
            status: Value(status.dbValue),
            merchantUuid: Value(draft.merchantUuid),
            memo: Value(draft.memo),
            externalRef: Value(draft.externalRef),
            deletedAt: const Value(null),
            updatedAt: now,
          ),
        );

    for (final p in draft.postings) {
      final postingUuid = newUuidV7();
      await db.into(db.postings).insert(
            PostingsCompanion.insert(
              uuid: postingUuid,
              entryUuid: entryUuid,
              accountUuid: p.accountUuid,
              personUuid: Value(p.personUuid),
              debitMinor: Value(p.debitMinor),
              creditMinor: Value(p.creditMinor),
              currencyCode: p.currencyCode.toUpperCase(),
              dueDate: Value(p.dueDate),
              updatedAt: now,
            ),
          );
      for (final tagUuid in p.tagUuids.toSet()) {
        await db.into(db.postingTags).insert(
              PostingTagsCompanion.insert(
                postingUuid: postingUuid,
                tagUuid: tagUuid,
              ),
            );
      }
    }

    for (final item in draft.receiptItems) {
      final itemUuid = newUuidV7();
      await db.into(db.receiptItems).insert(
            ReceiptItemsCompanion.insert(
              uuid: itemUuid,
              entryUuid: entryUuid,
              name: item.name,
              qty: Value(item.qty),
              unitPriceMinor: item.unitPriceMinor,
              lineTotalMinor: item.lineTotalMinor,
              expenseAccountUuid: item.expenseAccountUuid,
              componentsJson: Value(
                item.components.isEmpty ? null : jsonEncode(item.components),
              ),
              updatedAt: now,
            ),
          );
      for (final personUuid in item.assigneePersonUuids.toSet()) {
        await db.into(db.receiptItemAssignees).insert(
              ReceiptItemAssigneesCompanion.insert(
                receiptItemUuid: itemUuid,
                personUuid: personUuid,
              ),
            );
      }
    }

    return entryUuid;
  }

  Future<String> _reconcileInTx(ReconciliationRequest request) async {
    if (request.amountMinor <= 0) {
      throw const InvalidPostingException(
        'Reconciliation amountMinor must be positive.',
      );
    }

    final debitPosting = await (db.select(db.postings)
          ..where(
            (t) =>
                t.uuid.equals(request.debitPostingUuid) & t.deletedAt.isNull(),
          ))
        .getSingleOrNull();
    final creditPosting = await (db.select(db.postings)
          ..where(
            (t) =>
                t.uuid.equals(request.creditPostingUuid) & t.deletedAt.isNull(),
          ))
        .getSingleOrNull();

    if (debitPosting == null || creditPosting == null) {
      throw const InvalidPostingException(
        'Both debit and credit postings must exist to reconcile.',
      );
    }
    if (debitPosting.debitMinor <= 0 || creditPosting.creditMinor <= 0) {
      throw const InvalidPostingException(
        'Reconciliation requires a positive debit posting and positive credit posting.',
      );
    }
    if (debitPosting.accountUuid != creditPosting.accountUuid ||
        debitPosting.currencyCode != creditPosting.currencyCode) {
      throw const InvalidPostingException(
        'Reconciled postings must share the same account and currency.',
      );
    }
    if (debitPosting.personUuid != creditPosting.personUuid) {
      throw const InvalidPostingException(
        'Reconciled postings must belong to the same person.',
      );
    }

    final debitEntry = await (db.select(db.entries)
          ..where((t) => t.uuid.equals(debitPosting.entryUuid)))
        .getSingle();
    final creditEntry = await (db.select(db.entries)
          ..where((t) => t.uuid.equals(creditPosting.entryUuid)))
        .getSingle();

    if (debitEntry.status != EntryStatus.posted.dbValue ||
        creditEntry.status != EntryStatus.posted.dbValue) {
      throw const InvalidPostingException(
        'Only posted entries can be reconciled.',
      );
    }

    final debitReconciledRow = await db.customSelect(
      'SELECT COALESCE(SUM(amount_minor), 0) AS total FROM reconciliations WHERE debit_posting_uuid = ? AND deleted_at IS NULL',
      variables: [Variable.withString(debitPosting.uuid)],
    ).getSingle();
    final debitRemaining =
        debitPosting.debitMinor - debitReconciledRow.read<int>('total');
    if (request.amountMinor > debitRemaining) {
      throw OverReconciliationException(
        requestedMinor: request.amountMinor,
        remainingMinor: debitRemaining,
      );
    }

    final creditReconciledRow = await db.customSelect(
      'SELECT COALESCE(SUM(amount_minor), 0) AS total FROM reconciliations WHERE credit_posting_uuid = ? AND deleted_at IS NULL',
      variables: [Variable.withString(creditPosting.uuid)],
    ).getSingle();
    final creditRemaining =
        creditPosting.creditMinor - creditReconciledRow.read<int>('total');
    if (request.amountMinor > creditRemaining) {
      throw OverReconciliationException(
        requestedMinor: request.amountMinor,
        remainingMinor: creditRemaining,
      );
    }

    final now = nowEpochMs();
    final recUuid = newUuidV7();
    await db.into(db.reconciliations).insert(
          ReconciliationsCompanion.insert(
            uuid: recUuid,
            debitPostingUuid: debitPosting.uuid,
            creditPostingUuid: creditPosting.uuid,
            amountMinor: request.amountMinor,
            reconciledAt: request.reconciledAt ?? now,
            updatedAt: now,
          ),
        );
    return recUuid;
  }

  Future<List<({String postingUuid, int remainingMinor})>> _findOpenPostingsInTx({
    required String personUuid,
    required String accountUuid,
    required String currencyCode,
    required bool isReceivable,
  }) async {
    final rows = await db.customSelect(
      isReceivable
          ? '''
            SELECT p.uuid AS posting_uuid,
                   p.debit_minor - COALESCE((
                     SELECT SUM(r.amount_minor)
                     FROM reconciliations r
                     WHERE r.debit_posting_uuid = p.uuid AND r.deleted_at IS NULL
                   ), 0) AS remaining_minor
            FROM postings p
            INNER JOIN entries e
              ON e.uuid = p.entry_uuid
             AND e.status = 'posted'
             AND e.reversed_entry_uuid IS NULL
             AND e.deleted_at IS NULL
            WHERE p.deleted_at IS NULL
              AND p.account_uuid = ?
              AND p.person_uuid = ?
              AND p.currency_code = ?
              AND p.debit_minor > 0
            ORDER BY e.date ASC, e.updated_at ASC, p.uuid ASC
            '''
          : '''
            SELECT p.uuid AS posting_uuid,
                   p.credit_minor - COALESCE((
                     SELECT SUM(r.amount_minor)
                     FROM reconciliations r
                     WHERE r.credit_posting_uuid = p.uuid AND r.deleted_at IS NULL
                   ), 0) AS remaining_minor
            FROM postings p
            INNER JOIN entries e
              ON e.uuid = p.entry_uuid
             AND e.status = 'posted'
             AND e.reversed_entry_uuid IS NULL
             AND e.deleted_at IS NULL
            WHERE p.deleted_at IS NULL
              AND p.account_uuid = ?
              AND p.person_uuid = ?
              AND p.currency_code = ?
              AND p.credit_minor > 0
            ORDER BY e.date ASC, e.updated_at ASC, p.uuid ASC
            ''',
      variables: [
        Variable.withString(accountUuid),
        Variable.withString(personUuid),
        Variable.withString(currencyCode),
      ],
    ).get();

    return [
      for (final r in rows)
        if (r.read<int>('remaining_minor') > 0)
          (
            postingUuid: r.read<String>('posting_uuid'),
            remainingMinor: r.read<int>('remaining_minor'),
          ),
    ];
  }

  Future<AccountRow> _requireAccountByUuid(String uuid) async {
    final row = await (db.select(db.accounts)
          ..where((t) => t.uuid.equals(uuid) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) {
      throw InvalidPostingException('Account $uuid not found.');
    }
    return row;
  }

  Future<AccountRow> _requireSystemAccount(String code) async {
    final row = await (db.select(db.accounts)
          ..where(
            (t) =>
                t.code.equals(code) &
                t.isSystem.equals(true) &
                t.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    if (row == null) {
      throw InvalidPostingException('System account $code not found.');
    }
    return row;
  }

  Future<PersonRow> _requireSelfPerson() async {
    final row = await (db.select(db.people)
          ..where((t) => t.isSelf.equals(true) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    if (row == null) {
      throw const InvalidPostingException('Self person ("Me") not found.');
    }
    return row;
  }
}
