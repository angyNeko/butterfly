// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import 'app_db.dart';

/// Structured summary returned by [DataMigrationAutoFixer.run].
class MigrationAutoFixReport {
  final int accountsClassified;
  final int creditProfilesCreated;
  final int partialSplitsMerged;
  final int linkedAllocationsCreated;
  final int manualAllocationsCreated;
  final int brokenVoidLinksHealed;
  final int schedulesAutoLinked;
  final int liquidCashBeforeMinor;
  final int liquidCashAfterMinor;
  final int totalLiabilityBeforeMinor;
  final int totalLiabilityAfterMinor;
  final Map<String, ({String subtype, String? repaymentMode})>
      accountClassifications;
  final List<String> autoLinkedScheduleNames;

  const MigrationAutoFixReport({
    required this.accountsClassified,
    required this.creditProfilesCreated,
    required this.partialSplitsMerged,
    required this.linkedAllocationsCreated,
    required this.manualAllocationsCreated,
    required this.brokenVoidLinksHealed,
    required this.schedulesAutoLinked,
    required this.liquidCashBeforeMinor,
    required this.liquidCashAfterMinor,
    required this.totalLiabilityBeforeMinor,
    required this.totalLiabilityAfterMinor,
    required this.accountClassifications,
    required this.autoLinkedScheduleNames,
  });

  int get totalChanges =>
      accountsClassified +
      creditProfilesCreated +
      partialSplitsMerged +
      linkedAllocationsCreated +
      manualAllocationsCreated +
      brokenVoidLinksHealed +
      schedulesAutoLinked;
}

/// Idempotent v15 → v16 migration auto-fixer & integrity auditor.
///
/// Covers all 6 legacy data cases inside a single atomic transaction while
/// preserving LAN Sync LWW safety (soft-delete tombstones only; zero hard
/// deletes of synced rows).
abstract final class DataMigrationAutoFixer {
  static Future<MigrationAutoFixReport> run(
    AppDatabase db, {
    int? nowMs,
  }) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    // Capture before-snapshots of liquid cash & total liability balances.
    final liquidBefore = await _sumLiquidCashMinor(db);
    final liabBefore = await _sumTotalLiabilityMinor(db);

    var accountsClassified = 0;
    var creditProfilesCreated = 0;
    var partialSplitsMerged = 0;
    var linkedAllocationsCreated = 0;
    var manualAllocationsCreated = 0;
    var brokenVoidLinksHealed = 0;
    var schedulesAutoLinked = 0;
    final accountClassifications =
        <String, ({String subtype, String? repaymentMode})>{};
    final autoLinkedScheduleNames = <String>[];

    // -------------------------------------------------------------------------
    // 1. Deterministic `account_subtype` & `credit_profiles` backfill
    // -------------------------------------------------------------------------
    final groupRows = await db
        .customSelect(
          'SELECT uuid, name, nature FROM account_groups WHERE deleted_at IS NULL',
        )
        .get();
    final groupById = {
      for (final r in groupRows)
        r.read<String>('uuid'): (
          name: r.read<String>('name'),
          nature: r.read<String>('nature'),
        ),
    };

    final providerRows = await db
        .customSelect(
          'SELECT uuid, name FROM providers WHERE deleted_at IS NULL',
        )
        .get();
    final providerNameById = {
      for (final r in providerRows)
        r.read<String>('uuid'): r.read<String>('name'),
    };

    // Detect which liability accounts have active installment schedules.
    final schedRows = await db
        .customSelect(
          "SELECT uuid, name, kind, account_uuid, template_json, active "
          "FROM schedules WHERE deleted_at IS NULL AND active = 1 AND kind = 'installment'",
        )
        .get();
    final liabWithActiveInstallments = <String>{};
    for (final s in schedRows) {
      final accUuid = s.readNullable<String>('account_uuid');
      if (accUuid != null && accUuid.isNotEmpty) {
        liabWithActiveInstallments.add(accUuid);
      }
      final tmpl =
          ScheduleTemplate.fromJsonString(s.read<String>('template_json'));
      if (tmpl.liabilityAccountUuid != null &&
          tmpl.liabilityAccountUuid!.isNotEmpty) {
        liabWithActiveInstallments.add(tmpl.liabilityAccountUuid!);
      }
    }

