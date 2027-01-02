// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Well-known accounting codes on protected system accounts (`is_system = true`).
abstract final class SystemAccountCodes {
  static const String accountsReceivable = 'SYS_AR';
  static const String accountsPayable = 'SYS_AP';
  static const String openingBalanceEquity = 'SYS_OPENING_EQUITY';
  static const String roundingVariance = 'SYS_ROUNDING';
}

/// Fundamental double-entry accounting nature of an account or account group.
enum AccountNature {
  asset('asset'),
  liability('liability'),
  equity('equity'),
  income('income'),
  expense('expense');

  final String dbValue;
  const AccountNature(this.dbValue);

  /// Assets and expenses carry a normal debit balance (`DR - CR`).
  /// Liabilities, equity, and income carry a normal credit balance (`CR - DR`).
  bool get isDebitNormal =>
      this == AccountNature.asset || this == AccountNature.expense;

  static AccountNature fromDbValue(String value) {
    return AccountNature.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError('Unknown AccountNature: $value'),
    );
  }
}

/// Behavioral classification of an account, decoupled from UI [AccountGroup].
enum AccountSubtype {
  cash('cash'),
  bank('bank'),
  eWallet('e_wallet'),
  creditCard('credit_card'),
  creditLine('credit_line'),
  installmentLoan('installment_loan'),
  income('income'),
  expense('expense'),
  equity('equity');

  final String dbValue;
  const AccountSubtype(this.dbValue);

  bool get isLiquidCash =>
      this == AccountSubtype.cash ||
      this == AccountSubtype.bank ||
      this == AccountSubtype.eWallet;

  bool get isLiability =>
      this == AccountSubtype.creditCard ||
      this == AccountSubtype.creditLine ||
      this == AccountSubtype.installmentLoan;

  bool get isRevolvingCredit =>
      this == AccountSubtype.creditCard || this == AccountSubtype.creditLine;

  String get displayLabel => switch (this) {
        AccountSubtype.cash => 'Cash',
        AccountSubtype.bank => 'Bank Account',
        AccountSubtype.eWallet => 'E-Wallet',
        AccountSubtype.creditCard => 'Credit Card (Revolving)',
        AccountSubtype.creditLine => 'Credit Line (BNPL)',
        AccountSubtype.installmentLoan => 'Installment Loan (Fixed)',
        AccountSubtype.income => 'Income',
        AccountSubtype.expense => 'Expense',
        AccountSubtype.equity => 'Equity',
      };

  static AccountSubtype defaultForNature(AccountNature nature) => switch (nature) {
        AccountNature.asset => AccountSubtype.bank,
        AccountNature.liability => AccountSubtype.creditLine,
        AccountNature.income => AccountSubtype.income,
        AccountNature.expense => AccountSubtype.expense,
        AccountNature.equity => AccountSubtype.equity,
      };

  static AccountSubtype? tryFromDbValue(String? value) {
    if (value == null || value.isEmpty) return null;
    for (final e in AccountSubtype.values) {
      if (e.dbValue == value) return e;
    }
    return null;
  }

  static AccountSubtype fromDbValue(String value) {
    return tryFromDbValue(value) ??
        (throw ArgumentError('Unknown AccountSubtype: $value'));
  }
}

/// Repayment behavior for a liability account's [CreditProfile].
enum CreditRepaymentMode {
  statementRevolving('statement_revolving'),
  scheduleOnly('schedule_only'),
  hybrid('hybrid');

  final String dbValue;
  const CreditRepaymentMode(this.dbValue);

  String get displayLabel => switch (this) {
        CreditRepaymentMode.statementRevolving => 'Statement Revolving',
        CreditRepaymentMode.scheduleOnly => 'Schedule Only (Fixed Loan)',
        CreditRepaymentMode.hybrid => 'Hybrid (Revolving + Installments)',
      };

  static CreditRepaymentMode fromDbValue(String value) {
    return CreditRepaymentMode.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => CreditRepaymentMode.hybrid,
    );
  }
}

/// Kind of credit limit adjustment stored in `credit_limit_history`.
enum CreditLimitChangeKind {
  increase('increase'),
  decrease('decrease'),
  temporary('temporary');

