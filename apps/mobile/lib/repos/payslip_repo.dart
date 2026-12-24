// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';
import '../db/seeder.dart';
import '../db/syncable.dart';

/// Drift-backed implementation of [PayslipRepository] bridging the two-stage
/// salary -> payslip lifecycle with [LedgerRepository]'s immutable double-entry
/// journal.
class DriftPayslipRepository implements PayslipRepository {
  final AppDatabase db;
  final LedgerRepository ledgerRepo;
  final StagedEventRepository? stagedEventRepo;

  const DriftPayslipRepository({
    required this.db,
    required this.ledgerRepo,
    this.stagedEventRepo,
  });

  PayslipRecord _fromRow(PayslipRow row) => PayslipRecord(
        uuid: row.uuid,
        paydayDate: row.paydayDate,
        payslipReceivedDate: row.payslipReceivedDate,
        periodLabel: row.periodLabel,
        employerName: row.employerName,
        status: PayslipStatus.fromDbValue(row.status),
        depositAccountUuid: row.depositAccountUuid,
        netPayMinor: row.netPayMinor,
        currencyCode: row.currencyCode,
        linkedEntryUuid: row.linkedEntryUuid,
        attachmentUuid: row.attachmentUuid,
        lines: PayslipLineItem.decodeList(row.linesJson),
        employerGrossYtdMinor: row.employerGrossYtdMinor,
        employerTaxWithheldYtdMinor: row.employerTaxWithheldYtdMinor,
        notes: row.notes,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Stream<List<PayslipRecord>> watchAll({int? year}) {
    final query = db.select(db.payslips)
      ..where((t) {
        final notDeleted = t.deletedAt.isNull();
        if (year == null) return notDeleted;
        return notDeleted &
            t.paydayDate.isBiggerOrEqualValue('$year-01-01') &
            t.paydayDate.isSmallerOrEqualValue('$year-12-31');
      })
      ..orderBy([
        (t) => OrderingTerm.desc(t.paydayDate),
        (t) => OrderingTerm.desc(t.updatedAt),
      ]);
    return query.watch().map(
          (rows) => rows.map(_fromRow).toList(growable: false),
        );
  }

  @override
  Future<PayslipRecord?> getByUuid(String uuid) async {
    final row = await (db.select(db.payslips)
          ..where((t) => t.uuid.equals(uuid) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  @override
  Future<PayslipRecord?> getByLinkedEntryUuid(String entryUuid) async {
    final row = await (db.select(db.payslips)
          ..where(
            (t) =>
                t.linkedEntryUuid.equals(entryUuid) & t.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  Future<({
    String grossSalary,
    String allowances,
    String withholdingTax,
    String compiledStatutory,
    String otherDeduction,
  })> _resolveFallbackAccounts() async {
    await ensureCompiledStatutoryAccount(db);
    final all = await (db.select(db.accounts)
          ..where((t) => t.deletedAt.isNull() & t.archived.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();

    final incomes = all
        .where((a) => a.nature == AccountNature.income.dbValue && !a.isSystem)
        .toList();
    final expenses = all
        .where((a) => a.nature == AccountNature.expense.dbValue && !a.isSystem)
        .toList();

    final gross = incomes
            .where((a) => a.taxTag == TaxTag.taxableIncome.dbValue)
            .firstOrNull ??
        incomes.firstOrNull;
    final allowances = incomes
            .where((a) => a.taxTag == TaxTag.nonTaxableIncome.dbValue)
            .firstOrNull ??
        gross;
    final wtax = expenses
            .where((a) => a.taxTag == TaxTag.withholdingTax.dbValue)
            .firstOrNull ??
        expenses.firstOrNull;
    final compiledStat =
        expenses.where((a) => a.code == '5915').firstOrNull ??
            expenses
                .where((a) => a.taxTag == TaxTag.statutory.dbValue)
                .firstOrNull ??
            expenses.firstOrNull;
    final otherDed = expenses
            .where(
              (a) =>
                  a.taxTag == TaxTag.none.dbValue &&
                  a.name.toLowerCase().contains('other'),
            )
            .firstOrNull ??
        expenses
            .where((a) => a.taxTag == TaxTag.none.dbValue)
            .firstOrNull ??
        wtax;

    if (gross == null ||
        allowances == null ||
        wtax == null ||
        compiledStat == null ||
        otherDed == null) {
      throw const InvalidPostingException(
        'Missing required income/expense accounts to record a payslip.',
      );
    }

    return (
      grossSalary: gross.uuid,
      allowances: allowances.uuid,
      withholdingTax: wtax.uuid,
      compiledStatutory: compiledStat.uuid,
      otherDeduction: otherDed.uuid,
    );
  }

  Future<List<String>> _resolveStatutoryTagUuids() async {
    final tags = await (db.select(db.ledgerTags)
          ..where((t) => t.deletedAt.isNull() & t.active.equals(true)))
        .get();
    final stat = tags
        .where((t) => t.name.toLowerCase() == 'statutory')
        .firstOrNull;
    return stat == null ? const [] : [stat.uuid];
  }

  Future<String> _resolveOpeningEquityAccountUuid() async {
    final row = await (db.select(db.accounts)
          ..where(
            (t) =>
                t.code.equals(SystemAccountCodes.openingBalanceEquity) &
                t.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    if (row == null) {
      throw const InvalidPostingException(
        'Missing system opening-balance equity account.',
      );
    }
    return row.uuid;
  }

  @override
  Future<String> recordProvisionalSalary({
    required String paydayDate,
    required String depositAccountUuid,
    required int netPayMinor,
    required String currencyCode,
    String? periodLabel,
    String? employerName,
    String? existingEntryUuid,
    String? notes,
    bool affectWalletBalance = true,
  }) async {
    if (netPayMinor <= 0) {
      throw const InvalidPostingException(
        'Salary deposit amount must be positive.',
      );
    }
    final currency = currencyCode.toUpperCase();
    final cleanPeriod = _cleanOptional(periodLabel);
    final cleanEmployer = _cleanOptional(employerName);
    final cleanNotes = _cleanOptional(notes);

    return db.transaction(() async {
      String linkedEntryUuid;
      if (existingEntryUuid != null && existingEntryUuid.isNotEmpty) {
        final existingEntry = await (db.select(db.entries)
              ..where(
                (t) =>
                    t.uuid.equals(existingEntryUuid) & t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
        if (existingEntry == null) {
          throw const InvalidPostingException(
            'Selected deposit entry no longer exists.',
          );
        }
        linkedEntryUuid = existingEntry.uuid;
      } else {
        final fallbacks = await _resolveFallbackAccounts();
        final netDebitAccountUuid = affectWalletBalance
            ? depositAccountUuid
            : await _resolveOpeningEquityAccountUuid();
        final memoParts = <String>[
          'Salary (Pending Payslip)',
          ?cleanPeriod,
          ?cleanEmployer,
        ];
        linkedEntryUuid = await ledgerRepo.postEntry(
          EntryDraft(
            date: paydayDate,
            kind: EntryKind.income,
            memo: memoParts.join(' · '),
            postings: [
              PostingDraft.debit(
                accountUuid: netDebitAccountUuid,
                amountMinor: netPayMinor,
                currencyCode: currency,
              ),
              PostingDraft.credit(
                accountUuid: fallbacks.grossSalary,
                amountMinor: netPayMinor,
                currencyCode: currency,
              ),
            ],
          ),
        );
      }

      final id = newUuidV7();
      final now = nowEpochMs();
      await db.into(db.payslips).insert(
            PayslipsCompanion.insert(
              uuid: id,
              paydayDate: paydayDate,
              payslipReceivedDate: const Value(null),
              periodLabel: Value(cleanPeriod),
              employerName: Value(cleanEmployer),
              status: Value(PayslipStatus.pendingPayslip.dbValue),
              depositAccountUuid: depositAccountUuid,
              netPayMinor: netPayMinor,
              currencyCode: currency,
              linkedEntryUuid: Value(linkedEntryUuid),
              linesJson: const Value('[]'),
              notes: Value(cleanNotes),
              updatedAt: now,
            ),
          );
      return id;
    });
  }

  @override
  Future<String> saveCompletedPayslip({
    String? payslipUuid,
    required String paydayDate,
    required String payslipReceivedDate,
    required String depositAccountUuid,
    required int netPayMinor,
    required String currencyCode,
    required List<PayslipLineItem> lines,
    String? periodLabel,
    String? employerName,
    int? employerGrossYtdMinor,
    int? employerTaxWithheldYtdMinor,
    String? notes,
    String? existingEntryUuid,
    List<String> mergePendingPayslipUuids = const [],
    List<String> additionalExistingEntryUuids = const [],
    bool affectWalletBalance = true,
  }) async {
    if (netPayMinor <= 0) {
      throw const InvalidPostingException(
        'Net pay deposit must be positive.',
      );
    }
    final activeLines = lines.where((l) => l.amountMinor != 0).toList();
    if (activeLines.isEmpty) {
      throw const InvalidPostingException(
        'Add at least one earning line with a positive amount.',
      );
    }
    for (final line in activeLines) {
      if (line.amountMinor < 0) {
        throw InvalidPostingException(
          'Line "${line.label}" cannot be negative. Enter deductions under Deductions.',
        );
      }
      for (final split in line.subSplits) {
        if (split.amountMinor < 0) {
          throw InvalidPostingException(
            'Sub-split "${split.label}" cannot be negative.',
          );
        }
      }
    }

    final totals = PayslipCalculator.summarizeLines(activeLines);
    if (totals.hasUnbalancedSubSplits) {
      throw const InvalidPostingException(
        'Each itemized sub-split must add up to its parent payslip line.',
      );
    }
    if (totals.computedNetMinor != netPayMinor) {
      throw InvalidPostingException(
        'Payslip lines net (${totals.computedNetMinor}) does not match deposited net ($netPayMinor).',
      );
    }

    final currency = currencyCode.toUpperCase();
    final cleanPeriod = _cleanOptional(periodLabel);
    final cleanEmployer = _cleanOptional(employerName);
    final cleanNotes = _cleanOptional(notes);

    return db.transaction(() async {
      final existingRecord = payslipUuid == null
          ? null
          : await (db.select(db.payslips)
                ..where(
                  (t) => t.uuid.equals(payslipUuid) & t.deletedAt.isNull(),
                )
                ..limit(1))
              .getSingleOrNull();

      final fallbacks = await _resolveFallbackAccounts();
      final maps = PayslipCalculator.buildLedgerAccountMaps(
        lines: activeLines,
        fallbackTaxableIncomeAccountUuid: fallbacks.grossSalary,
        fallbackNonTaxableIncomeAccountUuid: fallbacks.allowances,
        fallbackTaxAccountUuid: fallbacks.withholdingTax,
        fallbackStatutoryAccountUuid: fallbacks.compiledStatutory,
        fallbackOtherDeductionAccountUuid: fallbacks.otherDeduction,
      );
      if (maps.incomeByAccountUuid.isEmpty) {
        throw const InvalidPostingException(
          'Payslip must include at least one earning line.',
        );
      }

      final statutoryTags = await _resolveStatutoryTagUuids();
      final netDebitAccountUuid = affectWalletBalance
          ? depositAccountUuid
          : await _resolveOpeningEquityAccountUuid();
      final postings = <PostingDraft>[
        PostingDraft.debit(
          accountUuid: netDebitAccountUuid,
          amountMinor: netPayMinor,
          currencyCode: currency,
        ),
        for (final entry in maps.deductionsByAccountUuid.entries)
          PostingDraft.debit(
            accountUuid: entry.key,
            amountMinor: entry.value,
            currencyCode: currency,
            tagUuids: statutoryTags,
          ),
        for (final entry in maps.incomeByAccountUuid.entries)
          PostingDraft.credit(
            accountUuid: entry.key,
            amountMinor: entry.value,
            currencyCode: currency,
          ),
      ];

      final memoParts = <String>[
        'Payslip',
        ?cleanPeriod,
        ?cleanEmployer,
      ];
      final draft = EntryDraft(
        date: paydayDate,
        kind: EntryKind.income,
        memo: memoParts.join(' · '),
        postings: postings,
      );

      final targetUuid = existingRecord?.uuid ?? payslipUuid ?? newUuidV7();
      final mergeIds = mergePendingPayslipUuids
          .where((id) => id.isNotEmpty && id != targetUuid)
          .toSet();
      final extraEntryUuids = <String>{
        for (final id in additionalExistingEntryUuids)
          if (id.isNotEmpty) id,
      };
      if (mergeIds.isNotEmpty) {
        final mergedRows = await (db.select(db.payslips)
              ..where(
                (t) => t.uuid.isIn(mergeIds.toList()) & t.deletedAt.isNull(),
              ))
            .get();
        for (final row in mergedRows) {
          final linked = row.linkedEntryUuid;
          if (linked != null && linked.isNotEmpty) {
            extraEntryUuids.add(linked);
          }
        }
      }

      String? oldEntryUuid =
          existingRecord?.linkedEntryUuid ?? existingEntryUuid;
      if ((oldEntryUuid == null || oldEntryUuid.isEmpty) &&
          extraEntryUuids.isNotEmpty) {
        oldEntryUuid = extraEntryUuids.first;
      }
      if (oldEntryUuid != null) {
        extraEntryUuids.remove(oldEntryUuid);
      }

      String newEntryUuid;
      if (oldEntryUuid != null && oldEntryUuid.isNotEmpty) {
        final oldRow = await (db.select(db.entries)
              ..where(
                (t) => t.uuid.equals(oldEntryUuid!) & t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
        if (oldRow != null && oldRow.status == EntryStatus.posted.dbValue) {
          newEntryUuid = await ledgerRepo.voidAndRepost(
            oldEntryUuid,
            replacement: draft,
          );
          if (stagedEventRepo != null) {
            await stagedEventRepo!.relinkEntry(oldEntryUuid, newEntryUuid);
          }
        } else {
          newEntryUuid = await ledgerRepo.postEntry(draft);
        }
      } else {
        newEntryUuid = await ledgerRepo.postEntry(draft);
      }

      // Void any additional linked deposit entries absorbed into this payslip.
      for (final extraUuid in extraEntryUuids) {
        final extraRow = await (db.select(db.entries)
              ..where(
                (t) => t.uuid.equals(extraUuid) & t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
        if (extraRow != null &&
            extraRow.status == EntryStatus.posted.dbValue) {
          await ledgerRepo.voidAndRepost(extraUuid);
          if (stagedEventRepo != null) {
            await stagedEventRepo!.relinkEntry(extraUuid, newEntryUuid);
          }
        }
      }

      final now = nowEpochMs();
      // Soft-delete merged pending payslips so they leave the pending queue.
      if (mergeIds.isNotEmpty) {
        await (db.update(db.payslips)
              ..where((t) => t.uuid.isIn(mergeIds.toList())))
            .write(
          PayslipsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }

      final encodedLines = PayslipLineItem.encodeList(activeLines);

      if (existingRecord == null) {
        await db.into(db.payslips).insert(
              PayslipsCompanion.insert(
                uuid: targetUuid,
                paydayDate: paydayDate,
                payslipReceivedDate: Value(payslipReceivedDate),
                periodLabel: Value(cleanPeriod),
                employerName: Value(cleanEmployer),
                status: Value(PayslipStatus.completed.dbValue),
                depositAccountUuid: depositAccountUuid,
                netPayMinor: netPayMinor,
                currencyCode: currency,
                linkedEntryUuid: Value(newEntryUuid),
                linesJson: Value(encodedLines),
                employerGrossYtdMinor: Value(employerGrossYtdMinor),
                employerTaxWithheldYtdMinor: Value(employerTaxWithheldYtdMinor),
                notes: Value(cleanNotes),
                updatedAt: now,
              ),
            );
      } else {
        await (db.update(db.payslips)
              ..where((t) => t.uuid.equals(existingRecord.uuid)))
            .write(
          PayslipsCompanion(
            paydayDate: Value(paydayDate),
            payslipReceivedDate: Value(payslipReceivedDate),
            periodLabel: Value(cleanPeriod),
            employerName: Value(cleanEmployer),
            status: Value(PayslipStatus.completed.dbValue),
            depositAccountUuid: Value(depositAccountUuid),
            netPayMinor: Value(netPayMinor),
            currencyCode: Value(currency),
            linkedEntryUuid: Value(newEntryUuid),
            linesJson: Value(encodedLines),
            employerGrossYtdMinor: Value(employerGrossYtdMinor),
            employerTaxWithheldYtdMinor: Value(employerTaxWithheldYtdMinor),
            notes: Value(cleanNotes),
            updatedAt: Value(now),
          ),
        );
      }

      return targetUuid;
    });
  }

  @override
  Future<void> deletePayslip(
    String payslipUuid, {
    bool voidLinkedEntry = true,
  }) {
    return db.transaction(() async {
      final row = await (db.select(db.payslips)
            ..where((t) => t.uuid.equals(payslipUuid) & t.deletedAt.isNull())
            ..limit(1))
          .getSingleOrNull();
      if (row == null) return;

      if (voidLinkedEntry &&
          row.linkedEntryUuid != null &&
          row.linkedEntryUuid!.isNotEmpty) {
        final entryRow = await (db.select(db.entries)
              ..where(
                (t) =>
                    t.uuid.equals(row.linkedEntryUuid!) & t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
        if (entryRow != null &&
            entryRow.status == EntryStatus.posted.dbValue) {
          await ledgerRepo.voidAndRepost(row.linkedEntryUuid!);
        }
      }

      final now = nowEpochMs();
      await (db.update(db.payslips)..where((t) => t.uuid.equals(payslipUuid)))
          .write(
        PayslipsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    });
  }

  // =========================================================================
  // Saved Payroll Profiles & Salary History
  // =========================================================================

  PayrollProfile _profileFromRow(PayrollProfileRow row) => PayrollProfile(
        uuid: row.uuid,
        employerName: row.employerName,
        depositAccountUuid: row.depositAccountUuid,
        currencyCode: row.currencyCode,
        firstPaydayDay: row.firstPaydayDay,
        secondPaydayDay: row.secondPaydayDay,
        basicPayPerCutoffMinor: row.basicPayPerCutoffMinor,
        standardWithholdingTaxMinor: row.standardWithholdingTaxMinor,
        statutorySchedule:
            StatutorySchedule.fromDbValue(row.statutorySchedule),
        autoCalcPhStatutory: row.autoCalcPhStatutory,
        autoUncompileStatutory: row.autoUncompileStatutory,
        customStatutoryMinor: row.customStatutoryMinor,
        allowances: PayrollAllowanceTemplate.decodeList(row.allowancesJson),
        transpoMealSplitMode:
            TranspoMealSplitMode.fromDbValue(row.transpoMealSplitMode),
        transpoMealPrimaryLabel: row.transpoMealPrimaryLabel,
        transpoMealSecondaryLabel: row.transpoMealSecondaryLabel,
        transpoMealFixedMinor: row.transpoMealFixedMinor,
        transpoMealPrimaryPct: row.transpoMealPrimaryPct,
        overtimeOnSecondCutoff: row.overtimeOnSecondCutoff,
        paydayAlertMatchingEnabled: row.paydayAlertMatchingEnabled,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  SalaryHistoryEntry _historyFromRow(SalaryHistoryRow row) =>
      SalaryHistoryEntry(
        uuid: row.uuid,
        profileUuid: row.profileUuid,
        effectiveDate: row.effectiveDate,
        basicPayPerCutoffMinor: row.basicPayPerCutoffMinor,
        withholdingTaxMinor: row.withholdingTaxMinor,
        notes: row.notes,
        sync: syncMetaFromColumns(
          ownerId: row.ownerId,
          syncSeq: row.syncSeq,
          updatedAt: row.updatedAt,
          deletedAt: row.deletedAt,
          syncScope: row.syncScope,
        ),
      );

  @override
  Stream<List<PayrollProfile>> watchProfiles() {
    final query = db.select(db.payrollProfiles)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    return query
        .watch()
        .map((rows) => rows.map(_profileFromRow).toList(growable: false));
  }

  @override
  Future<PayrollProfile?> getDefaultProfile() async {
    final row = await (db.select(db.payrollProfiles)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _profileFromRow(row);
  }

  @override
  Future<String> saveProfile(
    PayrollProfile profile, {
    bool recordHistoryIfChanged = true,
    String? effectiveDate,
    String? historyNotes,
  }) {
    final cleanEmployer = profile.employerName.trim();
    if (cleanEmployer.isEmpty) {
      throw const InvalidPostingException(
        'Employer name is required for a payroll profile.',
      );
    }
    if (profile.basicPayPerCutoffMinor <= 0) {
      throw const InvalidPostingException(
        'Base pay per cutoff must be greater than zero.',
      );
    }

    return db.transaction(() async {
      final now = nowEpochMs();
      final existing = profile.uuid.isEmpty
          ? null
          : await (db.select(db.payrollProfiles)
                ..where(
                  (t) => t.uuid.equals(profile.uuid) & t.deletedAt.isNull(),
                )
                ..limit(1))
              .getSingleOrNull();

      final targetUuid =
          existing?.uuid ?? (profile.uuid.isEmpty ? newUuidV7() : profile.uuid);
      final encodedAllowances =
          PayrollAllowanceTemplate.encodeList(profile.allowances);
      final firstDay = profile.firstPaydayDay.clamp(1, 31);
      final secondDay = profile.secondPaydayDay.clamp(1, 31);

      if (existing == null) {
        await db.into(db.payrollProfiles).insert(
              PayrollProfilesCompanion.insert(
                uuid: targetUuid,
                employerName: cleanEmployer,
                depositAccountUuid: Value(profile.depositAccountUuid),
                currencyCode: Value(profile.currencyCode.toUpperCase()),
                firstPaydayDay: Value(firstDay),
                secondPaydayDay: Value(secondDay),
                basicPayPerCutoffMinor: profile.basicPayPerCutoffMinor,
                standardWithholdingTaxMinor:
                    Value(profile.standardWithholdingTaxMinor),
                statutorySchedule: Value(profile.statutorySchedule.dbValue),
                autoCalcPhStatutory: Value(profile.autoCalcPhStatutory),
                autoUncompileStatutory: Value(profile.autoUncompileStatutory),
                customStatutoryMinor: Value(profile.customStatutoryMinor),
                allowancesJson: Value(encodedAllowances),
                transpoMealSplitMode:
                    Value(profile.transpoMealSplitMode.dbValue),
                transpoMealPrimaryLabel:
                    Value(profile.transpoMealPrimaryLabel.trim()),
                transpoMealSecondaryLabel:
                    Value(profile.transpoMealSecondaryLabel.trim()),
                transpoMealFixedMinor: Value(profile.transpoMealFixedMinor),
                transpoMealPrimaryPct:
                    Value(profile.transpoMealPrimaryPct.clamp(0, 100)),
                overtimeOnSecondCutoff: Value(profile.overtimeOnSecondCutoff),
                paydayAlertMatchingEnabled:
                    Value(profile.paydayAlertMatchingEnabled),
                updatedAt: now,
              ),
            );
      } else {
        await (db.update(db.payrollProfiles)
              ..where((t) => t.uuid.equals(targetUuid)))
            .write(
          PayrollProfilesCompanion(
            employerName: Value(cleanEmployer),
            depositAccountUuid: Value(profile.depositAccountUuid),
            currencyCode: Value(profile.currencyCode.toUpperCase()),
            firstPaydayDay: Value(firstDay),
            secondPaydayDay: Value(secondDay),
            basicPayPerCutoffMinor: Value(profile.basicPayPerCutoffMinor),
            standardWithholdingTaxMinor:
                Value(profile.standardWithholdingTaxMinor),
            statutorySchedule: Value(profile.statutorySchedule.dbValue),
            autoCalcPhStatutory: Value(profile.autoCalcPhStatutory),
            autoUncompileStatutory: Value(profile.autoUncompileStatutory),
            customStatutoryMinor: Value(profile.customStatutoryMinor),
            allowancesJson: Value(encodedAllowances),
            transpoMealSplitMode: Value(profile.transpoMealSplitMode.dbValue),
            transpoMealPrimaryLabel:
                Value(profile.transpoMealPrimaryLabel.trim()),
            transpoMealSecondaryLabel:
                Value(profile.transpoMealSecondaryLabel.trim()),
            transpoMealFixedMinor: Value(profile.transpoMealFixedMinor),
            transpoMealPrimaryPct:
                Value(profile.transpoMealPrimaryPct.clamp(0, 100)),
            overtimeOnSecondCutoff: Value(profile.overtimeOnSecondCutoff),
            paydayAlertMatchingEnabled:
                Value(profile.paydayAlertMatchingEnabled),
            updatedAt: Value(now),
          ),
        );
      }

      final shouldLogHistory = recordHistoryIfChanged &&
          (existing == null ||
              existing.basicPayPerCutoffMinor !=
                  profile.basicPayPerCutoffMinor);
      if (shouldLogHistory) {
        final today = DateTime.now();
        final effDate = _cleanOptional(effectiveDate) ??
            '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
        await db.into(db.salaryHistory).insert(
              SalaryHistoryCompanion.insert(
                uuid: newUuidV7(),
                profileUuid: targetUuid,
                effectiveDate: effDate,
                basicPayPerCutoffMinor: profile.basicPayPerCutoffMinor,
                withholdingTaxMinor:
                    Value(profile.standardWithholdingTaxMinor),
                notes: Value(
                  _cleanOptional(historyNotes) ??
                      (existing == null
                          ? 'Initial payroll profile'
                          : 'Base pay updated'),
                ),
                updatedAt: now,
              ),
            );
      }

      return targetUuid;
    });
  }

  @override
  Future<void> deleteProfile(String profileUuid) async {
    final now = nowEpochMs();
    await (db.update(db.payrollProfiles)
          ..where((t) => t.uuid.equals(profileUuid)))
        .write(
      PayrollProfilesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  @override
  Stream<List<SalaryHistoryEntry>> watchSalaryHistory({String? profileUuid}) {
    final query = db.select(db.salaryHistory)
      ..where((t) {
        final notDeleted = t.deletedAt.isNull();
        if (profileUuid == null || profileUuid.isEmpty) return notDeleted;
        return notDeleted & t.profileUuid.equals(profileUuid);
      })
      ..orderBy([
        (t) => OrderingTerm.desc(t.effectiveDate),
        (t) => OrderingTerm.desc(t.updatedAt),
      ]);
    return query
        .watch()
        .map((rows) => rows.map(_historyFromRow).toList(growable: false));
  }

  @override
  Future<void> deleteSalaryHistoryEntry(String uuid) async {
    final now = nowEpochMs();
    await (db.update(db.salaryHistory)..where((t) => t.uuid.equals(uuid)))
        .write(
      SalaryHistoryCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  String? _cleanOptional(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