    // Detect which liability accounts have posted expense/revolving usage.
    final revolvingRows = await db
        .customSelect(
          "SELECT DISTINCT p.account_uuid "
          "FROM postings p "
          "JOIN entries e ON e.uuid = p.entry_uuid "
          "WHERE p.deleted_at IS NULL AND e.deleted_at IS NULL "
          "  AND e.status = 'posted' AND e.kind IN ('expense', 'receipt') "
          "  AND p.credit_minor > 0",
        )
        .get();
    final liabWithRevolvingUsage = {
      for (final r in revolvingRows) r.read<String>('account_uuid'),
    };

    final existingProfileRows = await db
        .customSelect(
          'SELECT account_uuid, repayment_mode FROM credit_profiles WHERE deleted_at IS NULL',
        )
        .get();
    final existingProfiles = {
      for (final r in existingProfileRows)
        r.read<String>('account_uuid'): r.read<String>('repayment_mode'),
    };

    final accountRows = await db
        .customSelect(
          'SELECT uuid, name, nature, account_group_uuid, provider_uuid, '
          '       account_subtype, credit_limit_minor, statement_day, due_day, '
          '       interest_rate_bps, owner_id, sync_scope '
          'FROM accounts WHERE deleted_at IS NULL',
        )
        .get();

    for (final r in accountRows) {
      final uuid = r.read<String>('uuid');
      final name = r.read<String>('name');
      final nature = r.read<String>('nature');
      final groupUuid = r.read<String>('account_group_uuid');
      final providerUuid = r.readNullable<String>('provider_uuid');
      final currentSubtype = r.readNullable<String>('account_subtype');
      final creditLimit = r.readNullable<int>('credit_limit_minor');
      final statementDay = r.readNullable<int>('statement_day');
      final dueDay = r.readNullable<int>('due_day');
      final interestBps = r.readNullable<int>('interest_rate_bps');
      final ownerId = r.read<String>('owner_id');
      final syncScope = r.read<String>('sync_scope');

      final groupName = (groupById[groupUuid]?.name ?? '').toLowerCase();
      final provName = (providerNameById[providerUuid] ?? '').toLowerCase();
      final accNameLower = name.toLowerCase();

      String inferredSubtype;
      String? inferredRepaymentMode;

      if (nature == 'asset') {
        if (groupName.contains('cash') || accNameLower == 'cash') {
          inferredSubtype = AccountSubtype.cash.dbValue;
        } else if (groupName.contains('e-wallet') ||
            groupName.contains('ewallet') ||
            groupName.contains('wallet') ||
            provName.contains('maya') ||
            provName.contains('gcash') ||
            accNameLower.contains('gcash') ||
            accNameLower.contains('maya wallet')) {
          inferredSubtype = AccountSubtype.eWallet.dbValue;
        } else {
          inferredSubtype = AccountSubtype.bank.dbValue;
        }
      } else if (nature == 'liability') {
        final isCcGroup = groupName == 'credit card' ||
            groupName == 'credit cards' ||
            groupName.contains('credit card');
        if (isCcGroup) {
          inferredSubtype = AccountSubtype.creditCard.dbValue;
          inferredRepaymentMode = liabWithActiveInstallments.contains(uuid)
              ? CreditRepaymentMode.hybrid.dbValue
              : CreditRepaymentMode.statementRevolving.dbValue;
        } else if (liabWithRevolvingUsage.contains(uuid) ||
            (creditLimit != null && creditLimit > 0)) {
          inferredSubtype = AccountSubtype.creditLine.dbValue;
          inferredRepaymentMode = CreditRepaymentMode.hybrid.dbValue;
        } else {
          inferredSubtype = AccountSubtype.installmentLoan.dbValue;
          inferredRepaymentMode = CreditRepaymentMode.scheduleOnly.dbValue;
        }
      } else if (nature == 'income') {
        inferredSubtype = AccountSubtype.income.dbValue;
      } else if (nature == 'expense') {
        inferredSubtype = AccountSubtype.expense.dbValue;
      } else {
        inferredSubtype = AccountSubtype.equity.dbValue;
      }

      if (currentSubtype != inferredSubtype) {
        await db.customStatement(
          'UPDATE accounts SET account_subtype = ?, updated_at = ? WHERE uuid = ?',
          [inferredSubtype, now, uuid],
        );
        accountsClassified++;
      }

      if (nature == 'liability') {
        final mode = inferredRepaymentMode ?? CreditRepaymentMode.hybrid.dbValue;
        if (!existingProfiles.containsKey(uuid)) {
          await db.customStatement(
            'INSERT INTO credit_profiles '
            '(uuid, owner_id, sync_seq, updated_at, deleted_at, sync_scope, '
            ' account_uuid, credit_limit_minor, statement_day, due_day, '
            ' interest_rate_bps, repayment_mode) '
            'VALUES (?, ?, 0, ?, NULL, ?, ?, ?, ?, ?, ?, ?)',
            [
              uuid,
              ownerId,
              now,
              syncScope,
              uuid,
              creditLimit,
              statementDay,
              dueDay,
              interestBps,
              mode,
            ],
          );
          existingProfiles[uuid] = mode;
          creditProfilesCreated++;
        }
        accountClassifications[name] = (
          subtype: inferredSubtype,
          repaymentMode: existingProfiles[uuid],
        );
      } else {
        accountClassifications[name] = (
          subtype: inferredSubtype,
          repaymentMode: null,
        );
      }
    }