  final String dbValue;
  const CreditLimitChangeKind(this.dbValue);

  String get displayLabel => switch (this) {
        CreditLimitChangeKind.increase => 'Permanent Increase',
        CreditLimitChangeKind.decrease => 'Decrease',
        CreditLimitChangeKind.temporary => 'Temporary Increase',
      };

  static CreditLimitChangeKind fromDbValue(String value) {
    return CreditLimitChangeKind.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => CreditLimitChangeKind.increase,
    );
  }
}

/// Kind of allocation row in `occurrence_allocations`.
enum OccurrenceAllocationKind {
  payment('payment'),
  manualSettlement('manual_settlement');

  final String dbValue;
  const OccurrenceAllocationKind(this.dbValue);

  static OccurrenceAllocationKind fromDbValue(String value) {
    return OccurrenceAllocationKind.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => OccurrenceAllocationKind.payment,
    );
  }
}

/// Philippine tax and statutory classification tag on an account.
enum TaxTag {
  none('none'),
  taxableIncome('taxable_income'),
  nonTaxableIncome('non_taxable_income'),
  withholdingTax('withholding_tax'),
  statutory('statutory');

  final String dbValue;
  const TaxTag(this.dbValue);

  static TaxTag fromDbValue(String value) {
    return TaxTag.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => TaxTag.none,
    );
  }
}

/// Attachment level for a [LedgerTag].
enum TagScope {
  entry('entry'),
  posting('posting');

  final String dbValue;
  const TagScope(this.dbValue);

  static TagScope fromDbValue(String value) {
    return TagScope.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => TagScope.posting,
    );
  }
}

/// Recurrence unit for [ScheduleCadence].
enum CadenceIntervalUnit {
  day('day'),
  week('week'),
  month('month'),
  year('year');

  final String dbValue;
  const CadenceIntervalUnit(this.dbValue);

  static CadenceIntervalUnit fromDbValue(String value) {
    return CadenceIntervalUnit.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => CadenceIntervalUnit.month,
    );
  }
}

/// Event kind on an accounting journal header (`entries.kind`).
enum EntryKind {
  expense('expense'),
  income('income'),
  transfer('transfer'),
  receipt('receipt'),
  bill('bill'),
  payment('payment'),
  refund('refund'),
  opening('opening'),
  adjustment('adjustment');

  final String dbValue;
  const EntryKind(this.dbValue);

  static EntryKind fromDbValue(String value) {
    return EntryKind.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError('Unknown EntryKind: $value'),
    );
  }
}

/// Lifecycle state of a journal header (`entries.status`).
enum EntryStatus {
  draft('draft'),
  posted('posted'),
  voided('void');

  final String dbValue;
  const EntryStatus(this.dbValue);

  static EntryStatus fromDbValue(String value) {
    return EntryStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError('Unknown EntryStatus: $value'),
    );
  }
}

/// Category of a scheduled template (`schedules.kind`).
enum ScheduleKind {
  bill('bill'),
  installment('installment'),
  cardPayment('card_payment'),
  income('income');

  final String dbValue;
  const ScheduleKind(this.dbValue);

  static ScheduleKind fromDbValue(String value) {
    return ScheduleKind.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ScheduleKind.bill,
    );
  }
}

/// How due dates are determined for a [LedgerSchedule].
enum ScheduleTimingMode {
  /// Repeats automatically from a [ScheduleCadence] (e.g. 1x or 2x a month).
  staticTiming('static'),

  /// Single planned due date (`ScheduleOccurrence`) for one-off bills and planning.
  oneTime('one_time'),

  /// Explicit child due lines (`ScheduleOccurrence`) for irregular/BNPL dates.
  manual('manual');

  final String dbValue;
  const ScheduleTimingMode(this.dbValue);

  bool get usesExplicitOccurrences =>
      this == ScheduleTimingMode.manual || this == ScheduleTimingMode.oneTime;

  static ScheduleTimingMode fromDbValue(String value) {
    return ScheduleTimingMode.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ScheduleTimingMode.staticTiming,
    );
  }
}

