// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:xml/xml.dart';

import '../models/derived_models.dart';
import '../models/entity_models.dart';
import '../models/enums.dart';
import '../models/forecast_models.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../models/payslip_models.dart';
import '../money/money.dart';
import '../utils/schedule_template.dart';

/// Complete audit payload passed to [CashForecastExcelExporter.buildWorkbookBytes].
///
/// Pure Dart and completely decoupled from UI packages or Flutter styling.
class CashForecastExportData {
  final ForecastResult result;
  final ProjectionScenario scenario;
  final VariableSpendRunRate runRate;
  final int ledgerLiquidCashMinor;
  final List<AccountBalance> includedLiquidAccounts;
  final PayrollProfile? payrollProfile;
  final Map<String, LedgerAccount> accountsByUuid;
  final Map<String, FinancialProvider> providersByUuid;
  final Map<String, Merchant> merchantsByUuid;
  final Map<String, LedgerSchedule> schedulesByUuid;
  final Map<String, ScheduleCadence> cadencesByUuid;
  final List<ScheduleOccurrence> occurrences;
  final Map<String, ProjectionAdjustment> adjustmentsByUuid;
  final List<CurrencyRecord> currencies;
  final Map<String, double> fxRates;
  final DateTime exportedAt;

  const CashForecastExportData({
    required this.result,
    required this.scenario,
    required this.runRate,
    required this.ledgerLiquidCashMinor,
    this.includedLiquidAccounts = const [],
    this.payrollProfile,
    this.accountsByUuid = const {},
    this.providersByUuid = const {},
    this.merchantsByUuid = const {},
    this.schedulesByUuid = const {},
    this.cadencesByUuid = const {},
    this.occurrences = const [],
    this.adjustmentsByUuid = const {},
    this.currencies = const [],
    this.fxRates = const {},
    required this.exportedAt,
  });
}

/// Pure-Dart generator for the 3-sheet Cash Forecast audit workbook (`.xlsx`).
///
/// Sheets:
/// 1. `Monthly Summary` — monthly cash-flow rollup with Totals row.
/// 2. `Itemized Breakdown` — one row per projected item per month (signed
///    numeric amounts so each month reconciles directly to `Net Cash Flow`).
/// 3. `Forecast Assumptions` — key-value metadata, included accounts, daily
///    spend rate & method, safe-limit threshold, and audit diagnostics.
abstract final class CashForecastExcelExporter {
  static const String monthlySummarySheet = 'Monthly Summary';
  static const String itemizedBreakdownSheet = 'Itemized Breakdown';
  static const String assumptionsSheet = 'Forecast Assumptions';

  static const String xlsxMimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static final RegExp _worksheetPathPattern =
      RegExp(r'^xl/worksheets/sheet\d+\.xml$');

  static const Map<int, String> _weekdayNames = {
    DateTime.monday: 'Mon',
    DateTime.tuesday: 'Tue',
    DateTime.wednesday: 'Wed',
    DateTime.thursday: 'Thu',
    DateTime.friday: 'Fri',
    DateTime.saturday: 'Sat',
    DateTime.sunday: 'Sun',
  };

  /// Returns the canonical export filename: `butterfly_cash_forecast_YYYYMMDD.xlsx`.
  static String suggestedFileName([DateTime? timestamp]) {
    final stamp = DateFormat('yyyyMMdd').format(timestamp ?? DateTime.now());
    return 'butterfly_cash_forecast_$stamp.xlsx';
  }

  /// Builds the complete `.xlsx` workbook bytes with numeric 2-decimal currency
  /// formatting and frozen header rows on all 3 sheets.
  static Uint8List buildWorkbookBytes(CashForecastExportData data) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    if (defaultSheet != null && defaultSheet != monthlySummarySheet) {
      excel.rename(defaultSheet, monthlySummarySheet);
    }

    final summarySheet = excel[monthlySummarySheet];
    final itemizedSheet = excel[itemizedBreakdownSheet];
    final assumptions = excel[assumptionsSheet];
    excel.setDefaultSheet(monthlySummarySheet);

    final headerStyle = CellStyle(
      bold: true,
      horizontalAlign: HorizontalAlign.Left,
    );
    final headerNumStyle = CellStyle(
      bold: true,
      horizontalAlign: HorizontalAlign.Right,
    );
    final currencyStyle = CellStyle(
      numberFormat: NumFormat.standard_4,
      horizontalAlign: HorizontalAlign.Right,
    );
    final totalLabelStyle = CellStyle(
      bold: true,
      horizontalAlign: HorizontalAlign.Left,
    );
    final totalCurrencyStyle = CellStyle(
      bold: true,
      numberFormat: NumFormat.standard_4,
      horizontalAlign: HorizontalAlign.Right,
    );

    _buildMonthlySummarySheet(
      sheet: summarySheet,
      data: data,
      headerStyle: headerStyle,
      headerNumStyle: headerNumStyle,
      currencyStyle: currencyStyle,
      totalLabelStyle: totalLabelStyle,
      totalCurrencyStyle: totalCurrencyStyle,
    );

    _buildItemizedBreakdownSheet(
      sheet: itemizedSheet,
      data: data,
      headerStyle: headerStyle,
      headerNumStyle: headerNumStyle,
      currencyStyle: currencyStyle,
    );

    _buildAssumptionsSheet(
      sheet: assumptions,
      data: data,
      headerStyle: headerStyle,
      currencyStyle: currencyStyle,
    );

    final encoded = excel.encode();
    if (encoded == null) {
      throw StateError('Failed to encode cash forecast Excel workbook.');
    }