    // -------------------------------------------------------------------------
    // 2. Collapse legacy partial-split `schedule_occurrences` (LWW-safe)
    // -------------------------------------------------------------------------
    final dupGroups = await db
        .customSelect(
          'SELECT schedule_uuid, sequence '
          'FROM schedule_occurrences '
          'WHERE deleted_at IS NULL '
          'GROUP BY schedule_uuid, sequence '
          'HAVING COUNT(*) > 1',
        )
        .get();

    for (final g in dupGroups) {
      final schedUuid = g.read<String>('schedule_uuid');
      final seq = g.read<int>('sequence');
      final rows = await db
          .customSelect(
            'SELECT uuid, owner_id, sync_scope, due_date, amount_minor, '
            '       principal_minor, interest_minor, fee_minor, status, '
            '       paid_date, linked_entry_uuid '
            'FROM schedule_occurrences '
            'WHERE schedule_uuid = ? AND sequence = ? AND deleted_at IS NULL '
            'ORDER BY CASE WHEN status = \'unpaid\' THEN 0 ELSE 1 END, uuid ASC',
            variables: [Variable.withString(schedUuid), Variable.withInt(seq)],
          )
          .get();
      if (rows.length <= 1) continue;

      final canonical = rows.first;
      final canonicalUuid = canonical.read<String>('uuid');
      var mergedAmount = 0;
      var mergedPrincipal = 0;
      var mergedInterest = 0;
      var mergedFee = 0;
      var anyUnpaid = false;

      for (final row in rows) {
        final amt = row.read<int>('amount_minor');
        final norm = _normalizeBreakdown(
          amountMinor: amt,
          principalMinor: row.readNullable<int>('principal_minor'),
          interestMinor: row.readNullable<int>('interest_minor'),
          feeMinor: row.readNullable<int>('fee_minor'),
        );
        mergedAmount += amt;
        mergedPrincipal += norm.principal;
        mergedInterest += norm.interest;
        mergedFee += norm.fee;
        if (row.read<String>('status') != 'paid') {
          anyUnpaid = true;
        }
      }

      // Emit occurrence_allocations for each absorbed paid slice & soft-delete duplicates.
      for (var i = 1; i < rows.length; i++) {
        final dup = rows[i];
        final dupUuid = dup.read<String>('uuid');
        if (dup.read<String>('status') == 'paid') {
          final linkedEntry = dup.readNullable<String>('linked_entry_uuid');
          final entryValid =
              linkedEntry != null && await _isPostedEntry(db, linkedEntry);
          final norm = _normalizeBreakdown(
            amountMinor: dup.read<int>('amount_minor'),
            principalMinor: dup.readNullable<int>('principal_minor'),
            interestMinor: dup.readNullable<int>('interest_minor'),
            feeMinor: dup.readNullable<int>('fee_minor'),
          );
          if (linkedEntry != null && !entryValid) {
            brokenVoidLinksHealed++;
            anyUnpaid = true;
          } else {
            await _insertAllocationIfMissing(
              db,
              occurrenceUuid: canonicalUuid,
              entryUuid: entryValid ? linkedEntry : null,
              kind: entryValid
                  ? OccurrenceAllocationKind.payment
                  : OccurrenceAllocationKind.manualSettlement,
              principalMinor: norm.principal,
              interestMinor: norm.interest,
              feeMinor: norm.fee,
              allocatedAt: dup.readNullable<String>('paid_date') ??
                  dup.read<String>('due_date'),
              ownerId: dup.read<String>('owner_id'),
              syncScope: dup.read<String>('sync_scope'),
              now: now,
            );
            if (entryValid) {
              linkedAllocationsCreated++;
            } else {
              manualAllocationsCreated++;
            }
          }
        }
        await db.customStatement(
          'UPDATE schedule_occurrences '
          'SET deleted_at = ?, updated_at = ?, linked_entry_uuid = NULL '
          'WHERE uuid = ?',
          [now, now, dupUuid],
        );
        partialSplitsMerged++;
      }

      await db.customStatement(
        'UPDATE schedule_occurrences '
        'SET amount_minor = ?, principal_minor = ?, interest_minor = ?, '
        '    fee_minor = ?, status = ?, updated_at = ? '
        'WHERE uuid = ?',
        [
          mergedAmount,
          mergedPrincipal,
          mergedInterest,
          mergedFee,
          anyUnpaid ? 'unpaid' : 'paid',
          now,
          canonicalUuid,
        ],
      );
    }

