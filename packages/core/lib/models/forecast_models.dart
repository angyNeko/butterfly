// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../money/currency_converter.dart';
import '../money/money.dart';
import 'ledger_models.dart';
import 'masterdata_models.dart';
import 'payslip_models.dart';

/// Selectable projection horizon lengths.
enum ForecastHorizon {
  m3(3, '3M'),
  m6(6, '6M'),
  m12(12, '12M');

  final int months;
  final String label;
  const ForecastHorizon(this.months, this.label);

  String get longLabel => '$months months';

  static ForecastHorizon fromMonths(int months) => switch (months) {
        3 => ForecastHorizon.m3,
        12 => ForecastHorizon.m12,
        _ => ForecastHorizon.m6,
      };
}

/// Discretionary variable spend modeling mode for each projected month.
enum VariableSpendMode {
  historicalPace(
    'historical_pace',
    'Usual Pace',
    'Uses your recent average daily spending.',
  ),
  flatDaily(
    'flat_daily',
    'Daily Budget',
    'Same everyday spending budget every day.',
  ),
  weekdaySplit(
    'weekday_split',
    'Busy vs. Quiet Days',
    'Higher budget on busy days, lower budget on quiet days.',
  ),
  flatMonthly(
    'flat_monthly',
    'Monthly Budget',
    'One total everyday spending budget per month.',
  );

  final String dbValue;
  final String label;
  final String description;
  const VariableSpendMode(this.dbValue, this.label, this.description);

  static VariableSpendMode fromDbValue(String? value) => switch (value) {
        'historical_pace' => VariableSpendMode.historicalPace,
        'flat_daily' => VariableSpendMode.flatDaily,
        'weekday_split' => VariableSpendMode.weekdaySplit,
        'flat_monthly' => VariableSpendMode.flatMonthly,
        _ => VariableSpendMode.weekdaySplit,
      };
}

/// Direction of a What-If adjustment.
enum AdjustmentDirection {
  inflow('inflow', 'Extra Income'),
  outflow('outflow', 'One-Time Expense');

  final String dbValue;
  final String label;
  const AdjustmentDirection(this.dbValue, this.label);

  static AdjustmentDirection fromDbValue(String? value) => switch (value) {
        'inflow' => AdjustmentDirection.inflow,
        _ => AdjustmentDirection.outflow,
      };
}

/// How a What-If adjustment's amount is specified.
enum AdjustmentAmountMode {
  fixed('fixed', 'Fixed Amount'),
  percentOfBaseSalary('percent_of_base_salary', '% of Monthly Salary');

  final String dbValue;
  final String label;
  const AdjustmentAmountMode(this.dbValue, this.label);

  static AdjustmentAmountMode fromDbValue(String? value) => switch (value) {
        'percent_of_base_salary' => AdjustmentAmountMode.percentOfBaseSalary,
        _ => AdjustmentAmountMode.fixed,
      };
}

/// Local-only forecast configuration & scenario parameters.
class ProjectionScenario {
  static const String defaultUuid = 'default_scenario';
  static const Set<int> defaultHighSpendWeekdays = {
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
  };

  final String uuid;
  final String name;
  final int horizonMonths;
  final VariableSpendMode variableMode;
  final int? openingCashOverrideMinor;
  final int? netPayPerCutoffOverrideMinor;
  final int? baseSalaryMonthlyMinor;
  final int? firstPaydayDay;
  final int? secondPaydayDay;
  final int lookbackDays;
  final int flatDailyCapMinor;
  final int flatMonthlyCapMinor;
  final int highDayCapMinor;
  final int lowDayCapMinor;
  final Set<int> highSpendWeekdays;
  final bool showFixedOnlyCurve;
  final int updatedAt;

