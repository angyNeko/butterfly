// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:butterfly_core/core.dart';
import 'package:excel/excel.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

void main() {
  group('CashForecastExcelExporter', () {
    final asOf = DateTime(2026, 12, 16);
    final exportedAt = DateTime(2026, 12, 20, 10, 30, 0);

    const monthlyCadence = ScheduleCadence(
      uuid: 'cad_monthly',
      name: 'Monthly',
      intervalUnit: CadenceIntervalUnit.month,
      intervalCount: 1,
    );

    const profile = PayrollProfile(
      uuid: 'prof_acme',
      employerName: 'Acme Corp',
      firstPaydayDay: 10,
      secondPaydayDay: 25,
      basicPayPerCutoffMinor: 2500000,
    );

    const bankAccount = LedgerAccount(
      uuid: 'acc_bpi',
      accountGroupUuid: 'grp_bank',
      currencyCode: 'PHP',
      name: 'BPI Savings',
      nature: AccountNature.asset,
    );

    const walletAccount = LedgerAccount(
      uuid: 'acc_gcash',
      accountGroupUuid: 'grp_ewallet',
      currencyCode: 'PHP',
      name: 'GCash',
      nature: AccountNature.asset,
    );

    const ccAccount = LedgerAccount(
      uuid: 'acc_cc',
      accountGroupUuid: 'grp_cc',
      currencyCode: 'PHP',
      name: 'BPI Visa',
      nature: AccountNature.liability,
    );

    const providerMeralco = FinancialProvider(
      uuid: 'prov_meralco',
      name: 'Meralco',
    );

    const providerBillease = FinancialProvider(
      uuid: 'prov_billease',
      name: 'BillEase',
    );

    test('formats suggested filename as butterfly_cash_forecast_YYYYMMDD.xlsx', () {
      expect(
        CashForecastExcelExporter.suggestedFileName(DateTime(2026, 12, 20)),
        'butterfly_cash_forecast_20261220.xlsx',
      );
    });

    test('exports 3 sheets with numeric 2dp currency, frozen top rows, and exact reconciliation', () {
      final rentBill = LedgerSchedule(
        uuid: 'sched_rent',
        name: 'Electricity Bill',
        kind: ScheduleKind.bill,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: 'cad_monthly',
        providerUuid: 'prov_meralco',
        accountUuid: 'acc_bpi',
        nextRunDate: '2026-12-20',
        templateJson: const ScheduleTemplate(
          amountMinor: 350025, // ₱3,500.25
          currencyCode: 'PHP',
        ).toJsonString(),
      );

      final loan = LedgerSchedule(
        uuid: 'sched_loan',
        name: 'Phone Installment',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.manual,
        providerUuid: 'prov_billease',
        accountUuid: 'acc_gcash',
        nextRunDate: '2026-12-28',
        remainingCycles: 2,
        templateJson: const ScheduleTemplate(
          amountMinor: 500000,
          currencyCode: 'PHP',
        ).toJsonString(),
      );

      final staticLoanAudit = LedgerSchedule(
        uuid: 'sched_static_loan',
        name: 'Legacy Static Loan',
        kind: ScheduleKind.installment,
        timingMode: ScheduleTimingMode.staticTiming,
        cadenceUuid: 'cad_monthly',
        nextRunDate: '2027-01-05',
        remainingCycles: 4,
        templateJson: const ScheduleTemplate(
          amountMinor: 100000,
          currencyCode: 'PHP',
        ).toJsonString(),
      );

      final occurrences = [
        const ScheduleOccurrence(
          uuid: 'occ_loan_0',
          scheduleUuid: 'sched_loan',
          sequence: 1,
          dueDate: '2026-11-28',
          amountMinor: 500000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.paid,
          paidDate: '2026-11-28',
        ),
        const ScheduleOccurrence(
          uuid: 'occ_loan_1',
          scheduleUuid: 'sched_loan',
          sequence: 2,
          dueDate: '2026-12-28',
          amountMinor: 500000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        ),
        const ScheduleOccurrence(
          uuid: 'occ_loan_2',
          scheduleUuid: 'sched_loan',
          sequence: 3,
          dueDate: '2027-01-28',
          amountMinor: 500000,
          currencyCode: 'PHP',
          status: ScheduleOccurrenceStatus.unpaid,
        ),
      ];

      final bonusInflow = ProjectionAdjustment(
        uuid: 'adj_bonus',
        title: 'Year-End Bonus',
        direction: AdjustmentDirection.inflow,
        targetDate: '2026-12-22',
        amountMinor: 1000000, // ₱10,000.00
      );

      final giftOutflow = ProjectionAdjustment(
        uuid: 'adj_gift',
        title: 'Holiday Gifts',
        direction: AdjustmentDirection.outflow,
        targetDate: '2026-12-23',
        amountMinor: 450050, // ₱4,500.50
      );

      const scenario = ProjectionScenario(
        horizonMonths: 3,
        variableMode: VariableSpendMode.weekdaySplit,
        highDayCapMinor: 70000,
        lowDayCapMinor: 20000,
      );

      final existingCards = [
        const ExistingCardBalanceDue(
          accountUuid: 'acc_cc',
          accountName: 'BPI Visa',
          dueDate: '2026-12-27',
          amountMinor: 600000, // ₱6,000.00
          subtitle: 'Current statement due',
        ),
      ];

      final result = CashFlowProjector.project(
        ForecastInputSnapshot(
          asOfDate: asOf,
          ledgerLiquidCashMinor: 5000000, // ₱50,000.00
          latestCompletedPayslipNetMinor: 2200000, // ₱22,000.00
          payrollProfile: profile,
          activeSchedules: [rentBill, loan, staticLoanAudit],
          cadences: const [monthlyCadence],
          occurrences: occurrences,
          existingCardBalancesDue: existingCards,
          scenario: scenario,
          adjustments: [bonusInflow, giftOutflow],
        ),
      );

      final exportData = CashForecastExportData(
        result: result,
        scenario: scenario,
        runRate: VariableSpendRunRate.empty,
        ledgerLiquidCashMinor: 5000000,
        includedLiquidAccounts: const [
          AccountBalance(account: bankAccount, balanceMinor: 4000000),
          AccountBalance(account: walletAccount, balanceMinor: 1000000),
        ],
        payrollProfile: profile,
        accountsByUuid: const {
          'acc_bpi': bankAccount,
          'acc_gcash': walletAccount,
          'acc_cc': ccAccount,
        },
        providersByUuid: const {
          'prov_meralco': providerMeralco,
          'prov_billease': providerBillease,
        },
        schedulesByUuid: {
          rentBill.uuid: rentBill,
          loan.uuid: loan,
          staticLoanAudit.uuid: staticLoanAudit,
        },
        cadencesByUuid: const {'cad_monthly': monthlyCadence},
        occurrences: occurrences,
        adjustmentsByUuid: {
          bonusInflow.uuid: bonusInflow,
          giftOutflow.uuid: giftOutflow,
        },
        exportedAt: exportedAt,
      );

      final bytes = CashForecastExcelExporter.buildWorkbookBytes(exportData);
      expect(bytes, isNotEmpty);

      // 1. Decode back with excel package and verify exact 3 sheet names.
      final decoded = Excel.decodeBytes(bytes);
      expect(
        decoded.tables.keys.toList(),
        [
          'Monthly Summary',
          'Itemized Breakdown',
          'Forecast Assumptions',
        ],
      );

      // 2. Verify Sheet 1: Monthly Summary headers, numeric cells, 2dp format, and Totals row.
      final summary = decoded.tables['Monthly Summary']!;
      final summaryHeaders = summary.rows.first
          .map((c) => (c?.value as TextCellValue?)?.value.toString())
          .toList();
      expect(summaryHeaders, [
        'Month',
        'Starting Balance',
        'Income',
        'Bills',
        'Card & Loan Payments',
        'Extras',
        'Daily Spend Estimate',
        'Total Outflows',
        'Net Cash Flow',
        'Ending Balance',
        'Bills-Only Ending Balance',
        'Safe Limit Balance',
      ]);

      // 1 header + 3 months + 1 Totals row = 5 rows.
      expect(summary.rows.length, 5);

      double requireNumeric(CellValue? value, String label) {
        if (value is DoubleCellValue) return value.value;
        if (value is IntCellValue) return value.value.toDouble();
        fail('$label must be numeric (DoubleCellValue or IntCellValue), got $value');
      }

      for (var r = 1; r <= 4; r++) {
        for (var c = 1; c < 12; c++) {
          final cell = summary.rows[r][c]!;
          requireNumeric(cell.value, 'Summary Row $r Col $c');
          expect(
            cell.cellStyle?.numberFormat.formatCode,
            '#,##0.00',
            reason: 'Row $r Col $c must use 2-decimal currency format',
          );
        }
      }

      // Verify fractional centavos survive as exact numeric DoubleCellValue:
      // Month 0 Bills = ₱3,500.25 (fixed bills only), Card & Loan Payments = loans + ₱6,000.00 card due.
      expect(
        requireNumeric(summary.rows[1][3]!.value, 'Month 0 Bills'),
        closeTo(3500.25, 0.0001),
      );
      expect(
        requireNumeric(summary.rows[1][4]!.value, 'Month 0 Card & Loan Payments'),
        closeTo((result.buckets.first.loansInstallmentsMinor + 600000) / 100.0, 0.0001),
      );

      // Check Totals row horizontal identities.
      final totalsRow = summary.rows[4];
      expect((totalsRow[0]!.value as TextCellValue).value.toString(), 'Totals');
      final totStart = requireNumeric(totalsRow[1]!.value, 'totStart');
      final totIncome = requireNumeric(totalsRow[2]!.value, 'totIncome');
      final totBills = requireNumeric(totalsRow[3]!.value, 'totBills');
      final totLoans = requireNumeric(totalsRow[4]!.value, 'totLoans');
      final totExtras = requireNumeric(totalsRow[5]!.value, 'totExtras');
      final totDaily = requireNumeric(totalsRow[6]!.value, 'totDaily');
      final totOutflows = requireNumeric(totalsRow[7]!.value, 'totOutflows');
      final totNet = requireNumeric(totalsRow[8]!.value, 'totNet');
      final totEnd = requireNumeric(totalsRow[9]!.value, 'totEnd');

      expect(totBills + totLoans + totExtras + totDaily, closeTo(totOutflows, 0.005));
      expect(totIncome - totOutflows, closeTo(totNet, 0.005));
      expect(totStart + totNet, closeTo(totEnd, 0.005));

      // 3. Verify Sheet 2: Itemized Breakdown headers, categories, source info, and exact reconciliation with Sheet 1 Net Cash Flow.
      final itemized = decoded.tables['Itemized Breakdown']!;
      final itemizedHeaders = itemized.rows.first
          .map((c) => (c?.value as TextCellValue?)?.value.toString())
          .toList();
      expect(itemizedHeaders, [
        'Month',
        'Category',
        'Item Name / Description',
        'Source Account / Partner',
        'Amount',
        'Rule Type',
        'Start Date',
        'End Date (or Remaining Installments)',
        'Source Record ID',
      ]);

      final sumByMonth = <String, double>{};
      final categoriesSeen = <String>{};
      var sawLoanWithRemaining = false;
      var sawBillWithPartner = false;
      for (var r = 1; r < itemized.rows.length; r++) {
        final row = itemized.rows[r];
        final month = (row[0]!.value as TextCellValue).value.toString();
        final cat = (row[1]!.value as TextCellValue).value.toString();
        final source = (row[3]!.value as TextCellValue).value.toString();
        final amtCell = row[4]!;
        final endInfo = (row[7]!.value as TextCellValue).value.toString();
        final recordId = (row[8]!.value as TextCellValue).value.toString();

        final amt = requireNumeric(amtCell.value, 'Itemized Row $r Amount');
        expect(amtCell.cellStyle?.numberFormat.formatCode, '#,##0.00');

        categoriesSeen.add(cat);
        sumByMonth[month] = (sumByMonth[month] ?? 0.0) + amt;

        if (cat == 'Loan' &&
            source.contains('GCash') &&
            source.contains('BillEase') &&
            endInfo.contains('2027-01-28') &&
            recordId.contains('schedule:sched_loan / occ:')) {
          sawLoanWithRemaining = true;
        }
        if (cat == 'Bill' &&
            source.contains('BPI Savings') &&
            source.contains('Meralco') &&
            recordId == 'schedule:sched_rent') {
          sawBillWithPartner = true;
        }
      }

      expect(categoriesSeen, containsAll(['Income', 'Bill', 'Loan', 'Card & Loan Payments', 'Extra', 'Daily']));
      expect(sawLoanWithRemaining, isTrue);
      expect(sawBillWithPartner, isTrue);

      // Every month's itemized signed sum must equal Sheet 1 Net Cash Flow!
      for (var i = 0; i < result.buckets.length; i++) {
        final monthKey = result.buckets[i].monthKey;
        final sheet1Net = requireNumeric(summary.rows[i + 1][8]!.value, 'Sheet1 Net $monthKey');
        expect(
          sumByMonth[monthKey],
          closeTo(sheet1Net, 0.005),
          reason: 'Sheet 2 sum for $monthKey must equal Sheet 1 Net Cash Flow',
        );
      }

      // 4. Verify Sheet 3: Forecast Assumptions key fields & audit flag.
      final assumptions = decoded.tables['Forecast Assumptions']!;
      final paramMap = <String, Data?>{
        for (var r = 1; r < assumptions.rows.length; r++)
          (assumptions.rows[r][0]!.value as TextCellValue).value.toString():
              assumptions.rows[r][1],
      };

      expect(paramMap.containsKey('Export Timestamp'), isTrue);
      expect(paramMap.containsKey('Forecast Start / End Range'), isTrue);
      expect(
        requireNumeric(paramMap['Initial Starting Balance']?.value, 'Initial Starting Balance'),
        closeTo(50000.0, 0.001),
      );
      expect(paramMap.containsKey('Included Account: BPI Savings'), isTrue);
      expect(paramMap.containsKey('Included Account: GCash'), isTrue);
      expect(paramMap.containsKey('Daily Spending Plan Mode'), isTrue);
      expect(paramMap.containsKey('Daily Plan Calculation Method'), isTrue);
      expect(
        paramMap.containsKey('Safe Limit Threshold (Max Busy-Day Cap)'),
        isTrue,
      );
      expect(
        paramMap.containsKey('Audit Flag: Static-Timing Loans Not Projected'),
        isTrue,
      );

      // 5. Verify row 1 is frozen in OOXML on ALL 3 worksheets.
      final archive = ZipDecoder().decodeBytes(bytes);
      final sheetXmlFiles = archive.files
          .where((f) => f.isFile && RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name))
          .toList();
      expect(sheetXmlFiles.length, 3);

      for (final file in sheetXmlFiles) {
        final doc = XmlDocument.parse(utf8.decode(file.content as List<int>));
        final panes = doc.findAllElements('pane').toList();
        expect(panes.length, 1, reason: '${file.name} must have a frozen pane');
        expect(panes.first.getAttribute('state'), 'frozen');
        expect(panes.first.getAttribute('ySplit'), '1');
        expect(panes.first.getAttribute('topLeftCell'), 'A2');
      }
    });
  });
}