    // -------------------------------------------------------------------------
    // 3 & 4. Backfill `occurrence_allocations` for paid occurrences & heal void links
    // -------------------------------------------------------------------------
    final paidOccs = await db
        .customSelect(
          "SELECT uuid, schedule_uuid, owner_id, sync_scope, due_date, "
          "       amount_minor, principal_minor, interest_minor, fee_minor, "
          "       paid_date, linked_entry_uuid "
          "FROM schedule_occurrences "
          "WHERE deleted_at IS NULL AND status = 'paid'",
        )
        .get();

    for (final occ in paidOccs) {
      final occUuid = occ.read<String>('uuid');
      final schedUuid = occ.read<String>('schedule_uuid');
      final linkedEntry = occ.readNullable<String>('linked_entry_uuid');
      final norm = _normalizeBreakdown(
        amountMinor: occ.read<int>('amount_minor'),
        principalMinor: occ.readNullable<int>('principal_minor'),
        interestMinor: occ.readNullable<int>('interest_minor'),
        feeMinor: occ.readNullable<int>('fee_minor'),
      );

      if (linkedEntry != null && linkedEntry.isNotEmpty) {
        final isPosted = await _isPostedEntry(db, linkedEntry);
        if (!isPosted) {
          // Heal broken void link: reopen occurrence & reactivate schedule.
          await db.customStatement(
            "UPDATE schedule_occurrences "
            "SET status = 'unpaid', paid_date = NULL, linked_entry_uuid = NULL, updated_at = ? "
            "WHERE uuid = ?",
            [now, occUuid],
          );
          await db.customStatement(
            'UPDATE schedules SET active = 1, updated_at = ? WHERE uuid = ? AND active = 0',
            [now, schedUuid],
          );
          brokenVoidLinksHealed++;
          continue;
        }
        final inserted = await _insertAllocationIfMissing(
          db,
          occurrenceUuid: occUuid,
          entryUuid: linkedEntry,
          kind: OccurrenceAllocationKind.payment,
          principalMinor: norm.principal,
          interestMinor: norm.interest,
          feeMinor: norm.fee,
          allocatedAt:
              occ.readNullable<String>('paid_date') ?? occ.read<String>('due_date'),
          ownerId: occ.read<String>('owner_id'),
          syncScope: occ.read<String>('sync_scope'),
          now: now,
        );
        if (inserted) linkedAllocationsCreated++;
      } else {
        final inserted = await _insertAllocationIfMissing(
          db,
          occurrenceUuid: occUuid,
          entryUuid: null,
          kind: OccurrenceAllocationKind.manualSettlement,
          principalMinor: norm.principal,
          interestMinor: norm.interest,
          feeMinor: norm.fee,
          allocatedAt:
              occ.readNullable<String>('paid_date') ?? occ.read<String>('due_date'),
          ownerId: occ.read<String>('owner_id'),
          syncScope: occ.read<String>('sync_scope'),
          now: now,
        );
        if (inserted) manualAllocationsCreated++;
      }
    }

