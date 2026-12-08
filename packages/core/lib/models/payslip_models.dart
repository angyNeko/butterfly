// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'sync_meta.dart';

/// Lifecycle state of a [PayslipRecord].
enum PayslipStatus {
  /// Salary has already been deposited to the bank/wallet, but the official
  /// payslip document has not arrived yet (e.g. Nov 25 payday, PDF arrives
  /// early December).
  pendingPayslip('pending_payslip'),

  /// Official payslip breakdown has been recorded and reconciled against the
  /// net salary deposit.
  completed('completed');

  final String dbValue;
  const PayslipStatus(this.dbValue);

  static PayslipStatus fromDbValue(String value) => switch (value) {
        'pending_payslip' => PayslipStatus.pendingPayslip,
        'completed' => PayslipStatus.completed,
        _ => throw ArgumentError('Unknown PayslipStatus: $value'),
      };
}

/// Classification of a line item printed on a payslip.
enum PayslipLineCategory {
  earningTaxable('earning_taxable'),
  earningNonTaxable('earning_non_taxable'),
  deductionTax('deduction_tax'),
  deductionStatutory('deduction_statutory'),
  deductionOther('deduction_other');

  final String dbValue;
  const PayslipLineCategory(this.dbValue);

  bool get isEarning =>
      this == PayslipLineCategory.earningTaxable ||
      this == PayslipLineCategory.earningNonTaxable;

  bool get isDeduction => !isEarning;

  String get displayName => switch (this) {
        PayslipLineCategory.earningTaxable => 'Basic Pay & Compensation',
        PayslipLineCategory.earningNonTaxable => 'Allowances / De Minimis',
        PayslipLineCategory.deductionTax => 'Withholding Tax',
        PayslipLineCategory.deductionStatutory => 'Statutory Contributions',
        PayslipLineCategory.deductionOther => 'Other Deductions & Loans',
      };

  static PayslipLineCategory fromDbValue(String value) => switch (value) {
        'earning_taxable' => PayslipLineCategory.earningTaxable,
        'earning_non_taxable' => PayslipLineCategory.earningNonTaxable,
        'deduction_tax' => PayslipLineCategory.deductionTax,
        'deduction_statutory' => PayslipLineCategory.deductionStatutory,
        'deduction_other' => PayslipLineCategory.deductionOther,
        _ => throw ArgumentError('Unknown PayslipLineCategory: $value'),
      };
}

/// User-defined itemization of a lumped/compiled payslip line.
///
/// Examples:
/// - Employer lumps Transportation + Meal allowance onto one "Transportation
///   allowance" line (`₱3,260.00`) -> split into `Transportation Allowance` +
///   `Meal Allowance`.
/// - Employer compiles `SSS, PHIC & HDMF Contributions` (`₱2,447.50`) onto one
///   line -> optionally split into `SSS`, `PhilHealth`, and `Pag-IBIG` with
///   per-agency ledger accounts, OR kept compiled as a single statutory line.
class PayslipSubSplit {
  final String id;
  final String label;
  final int amountMinor;
  final String? accountUuid;

  const PayslipSubSplit({
    required this.id,
    required this.label,
    required this.amountMinor,
    this.accountUuid,
  });

  PayslipSubSplit copyWith({
    String? id,
    String? label,
    int? amountMinor,
    String? accountUuid,
    bool clearAccountUuid = false,
  }) =>
      PayslipSubSplit(
        id: id ?? this.id,
        label: label ?? this.label,
        amountMinor: amountMinor ?? this.amountMinor,
        accountUuid:
            clearAccountUuid ? null : (accountUuid ?? this.accountUuid),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'amountMinor': amountMinor,
        if (accountUuid != null) 'accountUuid': accountUuid,
      };

