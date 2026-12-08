// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('PayslipCalculator', () {
    test('computes exact net pay and YTD for compiled PH payslip with Transpo+Meal split', () {
      final lines = [
        const PayslipLineItem(
          id: 'l1',
          label: 'Basic pay',
          category: PayslipLineCategory.earningTaxable,
          amountMinor: 1495000, // 14,950.00
          accountUuid: 'acc-gross',
        ),
        const PayslipLineItem(
          id: 'l2',
          label: 'Overtime pay',
          category: PayslipLineCategory.earningTaxable,
          amountMinor: 265018, // 2,650.18
          accountUuid: 'acc-gross',
        ),
        const PayslipLineItem(
          id: 'l3',
          label: 'Transportation allowance',
          category: PayslipLineCategory.earningNonTaxable,
          amountMinor: 326000, // 3,260.00 (Transpo + Meal lumped by employer)
          accountUuid: 'acc-allow',
          isLumped: true,
          subSplits: [
            PayslipSubSplit(
              id: 's1',
              label: 'Transportation Allowance',
              amountMinor: 176000, // 1,760.00
              accountUuid: 'acc-allow',
            ),
            PayslipSubSplit(
              id: 's2',
              label: 'Meal Allowance',
              amountMinor: 150000, // 1,500.00
              accountUuid: 'acc-allow',
            ),
          ],
        ),
        const PayslipLineItem(
          id: 'l4',
          label: 'Communication allowance',
          category: PayslipLineCategory.earningNonTaxable,
          amountMinor: 60000, // 600.00
          accountUuid: 'acc-allow',
        ),
        const PayslipLineItem(
          id: 'l5',
          label: 'Withholding Tax',
          category: PayslipLineCategory.deductionTax,
          amountMinor: 118000, // 1,180.00
          accountUuid: 'acc-wtax',
        ),
        const PayslipLineItem(
          id: 'l6',
          label: 'SSS, PHIC & HDMF Contributions',
          category: PayslipLineCategory.deductionStatutory,
          amountMinor: 244750, // 2,447.50 (compiled)
          accountUuid: 'acc-stat-compiled',
          isLumped: true,
        ),
      ];

      final totals = PayslipCalculator.summarizeLines(lines);
      expect(totals.taxableEarningsMinor, 1760018);
      expect(totals.nonTaxableEarningsMinor, 386000);
      expect(totals.grossEarningsMinor, 2146018);
      expect(totals.withholdingTaxMinor, 118000);
      expect(totals.statutoryDeductionsMinor, 244750);
      expect(totals.totalDeductionsMinor, 362750);
      expect(totals.computedNetMinor, 1783268); // 17,832.68 exact!
      expect(totals.hasUnbalancedSubSplits, isFalse);

      final maps = PayslipCalculator.buildLedgerAccountMaps(
        lines: lines,
        fallbackTaxableIncomeAccountUuid: 'acc-gross',
        fallbackNonTaxableIncomeAccountUuid: 'acc-allow',
        fallbackTaxAccountUuid: 'acc-wtax',
        fallbackStatutoryAccountUuid: 'acc-stat-compiled',
        fallbackOtherDeductionAccountUuid: 'acc-other',
      );
      expect(maps.incomeByAccountUuid, {
        'acc-gross': 1760018,
        'acc-allow': 386000,
      });
      expect(maps.deductionsByAccountUuid, {
        'acc-wtax': 118000,
        'acc-stat-compiled': 244750,
      });

      final record = PayslipRecord(
        uuid: 'p1',
        paydayDate: '2026-11-25',
        payslipReceivedDate: '2026-12-02',
        periodLabel: 'Nov 2nd Half 2026',
        employerName: 'H. DE JESUS AND COMPANY',
        status: PayslipStatus.completed,
        depositAccountUuid: 'acc-bank',
        netPayMinor: 1783268,
        lines: lines,
        employerGrossYtdMinor: 41467009,
        employerTaxWithheldYtdMinor: 1546000,
      );
      expect(record.delayDays, 7);
      expect(record.paydayYear, 2026);

      final summary = PayslipCalculator.summarizeYear(
        [record],
        year: 2026,
        currencyCode: 'PHP',
      );
      expect(summary.completedCount, 1);
      expect(summary.pendingCount, 0);
      expect(summary.totalNetPayMinor, 1783268);
      expect(summary.latestEmployerGrossYtdMinor, 41467009);
      expect(summary.latestEmployerTaxWithheldYtdMinor, 1546000);

      // Sub-splits expand Transportation & Meal separately in itemized YTD.
      final earningLabels =
          summary.itemizedEarnings.map((b) => b.label).toList();
      expect(
        earningLabels,
        containsAll([
          'Basic pay',
          'Overtime pay',
          'Transportation Allowance',
          'Meal Allowance',
          'Communication allowance',
        ]),
      );
      final mealBucket = summary.itemizedEarnings
          .firstWhere((b) => b.label == 'Meal Allowance');
      expect(mealBucket.totalMinor, 150000);
      expect(mealBucket.isFromSubSplit, isTrue);

      final statBucket = summary.itemizedDeductions
          .firstWhere((b) => b.label == 'SSS, PHIC & HDMF Contributions');
      expect(statBucket.totalMinor, 244750);
      expect(statBucket.isCompiled, isTrue);
    });

    test('detects unbalanced sub-splits and maps per-agency statutory sub-splits', () {
      const unbalanced = PayslipLineItem(
        id: 'u1',
        label: 'Transportation allowance',
        category: PayslipLineCategory.earningNonTaxable,
        amountMinor: 326000,
        isLumped: true,
        subSplits: [
          PayslipSubSplit(id: 's1', label: 'Transpo', amountMinor: 170000),
          PayslipSubSplit(id: 's2', label: 'Meal', amountMinor: 150000),
        ],
      );
      expect(unbalanced.isSubSplitBalanced, isFalse);
      expect(unbalanced.subSplitVarianceMinor, 6000);
      expect(
        PayslipCalculator.summarizeLines([unbalanced]).hasUnbalancedSubSplits,
        isTrue,
      );

      final splitStatutory = [
        const PayslipLineItem(
          id: 'e1',
          label: 'Basic pay',
          category: PayslipLineCategory.earningTaxable,
          amountMinor: 1500000,
          accountUuid: 'acc-gross',
        ),
        const PayslipLineItem(
          id: 'd1',
          label: 'SSS, PHIC & HDMF Contributions',
          category: PayslipLineCategory.deductionStatutory,
          amountMinor: 244750,
          accountUuid: 'acc-stat-compiled',
          isLumped: true,
          subSplits: [
            PayslipSubSplit(
              id: 'sss',
              label: 'SSS',
              amountMinor: 112500,
              accountUuid: 'acc-sss',
            ),
            PayslipSubSplit(
              id: 'phic',
              label: 'PhilHealth',
              amountMinor: 112250,
              accountUuid: 'acc-phic',
            ),
            PayslipSubSplit(
              id: 'hdmf',
              label: 'Pag-IBIG',
              amountMinor: 20000,
              accountUuid: 'acc-hdmf',
            ),
          ],
        ),
      ];
      final maps = PayslipCalculator.buildLedgerAccountMaps(
        lines: splitStatutory,
        fallbackTaxableIncomeAccountUuid: 'acc-gross',
        fallbackNonTaxableIncomeAccountUuid: 'acc-allow',
        fallbackTaxAccountUuid: 'acc-wtax',
        fallbackStatutoryAccountUuid: 'acc-stat-compiled',
        fallbackOtherDeductionAccountUuid: 'acc-other',
      );
      expect(maps.deductionsByAccountUuid, {
        'acc-sss': 112500,
        'acc-phic': 112250,
        'acc-hdmf': 20000,
      });
    });

    test('suggestPeriodLabel handles PH semi-monthly cutoffs', () {
      expect(
        PayslipCalculator.suggestPeriodLabel('2026-11-10'),
        'Nov 1st Half 2026',
      );
      expect(
        PayslipCalculator.suggestPeriodLabel('2026-11-25'),
        'Nov 2nd Half 2026',
      );
    });
  });

  group('PhStatutoryCalculator & PayrollProfile Automation', () {
    test(
      'computes exact 2025/2026 PH statutory breakdown for ₱29,900/mo -> ₱2,447.50',
      () {
        final breakdown = PhStatutoryCalculator.calculateMonthly(2990000);
        expect(breakdown.sssMscMinor, 3000000); // ₱30,000 MSC bracket
        expect(breakdown.sssEmployeeMinor, 150000); // ₱1,500.00
        expect(breakdown.philHealthEmployeeMinor, 74750); // ₱747.50 (2.5%)
        expect(breakdown.pagIbigEmployeeMinor, 20000); // ₱200.00 cap
        expect(breakdown.totalMinor, 244750); // ₱2,447.50 EXACT!

        // Bracket boundary check: ₱29,749.99 -> ₱29,500 MSC vs ₱29,750.00 -> ₱30,000 MSC
        expect(
          PhStatutoryCalculator.calculateMonthly(2974999).sssMscMinor,
          2950000,
        );
        expect(
          PhStatutoryCalculator.calculateMonthly(2975000).sssMscMinor,
          3000000,
        );
        // Ceiling check: ₱120,000/mo -> SSS MSC capped at ₱35k, PHIC capped at ₱100k
        final high = PhStatutoryCalculator.calculateMonthly(12000000);
        expect(high.sssMscMinor, 3500000);
        expect(high.sssEmployeeMinor, 175000);
        expect(high.philHealthEmployeeMinor, 250000);
        expect(high.pagIbigEmployeeMinor, 20000);
      },
    );

    final sampleProfile = PayrollProfile(
      uuid: 'prof-1',
      employerName: 'H. DE JESUS AND COMPANY',
      depositAccountUuid: 'bank-1',
      firstPaydayDay: 10,
      secondPaydayDay: 25,
      basicPayPerCutoffMinor: 1495000,
      standardWithholdingTaxMinor: 68000,
      statutorySchedule: StatutorySchedule.secondCutoffOnly,
      autoCalcPhStatutory: true,
      autoUncompileStatutory: true,
      transpoMealSplitMode: TranspoMealSplitMode.fixedPrimaryRemainderSecondary,
      transpoMealPrimaryLabel: 'Transportation Allowance',
      transpoMealSecondaryLabel: 'Meal Allowance',
      transpoMealFixedMinor: 200000,
      overtimeOnSecondCutoff: true,
      allowances: const [
        PayrollAllowanceTemplate(
          id: 'a1',
          label: 'Transportation allowance',
          amountMinor: 380000,
          schedule: PayrollCutoffSchedule.everyCutoff,
          isTranspoMealLumped: true,
        ),
        PayrollAllowanceTemplate(
          id: 'a2',
          label: 'Communication allowance',
          amountMinor: 60000,
          schedule: PayrollCutoffSchedule.everyCutoff,
        ),
        PayrollAllowanceTemplate(
          id: 'a3',
          label: 'Rice allowance',
          amountMinor: 240000,
          schedule: PayrollCutoffSchedule.quarterlySecondCutoff,
        ),
      ],
    );

    test(
      'buildLinesFromProfile applies 10th vs 25th cutoff, quarterly Rice, Transpo/Meal split & PH statutory uncompile',
      () {
        // 10-Oct (1st cutoff): NO Overtime, NO Statutory, NO Rice
        final oct10 = PayslipCalculator.buildLinesFromProfile(
          profile: sampleProfile,
          paydayDate: '2026-10-10',
          grossSalaryAccountUuid: 'acc-gross',
          allowancesAccountUuid: 'acc-allow',
          withholdingTaxAccountUuid: 'acc-wtax',
          compiledStatutoryAccountUuid: 'acc-stat',
          sssAccountUuid: 'acc-sss',
          philHealthAccountUuid: 'acc-phic',
          pagIbigAccountUuid: 'acc-hdmf',
        );
        expect(oct10.any((l) => l.label == 'Overtime pay'), isFalse);
        expect(
          oct10.any((l) => l.category == PayslipLineCategory.deductionStatutory),
          isFalse,
        );
        expect(oct10.any((l) => l.label == 'Rice allowance'), isFalse);
        final transpo = oct10.firstWhere((l) => l.label == 'Transportation allowance');
        expect(transpo.subSplits.length, 2);
        expect(transpo.subSplits[0].amountMinor, 200000);
        expect(transpo.subSplits[1].amountMinor, 180000);
        expect(
          PayslipCalculator.summarizeLines(oct10).computedNetMinor,
          1867000, // Exact ₱18,670.00!
        );

        // 25-Sep (2nd cutoff in Q3): HAS Overtime, HAS uncompiled ₱2,447.50 statutory, HAS ₱2,400 Rice!
        final sep25 = PayslipCalculator.buildLinesFromProfile(
          profile: sampleProfile,
          paydayDate: '2026-09-25',
          grossSalaryAccountUuid: 'acc-gross',
          allowancesAccountUuid: 'acc-allow',
          withholdingTaxAccountUuid: 'acc-wtax',
          compiledStatutoryAccountUuid: 'acc-stat',
          sssAccountUuid: 'acc-sss',
          philHealthAccountUuid: 'acc-phic',
          pagIbigAccountUuid: 'acc-hdmf',
        );
        expect(sep25.any((l) => l.label == 'Overtime pay'), isTrue);
        expect(sep25.any((l) => l.label == 'Rice allowance'), isTrue);
        final stat = sep25.firstWhere(
          (l) => l.category == PayslipLineCategory.deductionStatutory,
        );
        expect(stat.amountMinor, 244750);
        expect(stat.subSplits.length, 3);
        expect(stat.subSplits[0].accountUuid, 'acc-sss');
        expect(stat.subSplits[0].amountMinor, 150000);
        expect(stat.subSplits[1].accountUuid, 'acc-phic');
        expect(stat.subSplits[1].amountMinor, 74750);
        expect(stat.subSplits[2].accountUuid, 'acc-hdmf');
        expect(stat.subSplits[2].amountMinor, 20000);
      },
    );

    test(
      'computeAutoSolveLineAmount solves Transportation on 10th and Overtime on 25th from deposited net',
      () {
        // 10-Oct deposited ₱18,490.00 -> solves Transportation from 3,800 to 3,620.00
        final oct10 = PayslipCalculator.buildLinesFromProfile(
          profile: sampleProfile,
          paydayDate: '2026-10-10',
          grossSalaryAccountUuid: 'acc-gross',
          allowancesAccountUuid: 'acc-allow',
          withholdingTaxAccountUuid: 'acc-wtax',
          compiledStatutoryAccountUuid: 'acc-stat',
        );
        final transpoIdx =
            oct10.indexWhere((l) => l.label == 'Transportation allowance');
        expect(
          PayslipCalculator.computeAutoSolveLineAmount(
            lines: oct10,
            targetIndex: transpoIdx,
            targetNetMinor: 1849000,
          ),
          362000,
        );

        // 25-Oct deposited ₱22,562.01 with Transpo 3,620 -> solves Overtime = ₱6,519.51
        final oct25 = PayslipCalculator.buildLinesFromProfile(
          profile: sampleProfile,
          paydayDate: '2026-10-25',
          grossSalaryAccountUuid: 'acc-gross',
          allowancesAccountUuid: 'acc-allow',
          withholdingTaxAccountUuid: 'acc-wtax',
          compiledStatutoryAccountUuid: 'acc-stat',
        );
        final oct25Adjusted = [
          for (final l in oct25)
            if (l.label == 'Transportation allowance')
              l.copyWith(amountMinor: 362000, subSplits: const [])
            else
              l,
        ];
        final otIdx = oct25Adjusted.indexWhere((l) => l.label == 'Overtime pay');
        expect(
          PayslipCalculator.computeAutoSolveLineAmount(
            lines: oct25Adjusted,
            targetIndex: otIdx,
            targetNetMinor: 2256201,
          ),
          651951,
        );
      },
    );

    test(
      'summarize13thMonthCap tracks ₱90,000 TRAIN exempt ceiling accurately',
      () {
        final nov10 = PayslipRecord(
          uuid: 'p-nov10',
          paydayDate: '2026-11-10',
          status: PayslipStatus.completed,
          depositAccountUuid: 'bank-1',
          netPayMinor: 4827000,
          lines: const [
            PayslipLineItem(
              id: 'b1',
              label: 'Basic pay',
              category: PayslipLineCategory.earningTaxable,
              amountMinor: 1495000,
            ),
            PayslipLineItem(
              id: 'b2',
              label: 'Bonus/13th Month Pay',
              category: PayslipLineCategory.earningTaxable,
              amountMinor: 2990000,
            ),
          ],
        );
        final cap = PayslipCalculator.summarize13thMonthCap([nov10], year: 2026);
        expect(cap.usedMinor, 2990000);
        expect(cap.remainingExemptMinor, 6010000);
        expect(cap.taxableExcessMinor, 0);
        expect(cap.bonusEntryCount, 1);
      },
    );

    test(
      'detectProfileChanges recommends auto-apply on raise, but NOT on Nov/Dec tax annualization',
      () {
        // Genuine Base Pay raise: 14,950 -> 16,500
        final raiseSuggestion = PayslipCalculator.detectProfileChanges(
          profile: sampleProfile,
          paydayDate: '2027-01-10',
          lines: const [
            PayslipLineItem(
              id: '1',
              label: 'Basic pay',
              category: PayslipLineCategory.earningTaxable,
              amountMinor: 1650000,
            ),
            PayslipLineItem(
              id: '2',
              label: 'Withholding Tax',
              category: PayslipLineCategory.deductionTax,
              amountMinor: 95000,
            ),
          ],
        );
        expect(raiseSuggestion, isNotNull);
        expect(raiseSuggestion!.hasBasicPayChange, isTrue);
        expect(raiseSuggestion.newBasicPayPerCutoffMinor, 1650000);
        expect(raiseSuggestion.newPhStatutory!.totalMinor, 267500);
        expect(raiseSuggestion.recommendAutoApply, isTrue);

        // Nov 25 year-end tax annualization (W/Tax 680 -> 1,180, Basic unchanged)
        final yearEndTax = PayslipCalculator.detectProfileChanges(
          profile: sampleProfile,
          paydayDate: '2026-11-25',
          lines: const [
            PayslipLineItem(
              id: '1',
              label: 'Basic pay',
              category: PayslipLineCategory.earningTaxable,
              amountMinor: 1495000,
            ),
            PayslipLineItem(
              id: '2',
              label: 'Withholding Tax',
              category: PayslipLineCategory.deductionTax,
              amountMinor: 118000,
            ),
          ],
        );
        expect(yearEndTax, isNotNull);
        expect(yearEndTax!.isLikelyYearEndTaxAdjustment, isTrue);
        expect(yearEndTax.recommendAutoApply, isFalse);
      },
    );

    test('matchPaydayAlert matches incoming bank credit near 25th payday', () {
      final ev = StagedEvent(
        uuid: 'ev-1',
        receivedAt: DateTime(2026, 11, 25, 9, 30).millisecondsSinceEpoch,
        androidPackage: 'com.bpi.ng.mobilebanking',
        rawTitle: 'Account Credited',
        rawBody: 'Your payroll account received PHP 17,832.68',
        parsedAmountMinor: 1783268,
        parsedCurrency: 'PHP',
        dedupeHash: 'h-1',
      );
      final match = PayslipCalculator.matchPaydayAlert(
        event: ev,
        profile: sampleProfile,
        suggestedWalletUuid: 'bank-1',
      );
      expect(match, isNotNull);
      expect(match!.cutoffHalf, 2);
      expect(match.paydayDate, '2026-11-25');
      expect(match.suggestedPeriodLabel, 'Nov 2nd Half 2026');

      // Small debit should NOT match
      final debit = StagedEvent(
        uuid: 'ev-2',
        receivedAt: DateTime(2026, 11, 25, 12, 0).millisecondsSinceEpoch,
        androidPackage: 'com.maya.app',
        rawTitle: 'Payment to Jollibee',
        rawBody: 'You paid PHP 350.00',
        parsedAmountMinor: 35000,
        parsedCurrency: 'PHP',
        dedupeHash: 'h-2',
      );
      expect(
        PayslipCalculator.matchPaydayAlert(
          event: debit,
          profile: sampleProfile,
        ),
        isNull,
      );
    });
  });
}
