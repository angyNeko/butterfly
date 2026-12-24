// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/native/ocr/gemini_ocr_service.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:butterfly_mobile/repos/payslip_repo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftLedgerRepository ledger;
  late DriftStagedEventRepository stagedRepo;
  late DriftPayslipRepository payslipRepo;

  setUp(() async {
    db = AppDatabase.inMemory();
    ledger = DriftLedgerRepository(db);
    stagedRepo = DriftStagedEventRepository(db);
    payslipRepo = DriftPayslipRepository(
      db: db,
      ledgerRepo: ledger,
      stagedEventRepo: stagedRepo,
    );
    // Trigger onCreate + seedInitialMasterdata.
    await db.select(db.accounts).get();
  });

  tearDown(() async {
    await db.close();
  });

  Future<AccountRow> findAccount({String? code, String? nameContains}) async {
    final all = await db.select(db.accounts).get();
    if (code != null) {
      return all.firstWhere((a) => a.code == code);
    }
    return all.firstWhere(
      (a) => a.name.toLowerCase().contains(nameContains!.toLowerCase()),
    );
  }

  Future<int> getBalanceMinor(String accountUuid) async {
    final balances = await ledger.watchAccountBalances().first;
    return balances.firstWhere((b) => b.account.uuid == accountUuid).balanceMinor;
  }

  test('seeds compiled statutory account 5915 with TaxTag.statutory', () async {
    final compiled = await findAccount(code: '5915');
    expect(compiled.name, 'Statutory Contributions (SSS/PHIC/HDMF)');
    expect(compiled.taxTag, TaxTag.statutory.dbValue);
  });

  test(
    'two-stage salary deposit on Nov 25 -> late payslip on Dec 2 reconciles cleanly without changing bank balance',
    () async {
      final wallet = await findAccount(nameContains: 'cash');
      final grossAcc = await findAccount(code: '4000');
      final allowAcc = await findAccount(code: '4100');
      final wtaxAcc = await findAccount(code: '5900');
      final compiledStatAcc = await findAccount(code: '5915');

      // Stage 1: On Nov 25 payday, user receives ₱17,832.68 without payslip yet.
      final pendingId = await payslipRepo.recordProvisionalSalary(
        paydayDate: '2026-11-25',
        depositAccountUuid: wallet.uuid,
        netPayMinor: 1783268,
        currencyCode: 'PHP',
        periodLabel: 'Nov 2nd Half 2026',
        employerName: 'H. DE JESUS AND COMPANY',
      );

      final pending = await payslipRepo.getByUuid(pendingId);
      expect(pending, isNotNull);
      expect(pending!.isPending, isTrue);
      expect(pending.payslipReceivedDate, isNull);
      expect(pending.linkedEntryUuid, isNotNull);
      expect(await getBalanceMinor(wallet.uuid), 1783268);

      final provisionalEntryUuid = pending.linkedEntryUuid!;

      // Stage 2: On Dec 2, payslip PDF arrives late with compiled statutory
      // deductions and lumped Transportation + Meal allowance.
      final completedId = await payslipRepo.saveCompletedPayslip(
        payslipUuid: pendingId,
        paydayDate: '2026-11-25',
        payslipReceivedDate: '2026-12-02',
        depositAccountUuid: wallet.uuid,
        netPayMinor: 1783268,
        currencyCode: 'PHP',
        periodLabel: 'Nov 2nd Half 2026',
        employerName: 'H. DE JESUS AND COMPANY',
        employerGrossYtdMinor: 41467009,
        employerTaxWithheldYtdMinor: 1546000,
        lines: [
          PayslipLineItem(
            id: newUuidV7(),
            label: 'Basic pay',
            category: PayslipLineCategory.earningTaxable,
            amountMinor: 1495000,
            accountUuid: grossAcc.uuid,
          ),
          PayslipLineItem(
            id: newUuidV7(),
            label: 'Overtime pay',
            category: PayslipLineCategory.earningTaxable,
            amountMinor: 265018,
            accountUuid: grossAcc.uuid,
          ),
          PayslipLineItem(
            id: newUuidV7(),
            label: 'Transportation allowance',
            category: PayslipLineCategory.earningNonTaxable,
            amountMinor: 326000,
            accountUuid: allowAcc.uuid,
            isLumped: true,
            subSplits: [
              PayslipSubSplit(
                id: newUuidV7(),
                label: 'Transportation Allowance',
                amountMinor: 176000,
                accountUuid: allowAcc.uuid,
              ),
              PayslipSubSplit(
                id: newUuidV7(),
                label: 'Meal Allowance',
                amountMinor: 150000,
                accountUuid: allowAcc.uuid,
              ),
            ],
          ),
          PayslipLineItem(
            id: newUuidV7(),
            label: 'Communication allowance',
            category: PayslipLineCategory.earningNonTaxable,
            amountMinor: 60000,
            accountUuid: allowAcc.uuid,
          ),
          PayslipLineItem(
            id: newUuidV7(),
            label: 'Withholding Tax',
            category: PayslipLineCategory.deductionTax,
            amountMinor: 118000,
            accountUuid: wtaxAcc.uuid,
          ),
          PayslipLineItem(
            id: newUuidV7(),
            label: 'SSS, PHIC & HDMF Contributions',
            category: PayslipLineCategory.deductionStatutory,
            amountMinor: 244750,
            accountUuid: compiledStatAcc.uuid,
            isLumped: true,
          ),
        ],
      );

      expect(completedId, pendingId);

      // Bank wallet balance MUST remain strictly unchanged at ₱17,832.68.
      expect(await getBalanceMinor(wallet.uuid), 1783268);

      // Old provisional entry is voided; new posted entry stays on 2026-11-25.
      final completed = await payslipRepo.getByUuid(completedId);
      expect(completed!.isCompleted, isTrue);
      expect(completed.delayDays, 7);
      expect(completed.linkedEntryUuid, isNot(provisionalEntryUuid));
      expect(completed.employerGrossYtdMinor, 41467009);
      expect(completed.employerTaxWithheldYtdMinor, 1546000);
      expect(completed.hasSubSplitLines, isTrue);

      final oldEntry =
          await ledger.watchEntryDetails(provisionalEntryUuid).first;
      expect(oldEntry!.entry.status, EntryStatus.voided);

      final newEntry =
          await ledger.watchEntryDetails(completed.linkedEntryUuid!).first;
      expect(newEntry!.entry.status, EntryStatus.posted);
      expect(newEntry.entry.date, '2026-11-25');

      // Tax YTD for 2026 reflects exact itemized gross, allowances, tax & compiled statutory.
      final ytd = await ledger.watchTaxYtd(2026).first;
      expect(ytd.taxableIncomeMinor, 1760018);
      expect(ytd.nonTaxableIncomeMinor, 386000);
      expect(ytd.withholdingTaxMinor, 118000);
      expect(ytd.statutoryDeductionsMinor, 244750);
    },
  );

  test(
    'linking existing bank deposit entry creates no duplicate posting and relinks staged events on completion',
    () async {
      final wallet = await findAccount(nameContains: 'cash');
      final grossAcc = await findAccount(code: '4000');
      final wtaxAcc = await findAccount(code: '5900');

      // Existing bank income entry (e.g. confirmed from a bank credit alert).
      final existingEntryUuid = await ledger.postEntry(
        EntryDraft(
          date: '2026-11-10',
          kind: EntryKind.income,
          memo: 'Payroll credit alert',
          postings: [
            PostingDraft.debit(
              accountUuid: wallet.uuid,
              amountMinor: 1500000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: grossAcc.uuid,
              amountMinor: 1500000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );

      final stagedUuid = newUuidV7();
      await stagedRepo.insertIfNew(
        StagedEvent(
          uuid: stagedUuid,
          receivedAt: DateTime.now().millisecondsSinceEpoch,
          androidPackage: 'com.bpi.ng.mobilebanking',
          rawTitle: 'Payroll Credit',
          rawBody: 'You received PHP 15,000.00',
          parsedAmountMinor: 1500000,
          parsedCurrency: 'PHP',
          dedupeHash: 'hash-payroll-1',
          status: StagedEventStatus.confirmed,
          linkedEntryUuid: existingEntryUuid,
        ),
      );

      final pendingId = await payslipRepo.recordProvisionalSalary(
        paydayDate: '2026-11-10',
        depositAccountUuid: wallet.uuid,
        netPayMinor: 1500000,
        currencyCode: 'PHP',
        existingEntryUuid: existingEntryUuid,
      );

      // No duplicate deposit created!
      expect(await getBalanceMinor(wallet.uuid), 1500000);

      await payslipRepo.saveCompletedPayslip(
        payslipUuid: pendingId,
        paydayDate: '2026-11-10',
        payslipReceivedDate: '2026-11-14',
        depositAccountUuid: wallet.uuid,
        netPayMinor: 1500000,
        currencyCode: 'PHP',
        lines: [
          PayslipLineItem(
            id: newUuidV7(),
            label: 'Basic pay',
            category: PayslipLineCategory.earningTaxable,
            amountMinor: 1600000,
            accountUuid: grossAcc.uuid,
          ),
          PayslipLineItem(
            id: newUuidV7(),
            label: 'Withholding Tax',
            category: PayslipLineCategory.deductionTax,
            amountMinor: 100000,
            accountUuid: wtaxAcc.uuid,
          ),
        ],
      );

      expect(await getBalanceMinor(wallet.uuid), 1500000);
      final updated = await payslipRepo.getByUuid(pendingId);
      final stagedAfter = await stagedRepo.getByUuid(stagedUuid);
      expect(stagedAfter!.linkedEntryUuid, updated!.linkedEntryUuid);

      // Deleting payslip voids the linked entry and restores wallet balance to 0.
      await payslipRepo.deletePayslip(pendingId);
      expect(await payslipRepo.getByUuid(pendingId), isNull);
      expect(await getBalanceMinor(wallet.uuid), 0);
    },
  );

  test(
    'PayrollProfile persists cleanly and logs SalaryHistory automatically on initial setup & raises',
    () async {
      final wallet = await findAccount(nameContains: 'cash');

      final profileId = await payslipRepo.saveProfile(
        PayrollProfile(
          uuid: '',
          employerName: 'H. DE JESUS AND COMPANY',
          depositAccountUuid: wallet.uuid,
          firstPaydayDay: 10,
          secondPaydayDay: 25,
          basicPayPerCutoffMinor: 1495000,
          standardWithholdingTaxMinor: 68000,
          transpoMealSplitMode:
              TranspoMealSplitMode.fixedPrimaryRemainderSecondary,
          transpoMealFixedMinor: 200000,
          allowances: const [
            PayrollAllowanceTemplate(
              id: 'a1',
              label: 'Communication allowance',
              amountMinor: 60000,
            ),
          ],
        ),
        effectiveDate: '2026-08-10',
      );

      final loaded = await payslipRepo.getDefaultProfile();
      expect(loaded, isNotNull);
      expect(loaded!.uuid, profileId);
      expect(loaded.employerName, 'H. DE JESUS AND COMPANY');
      expect(loaded.basicPayPerCutoffMinor, 1495000);
      expect(loaded.allowances.single.label, 'Communication allowance');

      var history = await payslipRepo.watchSalaryHistory().first;
      expect(history.length, 1);
      expect(history.first.basicPayPerCutoffMinor, 1495000);

      // Saving profile without changing base pay does NOT add duplicate history
      await payslipRepo.saveProfile(
        loaded.copyWith(standardWithholdingTaxMinor: 70000),
      );
      history = await payslipRepo.watchSalaryHistory().first;
      expect(history.length, 1);

      // Base pay raise appends a new SalaryHistory entry
      await payslipRepo.saveProfile(
        loaded.copyWith(basicPayPerCutoffMinor: 1650000),
        effectiveDate: '2027-01-10',
        historyNotes: 'Annual raise',
      );
      history = await payslipRepo.watchSalaryHistory().first;
      expect(history.length, 2);
      expect(history.first.basicPayPerCutoffMinor, 1650000);
      expect(history.first.notes, 'Annual raise');
    },
  );

  test(
    'MobileGeminiOcrService.parsePayslipJsonResponse parses PH payslip & DD-MMM-YYYY date accurately',
    () {
      const sampleJson = '''
      {
        "employerName": "H. DE JESUS AND COMPANY",
        "paydayDate": "25-Nov-2026",
        "currency": "PHP",
        "netPay": 17832.68,
        "employerGrossYtd": 414670.09,
        "employerTaxWithheldYtd": 15460.00,
        "lines": [
          {"label": "Basic pay", "category": "earning_taxable", "amount": 14950.00},
          {"label": "Overtime pay", "category": "earning_taxable", "amount": 2650.18},
          {"label": "Withholding Tax", "category": "deduction_tax", "amount": 1180.00},
          {"label": "SSS, PHIC & HDMF Contributions", "category": "deduction_statutory", "amount": 2447.50, "isLumped": true},
          {"label": "Transportation allowance", "category": "earning_non_taxable", "amount": 3260.00},
          {"label": "Communication allowance", "category": "earning_non_taxable", "amount": 600.00}
        ]
      }
      ''';

      final parsed = MobileGeminiOcrService.parsePayslipJsonResponse(
        sampleJson,
        modelUsed: 'Gemini 3.5 Flash-Lite',
      );
      expect(parsed.employerName, 'H. DE JESUS AND COMPANY');
      expect(parsed.paydayDate, '2026-11-25');
      expect(parsed.periodLabel, 'Nov 2nd Half 2026');
      expect(parsed.netPayMinor, 1783268);
      expect(parsed.employerGrossYtdMinor, 41467009);
      expect(parsed.employerTaxWithheldYtdMinor, 1546000);
      expect(parsed.lines.length, 6);
      expect(parsed.warnings, isEmpty);
      expect(
        PayslipCalculator.summarizeLines(parsed.lines).computedNetMinor,
        1783268,
      );
    },
  );

  test(
    'saveCompletedPayslip with affectWalletBalance: false records income & deductions without changing wallet balance',
    () async {
      final wallet = await findAccount(nameContains: 'cash');
      final grossAcc = await findAccount(code: '4000');
      final allowAcc = await findAccount(code: '4100');
      final wtaxAcc = await findAccount(code: '5900');
      final compiledStatAcc = await findAccount(code: '5915');

      // Seed wallet with ₱10,000.00 opening balance.
      await ledger.postOpeningBalance(
        accountUuid: wallet.uuid,
        amountMinor: 1000000,
        currencyCode: 'PHP',
        date: '2026-12-01',
      );
      expect(await getBalanceMinor(wallet.uuid), 1000000);

      final payslipId = await payslipRepo.saveCompletedPayslip(
        paydayDate: '2026-12-10',
        payslipReceivedDate: '2026-12-10',
        depositAccountUuid: wallet.uuid,
        netPayMinor: 1650000, // 15,000 + 3,000 - 1,000 - 500 = 16,500.00
        currencyCode: 'PHP',
        periodLabel: 'Dec 1st Half 2026',
        employerName: 'Acme Corp',
        affectWalletBalance: false,
        lines: [
          PayslipLineItem(
            id: '1',
            label: 'Basic Pay',
            category: PayslipLineCategory.earningTaxable,
            amountMinor: 1500000,
            accountUuid: grossAcc.uuid,
          ),
          PayslipLineItem(
            id: '2',
            label: 'Allowance',
            category: PayslipLineCategory.earningNonTaxable,
            amountMinor: 300000,
            accountUuid: allowAcc.uuid,
          ),
          PayslipLineItem(
            id: '3',
            label: 'Withholding Tax',
            category: PayslipLineCategory.deductionTax,
            amountMinor: 100000,
            accountUuid: wtaxAcc.uuid,
          ),
          PayslipLineItem(
            id: '4',
            label: 'Statutory',
            category: PayslipLineCategory.deductionStatutory,
            amountMinor: 50000,
            accountUuid: compiledStatAcc.uuid,
          ),
        ],
      );

      // Wallet balance must remain completely unchanged.
      expect(await getBalanceMinor(wallet.uuid), 1000000);

      // Income and deduction accounts reflect the payslip.
      expect(await getBalanceMinor(grossAcc.uuid), 1500000);
      expect(await getBalanceMinor(allowAcc.uuid), 300000);
      expect(await getBalanceMinor(wtaxAcc.uuid), 100000);
      expect(await getBalanceMinor(compiledStatAcc.uuid), 50000);

      final saved = await payslipRepo.getByUuid(payslipId);
      expect(saved, isNotNull);
      expect(saved!.isCompleted, isTrue);
      expect(saved.depositAccountUuid, wallet.uuid);
      expect(saved.netPayMinor, 1650000);
    },
  );

  test(
    'saveCompletedPayslip combines multiple pending deposits and standalone income into one payslip with zero wallet drift',
    () async {
      final wallet = await findAccount(nameContains: 'cash');
      final grossAcc = await findAccount(code: '4000');
      final allowAcc = await findAccount(code: '4100');
      final wtaxAcc = await findAccount(code: '5900');

      // 1. Two pending payslips on Dec 24 (salary + bonus split across 2 deposits).
      final pending1 = await payslipRepo.recordProvisionalSalary(
        paydayDate: '2026-12-24',
        depositAccountUuid: wallet.uuid,
        netPayMinor: 3156231, // ₱31,562.31
        currencyCode: 'PHP',
        periodLabel: 'Dec 2nd Half 2026',
      );
      final pending2 = await payslipRepo.recordProvisionalSalary(
        paydayDate: '2026-12-24',
        depositAccountUuid: wallet.uuid,
        netPayMinor: 4843800, // ₱48,438.00
        currencyCode: 'PHP',
        periodLabel: 'Dec Bonus',
      );
      // 2. Plus an extra standalone income deposit (e.g. VL payout) logged separately.
      final extraEntryUuid = await ledger.postEntry(
        EntryDraft(
          date: '2026-12-24',
          kind: EntryKind.income,
          memo: 'VL Payout',
          postings: [
            PostingDraft.debit(
              accountUuid: wallet.uuid,
              amountMinor: 500000, // ₱5,000.00
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: grossAcc.uuid,
              amountMinor: 500000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );

      // Total deposited in wallet before payslip arrives: ₱85,000.31.
      const combinedNet = 3156231 + 4843800 + 500000;
      expect(await getBalanceMinor(wallet.uuid), combinedNet);

      // 3. Reconcile all 3 deposits into 1 itemized payslip.
      final completedId = await payslipRepo.saveCompletedPayslip(
        payslipUuid: pending1,
        paydayDate: '2026-12-24',
        payslipReceivedDate: '2026-12-26',
        depositAccountUuid: wallet.uuid,
        netPayMinor: combinedNet,
        currencyCode: 'PHP',
        periodLabel: 'Dec 2nd Half 2026 + Bonus',
        mergePendingPayslipUuids: [pending2],
        additionalExistingEntryUuids: [extraEntryUuid],
        lines: [
          PayslipLineItem(
            id: 'l1',
            label: 'Basic Pay',
            category: PayslipLineCategory.earningTaxable,
            amountMinor: 4000031,
            accountUuid: grossAcc.uuid,
          ),
          PayslipLineItem(
            id: 'l2',
            label: 'Bonus / 13th Month',
            category: PayslipLineCategory.earningNonTaxable,
            amountMinor: 5000000,
            accountUuid: allowAcc.uuid,
          ),
          PayslipLineItem(
            id: 'l3',
            label: 'Withholding Tax',
            category: PayslipLineCategory.deductionTax,
            amountMinor: 500000,
            accountUuid: wtaxAcc.uuid,
          ),
        ],
      );

      expect(completedId, pending1);
      // Wallet balance must remain EXACTLY ₱85,000.31 (zero drift).
      expect(await getBalanceMinor(wallet.uuid), combinedNet);

      // Merged pending payslip must be soft-deleted; only 1 completed payslip remains.
      final allPayslips = await payslipRepo.watchAll().first;
      expect(allPayslips.length, 1);
      expect(allPayslips.single.uuid, pending1);
      expect(allPayslips.single.isCompleted, isTrue);
      expect(allPayslips.single.netPayMinor, combinedNet);

      // Income & tax accounts reflect ONLY the single itemized payslip.
      expect(await getBalanceMinor(grossAcc.uuid), 4000031);
      expect(await getBalanceMinor(allowAcc.uuid), 5000000);
      expect(await getBalanceMinor(wtaxAcc.uuid), 500000);
    },
  );
}
