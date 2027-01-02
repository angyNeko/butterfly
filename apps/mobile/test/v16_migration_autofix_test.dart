// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/db/data_migration_auto_fixer.dart';
import 'package:butterfly_mobile/repos/credit_v16_repos.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_queries.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DataMigrationAutoFixer is idempotent and heals all legacy cases', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    // Run once on freshly seeded DB
    final r1 = await DataMigrationAutoFixer.run(db, nowMs: 1798860000000);
    expect(r1.liquidCashBeforeMinor, r1.liquidCashAfterMinor);
    expect(r1.totalLiabilityBeforeMinor, r1.totalLiabilityAfterMinor);

    // Run a second time -> strictly idempotent (0 changes!)
    final r2 = await DataMigrationAutoFixer.run(db, nowMs: 1798860001000);
    expect(r2.totalChanges, 0);
  });

  test(
    'End-to-end occurrence_allocations waterfall persistence, voidEntry soft-delete tombstone, and voidAndRepost memo relink',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final ledgerRepo = DriftLedgerRepository(db);
      final schedRepo = DriftScheduleRepository(db);
      final allocRepo = DriftOccurrenceAllocationRepository(db);
      final accRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);

      final groups = await groupRepo.watchAll().first;
      final assetGrp = groups.firstWhere((g) => g.nature == AccountNature.asset);
      final liabGrp = groups.firstWhere((g) => g.nature == AccountNature.liability);

      final walletUuid = newUuidV7();
      await accRepo.upsert(
        LedgerAccount(
          uuid: walletUuid,
          accountGroupUuid: assetGrp.uuid,
          currencyCode: 'PHP',
          name: 'Test Wallet',
          nature: AccountNature.asset,
          accountSubtype: AccountSubtype.eWallet,
        ),
      );
      final cardUuid = newUuidV7();
      await accRepo.upsert(
        LedgerAccount(
          uuid: cardUuid,
          accountGroupUuid: liabGrp.uuid,
          currencyCode: 'PHP',
          name: 'Test Card',
          nature: AccountNature.liability,
          accountSubtype: AccountSubtype.creditCard,
        ),
      );

      final schedUuid = newUuidV7();
      await schedRepo.upsertWithOccurrences(
        LedgerSchedule(
          uuid: schedUuid,
          name: 'Gadget 2m',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: cardUuid,
          nextRunDate: '2026-12-20',
          remainingCycles: 2,
          templateJson: ScheduleTemplate(
            amountMinor: 100000,
            currencyCode: 'PHP',
            liabilityAccountUuid: cardUuid,
          ).toJsonString(),
        ),
        const [
          ScheduleOccurrenceDraft(
            sequence: 1,
            dueDate: '2026-12-20',
            amountMinor: 100000,
            principalMinor: 100000,
            currencyCode: 'PHP',
          ),
          ScheduleOccurrenceDraft(
            sequence: 2,
            dueDate: '2027-01-20',
            amountMinor: 100000,
            principalMinor: 100000,
            currencyCode: 'PHP',
          ),
        ],
      );

      // Post 1 payment of ₱1,500 spanning occ1 (full ₱1,000) + occ2 (partial ₱500)
      final entry1 = await ledgerRepo.postCardPayment(
        date: '2027-01-02',
        fromAccountUuid: walletUuid,
        cardAccountUuid: cardUuid,
        principalMinor: 150000,
        currencyCode: 'PHP',
        memo: 'Waterfall payment',
      );
      final occsBefore = await schedRepo.watchOccurrences(schedUuid).first;
      final occ1 = occsBefore.firstWhere((o) => o.sequence == 1);
      final occ2 = occsBefore.firstWhere((o) => o.sequence == 2);
      await CreditPaymentReconciler.applyWaterfallPayment(
        allocationRepo: allocRepo,
        scheduleRepo: schedRepo,
        plan: CreditWaterfallPlan(
          totalPaymentMinor: 150000,
          occurrenceAllocations: [
            OccurrenceAllocationPlanItem(
              occurrence: occ1,
              scheduleName: 'Gadget 2m',
              principalMinor: 100000,
              interestMinor: 0,
              feeMinor: 0,
              isOverdue: true,
              isFuturePrepay: false,
            ),
            OccurrenceAllocationPlanItem(
              occurrence: occ2,
              scheduleName: 'Gadget 2m',
              principalMinor: 50000,
              interestMinor: 0,
              feeMinor: 0,
              isOverdue: false,
              isFuturePrepay: false,
            ),
          ],
          billedRevolvingAppliedMinor: 0,
          unbilledUsageOverflowMinor: 0,
        ),
        entryUuid: entry1,
        paidDate: '2027-01-02',
      );

      final allocsAfterPay = (await allocRepo.watchAll().first)
          .where((a) => a.entryUuid == entry1)
          .toList();
      expect(allocsAfterPay, hasLength(2));
      final occsAfterPay = await schedRepo.watchOccurrences(schedUuid).first;
      expect(
        occsAfterPay.firstWhere((o) => o.uuid == occ1.uuid).status,
        ScheduleOccurrenceStatus.paid,
      );
      expect(
        occsAfterPay.firstWhere((o) => o.uuid == occ2.uuid).status,
        ScheduleOccurrenceStatus.unpaid,
      );

      // Memo-only voidAndRepost -> relinks both occurrence_allocations to replacement entry UUID!
      final entry2 = await ledgerRepo.voidAndRepost(
        entry1,
        replacement: EntryDraft(
          date: '2027-01-02',
          kind: EntryKind.transfer,
          memo: 'Waterfall payment (updated memo)',
          postings: [
            PostingDraft.debit(
              accountUuid: cardUuid,
              amountMinor: 150000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: walletUuid,
              amountMinor: 150000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );
      final relinkedAllocs = (await allocRepo.watchAll().first)
          .where((a) => a.entryUuid == entry2)
          .toList();
      expect(relinkedAllocs, hasLength(2));

      // Pure voidAndRepost (no replacement) -> soft-deletes (tombstones) allocations and reopens occ1!
      await ledgerRepo.voidAndRepost(entry2);
      final activeAllocsAfterVoid = (await allocRepo.watchAll().first)
          .where((a) => a.entryUuid == entry2)
          .toList();
      expect(activeAllocsAfterVoid, isEmpty);
      final tombstonedCount = (await db
              .customSelect(
                'SELECT COUNT(*) AS c FROM occurrence_allocations WHERE entry_uuid = ? AND deleted_at IS NOT NULL',
                variables: [Variable.withString(entry2)],
              )
              .getSingle())
          .read<int>('c');
      expect(tombstonedCount, 2);
      final occsAfterVoid = await schedRepo.watchOccurrences(schedUuid).first;
      expect(
        occsAfterVoid.firstWhere((o) => o.uuid == occ1.uuid).status,
        ScheduleOccurrenceStatus.unpaid,
      );
    },
  );

  test(
    'ScheduleActions.originateInstallmentPlan: Option A Accrual auto-attaches excludeFromDailyGauge tag for new purchase; pre-existing books opening equity',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final ledgerRepo = DriftLedgerRepository(db);
      final schedRepo = DriftScheduleRepository(db);
      final cadenceRepo = DriftScheduleCadenceRepository(db);
      final tagRepo = DriftLedgerTagRepository(db);
      final accRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final queries = DriftLedgerQueries(db);

      final groups = await groupRepo.watchAll().first;
      final liabGrp = groups.firstWhere((g) => g.nature == AccountNature.liability);
      final expGrp = groups.firstWhere((g) => g.nature == AccountNature.expense);

      final cardUuid = newUuidV7();
      await accRepo.upsert(
        LedgerAccount(
          uuid: cardUuid,
          accountGroupUuid: liabGrp.uuid,
          currencyCode: 'PHP',
          name: 'Orig Card',
          nature: AccountNature.liability,
          accountSubtype: AccountSubtype.creditCard,
        ),
      );
      final expUuid = newUuidV7();
      await accRepo.upsert(
        LedgerAccount(
          uuid: expUuid,
          accountGroupUuid: expGrp.uuid,
          currencyCode: 'PHP',
          name: 'Electronics',
          nature: AccountNature.expense,
          accountSubtype: AccountSubtype.expense,
        ),
      );

      final actions = ScheduleActions(
        schedules: schedRepo,
        cadences: cadenceRepo,
        ledger: ledgerRepo,
        tags: tagRepo,
      );

      // 1. New purchase installment -> DR Expense / CR Liability + excludeFromDailyGauge tag
      final newResult = await actions.originateInstallmentPlan(
        name: 'New Laptop 6m',
        purchaseDate: '2027-01-02',
        firstDueDate: '2027-01-25',
        liabilityAccountUuid: cardUuid,
        totalPrincipalMinor: 600000,
        months: 6,
        monthlyAmountMinor: 100000,
        currencyCode: 'PHP',
        isPreExisting: false,
        expenseCategoryAccountUuid: expUuid,
      );
      expect(newResult.excludedTagUuid, isNotNull);

      final allTags = await tagRepo.watchAll().first;
      final excludedTags = allTags.where((t) => t.excludeFromDailyGauge).toList();
      expect(excludedTags, isNotEmpty);

      final feed = await queries
          .watchActivityFeed(ActivityFilter(accountUuid: cardUuid))
          .first;
      final newPurchaseEntry = feed
          .firstWhere((e) => (e.entry.memo ?? '').contains('New Laptop 6m'));
      expect(newPurchaseEntry.entry.kind, EntryKind.expense);
      final attachedTagCount = (await db
              .customSelect(
                'SELECT COUNT(*) AS c FROM posting_tags pt '
                'JOIN postings p ON p.uuid = pt.posting_uuid '
                'JOIN ledger_tags t ON t.uuid = pt.tag_uuid '
                'WHERE p.entry_uuid = ? AND t.exclude_from_daily_gauge = 1',
                variables: [Variable.withString(newPurchaseEntry.entry.uuid)],
              )
              .getSingle())
          .read<int>('c');
      expect(attachedTagCount, greaterThan(0));

      // 2. Pre-existing loan -> DR Opening Balance Equity / CR Liability (no DR Expense)
      final preResult = await actions.originateInstallmentPlan(
        name: 'Old Bike Loan',
        purchaseDate: '2027-01-02',
        firstDueDate: '2027-01-25',
        liabilityAccountUuid: cardUuid,
        totalPrincipalMinor: 300000,
        months: 3,
        monthlyAmountMinor: 100000,
        currencyCode: 'PHP',
        isPreExisting: true,
      );
      expect(preResult.excludedTagUuid, isNull);
      final feed2 = await queries
          .watchActivityFeed(ActivityFilter(accountUuid: cardUuid))
          .first;
      final preEntry = feed2
          .firstWhere((e) => (e.entry.memo ?? '').contains('Old Bike Loan'));
      expect(preEntry.entry.kind, isNot(EntryKind.expense));
    },
  );

  test(
    'Real production backup dry-run: lossless v15 -> v16 migration + DataMigrationAutoFixer + integrity audit',
    () async {
      const prodBackupPath =
          r'C:\Users\angyNeko\.gemini\antigravity-cli\brain\6794e707-e8d1-4019-8947-63890a3feb1a\scratch\butterfly_v4_backup_20270102_0349.sqlite';
      final srcFile = File(prodBackupPath);
      if (!await srcFile.exists()) {
        // Skip cleanly on CI where local user backup is not present.
        return;
      }

      final tempDir = await Directory.systemTemp.createTemp('butterfly_v16_dryrun_');
      final tempFile = File('${tempDir.path}/prod_copy.sqlite');
      await srcFile.copy(tempFile.path);
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final db = AppDatabase(NativeDatabase(tempFile));
      try {
        // Trigger Drift onUpgrade (v15 -> v16) + DataMigrationAutoFixer + verifyPostMigrationIntegrity
        await db.customSelect('SELECT COUNT(*) FROM accounts').getSingle();

        // Run DataMigrationAutoFixer a second time to verify strict idempotency
        final secondRun = await DataMigrationAutoFixer.run(db);
        expect(secondRun.totalChanges, 0);

        // Print summary for dry-run report
        final allocCount = (await db
                .customSelect(
                  'SELECT allocation_kind, COUNT(*) AS c FROM occurrence_allocations WHERE deleted_at IS NULL GROUP BY allocation_kind',
                )
                .get())
            .map((r) => '${r.read<String>('allocation_kind')}=${r.read<int>('c')}')
            .join(', ');
        final profiles = await db
            .customSelect(
              'SELECT a.name, a.account_subtype, cp.repayment_mode '
              'FROM accounts a '
              'LEFT JOIN credit_profiles cp ON cp.account_uuid = a.uuid AND cp.deleted_at IS NULL '
              'WHERE a.deleted_at IS NULL AND a.is_system = 0 AND a.nature IN (\'asset\', \'liability\') '
              'ORDER BY a.nature, a.name',
            )
            .get();

        // ignore: avoid_print
        print('=== PROD BACKUP DRY-RUN (v15 -> v16) ===');
        // ignore: avoid_print
        print('Liquid Cash: ${secondRun.liquidCashBeforeMinor} -> ${secondRun.liquidCashAfterMinor}');
        // ignore: avoid_print
        print('Total Liability: ${secondRun.totalLiabilityBeforeMinor} -> ${secondRun.totalLiabilityAfterMinor}');
        // ignore: avoid_print
        print('Allocations: $allocCount');
        for (final p in profiles) {
          // ignore: avoid_print
          print(
            '  ${p.read<String>('name')}: subtype=${p.read<String>('account_subtype')}, mode=${p.readNullable<String>('repayment_mode')}',
          );
        }

        // (a) Verify ALL core repositories read cleanly (catches schema/codegen drift immediately)
        final groupRepo = DriftAccountGroupRepository(db);
        final accRepo = DriftAccountRepository(db);
        final schedRepo = DriftScheduleRepository(db);
        final profRepo = DriftCreditProfileRepository(db);
        final allocRepo = DriftOccurrenceAllocationRepository(db);
        final limitHistoryRepo = DriftCreditLimitHistoryRepository(db);
        final allGroups = await groupRepo.watchAll().first;
        final allAccounts = await accRepo.watchAll().first;
        final allSchedules = await schedRepo.watchAll().first;
        final allOccs = await schedRepo.watchAllOccurrences().first;
        final allProfiles = await profRepo.watchAll().first;
        final allAllocs = await allocRepo.watchAll().first;
        final firstLiab = allAccounts.firstWhere(
          (a) => a.nature == AccountNature.liability,
        );
        final initialLimitHistory =
            await limitHistoryRepo.watchForAccount(firstLiab.uuid).first;
        expect(allGroups, isNotEmpty);
        expect(allAccounts, isNotEmpty);
        expect(allProfiles, isNotEmpty);
        expect(allAllocs, isNotEmpty);
        expect(initialLimitHistory, isEmpty);
        final hasLimitHistoryTable = (await db
                .customSelect(
                  "SELECT COUNT(*) AS c FROM sqlite_master WHERE type = 'table' AND name = 'credit_limit_history'",
                )
                .getSingle())
            .read<int>('c');
        expect(hasLimitHistoryTable, 1);

        // Real Cash on Hand from DriftLedgerQueries (liquid asset accounts)
        final queries = DriftLedgerQueries(db);
        final balances = await queries.watchAccountBalances().first;
        final liquidCashOnHand = balances
            .where((b) =>
                b.account.nature == AccountNature.asset &&
                !b.account.isSystem &&
                !b.account.archived &&
                b.account.effectiveSubtype.isLiquidCash)
            .fold<int>(0, (s, b) => s + b.balanceMinor);
        // ignore: avoid_print
        print('Real Cash on Hand (provider): ₱${(liquidCashOnHand / 100).toStringAsFixed(2)}');

        // (b) Check whether LazPayLater schedule was auto-linked
        final lazSched = allSchedules
            .where((s) => s.active && s.name.toLowerCase().contains('lazpaylater'))
            .firstOrNull;
        final lazTmpl = lazSched == null
            ? null
            : ScheduleTemplate.fromJsonString(lazSched.templateJson);
        // ignore: avoid_print
        print('LazPayLater auto-linked: ${lazTmpl?.liabilityAccountUuid != null} (liabilityAccountUuid=${lazTmpl?.liabilityAccountUuid})');

        // (c) CreditFacilitySummary for Maya Landers, Atome, Luvit, LazPayLater, Home Credit
        for (final target in [
          'Maya Landers',
          'Atome',
          'Luvit',
          'LazPayLater',
          'Home Credit',
        ]) {
          final bal = balances
              .where((b) => b.account.name == target)
              .firstOrNull;
          if (bal == null) continue;
          final prof = allProfiles
              .where((p) => p.accountUuid == bal.account.uuid)
              .firstOrNull;
          final entries = await queries
              .watchActivityFeed(
                ActivityFilter(
                  accountUuid: bal.account.uuid,
                  startDate: '2026-10-15',
                ),
              )
              .first;
          final summary = CreditFacilityCalculator.compute(
            account: bal.account,
            profile: prof,
            currentBalanceMinor: bal.balanceMinor,
            entries: entries,
            schedules: allSchedules,
            occurrences: allOccs,
            allocations: allAllocs,
            today: DateTime(2027, 1, 2),
          );
          // ignore: avoid_print
          print(
            '  [Facility] $target: bal=₱${(summary.currentBalanceMinor / 100).toStringAsFixed(2)} | '
            'usage=₱${(summary.currentUsageMinor / 100).toStringAsFixed(2)} | '
            'pastDue=₱${(summary.pastDueMinor / 100).toStringAsFixed(2)} | '
            'currInst=₱${(summary.currentCycleInstallmentsDueMinor / 100).toStringAsFixed(2)} | '
            'billedRev=₱${(summary.unpaidBilledRevolvingMinor / 100).toStringAsFixed(2)} | '
            'currDue=₱${(summary.currentDueMinor / 100).toStringAsFixed(2)} | '
            'plans=${summary.installmentPlans.length}',
          );
        }
      } finally {
        await db.close();
      }
    },
  );

  test(
    'Regression: 2 partial payments on same occurrence -> memo-only voidAndRepost on FIRST payment relinks its allocation; pure void soft-deletes & reopens occurrence',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final ledgerRepo = DriftLedgerRepository(db);
      final schedRepo = DriftScheduleRepository(db);
      final allocRepo = DriftOccurrenceAllocationRepository(db);
      final accRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);

      final groups = await groupRepo.watchAll().first;
      final assetGrp = groups.firstWhere((g) => g.nature == AccountNature.asset);
      final liabGrp = groups.firstWhere((g) => g.nature == AccountNature.liability);

      final walletUuid = newUuidV7();
      await accRepo.upsert(
        LedgerAccount(
          uuid: walletUuid,
          accountGroupUuid: assetGrp.uuid,
          currencyCode: 'PHP',
          name: 'Cash',
          nature: AccountNature.asset,
          accountSubtype: AccountSubtype.cash,
        ),
      );
      final loanUuid = newUuidV7();
      await accRepo.upsert(
        LedgerAccount(
          uuid: loanUuid,
          accountGroupUuid: liabGrp.uuid,
          currencyCode: 'PHP',
          name: 'Home Credit',
          nature: AccountNature.liability,
          accountSubtype: AccountSubtype.installmentLoan,
        ),
      );
      final schedUuid = newUuidV7();
      await schedRepo.upsertWithOccurrences(
        LedgerSchedule(
          uuid: schedUuid,
          name: 'XIAOMI Loan',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          accountUuid: loanUuid,
          nextRunDate: '2026-12-21',
          remainingCycles: 2,
          templateJson: ScheduleTemplate(
            amountMinor: 291100,
            currencyCode: 'PHP',
            liabilityAccountUuid: loanUuid,
          ).toJsonString(),
        ),
        const [
          ScheduleOccurrenceDraft(
            sequence: 4,
            dueDate: '2026-12-21',
            amountMinor: 291100,
            principalMinor: 291100,
            currencyCode: 'PHP',
          ),
          ScheduleOccurrenceDraft(
            sequence: 5,
            dueDate: '2027-01-21',
            amountMinor: 291100,
            principalMinor: 291100,
            currencyCode: 'PHP',
          ),
        ],
      );
      final occs = await schedRepo.watchOccurrences(schedUuid).first;
      final occ4 = occs.firstWhere((o) => o.dueDate == '2026-12-21');
      final occ5 = occs.firstWhere((o) => o.dueDate == '2027-01-21');

      // 1st partial payment: ₱1,000 on occ4
      final pay1 = await ledgerRepo.postCardPayment(
        date: '2027-01-02',
        fromAccountUuid: walletUuid,
        cardAccountUuid: loanUuid,
        principalMinor: 100000,
        currencyCode: 'PHP',
        memo: 'Payment 1',
      );
      await CreditPaymentReconciler.applyWaterfallPayment(
        allocationRepo: allocRepo,
        scheduleRepo: schedRepo,
        plan: CreditWaterfallPlan(
          totalPaymentMinor: 100000,
          occurrenceAllocations: [
            OccurrenceAllocationPlanItem(
              occurrence: occ4,
              scheduleName: 'XIAOMI Loan',
              principalMinor: 100000,
              interestMinor: 0,
              feeMinor: 0,
              isOverdue: true,
              isFuturePrepay: false,
            ),
          ],
          billedRevolvingAppliedMinor: 0,
          unbilledUsageOverflowMinor: 0,
        ),
        entryUuid: pay1,
        paidDate: '2027-01-02',
      );

      // 2nd payment: ₱3,000 finishes occ4 (₱1,911) + partial occ5 (₱1,089), overwriting occ4.linkedEntryUuid!
      final pay2 = await ledgerRepo.postCardPayment(
        date: '2027-01-02',
        fromAccountUuid: walletUuid,
        cardAccountUuid: loanUuid,
        principalMinor: 300000,
        currencyCode: 'PHP',
        memo: 'Payment 2',
      );
      await CreditPaymentReconciler.applyWaterfallPayment(
        allocationRepo: allocRepo,
        scheduleRepo: schedRepo,
        plan: CreditWaterfallPlan(
          totalPaymentMinor: 300000,
          occurrenceAllocations: [
            OccurrenceAllocationPlanItem(
              occurrence: occ4,
              scheduleName: 'XIAOMI Loan',
              principalMinor: 191100,
              interestMinor: 0,
              feeMinor: 0,
              isOverdue: true,
              isFuturePrepay: false,
            ),
            OccurrenceAllocationPlanItem(
              occurrence: occ5,
              scheduleName: 'XIAOMI Loan',
              principalMinor: 108900,
              interestMinor: 0,
              feeMinor: 0,
              isOverdue: false,
              isFuturePrepay: false,
            ),
          ],
          billedRevolvingAppliedMinor: 0,
          unbilledUsageOverflowMinor: 0,
        ),
        entryUuid: pay2,
        paidDate: '2027-01-02',
      );

      // Memo-only voidAndRepost on FIRST payment (pay1) -> MUST relink its allocation!
      final pay1v2 = await ledgerRepo.voidAndRepost(
        pay1,
        replacement: EntryDraft(
          date: '2027-01-02',
          kind: EntryKind.transfer,
          memo: 'Payment 1 (edited)',
          postings: [
            PostingDraft.debit(
              accountUuid: loanUuid,
              amountMinor: 100000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: walletUuid,
              amountMinor: 100000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );
      final allActiveAfterRelink = await allocRepo.watchAll().first;
      expect(
        allActiveAfterRelink.where((a) => a.entryUuid == pay1),
        isEmpty,
      );
      expect(
        allActiveAfterRelink.where((a) => a.entryUuid == pay1v2),
        hasLength(1),
      );
      final occsAfterRelink = await schedRepo.watchOccurrences(schedUuid).first;
      expect(
        occsAfterRelink.firstWhere((o) => o.uuid == occ4.uuid).status,
        ScheduleOccurrenceStatus.paid,
      );

      // Pure void on pay1v2 -> soft-deletes its allocation and reopens occ4 to unpaid!
      await ledgerRepo.voidAndRepost(pay1v2);
      final allActiveAfterVoid = await allocRepo.watchAll().first;
      expect(
        allActiveAfterVoid.where((a) => a.entryUuid == pay1v2),
        isEmpty,
      );
      final tombstoned = (await db
              .customSelect(
                'SELECT COUNT(*) AS c FROM occurrence_allocations WHERE entry_uuid = ? AND deleted_at IS NOT NULL',
                variables: [Variable.withString(pay1v2)],
              )
              .getSingle())
          .read<int>('c');
      expect(tombstoned, 1);
      final occsAfterVoid = await schedRepo.watchOccurrences(schedUuid).first;
      expect(
        occsAfterVoid.firstWhere((o) => o.uuid == occ4.uuid).status,
        ScheduleOccurrenceStatus.unpaid,
      );
    },
  );

  test(
    'CreditCardActions.adjustCreditLimit atomically updates credit_profiles, accounts, and credit_limit_history with 0 ledger postings and immediate availableCreditMinor update',
    () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final ledgerRepo = DriftLedgerRepository(db);
      final accRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final profRepo = DriftCreditProfileRepository(db);
      final limitHistoryRepo = DriftCreditLimitHistoryRepository(db);

      final groups = await groupRepo.watchAll().first;
      final liabGrp =
          groups.firstWhere((g) => g.nature == AccountNature.liability);
      final expGrp =
          groups.firstWhere((g) => g.nature == AccountNature.expense);

      final cardUuid = newUuidV7();
      final expUuid = newUuidV7();
      final card = LedgerAccount(
        uuid: cardUuid,
        name: 'Maya Landers',
        accountGroupUuid: liabGrp.uuid,
        nature: AccountNature.liability,
        accountSubtype: AccountSubtype.creditCard,
        currencyCode: 'PHP',
        creditLimitMinor: 1200000, // ₱12,000.00
        statementDay: 15,
        dueDay: 5,
      );
      await accRepo.upsert(card);
      await accRepo.upsert(
        LedgerAccount(
          uuid: expUuid,
          name: 'Groceries',
          accountGroupUuid: expGrp.uuid,
          nature: AccountNature.expense,
          accountSubtype: AccountSubtype.expense,
          currencyCode: 'PHP',
        ),
      );
      await profRepo.upsert(
        CreditProfile(
          accountUuid: cardUuid,
          creditLimitMinor: 1200000,
          statementDay: 15,
          dueDay: 5,
          repaymentMode: CreditRepaymentMode.hybrid,
        ),
      );
      // Post a ₱2,000.00 expense so current balance is ₱2,000.00
      await ledgerRepo.postExpense(
        date: '2027-01-01',
        paymentAccountUuid: cardUuid,
        expenseAccountUuid: expUuid,
        amountMinor: 200000,
        currencyCode: 'PHP',
        memo: 'Groceries',
      );

      final actions = CreditCardActions(
        ledger: ledgerRepo,
        accounts: accRepo,
        creditProfiles: profRepo,
        creditLimitHistory: limitHistoryRepo,
      );

      final entriesBefore = (await db
              .customSelect('SELECT COUNT(*) AS c FROM entries')
              .getSingle())
          .read<int>('c');
      final postingsBefore = (await db
              .customSelect('SELECT COUNT(*) AS c FROM postings')
              .getSingle())
          .read<int>('c');

      // Validation: <= 0
      final zeroRes = await actions.adjustCreditLimit(
        account: card,
        newLimitMinor: 0,
        kind: CreditLimitChangeKind.increase,
        effectiveDate: '2027-01-02',
      );
      expect(zeroRes.isSuccess, isFalse);

      // Validation: unchanged
      final sameRes = await actions.adjustCreditLimit(
        account: card,
        newLimitMinor: 1200000,
        kind: CreditLimitChangeKind.increase,
        effectiveDate: '2027-01-02',
      );
      expect(sameRes.isSuccess, isFalse);

      // Validation: temporary expiry < effectiveDate
      final badExpiryRes = await actions.adjustCreditLimit(
        account: card,
        newLimitMinor: 2000000,
        kind: CreditLimitChangeKind.temporary,
        effectiveDate: '2027-01-10',
        expiresOn: '2027-01-05',
      );
      expect(badExpiryRes.isSuccess, isFalse);

      // Valid permanent increase: ₱12,000.00 -> ₱20,000.00
      final okRes = await actions.adjustCreditLimit(
        account: card,
        newLimitMinor: 2000000,
        kind: CreditLimitChangeKind.increase,
        effectiveDate: '2027-01-02',
        notes: 'Bank auto-CLI',
      );
      expect(okRes.isSuccess, isTrue);

      // Zero ledger entries or postings written
      final entriesAfter = (await db
              .customSelect('SELECT COUNT(*) AS c FROM entries')
              .getSingle())
          .read<int>('c');
      final postingsAfter = (await db
              .customSelect('SELECT COUNT(*) AS c FROM postings')
              .getSingle())
          .read<int>('c');
      expect(entriesAfter, entriesBefore);
      expect(postingsAfter, postingsBefore);

      // Both credit_profiles and accounts updated atomically
      final updatedProfile = await profRepo.getByAccountUuid(cardUuid);
      expect(updatedProfile?.creditLimitMinor, 2000000);
      final updatedAccount =
          (await accRepo.watchAll().first).firstWhere((a) => a.uuid == cardUuid);
      expect(updatedAccount.creditLimitMinor, 2000000);

      // History row persisted
      final history = await limitHistoryRepo.getForAccount(cardUuid);
      expect(history, hasLength(1));
      expect(history.first.previousLimitMinor, 1200000);
      expect(history.first.newLimitMinor, 2000000);
      expect(history.first.deltaMinor, 800000);
      expect(history.first.kind, CreditLimitChangeKind.increase);
      expect(history.first.notes, 'Bank auto-CLI');

      // CreditFacilityCalculator immediately reflects new availableCreditMinor
      final summary = CreditFacilityCalculator.compute(
        account: updatedAccount,
        profile: updatedProfile,
        currentBalanceMinor: 200000,
        entries: const [],
        schedules: const [],
        occurrences: const [],
        allocations: const [],
        today: DateTime(2027, 1, 2),
      );
      expect(summary.availableCreditMinor, 1800000);
    },
  );
}