    // -------------------------------------------------------------------------
    // 5. Auto-heal unlinked / asset-pointing installment schedules (1:1 match)
    // -------------------------------------------------------------------------
    final activeLiabs = await db
        .customSelect(
          "SELECT uuid, name, provider_uuid FROM accounts "
          "WHERE deleted_at IS NULL AND archived = 0 AND nature = 'liability'",
        )
        .get();
    final assetUuids = (await db
            .customSelect(
              "SELECT uuid FROM accounts WHERE deleted_at IS NULL AND nature = 'asset'",
            )
            .get())
        .map((r) => r.read<String>('uuid'))
        .toSet();

    for (final s in schedRows) {
      final schedUuid = s.read<String>('uuid');
      final schedName = s.read<String>('name');
      final accUuid = s.readNullable<String>('account_uuid');
      final rawJson = s.read<String>('template_json');
      final tmpl = ScheduleTemplate.fromJsonString(rawJson);

      final hasValidLiab = tmpl.liabilityAccountUuid != null &&
          tmpl.liabilityAccountUuid!.isNotEmpty &&
          !assetUuids.contains(tmpl.liabilityAccountUuid);
      if (hasValidLiab) continue;

      final normSched = _norm(schedName);
      final matches = activeLiabs.where((a) {
        final normAcc = _norm(a.read<String>('name'));
        return normAcc.isNotEmpty &&
            (normSched == normAcc ||
                normSched.contains(normAcc) ||
                normAcc.contains(normSched));
      }).toList();

      if (matches.length == 1) {
        final targetLiabUuid = matches.single.read<String>('uuid');
        Map<String, dynamic> decoded;
        try {
          decoded = (jsonDecode(rawJson) as Map).cast<String, dynamic>();
        } catch (_) {
          decoded = <String, dynamic>{};
        }
        decoded['liabilityAccountUuid'] = targetLiabUuid;
        final updatedJson = jsonEncode(decoded);
        final shouldFixAccUuid =
            accUuid == null || accUuid.isEmpty || assetUuids.contains(accUuid);
        await db.customStatement(
          'UPDATE schedules SET template_json = ?, account_uuid = ?, updated_at = ? '
          'WHERE uuid = ?',
          [
            updatedJson,
            shouldFixAccUuid ? targetLiabUuid : accUuid,
            now,
            schedUuid,
          ],
        );
        schedulesAutoLinked++;
        autoLinkedScheduleNames.add(schedName);
      }
    }