  factory PayslipSubSplit.fromJson(Map<String, dynamic> json) =>
      PayslipSubSplit(
        id: (json['id'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        amountMinor: (json['amountMinor'] as num?)?.toInt() ?? 0,
        accountUuid: json['accountUuid'] as String?,
      );
}

/// Single printed line item on a payslip, with optional [subSplits] when the
/// employer compiled/lumped multiple items into one row.
class PayslipLineItem {
  final String id;
  final String label;
  final PayslipLineCategory category;
  final int amountMinor;
  final String? accountUuid;
  final bool isLumped;
  final List<PayslipSubSplit> subSplits;

  const PayslipLineItem({
    required this.id,
    required this.label,
    required this.category,
    required this.amountMinor,
    this.accountUuid,
    this.isLumped = false,
    this.subSplits = const [],
  });

  bool get hasSubSplits => subSplits.isNotEmpty;

  int get subSplitSumMinor =>
      subSplits.fold<int>(0, (sum, item) => sum + item.amountMinor);

  int get subSplitVarianceMinor => amountMinor - subSplitSumMinor;

  bool get isSubSplitBalanced => !hasSubSplits || subSplitVarianceMinor == 0;

  PayslipLineItem copyWith({
    String? id,
    String? label,
    PayslipLineCategory? category,
    int? amountMinor,
    String? accountUuid,
    bool clearAccountUuid = false,
    bool? isLumped,
    List<PayslipSubSplit>? subSplits,
  }) =>
      PayslipLineItem(
        id: id ?? this.id,
        label: label ?? this.label,
        category: category ?? this.category,
        amountMinor: amountMinor ?? this.amountMinor,
        accountUuid:
            clearAccountUuid ? null : (accountUuid ?? this.accountUuid),
        isLumped: isLumped ?? this.isLumped,
        subSplits: subSplits ?? this.subSplits,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'category': category.dbValue,
        'amountMinor': amountMinor,
        if (accountUuid != null) 'accountUuid': accountUuid,
        'isLumped': isLumped,
        if (subSplits.isNotEmpty)
          'subSplits': subSplits.map((s) => s.toJson()).toList(growable: false),
      };

  factory PayslipLineItem.fromJson(Map<String, dynamic> json) {
    final rawSplits = json['subSplits'];
    final splits = rawSplits is List
        ? rawSplits
            .whereType<Map<String, dynamic>>()
            .map(PayslipSubSplit.fromJson)
            .toList(growable: false)
        : const <PayslipSubSplit>[];
    return PayslipLineItem(
      id: (json['id'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      category: PayslipLineCategory.fromDbValue(
        (json['category'] as String?) ??
            PayslipLineCategory.earningTaxable.dbValue,
      ),
      amountMinor: (json['amountMinor'] as num?)?.toInt() ?? 0,
      accountUuid: json['accountUuid'] as String?,
      isLumped: (json['isLumped'] as bool?) ?? false,
      subSplits: splits,
    );
  }

  static String encodeList(List<PayslipLineItem> lines) =>
      jsonEncode(lines.map((l) => l.toJson()).toList(growable: false));

  static List<PayslipLineItem> decodeList(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PayslipLineItem.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }
}

/// Persisted salary / payslip record linked to a posted `EntryKind.income`
/// journal entry.
class PayslipRecord {
  final String uuid;

  /// Payday date (`YYYY-MM-DD`, e.g. `2026-11-25`) when the salary was earned
  /// and deposited. Used for the ledger entry date and tax year attribution.
  final String paydayDate;

  /// Date (`YYYY-MM-DD`, e.g. `2026-12-02`) when the payslip document actually
  /// arrived. Null while [status] is [PayslipStatus.pendingPayslip].
  final String? payslipReceivedDate;

  final String? periodLabel;
  final String? employerName;
  final PayslipStatus status;
  final String depositAccountUuid;
  final int netPayMinor;
  final String currencyCode;
  final String? linkedEntryUuid;
  final String? attachmentUuid;
  final List<PayslipLineItem> lines;

  /// Optional employer-printed YTD totals from the payslip footer for
  /// cross-checking against Butterfly's derived YTD figures.
  final int? employerGrossYtdMinor;
  final int? employerTaxWithheldYtdMinor;

  final String? notes;
  final SyncMeta sync;

  const PayslipRecord({
    required this.uuid,
    required this.paydayDate,
    this.payslipReceivedDate,
    this.periodLabel,
    this.employerName,
    required this.status,
    required this.depositAccountUuid,
    required this.netPayMinor,
    this.currencyCode = 'PHP',
    this.linkedEntryUuid,
    this.attachmentUuid,
    this.lines = const [],
    this.employerGrossYtdMinor,
    this.employerTaxWithheldYtdMinor,
    this.notes,
    this.sync = const SyncMeta(),
  });

  bool get isPending => status == PayslipStatus.pendingPayslip;
  bool get isCompleted => status == PayslipStatus.completed;

  int get paydayYear {
    if (paydayDate.length >= 4) {
      return int.tryParse(paydayDate.substring(0, 4)) ?? DateTime.now().year;
    }
    return DateTime.now().year;
  }

  /// Calendar days between [paydayDate] and [payslipReceivedDate], or null if
  /// not yet received or invalid.
  int? get delayDays {
    final rec = payslipReceivedDate;
    if (rec == null || rec.isEmpty) return null;
    final paid = DateTime.tryParse(paydayDate);
    final received = DateTime.tryParse(rec);
    if (paid == null || received == null) return null;
    return received.difference(paid).inDays;
  }

  /// True if any line in [lines] was marked as compiled/lumped by the employer.
  bool get hasLumpedLines => lines.any((l) => l.isLumped);

  /// True if any line in [lines] has user-defined [PayslipSubSplit] items.
  bool get hasSubSplitLines => lines.any((l) => l.hasSubSplits);

  PayslipRecord copyWith({
    String? uuid,
    String? paydayDate,
    String? payslipReceivedDate,
    bool clearPayslipReceivedDate = false,
    String? periodLabel,
    bool clearPeriodLabel = false,
    String? employerName,
    bool clearEmployerName = false,
    PayslipStatus? status,
    String? depositAccountUuid,
    int? netPayMinor,
    String? currencyCode,
    String? linkedEntryUuid,
    bool clearLinkedEntryUuid = false,
    String? attachmentUuid,
    bool clearAttachmentUuid = false,
    List<PayslipLineItem>? lines,
    int? employerGrossYtdMinor,
    bool clearEmployerGrossYtdMinor = false,
    int? employerTaxWithheldYtdMinor,
    bool clearEmployerTaxWithheldYtdMinor = false,
    String? notes,
    bool clearNotes = false,
    SyncMeta? sync,
  }) =>
      PayslipRecord(
        uuid: uuid ?? this.uuid,
        paydayDate: paydayDate ?? this.paydayDate,
        payslipReceivedDate: clearPayslipReceivedDate
            ? null
            : (payslipReceivedDate ?? this.payslipReceivedDate),
        periodLabel:
            clearPeriodLabel ? null : (periodLabel ?? this.periodLabel),
        employerName:
            clearEmployerName ? null : (employerName ?? this.employerName),
        status: status ?? this.status,
        depositAccountUuid: depositAccountUuid ?? this.depositAccountUuid,
        netPayMinor: netPayMinor ?? this.netPayMinor,
        currencyCode: currencyCode ?? this.currencyCode,
        linkedEntryUuid: clearLinkedEntryUuid
            ? null
            : (linkedEntryUuid ?? this.linkedEntryUuid),
        attachmentUuid:
            clearAttachmentUuid ? null : (attachmentUuid ?? this.attachmentUuid),
        lines: lines ?? this.lines,
        employerGrossYtdMinor: clearEmployerGrossYtdMinor
            ? null
            : (employerGrossYtdMinor ?? this.employerGrossYtdMinor),
        employerTaxWithheldYtdMinor: clearEmployerTaxWithheldYtdMinor
            ? null
            : (employerTaxWithheldYtdMinor ?? this.employerTaxWithheldYtdMinor),
        notes: clearNotes ? null : (notes ?? this.notes),
        sync: sync ?? this.sync,
      );
}

/// Computed totals for a single payslip's lines.
class PayslipTotals {
  final int taxableEarningsMinor;
  final int nonTaxableEarningsMinor;
  final int withholdingTaxMinor;
  final int statutoryDeductionsMinor;
  final int otherDeductionsMinor;
  final bool hasUnbalancedSubSplits;

  const PayslipTotals({
    required this.taxableEarningsMinor,
    required this.nonTaxableEarningsMinor,
    required this.withholdingTaxMinor,
    required this.statutoryDeductionsMinor,
    required this.otherDeductionsMinor,
    required this.hasUnbalancedSubSplits,
  });

  int get grossEarningsMinor => taxableEarningsMinor + nonTaxableEarningsMinor;

  int get totalDeductionsMinor =>
      withholdingTaxMinor + statutoryDeductionsMinor + otherDeductionsMinor;

  int get computedNetMinor => grossEarningsMinor - totalDeductionsMinor;
}

/// Aggregated yearly bucket for a specific itemized line label (expanding
/// sub-splits where present so e.g. Transportation and Meal show separately).
class PayslipItemizedBucket {
  final String label;
  final PayslipLineCategory category;
  final int totalMinor;
  final int occurrenceCount;
  final bool isFromSubSplit;
  final bool isCompiled;

  const PayslipItemizedBucket({
    required this.label,
    required this.category,
    required this.totalMinor,
    required this.occurrenceCount,
    this.isFromSubSplit = false,
    this.isCompiled = false,
  });
}

/// Annual payslip analytics rollup for the dedicated Payslips page.
class PayslipYearSummary {
  final int year;
  final String currencyCode;
  final int completedCount;
  final int pendingCount;
  final int pendingNetMinor;
  final int taxableEarningsMinor;
  final int nonTaxableEarningsMinor;
  final int withholdingTaxMinor;
  final int statutoryDeductionsMinor;
  final int otherDeductionsMinor;
  final int totalNetPayMinor;
  final int? latestEmployerGrossYtdMinor;
  final int? latestEmployerTaxWithheldYtdMinor;
  final String? latestEmployerYtdDate;
  final List<PayslipItemizedBucket> itemizedEarnings;
  final List<PayslipItemizedBucket> itemizedDeductions;

  const PayslipYearSummary({
    required this.year,
    required this.currencyCode,
    required this.completedCount,
    required this.pendingCount,
    required this.pendingNetMinor,
    required this.taxableEarningsMinor,
    required this.nonTaxableEarningsMinor,
    required this.withholdingTaxMinor,
    required this.statutoryDeductionsMinor,
    required this.otherDeductionsMinor,
    required this.totalNetPayMinor,
    this.latestEmployerGrossYtdMinor,
    this.latestEmployerTaxWithheldYtdMinor,
    this.latestEmployerYtdDate,
    this.itemizedEarnings = const [],
    this.itemizedDeductions = const [],
  });

  int get totalGrossMinor => taxableEarningsMinor + nonTaxableEarningsMinor;

  int get totalDeductionsMinor =>
      withholdingTaxMinor + statutoryDeductionsMinor + otherDeductionsMinor;
}

// ===========================================================================
// Saved Payroll Profile, PH Statutory Breakdown, Salary History & Automation
// ===========================================================================

/// When a recurring allowance appears across semi-monthly cutoffs.
enum PayrollCutoffSchedule {
  everyCutoff('every_cutoff', 'Every Cutoff'),
  firstCutoffOnly('first_cutoff', '1st Cutoff Only'),
  secondCutoffOnly('second_cutoff', '2nd Cutoff Only'),
  quarterlySecondCutoff('quarterly_second', 'Quarterly (2nd Cutoff)');

  final String dbValue;
  final String displayName;
  const PayrollCutoffSchedule(this.dbValue, this.displayName);

  bool appliesTo({required int cutoffHalf, required int month}) => switch (this) {
        PayrollCutoffSchedule.everyCutoff => true,
        PayrollCutoffSchedule.firstCutoffOnly => cutoffHalf == 1,
        PayrollCutoffSchedule.secondCutoffOnly => cutoffHalf == 2,
        PayrollCutoffSchedule.quarterlySecondCutoff =>
          cutoffHalf == 2 && (month == 3 || month == 6 || month == 9 || month == 12),
      };

  static PayrollCutoffSchedule fromDbValue(String? value) => switch (value) {
        'every_cutoff' => PayrollCutoffSchedule.everyCutoff,
        'first_cutoff' => PayrollCutoffSchedule.firstCutoffOnly,
        'second_cutoff' => PayrollCutoffSchedule.secondCutoffOnly,
        'quarterly_second' => PayrollCutoffSchedule.quarterlySecondCutoff,
        _ => PayrollCutoffSchedule.everyCutoff,
      };
}

/// Which cutoff(s) deduct statutory contributions (SSS, PhilHealth, Pag-IBIG).
enum StatutorySchedule {
  secondCutoffOnly('second_cutoff', '2nd Cutoff Only (Monthly)'),
  splitBothCutoffs('both_cutoffs', 'Split 50/50 Both Cutoffs'),
  firstCutoffOnly('first_cutoff', '1st Cutoff Only (Monthly)');

  final String dbValue;
  final String displayName;
  const StatutorySchedule(this.dbValue, this.displayName);

  bool appliesToCutoff(int cutoffHalf) => switch (this) {
        StatutorySchedule.secondCutoffOnly => cutoffHalf == 2,
        StatutorySchedule.firstCutoffOnly => cutoffHalf == 1,
        StatutorySchedule.splitBothCutoffs => true,
      };

  static StatutorySchedule fromDbValue(String? value) => switch (value) {
        'second_cutoff' => StatutorySchedule.secondCutoffOnly,
        'both_cutoffs' => StatutorySchedule.splitBothCutoffs,
        'first_cutoff' => StatutorySchedule.firstCutoffOnly,
        _ => StatutorySchedule.secondCutoffOnly,
      };
}

/// Strategy for automatically separating a lumped Transportation + Meal
/// allowance line into explicit sub-splits.
enum TranspoMealSplitMode {
  none('none', 'Keep Combined'),
  fixedPrimaryRemainderSecondary(
    'fixed_primary',
    'Fixed Transpo + Remainder Meal',
  ),
  fixedSecondaryRemainderPrimary(
    'fixed_secondary',
    'Fixed Meal + Remainder Transpo',
  ),
  percentageSplit('percent', 'Percentage Split');

  final String dbValue;
  final String displayName;
  const TranspoMealSplitMode(this.dbValue, this.displayName);

  static TranspoMealSplitMode fromDbValue(String? value) => switch (value) {
        'fixed_primary' => TranspoMealSplitMode.fixedPrimaryRemainderSecondary,
        'fixed_secondary' => TranspoMealSplitMode.fixedSecondaryRemainderPrimary,
        'percent' => TranspoMealSplitMode.percentageSplit,
        _ => TranspoMealSplitMode.none,
      };
}

/// Recurring allowance definition inside a [PayrollProfile].
class PayrollAllowanceTemplate {
  final String id;
  final String label;
  final int amountMinor;
  final PayrollCutoffSchedule schedule;
  final PayslipLineCategory category;
  final String? accountUuid;

  /// Marks a lumped allowance line (e.g. `Transportation allowance` that also
  /// contains Meal allowance) so the profile's [TranspoMealSplitMode] applies
  /// automatically.
  final bool isTranspoMealLumped;

  const PayrollAllowanceTemplate({
    required this.id,
    required this.label,
    required this.amountMinor,
    this.schedule = PayrollCutoffSchedule.everyCutoff,
    this.category = PayslipLineCategory.earningNonTaxable,
    this.accountUuid,
    this.isTranspoMealLumped = false,
  });

  PayrollAllowanceTemplate copyWith({
    String? id,
    String? label,
    int? amountMinor,
    PayrollCutoffSchedule? schedule,
    PayslipLineCategory? category,
    String? accountUuid,
    bool clearAccountUuid = false,
    bool? isTranspoMealLumped,
  }) =>
      PayrollAllowanceTemplate(
        id: id ?? this.id,
        label: label ?? this.label,
        amountMinor: amountMinor ?? this.amountMinor,
        schedule: schedule ?? this.schedule,
        category: category ?? this.category,
        accountUuid:
            clearAccountUuid ? null : (accountUuid ?? this.accountUuid),
        isTranspoMealLumped: isTranspoMealLumped ?? this.isTranspoMealLumped,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'amountMinor': amountMinor,
        'schedule': schedule.dbValue,
        'category': category.dbValue,
        if (accountUuid != null) 'accountUuid': accountUuid,
        'isTranspoMealLumped': isTranspoMealLumped,
      };

  factory PayrollAllowanceTemplate.fromJson(Map<String, dynamic> json) =>
      PayrollAllowanceTemplate(
        id: (json['id'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        amountMinor: (json['amountMinor'] as num?)?.toInt() ?? 0,
        schedule: PayrollCutoffSchedule.fromDbValue(json['schedule'] as String?),
        category: PayslipLineCategory.fromDbValue(
          (json['category'] as String?) ??
              PayslipLineCategory.earningNonTaxable.dbValue,
        ),
        accountUuid: json['accountUuid'] as String?,
        isTranspoMealLumped: (json['isTranspoMealLumped'] as bool?) ?? false,
      );

  static String encodeList(List<PayrollAllowanceTemplate> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList(growable: false));

  static List<PayrollAllowanceTemplate> decodeList(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PayrollAllowanceTemplate.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }
}

/// Saved employer payroll template used to auto-fill semi-monthly payslips,
/// auto-uncompile PH statutory contributions, split lumped allowances, match
/// incoming payday bank notifications, and track salary raises over time.
class PayrollProfile {
  final String uuid;
  final String employerName;
  final String? depositAccountUuid;
  final String currencyCode;

  /// Day of month for the 1st cutoff (e.g. `10` or `15`).
  final int firstPaydayDay;

  /// Day of month for the 2nd cutoff (e.g. `25` or `30`).
  final int secondPaydayDay;

  /// Base salary per semi-monthly cutoff in minor units (e.g. `1495000` for
  /// `₱14,950.00`). Monthly basic pay is `basicPayPerCutoffMinor * 2`.
  final int basicPayPerCutoffMinor;

  /// Standard semi-monthly withholding tax in minor units.
  final int standardWithholdingTaxMinor;

  final StatutorySchedule statutorySchedule;

  /// When true, computes 2025/2026 PH SSS + PhilHealth + Pag-IBIG employee
  /// shares directly from `basicPayPerCutoffMinor * 2`.
  final bool autoCalcPhStatutory;

  /// When true, attaches itemized SSS / PhilHealth / Pag-IBIG sub-splits under
  /// the compiled `SSS, PHIC & HDMF Contributions` line automatically.
  final bool autoUncompileStatutory;

  /// Optional custom statutory deduction per statutory cutoff when
  /// [autoCalcPhStatutory] is false.
  final int? customStatutoryMinor;

  /// Recurring allowances (e.g. Transportation, Communication, Quarterly Rice).
  final List<PayrollAllowanceTemplate> allowances;

  /// Optional automatic split rule for a lumped Transpo + Meal allowance line.
  final TranspoMealSplitMode transpoMealSplitMode;
  final String transpoMealPrimaryLabel;
  final String transpoMealSecondaryLabel;
  final int transpoMealFixedMinor;
  final int transpoMealPrimaryPct;

  /// When true, includes `Overtime pay` automatically on the 2nd cutoff.
  final bool overtimeOnSecondCutoff;

  /// When true, bank credit alerts near [firstPaydayDay] / [secondPaydayDay]
  /// show a 1-tap "Log as Pending Payslip" suggestion.
  final bool paydayAlertMatchingEnabled;

  final SyncMeta sync;

  const PayrollProfile({
    required this.uuid,
    required this.employerName,
    this.depositAccountUuid,
    this.currencyCode = 'PHP',
    this.firstPaydayDay = 10,
    this.secondPaydayDay = 25,
    required this.basicPayPerCutoffMinor,
    this.standardWithholdingTaxMinor = 0,
    this.statutorySchedule = StatutorySchedule.secondCutoffOnly,
    this.autoCalcPhStatutory = true,
    this.autoUncompileStatutory = true,
    this.customStatutoryMinor,
    this.allowances = const [],
    this.transpoMealSplitMode = TranspoMealSplitMode.none,
    this.transpoMealPrimaryLabel = 'Transportation Allowance',
    this.transpoMealSecondaryLabel = 'Meal Allowance',
    this.transpoMealFixedMinor = 0,
    this.transpoMealPrimaryPct = 50,
    this.overtimeOnSecondCutoff = true,
    this.paydayAlertMatchingEnabled = true,
    this.sync = const SyncMeta(),
  });

  int get monthlyBasicPayMinor => basicPayPerCutoffMinor * 2;

  PayrollProfile copyWith({
    String? uuid,
    String? employerName,
    String? depositAccountUuid,
    bool clearDepositAccountUuid = false,
    String? currencyCode,
    int? firstPaydayDay,
    int? secondPaydayDay,
    int? basicPayPerCutoffMinor,
    int? standardWithholdingTaxMinor,
    StatutorySchedule? statutorySchedule,
    bool? autoCalcPhStatutory,
    bool? autoUncompileStatutory,
    int? customStatutoryMinor,
    bool clearCustomStatutoryMinor = false,
    List<PayrollAllowanceTemplate>? allowances,
    TranspoMealSplitMode? transpoMealSplitMode,
    String? transpoMealPrimaryLabel,
    String? transpoMealSecondaryLabel,
    int? transpoMealFixedMinor,
    int? transpoMealPrimaryPct,
    bool? overtimeOnSecondCutoff,
    bool? paydayAlertMatchingEnabled,
    SyncMeta? sync,
  }) =>
      PayrollProfile(
        uuid: uuid ?? this.uuid,
        employerName: employerName ?? this.employerName,
        depositAccountUuid: clearDepositAccountUuid
            ? null
            : (depositAccountUuid ?? this.depositAccountUuid),
        currencyCode: currencyCode ?? this.currencyCode,
        firstPaydayDay: firstPaydayDay ?? this.firstPaydayDay,
        secondPaydayDay: secondPaydayDay ?? this.secondPaydayDay,
        basicPayPerCutoffMinor:
            basicPayPerCutoffMinor ?? this.basicPayPerCutoffMinor,
        standardWithholdingTaxMinor:
            standardWithholdingTaxMinor ?? this.standardWithholdingTaxMinor,
        statutorySchedule: statutorySchedule ?? this.statutorySchedule,
        autoCalcPhStatutory: autoCalcPhStatutory ?? this.autoCalcPhStatutory,
        autoUncompileStatutory:
            autoUncompileStatutory ?? this.autoUncompileStatutory,
        customStatutoryMinor: clearCustomStatutoryMinor
            ? null
            : (customStatutoryMinor ?? this.customStatutoryMinor),
        allowances: allowances ?? this.allowances,
        transpoMealSplitMode: transpoMealSplitMode ?? this.transpoMealSplitMode,
        transpoMealPrimaryLabel:
            transpoMealPrimaryLabel ?? this.transpoMealPrimaryLabel,
        transpoMealSecondaryLabel:
            transpoMealSecondaryLabel ?? this.transpoMealSecondaryLabel,
        transpoMealFixedMinor:
            transpoMealFixedMinor ?? this.transpoMealFixedMinor,
        transpoMealPrimaryPct:
            transpoMealPrimaryPct ?? this.transpoMealPrimaryPct,
        overtimeOnSecondCutoff:
            overtimeOnSecondCutoff ?? this.overtimeOnSecondCutoff,
        paydayAlertMatchingEnabled:
            paydayAlertMatchingEnabled ?? this.paydayAlertMatchingEnabled,
        sync: sync ?? this.sync,
      );
}

/// Historical base salary snapshot recorded whenever a user sets up their
/// [PayrollProfile] or accepts a salary raise update from a payslip.
class SalaryHistoryEntry {
  final String uuid;
  final String profileUuid;
  final String effectiveDate;
  final int basicPayPerCutoffMinor;
  final int? withholdingTaxMinor;
  final String? notes;
  final SyncMeta sync;

  const SalaryHistoryEntry({
    required this.uuid,
    required this.profileUuid,
    required this.effectiveDate,
    required this.basicPayPerCutoffMinor,
    this.withholdingTaxMinor,
    this.notes,
    this.sync = const SyncMeta(),
  });

  int get monthlyBasicPayMinor => basicPayPerCutoffMinor * 2;
}

/// Exact 2025/2026 Philippine employee-share statutory breakdown derived from
/// monthly basic pay.
class PhStatutoryBreakdown {
  final int monthlyBasicMinor;
  final int sssMscMinor;
  final int sssEmployeeMinor;
  final int philHealthEmployeeMinor;
  final int pagIbigEmployeeMinor;

  const PhStatutoryBreakdown({
    required this.monthlyBasicMinor,
    required this.sssMscMinor,
    required this.sssEmployeeMinor,
    required this.philHealthEmployeeMinor,
    required this.pagIbigEmployeeMinor,
  });

  int get totalMinor =>
      sssEmployeeMinor + philHealthEmployeeMinor + pagIbigEmployeeMinor;
}

/// Annual tracking of 13th Month Pay & Other Benefits against the PH TRAIN Law
/// ₱90,000.00 tax-exempt ceiling (BIR Form 2316).
class Bir13thMonthSummary {
  /// Statutory ₱90,000.00 exemption cap (`9,000,000` centavos).
  static const int defaultExemptCapMinor = 9000000;

  final int year;
  final int exemptCapMinor;
  final int usedMinor;
  final int bonusEntryCount;

  const Bir13thMonthSummary({
    required this.year,
    this.exemptCapMinor = defaultExemptCapMinor,
    required this.usedMinor,
    required this.bonusEntryCount,
  });

  int get remainingExemptMinor =>
      usedMinor >= exemptCapMinor ? 0 : exemptCapMinor - usedMinor;

  int get taxableExcessMinor =>
      usedMinor > exemptCapMinor ? usedMinor - exemptCapMinor : 0;

  double get usedFraction =>
      exemptCapMinor <= 0 ? 0.0 : (usedMinor / exemptCapMinor).clamp(0.0, 1.0);
}

/// Detected difference between an edited payslip and the saved [PayrollProfile]
/// used to show an inline "Update saved profile?" prompt on raises/rate changes.
class PayrollProfileChangeSuggestion {
  final PayrollProfile currentProfile;
  final int? newBasicPayPerCutoffMinor;
  final PhStatutoryBreakdown? newPhStatutory;
  final int? newWithholdingTaxMinor;

  /// True when a withholding tax jump happens in Nov/Dec without a basic pay
  /// raise (likely year-end tax annualization rather than a permanent change).
  final bool isLikelyYearEndTaxAdjustment;

  /// Fixed allowances whose amounts changed (excluding lumped variable lines).
  final List<PayrollAllowanceTemplate> updatedAllowances;

  const PayrollProfileChangeSuggestion({
    required this.currentProfile,
    this.newBasicPayPerCutoffMinor,
    this.newPhStatutory,
    this.newWithholdingTaxMinor,
    this.isLikelyYearEndTaxAdjustment = false,
    this.updatedAllowances = const [],
  });

  bool get hasBasicPayChange => newBasicPayPerCutoffMinor != null;
  bool get hasWithholdingTaxChange => newWithholdingTaxMinor != null;
  bool get hasAllowanceChange => updatedAllowances.isNotEmpty;

  bool get hasAnyChange =>
      hasBasicPayChange || hasWithholdingTaxChange || hasAllowanceChange;

  /// Whether the "Update saved profile" checkbox should default to ON.
  /// Defaults ON for basic pay raises or permanent allowance changes, OFF for
  /// likely year-end withholding tax spikes.
  bool get recommendAutoApply =>
      hasBasicPayChange ||
      hasAllowanceChange ||
      (hasWithholdingTaxChange && !isLikelyYearEndTaxAdjustment);
}

/// Result of matching a captured bank/wallet credit notification against the
/// saved [PayrollProfile].
class PaydayAlertMatch {
  final PayrollProfile profile;
  final int cutoffHalf;
  final String paydayDate;
  final String suggestedPeriodLabel;
  final String reason;

  const PaydayAlertMatch({
    required this.profile,
    required this.cutoffHalf,
    required this.paydayDate,
    required this.suggestedPeriodLabel,
    required this.reason,
  });
}

/// Structured result extracted from a payslip screenshot or photo by the AI
/// OCR waterfall.
class OcrPayslipResult {
  final String? employerName;
  final String? paydayDate;
  final String? periodLabel;
  final int? netPayMinor;
  final String currencyCode;
  final List<PayslipLineItem> lines;
  final int? employerGrossYtdMinor;
  final int? employerTaxWithheldYtdMinor;
  final String modelUsed;
  final String? attachmentRelativePath;
  final String? attachmentSha256;
  final String? attachmentMimeType;
  final List<String> warnings;

  const OcrPayslipResult({
    this.employerName,
    this.paydayDate,
    this.periodLabel,
    this.netPayMinor,
    this.currencyCode = 'PHP',
    this.lines = const [],
    this.employerGrossYtdMinor,
    this.employerTaxWithheldYtdMinor,
    required this.modelUsed,
    this.attachmentRelativePath,
    this.attachmentSha256,
    this.attachmentMimeType,
    this.warnings = const [],
  });
}