    return _freezeTopRowOnAllSheets(Uint8List.fromList(encoded));
  }

  static void _buildMonthlySummarySheet({
    required Sheet sheet,
    required CashForecastExportData data,
    required CellStyle headerStyle,
    required CellStyle headerNumStyle,
    required CellStyle currencyStyle,
    required CellStyle totalLabelStyle,
    required CellStyle totalCurrencyStyle,
  }) {
    const headers = [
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
    ];

    for (var col = 0; col < headers.length; col++) {
      _setTextCell(
        sheet,
        col: col,
        row: 0,
        value: headers[col],
        style: col == 0 ? headerStyle : headerNumStyle,
      );
    }

    final spec = data.result.currencySpec;
    final buckets = data.result.buckets;

    var sumIncomeMinor = 0;
    var sumBillsMinor = 0;
    var sumLoansMinor = 0;
    var sumExtrasMinor = 0;
    var sumDailyMinor = 0;
    var sumOutflowsMinor = 0;
    var sumNetMinor = 0;

    for (var i = 0; i < buckets.length; i++) {
      final row = i + 1;
      final b = buckets[i];
      final incomeMinor = b.totalInflowsMinor;
      final billsMinor = b.fixedBillsMinor;
      final loansMinor = b.cardAndLoanPaymentsMinor;
      final extrasMinor = b.whatIfOutflowsMinor;
      final dailyMinor = b.variableSpendMinor;
      final totalOutflowsMinor = b.totalExpensesMinor;
      final netMinor = b.netFlowMinor;

      sumIncomeMinor += incomeMinor;
      sumBillsMinor += billsMinor;
      sumLoansMinor += loansMinor;
      sumExtrasMinor += extrasMinor;
      sumDailyMinor += dailyMinor;
      sumOutflowsMinor += totalOutflowsMinor;
      sumNetMinor += netMinor;

      _setTextCell(sheet, col: 0, row: row, value: b.monthKey);
      _setCurrencyCell(sheet, col: 1, row: row, minor: b.startingCashMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 2, row: row, minor: incomeMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 3, row: row, minor: billsMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 4, row: row, minor: loansMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 5, row: row, minor: extrasMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 6, row: row, minor: dailyMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 7, row: row, minor: totalOutflowsMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 8, row: row, minor: netMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 9, row: row, minor: b.endingCashMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 10, row: row, minor: b.fixedOnlyEndingCashMinor, spec: spec, style: currencyStyle);
      _setCurrencyCell(sheet, col: 11, row: row, minor: b.breakEvenEndingCashMinor, spec: spec, style: currencyStyle);
    }

    // Totals row at the bottom.
    final totalRow = buckets.length + 1;
    final lastBucket = buckets.isNotEmpty ? buckets.last : null;
    _setTextCell(sheet, col: 0, row: totalRow, value: 'Totals', style: totalLabelStyle);
    _setCurrencyCell(
      sheet,
      col: 1,
      row: totalRow,
      minor: data.result.openingCashMinor,
      spec: spec,
      style: totalCurrencyStyle,
    );
    _setCurrencyCell(sheet, col: 2, row: totalRow, minor: sumIncomeMinor, spec: spec, style: totalCurrencyStyle);
    _setCurrencyCell(sheet, col: 3, row: totalRow, minor: sumBillsMinor, spec: spec, style: totalCurrencyStyle);
    _setCurrencyCell(sheet, col: 4, row: totalRow, minor: sumLoansMinor, spec: spec, style: totalCurrencyStyle);
    _setCurrencyCell(sheet, col: 5, row: totalRow, minor: sumExtrasMinor, spec: spec, style: totalCurrencyStyle);
    _setCurrencyCell(sheet, col: 6, row: totalRow, minor: sumDailyMinor, spec: spec, style: totalCurrencyStyle);
    _setCurrencyCell(sheet, col: 7, row: totalRow, minor: sumOutflowsMinor, spec: spec, style: totalCurrencyStyle);
    _setCurrencyCell(sheet, col: 8, row: totalRow, minor: sumNetMinor, spec: spec, style: totalCurrencyStyle);
    _setCurrencyCell(
      sheet,
      col: 9,
      row: totalRow,
      minor: lastBucket?.endingCashMinor ?? data.result.openingCashMinor,
      spec: spec,
      style: totalCurrencyStyle,
    );
    _setCurrencyCell(
      sheet,
      col: 10,
      row: totalRow,
      minor: lastBucket?.fixedOnlyEndingCashMinor ?? data.result.openingCashMinor,
      spec: spec,
      style: totalCurrencyStyle,
    );
    _setCurrencyCell(
      sheet,
      col: 11,
      row: totalRow,
      minor: lastBucket?.breakEvenEndingCashMinor ?? data.result.openingCashMinor,
      spec: spec,
      style: totalCurrencyStyle,
    );

    const widths = [14.0, 18.0, 16.0, 16.0, 16.0, 16.0, 21.0, 17.0, 17.0, 18.0, 24.0, 20.0];
    for (var col = 0; col < widths.length; col++) {
      sheet.setColumnWidth(col, widths[col]);
    }
  }

  static void _buildItemizedBreakdownSheet({
    required Sheet sheet,
    required CashForecastExportData data,
    required CellStyle headerStyle,
    required CellStyle headerNumStyle,
    required CellStyle currencyStyle,
  }) {
    const headers = [
      'Month',
      'Category',
      'Item Name / Description',
      'Source Account / Partner',
      'Amount',
      'Rule Type',
      'Start Date',
      'End Date (or Remaining Installments)',
      'Source Record ID',
    ];

    for (var col = 0; col < headers.length; col++) {
      _setTextCell(
        sheet,
        col: col,
        row: 0,
        value: headers[col],
        style: col == 4 ? headerNumStyle : headerStyle,
      );
    }

    final spec = data.result.currencySpec;
    final asOf = data.result.asOfDate ?? data.exportedAt;
    final today = DateTime(asOf.year, asOf.month, asOf.day);

    // Pre-index occurrences by schedule and by UUID for fast, accurate audit metadata.
    final occByUuid = <String, ScheduleOccurrence>{
      for (final occ in data.occurrences) occ.uuid: occ,
    };
    final allOccsBySchedule = <String, List<ScheduleOccurrence>>{};
    final unpaidOccsBySchedule = <String, List<ScheduleOccurrence>>{};
    for (final occ in data.occurrences) {
      allOccsBySchedule.putIfAbsent(occ.scheduleUuid, () => []).add(occ);
      if (occ.status == ScheduleOccurrenceStatus.unpaid &&
          occ.linkedEntryUuid == null) {
        unpaidOccsBySchedule.putIfAbsent(occ.scheduleUuid, () => []).add(occ);
      }
    }
    for (final list in allOccsBySchedule.values) {
      list.sort(_compareOccurrences);
    }
    for (final list in unpaidOccsBySchedule.values) {
      list.sort(_compareOccurrences);
    }

    final firstPayday =
        (data.scenario.firstPaydayDay ?? data.payrollProfile?.firstPaydayDay ?? 10)
            .clamp(1, 31);
    final secondPayday =
        (data.scenario.secondPaydayDay ?? data.payrollProfile?.secondPaydayDay ?? 25)
            .clamp(1, 31);

    // Track static bill emission count across months so each row shows exact
    // remaining cycles at that point in the projection.
    final staticBillEmittedSoFar = <String, int>{};

    var row = 1;
    for (final bucket in data.result.buckets) {
      for (final item in bucket.lineItems) {
        final signedMinor = item.isInflow ? item.amountMinor : -item.amountMinor;
        final rowData = _describeLineItem(
          item: item,
          data: data,
          occByUuid: occByUuid,
          allOccsBySchedule: allOccsBySchedule,
          unpaidOccsBySchedule: unpaidOccsBySchedule,
          staticBillEmittedSoFar: staticBillEmittedSoFar,
          firstPayday: firstPayday,
          secondPayday: secondPayday,
        );

        _setTextCell(sheet, col: 0, row: row, value: bucket.monthKey);
        _setTextCell(sheet, col: 1, row: row, value: rowData.category);
        _setTextCell(sheet, col: 2, row: row, value: rowData.description);
        _setTextCell(sheet, col: 3, row: row, value: rowData.sourceAccountOrPartner);
        _setCurrencyCell(
          sheet,
          col: 4,
          row: row,
          minor: signedMinor,
          spec: spec,
          style: currencyStyle,
        );
        _setTextCell(sheet, col: 5, row: row, value: rowData.ruleType);
        _setTextCell(sheet, col: 6, row: row, value: rowData.startDate);
        _setTextCell(sheet, col: 7, row: row, value: rowData.endDateOrRemaining);
        _setTextCell(sheet, col: 8, row: row, value: rowData.sourceRecordId);
        row++;
      }

      // Emit Daily Spend Estimate row for every projected month with days or spend.
      if (bucket.variableSpendMinor != 0 || bucket.totalDays > 0) {
        final monthStart = bucket.isPartialFirstMonth
            ? today.add(const Duration(days: 1))
            : DateTime(bucket.year, bucket.month, 1);
        final monthEnd = DateTime(bucket.year, bucket.month + 1, 0);
        final startIso = monthStart.isAfter(monthEnd)
            ? formatIsoDate(monthEnd)
            : formatIsoDate(monthStart);
        final endIso = formatIsoDate(monthEnd);

        _setTextCell(sheet, col: 0, row: row, value: bucket.monthKey);
        _setTextCell(sheet, col: 1, row: row, value: 'Daily');
        _setTextCell(
          sheet,
          col: 2,
          row: row,
          value: _describeDailySpendRow(bucket, data, monthEnd.day),
        );
        _setTextCell(
          sheet,
          col: 3,
          row: row,
          value: 'Daily Spend Plan (${data.scenario.variableMode.label})',
        );
        _setCurrencyCell(
          sheet,
          col: 4,
          row: row,
          minor: -bucket.variableSpendMinor,
          spec: spec,
          style: currencyStyle,
        );
        _setTextCell(sheet, col: 5, row: row, value: 'Estimate');
        _setTextCell(sheet, col: 6, row: row, value: startIso);
        _setTextCell(sheet, col: 7, row: row, value: endIso);
        _setTextCell(sheet, col: 8, row: row, value: 'scenario:${data.scenario.uuid}');
        row++;
      }
    }

    const widths = [12.0, 12.0, 46.0, 28.0, 16.0, 15.0, 14.0, 34.0, 38.0];
    for (var col = 0; col < widths.length; col++) {
      sheet.setColumnWidth(col, widths[col]);
    }
  }

  static void _buildAssumptionsSheet({
    required Sheet sheet,
    required CashForecastExportData data,
    required CellStyle headerStyle,
    required CellStyle currencyStyle,
  }) {
    const headers = ['Parameter', 'Value', 'Notes'];
    for (var col = 0; col < headers.length; col++) {
      _setTextCell(sheet, col: col, row: 0, value: headers[col], style: headerStyle);
    }

    final result = data.result;
    final spec = result.currencySpec;
    final scenario = data.scenario;
    final buckets = result.buckets;
    final asOf = result.asOfDate ?? data.exportedAt;
    final startRange = buckets.isNotEmpty ? buckets.first.monthKey : 'N/A';
    final endRange = buckets.isNotEmpty ? buckets.last.monthKey : 'N/A';
    final firstPayday =
        (scenario.firstPaydayDay ?? data.payrollProfile?.firstPaydayDay ?? 10)
            .clamp(1, 31);
    final secondPayday =
        (scenario.secondPaydayDay ?? data.payrollProfile?.secondPaydayDay ?? 25)
            .clamp(1, 31);

    var row = 1;

    void addTextRow(String key, String value, [String notes = '']) {
      _setTextCell(sheet, col: 0, row: row, value: key);
      _setTextCell(sheet, col: 1, row: row, value: value);
      if (notes.isNotEmpty) {
        _setTextCell(sheet, col: 2, row: row, value: notes);
      }
      row++;
    }

    void addMoneyRow(String key, int minor, [String notes = '']) {
      _setTextCell(sheet, col: 0, row: row, value: key);
      _setCurrencyCell(sheet, col: 1, row: row, minor: minor, spec: spec, style: currencyStyle);
      if (notes.isNotEmpty) {
        _setTextCell(sheet, col: 2, row: row, value: notes);
      }
      row++;
    }

    addTextRow(
      'Export Timestamp',
      DateFormat('yyyy-MM-dd HH:mm:ss').format(data.exportedAt),
      'Local device time',
    );
    addTextRow(
      'Forecast As-Of Date',
      formatIsoDate(asOf),
      'Projected cash flows occur strictly after this date (except existing overdue card balances placed in Month 0).',
    );
    addTextRow(
      'Forecast Start / End Range',
      '$startRange to $endRange',
      '${scenario.horizonMonths}-month horizon (${buckets.length} monthly buckets; first month is partial remaining days).',
    );
    addTextRow(
      'Display Currency',
      '${spec.code} (${spec.symbol})',
      'All currency cells are stored as numeric values formatted to 2 decimal places.',
    );

    // Initial Starting Balance & Included Liquid Accounts
    final includedNames = data.includedLiquidAccounts
        .map((a) => '${a.account.name} (${a.account.currencyCode})')
        .toList(growable: false);
    addMoneyRow(
      'Initial Starting Balance',
      result.openingCashMinor,
      result.isOpeningCashOverridden
          ? 'Manual override active (computed ledger liquid cash was ${_formatMoney(data.ledgerLiquidCashMinor, spec)}).'
          : 'Sum of ${data.includedLiquidAccounts.length} active liquid money account(s): ${includedNames.isEmpty ? "None" : includedNames.join(", ")}.',
    );
    if (result.isOpeningCashOverridden) {
      addMoneyRow(
        'Ledger Liquid Cash (Before Override)',
        data.ledgerLiquidCashMinor,
        'Actual sum of liquid accounts: ${includedNames.isEmpty ? "None" : includedNames.join(", ")}.',
      );
    }
    for (final bal in data.includedLiquidAccounts) {
      final convertedMinor = ForecastResult.convertToTargetMinor(
        sourceMinor: bal.balanceMinor,
        sourceCurrencyCode: bal.account.currencyCode,
        targetSpec: spec,
        currencies: data.currencies,
        fxRates: data.fxRates,
      );
      final fxNote = bal.account.currencyCode.toUpperCase() != spec.code.toUpperCase()
          ? 'Converted from ${bal.account.currencyCode} ${_formatMoney(bal.balanceMinor, CurrencySpec(code: bal.account.currencyCode, symbol: '${bal.account.currencyCode} '))}'
          : 'Included liquid account (${bal.account.uuid})';
      addMoneyRow(
        'Included Account: ${bal.account.name}',
        convertedMinor,
        fxNote,
      );
    }

    // Payroll / Income assumptions
    addMoneyRow(
      'Take-Home Pay per Cutoff',
      result.effectiveNetPayPerCutoffMinor,
      result.isNetPayOverridden
          ? 'Manual override active. Paydays: day $firstPayday & day $secondPayday.'
          : 'Auto from latest completed payslip / payroll profile. Paydays: day $firstPayday & day $secondPayday.',
    );
    addMoneyRow(
      'Monthly Base Salary (for % Extras)',
      result.effectiveBaseSalaryMonthlyMinor,
      'Used when a What-If adjustment is specified as % of monthly salary.',
    );

    // Daily Spending Plan rate & calculation method
    addTextRow(
      'Daily Spending Plan Mode',
      '${scenario.variableMode.label} (${scenario.variableMode.dbValue})',
      scenario.variableMode.description,
    );
    switch (scenario.variableMode) {
      case VariableSpendMode.weekdaySplit:
        final busyDays = (scenario.highSpendWeekdays.toList()..sort())
            .map((d) => _weekdayNames[d] ?? '$d')
            .join(', ');
        addMoneyRow(
          'Daily Plan: Busy-Day Rate',
          scenario.highDayCapMinor,
          'Applied on: ${busyDays.isEmpty ? "None" : busyDays}.',
        );
        addMoneyRow(
          'Daily Plan: Quiet-Day Rate',
          scenario.lowDayCapMinor,
          'Applied on all other days of the week.',
        );
        addTextRow(
          'Daily Plan Calculation Method',
          '(Busy Days × Busy-Day Rate) + (Quiet Days × Quiet-Day Rate)',
          'Calculated over remaining days in Month 0 and full calendar days in later months.',
        );
      case VariableSpendMode.flatDaily:
        addMoneyRow(
          'Daily Plan: Flat Daily Rate',
          scenario.flatDailyCapMinor,
          'Fixed daily spending allowance.',
        );
        addTextRow(
          'Daily Plan Calculation Method',
          'Projected Days × Flat Daily Rate',
          'Calculated over remaining days in Month 0 and full calendar days in later months.',
        );
      case VariableSpendMode.historicalPace:
        addMoneyRow(
          'Daily Plan: Historical Daily Run-Rate',
          result.dailyRunRateMinor,
          'Lookback window: ${scenario.lookbackDays} days (${result.runRateElapsedDays} elapsed days, total recent expense ${_formatMoney(data.runRate.totalExpenseMinor, spec)}).',
        );
        addTextRow(
          'Daily Plan Calculation Method',
          'Projected Days × Historical Daily Run-Rate',
          'Uses average daily discretionary expense over the configured lookback window.',
        );
      case VariableSpendMode.flatMonthly:
        addMoneyRow(
          'Daily Plan: Monthly Budget Cap',
          scenario.flatMonthlyCapMinor,
          'Fixed monthly everyday spending allowance.',
        );
        addTextRow(
          'Daily Plan Calculation Method',
          'Full Monthly Cap (prorated by remaining days in Month 0)',
          'Month 0 uses round(Monthly Cap × Remaining Days / Calendar Days in Month).',
        );
      case VariableSpendMode.dayByDay:
        final isCustom = scenario.weekdayCapsMinor != null;
        final rates = result.effectiveWeekdayRatesMinor;
        final summaryParts = [
          for (var d = DateTime.monday; d <= DateTime.sunday; d++)
            '${_weekdayNames[d]} ${_formatMoney(rates[d] ?? 0, spec)}',
        ].join(', ');
        addTextRow(
          'Daily Plan: Per-Weekday Rates (Mon–Sun)',
          summaryParts,
          isCustom
              ? 'Custom user overrides active.'
              : 'Live historical averages over ${scenario.lookbackDays}-day lookback window.',
        );
        addTextRow(
          'Daily Plan Calculation Method',
          'SUM(Weekday Count in Month × Weekday Rate for Mon..Sun)',
          'Uses exact calendar occurrences of each weekday (remaining days only in Month 0).',
        );
    }

    // Safe Limit (Break-Even) Threshold
    final be = result.breakEven;
    addTextRow(
      'Safe Limit Status',
      be.isFeasible ? 'Feasible' : 'Shortfall (Infeasible)',
      be.isFeasible
          ? 'Bottleneck month: ${be.bottleneckMonthKey ?? "None"}.'
          : 'Bills & loans exceed cash + income by ${be.bottleneckMonthKey ?? "horizon"} even at 0 discretionary spend.',
    );
    addMoneyRow(
      be.isWeekdaySplitHighCap
          ? 'Safe Limit Threshold (Max Busy-Day Cap)'
          : be.isDayByDayScaled
              ? 'Safe Limit Threshold (Scaled Daily Avg)'
              : 'Safe Limit Threshold (Max Daily Cap)',
      be.dailyCapMinor,
      be.isWeekdaySplitHighCap
          ? 'Maximum busy-day cap to keep ending balance >= 0 while holding quiet days at ${_formatMoney(be.lowDayCapMinor ?? 0, spec)}.'
          : be.isDayByDayScaled
              ? 'Uniformly scaled day-by-day plan (${_formatMoney(be.scaledWeeklyTotalMinor, spec)}/wk${be.dayByDayScaleFactor != null ? ", ${(be.dayByDayScaleFactor! * 100).round()}% of plan" : ""}) to keep ending balance >= 0.'
              : 'Maximum flat daily spend across all projected days to keep ending balance >= 0.',
    );
    addMoneyRow(
      'Lowest Projected Balance (Trough)',
      result.troughBucket.endingCashMinor,
      'Occurs in ${result.troughBucket.monthKey} (${result.troughBucket.label}).',
    );
    addMoneyRow(
      'Horizon Ending Balance',
      result.horizonEndingCashMinor,
      'Projected balance at end of $endRange.',
    );

    // Reconciliation & audit diagnostics
    addTextRow(
      'Reconciliation Rule (Sheets 1 & 2)',
      'SUMIFS(Itemized Breakdown Amount by Month) = Monthly Summary Net Cash Flow',
      'Sheet 1 Income includes regular paydays + Extra Income What-If items; Sheet 1 Bills includes fixed recurring bills only; Sheet 1 Card & Loan Payments combines loan/BNPL installments + one-off existing revolving card balances due; Sheet 2 uses signed amounts (+ inflow, - outflow).',
    );

    final unprojectedStaticInstallments = data.schedulesByUuid.values
        .where(
          (s) =>
              s.active &&
              s.kind == ScheduleKind.installment &&
              s.timingMode == ScheduleTimingMode.staticTiming,
        )
        .map((s) => s.name)
        .toList(growable: false);
    if (unprojectedStaticInstallments.isNotEmpty) {
      addTextRow(
        'Audit Flag: Static-Timing Loans Not Projected',
        '${unprojectedStaticInstallments.length} schedule(s)',
        'Active installment schedules using static timing (no child occurrences) are currently not projected by CashFlowProjector: ${unprojectedStaticInstallments.join(", ")}.',
      );
    }

    final unprojectedIncomeSchedules = data.schedulesByUuid.values
        .where((s) => s.active && s.kind == ScheduleKind.income)
        .map((s) => s.name)
        .toList(growable: false);
    if (unprojectedIncomeSchedules.isNotEmpty) {
      addTextRow(
        'Audit Flag: Recurring Income Schedules Not Projected',
        '${unprojectedIncomeSchedules.length} schedule(s)',
        'CashFlowProjector only projects Payroll Profile paydays; recurring income schedules are excluded: ${unprojectedIncomeSchedules.join(", ")}.',
      );
    }

    sheet.setColumnWidth(0, 38.0);
    sheet.setColumnWidth(1, 34.0);
    sheet.setColumnWidth(2, 72.0);
  }

  static _ItemizedRowData _describeLineItem({
    required ForecastLineItem item,
    required CashForecastExportData data,
    required Map<String, ScheduleOccurrence> occByUuid,
    required Map<String, List<ScheduleOccurrence>> allOccsBySchedule,
    required Map<String, List<ScheduleOccurrence>> unpaidOccsBySchedule,
    required Map<String, int> staticBillEmittedSoFar,
    required int firstPayday,
    required int secondPayday,
  }) {
    final fxTag = item.sourceCurrencyCode.toUpperCase() !=
            data.result.currencySpec.code.toUpperCase()
        ? ' [FX ${item.sourceCurrencyCode}]'
        : '';

    switch (item.kind) {
      case ForecastLineItemKind.income:
        final employer = data.payrollProfile?.employerName.trim() ?? '';
        final source = data.result.isNetPayOverridden
            ? (employer.isNotEmpty ? '$employer (Override)' : 'Manual Net Pay Override')
            : (employer.isNotEmpty ? employer : 'Payroll Profile');
        final recordId = data.payrollProfile != null
            ? 'payroll:${data.payrollProfile!.uuid}'
            : 'scenario:${data.scenario.uuid}';
        return _ItemizedRowData(
          category: 'Income',
          description: '${item.title} (${item.date})$fxTag',
          sourceAccountOrPartner: source,
          ruleType: 'Recurring',
          startDate: item.date,
          endDateOrRemaining: 'Ongoing (Paydays: $firstPayday & $secondPayday)',
          sourceRecordId: recordId,
        );

      case ForecastLineItemKind.fixedBill:
        final sched = item.scheduleUuid != null
            ? data.schedulesByUuid[item.scheduleUuid!]
            : null;
        final occ = _resolveOccurrence(item, occByUuid, allOccsBySchedule);
        final source = _resolveScheduleSourceLabel(sched, data);
        final subtitlePart = (item.subtitle != null &&
                item.subtitle!.trim().isNotEmpty &&
                item.subtitle!.trim() != item.title.trim())
            ? ' — ${item.subtitle!.trim()}'
            : '';
        final desc = '${item.title}$subtitlePart (Due ${item.date})$fxTag';

        if (sched == null) {
          return _ItemizedRowData(
            category: 'Bill',
            description: desc,
            sourceAccountOrPartner: source,
            ruleType: 'Recurring',
            startDate: item.date,
            endDateOrRemaining: 'Unknown',
            sourceRecordId: item.scheduleUuid != null
                ? 'schedule:${item.scheduleUuid}'
                : 'bill',
          );
        }

        if (sched.timingMode == ScheduleTimingMode.staticTiming) {
          final cadence = sched.cadenceUuid != null
              ? data.cadencesByUuid[sched.cadenceUuid!]
              : null;
          final emitted = (staticBillEmittedSoFar[sched.uuid] ?? 0) + 1;
          staticBillEmittedSoFar[sched.uuid] = emitted;

          final String endInfo;
          if (sched.remainingCycles == null) {
            endInfo = 'No end date (Ongoing)';
          } else {
            final remainingAfter =
                (sched.remainingCycles! - emitted).clamp(0, 999999);
            final estEnd = cadence != null
                ? _estimateStaticEndDate(
                    sched.nextRunDate,
                    cadence,
                    sched.remainingCycles!,
                  )
                : null;
            endInfo = estEnd != null
                ? '$estEnd ($remainingAfter left after this; ${sched.remainingCycles} total rem.)'
                : '$remainingAfter left after this (${sched.remainingCycles} total rem.)';
          }

          return _ItemizedRowData(
            category: 'Bill',
            description: desc,
            sourceAccountOrPartner: source,
            ruleType: 'Recurring',
            startDate: sched.nextRunDate,
            endDateOrRemaining: endInfo,
            sourceRecordId: 'schedule:${sched.uuid}',
          );
        }

        final allOccs = allOccsBySchedule[sched.uuid] ?? const [];
        final unpaidOccs = unpaidOccsBySchedule[sched.uuid] ?? const [];
        final startDate = allOccs.isNotEmpty ? allOccs.first.dueDate : sched.nextRunDate;
        final isOneTime = sched.timingMode == ScheduleTimingMode.oneTime ||
            allOccs.length <= 1;
        final String endInfo;
        if (isOneTime) {
          endInfo = 'One-time (${occ?.dueDate ?? item.date})';
        } else {
          final lastUnpaid = unpaidOccs.isNotEmpty ? unpaidOccs.last.dueDate : item.date;
          final remainingFromHere = occ != null
              ? unpaidOccs
                  .where((o) => _compareOccurrences(o, occ) >= 0)
                  .length
              : unpaidOccs.length;
          endInfo = '$lastUnpaid ($remainingFromHere of ${unpaidOccs.length} unpaid left)';
        }

        return _ItemizedRowData(
          category: 'Bill',
          description: desc,
          sourceAccountOrPartner: source,
          ruleType: isOneTime ? 'One-time' : 'Recurring',
          startDate: startDate,
          endDateOrRemaining: endInfo,
          sourceRecordId: occ != null
              ? 'schedule:${sched.uuid} / occ:${occ.uuid}'
              : 'schedule:${sched.uuid}',
        );

      case ForecastLineItemKind.cardBalanceDue:
        final acct = item.accountUuid != null
            ? data.accountsByUuid[item.accountUuid!]
            : null;
        final provider = acct?.providerUuid != null
            ? data.providersByUuid[acct!.providerUuid!]
            : null;
        final sourceParts = <String>[
          if (acct != null) acct.name else item.title,
          if (provider != null && provider.name != (acct?.name ?? item.title))
            provider.name,
        ];
        final subtitlePart = (item.subtitle != null && item.subtitle!.trim().isNotEmpty)
            ? ' — ${item.subtitle!.trim()}'
            : '';
        return _ItemizedRowData(
          category: 'Card & Loan Payments',
          description: '${item.title}$subtitlePart (Due ${item.date})$fxTag',
          sourceAccountOrPartner: sourceParts.join(' · '),
          ruleType: 'One-time',
          startDate: item.date,
          endDateOrRemaining: 'One-time card balance (${item.date})',
          sourceRecordId: item.accountUuid != null
              ? 'account:${item.accountUuid}'
              : 'card_balance',
        );

      case ForecastLineItemKind.loanInstallment:
        final sched = item.scheduleUuid != null
            ? data.schedulesByUuid[item.scheduleUuid!]
            : null;
        final occ = _resolveOccurrence(item, occByUuid, allOccsBySchedule);
        final source = _resolveScheduleSourceLabel(sched, data);
        final allOccs = item.scheduleUuid != null
            ? (allOccsBySchedule[item.scheduleUuid!] ?? const [])
            : const <ScheduleOccurrence>[];
        final unpaidOccs = item.scheduleUuid != null
            ? (unpaidOccsBySchedule[item.scheduleUuid!] ?? const [])
            : const <ScheduleOccurrence>[];

        final subtitlePart = (item.subtitle != null && item.subtitle!.trim().isNotEmpty)
            ? ' — ${item.subtitle!.trim()}'
            : '';
        final finalTag = item.isFinalLoanPayment ? ' [Final Payment]' : '';
        final desc = '${item.title}$subtitlePart (Due ${item.date})$finalTag$fxTag';

        final startDate = allOccs.isNotEmpty
            ? allOccs.first.dueDate
            : (sched?.nextRunDate ?? item.date);
        final lastUnpaid = unpaidOccs.isNotEmpty ? unpaidOccs.last.dueDate : item.date;
        final remainingAfterThis = occ != null
            ? unpaidOccs.where((o) => _compareOccurrences(o, occ) > 0).length
            : (unpaidOccs.isNotEmpty ? unpaidOccs.length - 1 : 0);
        final seqPart = occ != null && allOccs.isNotEmpty
            ? '#${occ.sequence}/${allOccs.length}, '
            : '';
        final endInfo =
            '$lastUnpaid ($seqPart$remainingAfterThis remaining after this)';

        return _ItemizedRowData(
          category: 'Loan',
          description: desc,
          sourceAccountOrPartner: source,
          ruleType: 'Installment',
          startDate: startDate,
          endDateOrRemaining: endInfo,
          sourceRecordId: occ != null && item.scheduleUuid != null
              ? 'schedule:${item.scheduleUuid} / occ:${occ.uuid}'
              : 'schedule:${item.scheduleUuid ?? ""}',
        );

      case ForecastLineItemKind.whatIfInflow:
      case ForecastLineItemKind.whatIfOutflow:
        final adj = item.adjustmentUuid != null
            ? data.adjustmentsByUuid[item.adjustmentUuid!]
            : null;
        final dirLabel = item.kind == ForecastLineItemKind.whatIfInflow
            ? 'Extra Income'
            : 'Extra Expense';
        final notesPart = (item.subtitle != null && item.subtitle!.trim().isNotEmpty)
            ? ' — ${item.subtitle!.trim()}'
            : '';
        return _ItemizedRowData(
          category: 'Extra',
          description: '${item.title}$notesPart ($dirLabel, ${item.date})$fxTag',
          sourceAccountOrPartner: 'What-If Scenario (${data.scenario.name})',
          ruleType: 'One-time',
          startDate: adj?.targetDate ?? item.date,
          endDateOrRemaining: adj?.targetDate ?? item.date,
          sourceRecordId: 'adjustment:${item.adjustmentUuid ?? ""}',
        );
    }
  }

  static String _describeDailySpendRow(
    MonthlyForecastBucket bucket,
    CashForecastExportData data,
    int daysInCalendarMonth,
  ) {
    final spec = data.result.currencySpec;
    final scenario = data.scenario;
    final dayLabel = bucket.isPartialFirstMonth
        ? '${bucket.totalDays} remaining days'
        : '${bucket.totalDays} days';
    return switch (scenario.variableMode) {
      VariableSpendMode.weekdaySplit =>
        'Daily Spend Estimate ($dayLabel: ${bucket.highDays} busy × ${_formatMoney(scenario.highDayCapMinor, spec)} + ${bucket.lowDays} quiet × ${_formatMoney(scenario.lowDayCapMinor, spec)})',
      VariableSpendMode.flatDaily =>
        'Daily Spend Estimate ($dayLabel × ${_formatMoney(scenario.flatDailyCapMinor, spec)}/day)',
      VariableSpendMode.historicalPace =>
        'Daily Spend Estimate ($dayLabel × ${_formatMoney(data.result.dailyRunRateMinor, spec)}/day avg)',
      VariableSpendMode.flatMonthly => bucket.isPartialFirstMonth
          ? 'Daily Spend Estimate (prorated ${bucket.totalDays}/$daysInCalendarMonth days of ${_formatMoney(scenario.flatMonthlyCapMinor, spec)}/mo)'
          : 'Daily Spend Estimate (monthly cap ${_formatMoney(scenario.flatMonthlyCapMinor, spec)})',
      VariableSpendMode.dayByDay =>
        'Daily Spend Estimate ($dayLabel, Day-by-Day: ${[
          for (var d = DateTime.monday; d <= DateTime.sunday; d++)
            if ((bucket.weekdayCounts[d] ?? 0) > 0)
              '${bucket.weekdayCounts[d]}×${_weekdayNames[d]}@${_formatMoney(data.result.effectiveWeekdayRatesMinor[d] ?? 0, spec)}',
        ].join(", ")})',
    };
  }

  static String _formatMoney(int minor, CurrencySpec spec) {
    final major = _minorToMajor(minor, spec);
    final formatted = NumberFormat('#,##0.00').format(major.abs());
    return minor < 0 ? '-${spec.symbol}$formatted' : '${spec.symbol}$formatted';
  }

  static ScheduleOccurrence? _resolveOccurrence(
    ForecastLineItem item,
    Map<String, ScheduleOccurrence> occByUuid,
    Map<String, List<ScheduleOccurrence>> allOccsBySchedule,
  ) {
    if (item.occurrenceUuid != null) {
      final direct = occByUuid[item.occurrenceUuid!];
      if (direct != null) return direct;
    }
    if (item.scheduleUuid == null) return null;
    final list = allOccsBySchedule[item.scheduleUuid!];
    if (list == null) return null;
    for (final occ in list) {
      if (occ.dueDate == item.date &&
          occ.amountMinor == item.originalAmountMinor) {
        return occ;
      }
    }
    return null;
  }

  static String _resolveScheduleSourceLabel(
    LedgerSchedule? sched,
    CashForecastExportData data,
  ) {
    if (sched == null) return '—';
    final tmpl = ScheduleTemplate.fromJsonString(sched.templateJson);
    final parts = <String>[];
    void addUnique(String? value) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty && !parts.contains(trimmed)) {
        parts.add(trimmed);
      }
    }

    final payAccUuid = sched.accountUuid ?? tmpl.paymentOrDepositAccountUuid;
    if (payAccUuid != null) {
      addUnique(data.accountsByUuid[payAccUuid]?.name);
    }
    if (tmpl.liabilityAccountUuid != null) {
      addUnique(data.accountsByUuid[tmpl.liabilityAccountUuid!]?.name);
    }
    if (sched.providerUuid != null) {
      addUnique(data.providersByUuid[sched.providerUuid!]?.name);
    }
    if (sched.merchantUuid != null) {
      addUnique(data.merchantsByUuid[sched.merchantUuid!]?.name);
    }
    return parts.isEmpty ? '—' : parts.join(' · ');
  }

  static String? _estimateStaticEndDate(
    String startIso,
    ScheduleCadence cadence,
    int remainingCycles,
  ) {
    if (remainingCycles <= 0) return startIso;
    var cursor = startIso;
    final steps = (remainingCycles - 1).clamp(0, 240);
    for (var i = 0; i < steps; i++) {
      cursor = advanceScheduleNextRunDate(cursor, cadence);
    }
    return cursor;
  }

  static int _compareOccurrences(ScheduleOccurrence a, ScheduleOccurrence b) {
    final cmp = a.dueDate.compareTo(b.dueDate);
    return cmp != 0 ? cmp : a.sequence.compareTo(b.sequence);
  }

  static double _minorToMajor(int minor, CurrencySpec spec) {
    final factor = spec.minorUnitFactor;
    if (factor <= 1) return minor.toDouble();
    return double.parse((minor / factor).toStringAsFixed(2));
  }

  static void _setTextCell(
    Sheet sheet, {
    required int col,
    required int row,
    required String value,
    CellStyle? style,
  }) {
    final cell = sheet.cell(
      CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
    );
    cell.value = TextCellValue(value);
    if (style != null) {
      cell.cellStyle = style;
    }
  }

  static void _setCurrencyCell(
    Sheet sheet, {
    required int col,
    required int row,
    required int minor,
    required CurrencySpec spec,
    required CellStyle style,
  }) {
    final cell = sheet.cell(
      CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
    );
    cell.value = DoubleCellValue(_minorToMajor(minor, spec));
    cell.cellStyle = style;
  }

  /// Injects OOXML top-row freeze panes (`ySplit="1"`, `topLeftCell="A2"`,
  /// `state="frozen"`) into every worksheet XML inside the encoded `.xlsx`.
  static Uint8List _freezeTopRowOnAllSheets(Uint8List xlsxBytes) {
    final archive = ZipDecoder().decodeBytes(xlsxBytes);
    final outArchive = Archive();

    for (final file in archive.files) {
      if (!file.isFile) continue;
      final rawBytes = file.content as List<int>;
      if (!_worksheetPathPattern.hasMatch(file.name)) {
        outArchive.addFile(ArchiveFile(file.name, rawBytes.length, rawBytes));
        continue;
      }

      final xmlText = utf8.decode(rawBytes);
      final document = XmlDocument.parse(xmlText);
      final worksheet = document.rootElement;

      var sheetViews = worksheet.getElement('sheetViews');
      if (sheetViews == null) {
        sheetViews = XmlElement(XmlName('sheetViews'), [], [
          XmlElement(
            XmlName('sheetView'),
            [XmlAttribute(XmlName('workbookViewId'), '0')],
          ),
        ]);
        // Insert before sheetFormatPr / cols / sheetData per ECMA-376 order.
        final insertIdx = worksheet.children.indexWhere(
          (node) =>
              node is XmlElement &&
              (node.name.local == 'sheetFormatPr' ||
                  node.name.local == 'cols' ||
                  node.name.local == 'sheetData'),
        );
        if (insertIdx >= 0) {
          worksheet.children.insert(insertIdx, sheetViews);
        } else {
          worksheet.children.add(sheetViews);
        }
      }

      var sheetView = sheetViews.getElement('sheetView');
      if (sheetView == null) {
        sheetView = XmlElement(
          XmlName('sheetView'),
          [XmlAttribute(XmlName('workbookViewId'), '0')],
        );
        sheetViews.children.add(sheetView);
      }

      sheetView.children.removeWhere(
        (node) =>
            node is XmlElement &&
            (node.name.local == 'pane' || node.name.local == 'selection'),
      );
      sheetView.children.addAll([
        XmlElement(XmlName('pane'), [
          XmlAttribute(XmlName('ySplit'), '1'),
          XmlAttribute(XmlName('topLeftCell'), 'A2'),
          XmlAttribute(XmlName('activePane'), 'bottomLeft'),
          XmlAttribute(XmlName('state'), 'frozen'),
        ]),
        XmlElement(XmlName('selection'), [
          XmlAttribute(XmlName('pane'), 'bottomLeft'),
          XmlAttribute(XmlName('activeCell'), 'A2'),
          XmlAttribute(XmlName('sqref'), 'A2'),
        ]),
      ]);

      final updatedBytes = utf8.encode(document.toXmlString());
      outArchive.addFile(
        ArchiveFile(file.name, updatedBytes.length, updatedBytes),
      );
    }

    final reencoded = ZipEncoder().encode(outArchive);
    if (reencoded == null) {
      throw StateError('Failed to re-encode frozen cash forecast workbook.');
    }
    return Uint8List.fromList(reencoded);
  }
}

class _ItemizedRowData {
  final String category;
  final String description;
  final String sourceAccountOrPartner;
  final String ruleType;
  final String startDate;
  final String endDateOrRemaining;
  final String sourceRecordId;

  const _ItemizedRowData({
    required this.category,
    required this.description,
    required this.sourceAccountOrPartner,
    required this.ruleType,
    required this.startDate,
    required this.endDateOrRemaining,
    required this.sourceRecordId,
  });
}