    // -------------------------------------------------------------------------
    // 6. Cache invalidation & Post-Migration Integrity Audit
    // -------------------------------------------------------------------------
    final metaTables = (await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'daily_rollup_meta'",
            )
            .get())
        .length;
    if (metaTables > 0) {
      await db.customStatement(
        'UPDATE daily_rollup_meta '
        'SET needs_full_rebuild = 1, materialized_through_date = NULL '
        'WHERE id = 1',
      );
    }

    final liquidAfter = await _sumLiquidCashMinor(db);
    final liabAfter = await _sumTotalLiabilityMinor(db);

    await verifyPostMigrationIntegrity(
      db,
      liquidBeforeMinor: liquidBefore,
      liquidAfterMinor: liquidAfter,
      liabBeforeMinor: liabBefore,
      liabAfterMinor: liabAfter,
    );

    return MigrationAutoFixReport(
      accountsClassified: accountsClassified,
      creditProfilesCreated: creditProfilesCreated,
      partialSplitsMerged: partialSplitsMerged,
      linkedAllocationsCreated: linkedAllocationsCreated,
      manualAllocationsCreated: manualAllocationsCreated,
      brokenVoidLinksHealed: brokenVoidLinksHealed,
      schedulesAutoLinked: schedulesAutoLinked,
      liquidCashBeforeMinor: liquidBefore,
      liquidCashAfterMinor: liquidAfter,
      totalLiabilityBeforeMinor: liabBefore,
      totalLiabilityAfterMinor: liabAfter,
      accountClassifications: accountClassifications,
      autoLinkedScheduleNames: autoLinkedScheduleNames,
    );
  }

  /// Verifies strict post-migration invariants; throws [StateError] if any fail
  /// so the enclosing Drift upgrade transaction rolls back atomically.
  static Future<void> verifyPostMigrationIntegrity(
    AppDatabase db, {
    required int liquidBeforeMinor,
    required int liquidAfterMinor,
    required int liabBeforeMinor,
    required int liabAfterMinor,
  }) async {
    final validSubtypes = AccountSubtype.values.map((e) => "'${e.dbValue}'").join(',');
    final badSubtypes = (await db
            .customSelect(
              'SELECT COUNT(*) AS c FROM accounts '
              'WHERE deleted_at IS NULL '
              '  AND (account_subtype IS NULL OR account_subtype NOT IN ($validSubtypes))',
            )
            .getSingle())
        .read<int>('c');
    if (badSubtypes != 0) {
      throw StateError(
        'Post-migration integrity failure: $badSubtypes accounts have null/invalid account_subtype.',
      );
    }

    final missingProfiles = (await db
            .customSelect(
              "SELECT COUNT(*) AS c FROM accounts a "
              "WHERE a.deleted_at IS NULL AND a.nature = 'liability' "
              "  AND NOT EXISTS ("
              "    SELECT 1 FROM credit_profiles cp "
              "    WHERE cp.account_uuid = a.uuid AND cp.deleted_at IS NULL"
              "  )",
            )
            .getSingle())
        .read<int>('c');
    if (missingProfiles != 0) {
      throw StateError(
        'Post-migration integrity failure: $missingProfiles liability accounts missing credit_profiles.',
      );
    }

    final brokenAllocs = (await db
            .customSelect(
              "SELECT COUNT(*) AS c FROM occurrence_allocations oa "
              "WHERE oa.deleted_at IS NULL AND oa.entry_uuid IS NOT NULL "
              "  AND NOT EXISTS ("
              "    SELECT 1 FROM entries e "
              "    WHERE e.uuid = oa.entry_uuid AND e.deleted_at IS NULL AND e.status = 'posted'"
              "  )",
            )
            .getSingle())
        .read<int>('c');
    if (brokenAllocs != 0) {
      throw StateError(
        'Post-migration integrity failure: $brokenAllocs active occurrence_allocations reference missing/voided entries.',
      );
    }

    if (liquidBeforeMinor != liquidAfterMinor) {
      throw StateError(
        'Post-migration integrity failure: liquid cash delta ($liquidBeforeMinor -> $liquidAfterMinor).',
      );
    }
    if (liabBeforeMinor != liabAfterMinor) {
      throw StateError(
        'Post-migration integrity failure: total liability delta ($liabBeforeMinor -> $liabAfterMinor).',
      );
    }
  }

  static ({int principal, int interest, int fee}) _normalizeBreakdown({
    required int amountMinor,
    required int? principalMinor,
    required int? interestMinor,
    required int? feeMinor,
  }) {
    final amt = amountMinor < 0 ? 0 : amountMinor;
    var fee = (feeMinor ?? 0).clamp(0, amt);
    var interest = (interestMinor ?? 0).clamp(0, amt - fee);
    var principal = (principalMinor ?? (amt - interest - fee)).clamp(0, amt);
    final sum = principal + interest + fee;
    if (sum != amt) {
      principal = (amt - interest - fee).clamp(0, amt);
    }
    return (principal: principal, interest: interest, fee: fee);
  }

  static Future<bool> _isPostedEntry(AppDatabase db, String entryUuid) async {
    final rows = await db
        .customSelect(
          "SELECT status FROM entries WHERE uuid = ? AND deleted_at IS NULL",
          variables: [Variable.withString(entryUuid)],
        )
        .get();
    return rows.isNotEmpty && rows.first.read<String>('status') == 'posted';
  }

  static Future<bool> _insertAllocationIfMissing(
    AppDatabase db, {
    required String occurrenceUuid,
    required String? entryUuid,
    required OccurrenceAllocationKind kind,
    required int principalMinor,
    required int interestMinor,
    required int feeMinor,
    required String allocatedAt,
    required String ownerId,
    required String syncScope,
    required int now,
  }) async {
    final existing = entryUuid != null
        ? await db
            .customSelect(
              'SELECT uuid FROM occurrence_allocations '
              'WHERE occurrence_uuid = ? AND entry_uuid = ? AND deleted_at IS NULL LIMIT 1',
              variables: [
                Variable.withString(occurrenceUuid),
                Variable.withString(entryUuid),
              ],
            )
            .get()
        : await db
            .customSelect(
              "SELECT uuid FROM occurrence_allocations "
              "WHERE occurrence_uuid = ? AND entry_uuid IS NULL "
              "  AND allocation_kind = 'manual_settlement' AND deleted_at IS NULL LIMIT 1",
              variables: [Variable.withString(occurrenceUuid)],
            )
            .get();
    if (existing.isNotEmpty) return false;

    final allocUuid = newUuidV7();
    await db.customStatement(
      'INSERT INTO occurrence_allocations '
      '(uuid, owner_id, sync_seq, updated_at, deleted_at, sync_scope, '
      ' occurrence_uuid, entry_uuid, allocation_kind, principal_minor, '
      ' interest_minor, fee_minor, allocated_at) '
      'VALUES (?, ?, 0, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        allocUuid,
        ownerId,
        now,
        syncScope,
        occurrenceUuid,
        entryUuid,
        kind.dbValue,
        principalMinor,
        interestMinor,
        feeMinor,
        allocatedAt,
      ],
    );
    return true;
  }

  static Future<int> _sumLiquidCashMinor(AppDatabase db) async {
    final row = await db
        .customSelect(
          "SELECT COALESCE(SUM(p.debit_minor - p.credit_minor), 0) AS bal "
          "FROM postings p "
          "JOIN entries e ON e.uuid = p.entry_uuid "
          "JOIN accounts a ON a.uuid = p.account_uuid "
          "WHERE p.deleted_at IS NULL AND e.deleted_at IS NULL AND e.status = 'posted' "
          "  AND a.deleted_at IS NULL AND a.nature = 'asset' AND a.is_system = 0",
        )
        .getSingle();
    return row.read<int>('bal');
  }

  static Future<int> _sumTotalLiabilityMinor(AppDatabase db) async {
    final row = await db
        .customSelect(
          "SELECT COALESCE(SUM(p.credit_minor - p.debit_minor), 0) AS bal "
          "FROM postings p "
          "JOIN entries e ON e.uuid = p.entry_uuid "
          "JOIN accounts a ON a.uuid = p.account_uuid "
          "WHERE p.deleted_at IS NULL AND e.deleted_at IS NULL AND e.status = 'posted' "
          "  AND a.deleted_at IS NULL AND a.nature = 'liability' AND a.is_system = 0",
        )
        .getSingle();
    return row.read<int>('bal');
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}