/// Lifecycle state of a child bill line (`schedule_occurrences.status`).
enum ScheduleOccurrenceStatus {
  unpaid('unpaid'),
  paid('paid'),
  skipped('skipped');

  final String dbValue;
  const ScheduleOccurrenceStatus(this.dbValue);

  static ScheduleOccurrenceStatus fromDbValue(String value) {
    return ScheduleOccurrenceStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ScheduleOccurrenceStatus.unpaid,
    );
  }
}

/// Triage status of a captured Android notification in `staged_events`.
enum StagedEventStatus {
  pending('pending'),
  confirmed('confirmed'),
  ignored('ignored');

  final String dbValue;
  const StagedEventStatus(this.dbValue);

  static StagedEventStatus fromDbValue(String value) {
    return StagedEventStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => StagedEventStatus.pending,
    );
  }
}

/// User theme preference stored in local app preferences.
enum AppThemePreference {
  system('system'),
  light('light'),
  dark('dark'),
  oled('oled');

  final String storageValue;
  const AppThemePreference(this.storageValue);

  static AppThemePreference fromStorageValue(String? value) {
    return AppThemePreference.values.firstWhere(
      (e) => e.storageValue == value,
      orElse: () => AppThemePreference.system,
    );
  }
}

/// Reason for a wallet, bank, or card balance reconciliation adjustment.
enum BalanceReconciliationReason {
  /// Variance caused by an inaccurate or missing starting balance.
  /// Posts against `SYS_OPENING_EQUITY` (`EntryKind.opening`).
  startingBalance,

  /// Variance caused by bank/e-wallet interest earned (or finance charge on a liability).
  interest,

  /// Variance caused by unlogged spending, deposits, or miscellaneous items.
  unloggedItems,

  /// Variance caused by an unlogged transfer or credit card payment from one or
  /// more wallets/banks (`EntryKind.transfer`).
  transfer,
}

/// Reporting lens controlling how liquid Cash Flow vs. Credit/BNPL activity is
/// presented in Daily, Weekly, and Monthly reports.
enum ReportLedgerLens {
  /// Liquid cash perspective: Cash/E-Wallet/Bank expenses + Card/BNPL/Loan
  /// payments (`debtPaymentMinor`) vs. net take-home cash inflows. Credit card
  /// swipes are excluded because cash has not left a liquid account yet.
  cashFlow('cash_flow', 'Cash Flow'),

  /// Credit Card, BNPL & Loan perspective: new credit charges, repayments,
  /// interest/fees, net debt change, and per-card/BNPL summaries.
  creditCard('credit_card', 'Credit & BNPL'),

  /// Accrual combined lifestyle view: all expenses across cash + credit,
  /// excluding debt repayments so swipes and repayments never double-count.
  combined('combined', 'All Spend');

  final String storageValue;
  final String label;
  const ReportLedgerLens(this.storageValue, this.label);

  static ReportLedgerLens fromStorageValue(String? value) => switch (value) {
        'cash_flow' => ReportLedgerLens.cashFlow,
        'credit_card' => ReportLedgerLens.creditCard,
        'combined' => ReportLedgerLens.combined,
        _ => ReportLedgerLens.cashFlow,
      };
}

/// Controls which discretionary expenses count toward the Home Daily Spending
/// gauge, HyperIsland badge, and daily budget adherence calculations.
enum DailySpendScope {
  /// Includes Cash, Bank, E-Wallet, and Credit Card discretionary swipes.
  /// Card/BNPL/Loan principal payments remain excluded.
  all('all', 'All (Cash, E-Wallet & Credit)'),

  /// Includes only Cash, E-Wallet, and Bank discretionary expenses.
  /// Credit card swipes are surfaced separately in the companion status strip.
  liquidOnly('liquid_only', 'Cash, Bank & E-Wallet Only');

  final String storageValue;
  final String label;
  const DailySpendScope(this.storageValue, this.label);

  static DailySpendScope fromStorageValue(String? value) => switch (value) {
        'liquid_only' => DailySpendScope.liquidOnly,
        _ => DailySpendScope.all,
      };
}