  const ProjectionScenario({
    this.uuid = defaultUuid,
    this.name = 'My Plan',
    this.horizonMonths = 6,
    this.variableMode = VariableSpendMode.weekdaySplit,
    this.openingCashOverrideMinor,
    this.netPayPerCutoffOverrideMinor,
    this.baseSalaryMonthlyMinor,
    this.firstPaydayDay,
    this.secondPaydayDay,
    this.lookbackDays = 30,
    this.flatDailyCapMinor = 50000,
    this.flatMonthlyCapMinor = 1500000,
    this.highDayCapMinor = 70000,
    this.lowDayCapMinor = 20000,
    this.highSpendWeekdays = defaultHighSpendWeekdays,
    this.showFixedOnlyCurve = false,
    this.updatedAt = 0,
  });

  ForecastHorizon get horizon => ForecastHorizon.fromMonths(horizonMonths);

  ProjectionScenario copyWith({
    String? uuid,
    String? name,
    int? horizonMonths,
    VariableSpendMode? variableMode,
    int? openingCashOverrideMinor,
    bool clearOpeningCashOverride = false,
    int? netPayPerCutoffOverrideMinor,
    bool clearNetPayPerCutoffOverride = false,
    int? baseSalaryMonthlyMinor,
    bool clearBaseSalaryMonthly = false,
    int? firstPaydayDay,
    bool clearFirstPaydayDay = false,
    int? secondPaydayDay,
    bool clearSecondPaydayDay = false,
    int? lookbackDays,
    int? flatDailyCapMinor,
    int? flatMonthlyCapMinor,
    int? highDayCapMinor,
    int? lowDayCapMinor,
    Set<int>? highSpendWeekdays,
    bool? showFixedOnlyCurve,
    int? updatedAt,
  }) =>
      ProjectionScenario(
        uuid: uuid ?? this.uuid,
        name: name ?? this.name,
        horizonMonths: horizonMonths ?? this.horizonMonths,
        variableMode: variableMode ?? this.variableMode,
        openingCashOverrideMinor: clearOpeningCashOverride
            ? null
            : (openingCashOverrideMinor ?? this.openingCashOverrideMinor),
        netPayPerCutoffOverrideMinor: clearNetPayPerCutoffOverride
            ? null
            : (netPayPerCutoffOverrideMinor ?? this.netPayPerCutoffOverrideMinor),
        baseSalaryMonthlyMinor: clearBaseSalaryMonthly
            ? null
            : (baseSalaryMonthlyMinor ?? this.baseSalaryMonthlyMinor),
        firstPaydayDay:
            clearFirstPaydayDay ? null : (firstPaydayDay ?? this.firstPaydayDay),
        secondPaydayDay: clearSecondPaydayDay
            ? null
            : (secondPaydayDay ?? this.secondPaydayDay),
        lookbackDays: (lookbackDays ?? this.lookbackDays).clamp(14, 30),
        flatDailyCapMinor: flatDailyCapMinor ?? this.flatDailyCapMinor,
        flatMonthlyCapMinor: flatMonthlyCapMinor ?? this.flatMonthlyCapMinor,
        highDayCapMinor: highDayCapMinor ?? this.highDayCapMinor,
        lowDayCapMinor: lowDayCapMinor ?? this.lowDayCapMinor,
        highSpendWeekdays: highSpendWeekdays ?? this.highSpendWeekdays,
        showFixedOnlyCurve: showFixedOnlyCurve ?? this.showFixedOnlyCurve,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

/// Toggleable What-If one-off inflow/outflow adjustment stored locally.
class ProjectionAdjustment {
  final String uuid;
  final String scenarioUuid;
  final String title;
  final AdjustmentDirection direction;
  final String targetDate;
  final AdjustmentAmountMode amountMode;
  final int amountMinor;
  final int? percentBps;
  final bool enabled;
  final String? notes;
  final int sortOrder;
  final int updatedAt;

  const ProjectionAdjustment({
    required this.uuid,
    this.scenarioUuid = ProjectionScenario.defaultUuid,
    required this.title,
    required this.direction,
    required this.targetDate,
    this.amountMode = AdjustmentAmountMode.fixed,
    this.amountMinor = 0,
    this.percentBps,
    this.enabled = true,
    this.notes,
    this.sortOrder = 0,
    this.updatedAt = 0,
  });

  /// Resolves the effective integer minor-unit amount given
  /// [effectiveBaseSalaryMonthlyMinor].
  int resolvedAmountMinor(int effectiveBaseSalaryMonthlyMinor) {
    if (amountMode == AdjustmentAmountMode.fixed) {
      return amountMinor < 0 ? 0 : amountMinor;
    }
    final bps = percentBps ?? 0;
    if (bps <= 0 || effectiveBaseSalaryMonthlyMinor <= 0) return 0;
    return (((BigInt.from(effectiveBaseSalaryMonthlyMinor) * BigInt.from(bps)) +
                BigInt.from(5000)) ~/
            BigInt.from(10000))
        .toInt();
  }

  ProjectionAdjustment copyWith({
    String? uuid,
    String? scenarioUuid,
    String? title,
    AdjustmentDirection? direction,
    String? targetDate,
    AdjustmentAmountMode? amountMode,
    int? amountMinor,
    int? percentBps,
    bool clearPercentBps = false,
    bool? enabled,
    String? notes,
    bool clearNotes = false,
    int? sortOrder,
    int? updatedAt,
  }) =>
      ProjectionAdjustment(
        uuid: uuid ?? this.uuid,
        scenarioUuid: scenarioUuid ?? this.scenarioUuid,
        title: title ?? this.title,
        direction: direction ?? this.direction,
        targetDate: targetDate ?? this.targetDate,
        amountMode: amountMode ?? this.amountMode,
        amountMinor: amountMinor ?? this.amountMinor,
        percentBps: clearPercentBps ? null : (percentBps ?? this.percentBps),
        enabled: enabled ?? this.enabled,
        notes: clearNotes ? null : (notes ?? this.notes),
        sortOrder: sortOrder ?? this.sortOrder,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

/// Historical variable spend run-rate over a 14–30 day lookback window.
class VariableSpendRunRate {
  final int totalExpenseMinor;
  final int elapsedDays;
  final String? earliestExpenseDate;
  final int lookbackDays;
  final String currencyCode;

  const VariableSpendRunRate({
    required this.totalExpenseMinor,
    required this.elapsedDays,
    this.earliestExpenseDate,
    required this.lookbackDays,
    this.currencyCode = 'PHP',
  });

  static const empty = VariableSpendRunRate(
    totalExpenseMinor: 0,
    elapsedDays: 1,
    lookbackDays: 30,
  );

  int get dailyRunRateMinor =>
      elapsedDays <= 0 ? 0 : (totalExpenseMinor / elapsedDays).round();
}

/// Kind of itemized event inside a monthly forecast breakdown.
enum ForecastLineItemKind {
  income,
  fixedBill,
  loanInstallment,
  cardBalanceDue,
  whatIfInflow,
  whatIfOutflow,
}

/// One-off existing unpaid revolving credit card balance as of `today`
/// (statement due or unbilled posted charges), never duplicating future
/// discretionary swipes or unbilled installment schedules.
class ExistingCardBalanceDue {
  final String accountUuid;
  final String accountName;

  /// ISO `YYYY-MM-DD` due date.
  final String dueDate;
  final int amountMinor;
  final String currencyCode;
  final String? subtitle;

  const ExistingCardBalanceDue({
    required this.accountUuid,
    required this.accountName,
    required this.dueDate,
    required this.amountMinor,
    this.currencyCode = 'PHP',
    this.subtitle,
  });
}

/// Single dated cash-flow event inside a [MonthlyForecastBucket].
class ForecastLineItem {
  final String date;
  final String title;
  final int amountMinor;
  final ForecastLineItemKind kind;
  final String sourceCurrencyCode;
  final int originalAmountMinor;
  final bool isFinalLoanPayment;
  final String? scheduleUuid;
  final String? adjustmentUuid;
  final String? subtitle;

  const ForecastLineItem({
    required this.date,
    required this.title,
    required this.amountMinor,
    required this.kind,
    required this.sourceCurrencyCode,
    required this.originalAmountMinor,
    this.isFinalLoanPayment = false,
    this.scheduleUuid,
    this.adjustmentUuid,
    this.subtitle,
  });

  bool get isInflow =>
      kind == ForecastLineItemKind.income ||
      kind == ForecastLineItemKind.whatIfInflow;

  bool get isFxConverted => sourceCurrencyCode != 'PHP';
}

/// Projected cash-flow totals and ending balances for a single month.
class MonthlyForecastBucket {
  final int year;
  final int month;
  final String monthKey;
  final String label;
  final String shortLabel;
  final bool isPartialFirstMonth;
  final int totalDays;
  final int highDays;
  final int lowDays;
  final int regularIncomeMinor;
  final int whatIfInflowsMinor;
  final int fixedBillsMinor;
  final int loansInstallmentsMinor;
  final int cardBalancesDueMinor;
  final int whatIfOutflowsMinor;
  final int variableSpendMinor;
  final int startingCashMinor;
  final int endingCashMinor;
  final int fixedOnlyEndingCashMinor;
  final int breakEvenEndingCashMinor;
  final List<ForecastLineItem> lineItems;

  const MonthlyForecastBucket({
    required this.year,
    required this.month,
    required this.monthKey,
    required this.label,
    required this.shortLabel,
    required this.isPartialFirstMonth,
    required this.totalDays,
    required this.highDays,
    required this.lowDays,
    required this.regularIncomeMinor,
    required this.whatIfInflowsMinor,
    required this.fixedBillsMinor,
    required this.loansInstallmentsMinor,
    this.cardBalancesDueMinor = 0,
    required this.whatIfOutflowsMinor,
    required this.variableSpendMinor,
    required this.startingCashMinor,
    required this.endingCashMinor,
    required this.fixedOnlyEndingCashMinor,
    required this.breakEvenEndingCashMinor,
    required this.lineItems,
  });

  int get totalInflowsMinor => regularIncomeMinor + whatIfInflowsMinor;

  int get fixedAndLoansMinor =>
      fixedBillsMinor + loansInstallmentsMinor + cardBalancesDueMinor;

  int get totalExpensesMinor =>
      fixedBillsMinor +
      loansInstallmentsMinor +
      cardBalancesDueMinor +
      whatIfOutflowsMinor +
      variableSpendMinor;

  int get netFlowMinor => totalInflowsMinor - totalExpensesMinor;

  MonthlyForecastBucket copyWith({
    int? breakEvenEndingCashMinor,
  }) =>
      MonthlyForecastBucket(
        year: year,
        month: month,
        monthKey: monthKey,
        label: label,
        shortLabel: shortLabel,
        isPartialFirstMonth: isPartialFirstMonth,
        totalDays: totalDays,
        highDays: highDays,
        lowDays: lowDays,
        regularIncomeMinor: regularIncomeMinor,
        whatIfInflowsMinor: whatIfInflowsMinor,
        fixedBillsMinor: fixedBillsMinor,
        loansInstallmentsMinor: loansInstallmentsMinor,
        cardBalancesDueMinor: cardBalancesDueMinor,
        whatIfOutflowsMinor: whatIfOutflowsMinor,
        variableSpendMinor: variableSpendMinor,
        startingCashMinor: startingCashMinor,
        endingCashMinor: endingCashMinor,
        fixedOnlyEndingCashMinor: fixedOnlyEndingCashMinor,
        breakEvenEndingCashMinor:
            breakEvenEndingCashMinor ?? this.breakEvenEndingCashMinor,
        lineItems: lineItems,
      );
}

/// Solution from the Auto Break-Even Solver.
class BreakEvenSolution {
  final bool isFeasible;
  final int dailyCapMinor;
  final bool isWeekdaySplitHighCap;
  final int? lowDayCapMinor;
  final String? bottleneckMonthKey;

  const BreakEvenSolution({
    required this.isFeasible,
    required this.dailyCapMinor,
    this.isWeekdaySplitHighCap = false,
    this.lowDayCapMinor,
    this.bottleneckMonthKey,
  });
}

/// Pure-Dart input bundle passed to [CashFlowProjector.project].
class ForecastInputSnapshot {
  final DateTime asOfDate;
  final CurrencySpec currencySpec;
  final List<CurrencyRecord> currencies;
  final Map<String, double> fxRates;
  final int ledgerLiquidCashMinor;
  final int? latestCompletedPayslipNetMinor;
  final PayrollProfile? payrollProfile;
  final List<LedgerSchedule> activeSchedules;
  final List<ScheduleCadence> cadences;
  final List<ScheduleOccurrence> occurrences;
  final List<ExistingCardBalanceDue> existingCardBalancesDue;
  final VariableSpendRunRate runRate;
  final ProjectionScenario scenario;
  final List<ProjectionAdjustment> adjustments;

  const ForecastInputSnapshot({
    required this.asOfDate,
    this.currencySpec = CurrencySpec.php,
    this.currencies = const [],
    this.fxRates = const {},
    required this.ledgerLiquidCashMinor,
    this.latestCompletedPayslipNetMinor,
    this.payrollProfile,
    this.activeSchedules = const [],
    this.cadences = const [],
    this.occurrences = const [],
    this.existingCardBalancesDue = const [],
    this.runRate = VariableSpendRunRate.empty,
    this.scenario = const ProjectionScenario(),
    this.adjustments = const [],
  });
}

/// Complete, synchronously computed output of [CashFlowProjector.project].
class ForecastResult {
  final int openingCashMinor;
  final bool isOpeningCashOverridden;
  final int effectiveNetPayPerCutoffMinor;
  final bool isNetPayOverridden;
  final int effectiveBaseSalaryMonthlyMinor;
  final int dailyRunRateMinor;
  final int runRateElapsedDays;
  final List<MonthlyForecastBucket> buckets;
  final MonthlyForecastBucket troughBucket;
  final int horizonEndingCashMinor;
  final BreakEvenSolution breakEven;
  final CurrencySpec currencySpec;
  final DateTime? asOfDate;

  const ForecastResult({
    required this.openingCashMinor,
    required this.isOpeningCashOverridden,
    required this.effectiveNetPayPerCutoffMinor,
    required this.isNetPayOverridden,
    required this.effectiveBaseSalaryMonthlyMinor,
    required this.dailyRunRateMinor,
    required this.runRateElapsedDays,
    required this.buckets,
    required this.troughBucket,
    required this.horizonEndingCashMinor,
    required this.breakEven,
    required this.currencySpec,
    this.asOfDate,
  });

  bool get hasNegativeTrough => troughBucket.endingCashMinor < 0;

  /// Helper to convert a foreign minor amount to [currencySpec].
  static int convertToTargetMinor({
    required int sourceMinor,
    required String sourceCurrencyCode,
    required CurrencySpec targetSpec,
    required List<CurrencyRecord> currencies,
    required Map<String, double> fxRates,
  }) {
    final upper = sourceCurrencyCode.trim().toUpperCase();
    if (upper == targetSpec.code.toUpperCase() || sourceMinor == 0) {
      return sourceMinor;
    }
    final sourceSpec = CurrencyConverter.specForCode(upper, currencies);
    final rate = CurrencyConverter.resolveRate(upper, targetSpec.code, fxRates);
    if (rate == null || rate <= 0) return sourceMinor;
    return CurrencyConverter.convertMinor(
      sourceMinor: sourceMinor,
      sourceSpec: sourceSpec,
      targetSpec: targetSpec,
      rate: rate,
    );
  }
}
