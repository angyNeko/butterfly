// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../core/utils/currency_catalog.dart';
import '../../accounts/models/account_model.dart';

/// Billing cadence for an [InstallmentPlan].
enum InstallmentFrequency {
  monthly('monthly', 'Monthly', '1×/mo'),
  semiMonthly('semi_monthly', '2× / Month', '2×/mo'),
  biweekly('biweekly', 'Biweekly', '14d');

  final String key;
  final String label;
  final String shortLabel;

  const InstallmentFrequency(this.key, this.label, this.shortLabel);

  static InstallmentFrequency fromKey(String? raw) {
    return InstallmentFrequency.values.firstWhere(
      (f) => f.key == raw,
      orElse: () => InstallmentFrequency.monthly,
    );
  }
}

/// A single scheduled installment ("mini") inside an [InstallmentPlan].
class InstallmentMini {
  /// 1-based installment sequence number (e.g. 1, 2, 3 of 3).
  final int index;
  double amount;
  DateTime dueDate;
  bool paid;
  DateTime? paidDate;

  /// Links to the [FinanceTransaction.txId] that paid this mini (null if marked
  /// as already paid historically without a wallet debit).
  String? paidTxId;

  /// Cumulative advance / partial payment made toward this mini before it is
  /// fully settled (e.g. paying part of a Lazada LazPayLater month early).
  double paidAmount;

  /// Transaction IDs of partial / advance payments applied to this mini.
  List<String> partialTxIds;

  InstallmentMini({
    required this.index,
    required this.amount,
    required this.dueDate,
    bool paid = false,
    DateTime? paidDate,
    this.paidTxId,
    double? paidAmount,
    List<String>? partialTxIds,
  }) : paid =
           paid ||
           (amount > 0.005 && (paidAmount ?? 0.0) >= amount - 0.01),
       paidDate =
           (paid || (amount > 0.005 && (paidAmount ?? 0.0) >= amount - 0.01))
           ? (paidDate ?? (paid ? null : dueDate))
           : null,
       paidAmount =
           (paid || (amount > 0.005 && (paidAmount ?? 0.0) >= amount - 0.01))
           ? amount
           : (paidAmount ?? 0.0).clamp(0.0, amount > 0 ? amount : 0.0),
       partialTxIds = List<String>.from(partialTxIds ?? const []);

  double get effectivePaidAmount =>
      paid ? amount : paidAmount.clamp(0.0, amount);

  double get remainingAmount =>
      paid ? 0.0 : (amount - paidAmount).clamp(0.0, amount);

  bool get hasPartialPayment => !paid && paidAmount > 0.005;

  InstallmentMini copyWith({
    int? index,
    double? amount,
    DateTime? dueDate,
    bool? paid,
    DateTime? paidDate,
    bool clearPaidDate = false,
    String? paidTxId,
    bool clearPaidTxId = false,
    double? paidAmount,
    List<String>? partialTxIds,
  }) {
    final nextAmount = amount ?? this.amount;
    final rawPaidAmount = paidAmount ?? ((paid ?? this.paid) ? nextAmount : this.paidAmount);
    final nextPaid =
        (paid ?? this.paid) ||
        (nextAmount > 0.005 && rawPaidAmount >= nextAmount - 0.01);
    final resolvedPaidDate = clearPaidDate
        ? (nextPaid ? (paidDate ?? DateTime.now()) : null)
        : (paidDate ?? this.paidDate ?? (nextPaid && !this.paid ? DateTime.now() : null));
    return InstallmentMini(
      index: index ?? this.index,
      amount: nextAmount,
      dueDate: dueDate ?? this.dueDate,
      paid: nextPaid,
      paidDate: resolvedPaidDate,
      paidTxId: clearPaidTxId ? null : (paidTxId ?? this.paidTxId),
      paidAmount: nextPaid ? nextAmount : rawPaidAmount,
      partialTxIds: partialTxIds ?? this.partialTxIds,
    );
  }

  Map<String, dynamic> toMap() => {
    'index': index,
    'amount': amount,
    'dueDate': dueDate.toIso8601String(),
    'paid': paid,
    if (paidDate != null) 'paidDate': paidDate!.toIso8601String(),
    if (paidTxId != null) 'paidTxId': paidTxId,
    if (paidAmount > 0.005 && !paid) 'paidAmount': paidAmount,
    if (partialTxIds.isNotEmpty) 'partialTxIds': partialTxIds,
  };

  factory InstallmentMini.fromMap(Map<String, dynamic> map) {
    final rawPaid = map['paid'] as bool? ?? false;
    final amount = (map['amount'] as num).toDouble();
    final rawPaidAmount = (map['paidAmount'] as num?)?.toDouble() ?? 0.0;
    final dueDate = DateTime.parse(map['dueDate'] as String);
    final effectivePaid =
        rawPaid || (amount > 0.005 && rawPaidAmount >= amount - 0.01);
    final parsedPaidDate = map['paidDate'] != null
        ? DateTime.tryParse(map['paidDate'] as String)
        : null;
    return InstallmentMini(
      index: (map['index'] as num).toInt(),
      amount: amount,
      dueDate: dueDate,
      paid: effectivePaid,
      paidDate: effectivePaid ? (parsedPaidDate ?? (rawPaid ? null : dueDate)) : null,
      paidTxId: map['paidTxId'] as String?,
      paidAmount: effectivePaid ? amount : rawPaidAmount,
      partialTxIds:
          (map['partialTxIds'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
    );
  }
}

/// An installment, split-bill, or standalone loan plan (e.g., Atome 3-Pay,
/// Luvit 3-6 mo, BillEase 12× 2×/month, Maya CC installment, Lazada LazPayLater,
/// Home Credit, GLoan, SB Salad, Maya Personal Loan).
///
/// - When [accountId] is non-null, the plan is card-backed and tracked against
///   that credit card / BNPL [Account].
/// - When [accountId] is `null`, the plan is a **standalone loan** tracked
///   directly here without requiring a synthetic Credit Card account shell.
class InstallmentPlan {
  final String planId;

  /// Optional linked credit card / BNPL account ID. `null` for standalone loans
  /// (Home Credit, GLoan, SB Salad, Maya Personal Loan, etc.).
  final String? accountId;

  /// Optional provider/lender name (especially useful for standalone loans,
  /// e.g. `"Home Credit"`, `"GLoan"`, `"SB Salad"`, `"Maya Personal Loan"`).
  String? providerName;

  String title;
  String currency;

  /// Total number of scheduled installment payments ("minis"). Kept as
  /// `termMonths` for backward compatibility with existing Sembast records and
  /// Schema v2 backup files.
  int termMonths;
  InstallmentFrequency frequency;
  double totalAmount;

  /// Fraction (0.0 to 1.0) of each unpaid mini representing installment
  /// interest/fees NOT deducted from the card's credit limit (e.g. BNPL apps
  /// where Used Credit tracks principal only while Total Payable includes
  /// installment fees). Defaults to `0.0` (100% counts against credit limit).
  double excludedInterestRatio;

  /// When `false` (default for direct Atome / Luvit / BNPL purchases), creating
  /// this plan posts an accounting liability adjustment for the unpaid balance
  /// (so Available Credit & Total Owed update immediately without spiking
  /// today's Daily Spend), and paying each mini counts toward that day's spend
  /// (Option 1).
  ///
  /// When `true` (converting a statement of already-logged card purchases),
  /// creating the plan does not re-add the principal to the card balance, and
  /// paying each mini is treated as a pure debt transfer so spending is never
  /// double-counted. Always `false` for standalone loans (`accountId == null`).
  bool alreadyInCardBalance;

  /// Whether paying a mini of this plan counts toward Monthly/Bills Spending
  /// (always `true` for standalone loans; `true` when `!alreadyInCardBalance`
  /// on card-backed plans).
  bool countsMiniPaymentAsSpending;

  /// Optional link to the initial liability adjustment transaction posted when
  /// the plan was created (cleaned up if the plan is deleted).
  String? initialAdjustmentTxId;

  /// Optional category assigned when mini payments count toward spending.
  String? categoryId;
  String? notes;
  final DateTime createdAt;
  List<InstallmentMini> minis;

  InstallmentPlan({
    required this.planId,
    String? accountId,
    String? providerName,
    required this.title,
    this.currency = CurrencyCatalog.defaultSymbol,
    required this.termMonths,
    this.frequency = InstallmentFrequency.monthly,
    required this.totalAmount,
    double excludedInterestRatio = 0.0,
    bool alreadyInCardBalance = false,
    bool? countsMiniPaymentAsSpending,
    this.initialAdjustmentTxId,
    this.categoryId,
    this.notes,
    DateTime? createdAt,
    required List<InstallmentMini> minis,
  }) : accountId = (accountId != null && accountId.trim().isNotEmpty)
           ? accountId.trim()
           : null,
       providerName = (providerName != null && providerName.trim().isNotEmpty)
           ? providerName.trim()
           : null,
       excludedInterestRatio =
           (accountId == null || accountId.trim().isEmpty)
           ? 0.0
           : excludedInterestRatio.clamp(0.0, 1.0),
       alreadyInCardBalance =
           (accountId == null || accountId.trim().isEmpty)
           ? false
           : alreadyInCardBalance,
       countsMiniPaymentAsSpending =
           (accountId == null || accountId.trim().isEmpty)
           ? true
           : (countsMiniPaymentAsSpending ?? !alreadyInCardBalance),
       createdAt = createdAt ?? DateTime.now(),
       minis = List<InstallmentMini>.from(minis);

  /// True when this plan is tracked as a standalone loan without a backing
  /// Credit Card / BNPL account shell.
  bool get isStandaloneLoan => accountId == null || accountId!.trim().isEmpty;

  /// Resolved lender/provider label for grouping in Monthly Dues and exports.
  String get effectiveProviderName {
    final explicit = providerName?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    return Account.inferSourceName(title) ?? 'Loan';
  }

  int get paidCount => minis.where((m) => m.paid).length;

  int get unpaidCount => minis.where((m) => !m.paid).length;

  bool get isCompleted => minis.isNotEmpty && unpaidCount == 0;

  double get paidAmount =>
      minis.fold<double>(0.0, (s, m) => s + m.effectivePaidAmount);

  double get remainingAmount =>
      minis.fold<double>(0.0, (s, m) => s + m.remainingAmount);

  bool get hasExcludedInterest => excludedInterestRatio > 0.0001;

  /// Portion of [remainingAmount] representing future installment interest/fees
  /// that do NOT consume the card's credit limit.
  double get unpaidInterestExcludedFromLimit => !hasExcludedInterest
      ? 0.0
      : (remainingAmount * excludedInterestRatio).clamp(0.0, remainingAmount);

  /// Portion of [remainingAmount] currently occupying the card's credit limit.
  double get remainingPrincipal =>
      (remainingAmount - unpaidInterestExcludedFromLimit).clamp(
        0.0,
        remainingAmount,
      );

  /// Computes [excludedInterestRatio] from the unpaid payable total and either
  /// the principal/used-credit amount or the excluded interest/fee amount.
  static double computeExcludedInterestRatio({
    required double unpaidPayable,
    double? principalUsedCredit,
    double? interestFees,
  }) {
    if (unpaidPayable <= 0.005) return 0.0;
    var excluded = 0.0;
    if (interestFees != null && interestFees > 0.005) {
      excluded = interestFees;
    } else if (principalUsedCredit != null &&
        principalUsedCredit >= 0 &&
        principalUsedCredit < unpaidPayable - 0.005) {
      excluded = unpaidPayable - principalUsedCredit;
    }
    return (excluded / unpaidPayable).clamp(0.0, 1.0);
  }

  double get monthlyAmount => minis.isEmpty ? 0.0 : minis.first.amount;

  /// The earliest unpaid mini (by dueDate, then index), or `null` if fully paid.
  InstallmentMini? get nextUnpaidMini {
    final unpaid = minis.where((m) => !m.paid).toList()
      ..sort((a, b) {
        final cmp = a.dueDate.compareTo(b.dueDate);
        return cmp != 0 ? cmp : a.index.compareTo(b.index);
      });
    return unpaid.isEmpty ? null : unpaid.first;
  }

  /// Sum of unpaid minis (remaining amounts) that are overdue or due within the
  /// current month.
  double dueThroughMonthAmount(DateTime reference) {
    final endOfMonth = DateTime(reference.year, reference.month + 1, 0, 23, 59);
    return minis
        .where((m) => !m.paid && !m.dueDate.isAfter(endOfMonth))
        .fold<double>(0.0, (s, m) => s + m.remainingAmount);
  }

  /// Returns the `(firstDay, secondDay)` monthly cutoff pair derived from
  /// [anchor] for [InstallmentFrequency.semiMonthly] schedules:
  /// - `day <= 15` → `(day, day + 15)` (e.g., 15th → 15 & 30; 5th → 5 & 20)
  /// - `day in 16..30` → `(day - 15, day)` (e.g., 30th → 15 & 30; 20th → 5 & 20)
  /// - `day == 31` → `(15, 31)` (15th & month-end)
  static (int firstDay, int secondDay) semiMonthlyDayPair(DateTime anchor) {
    final day = anchor.day;
    if (day <= 15) return (day, day + 15);
    if (day == 31) return (15, 31);
    return (day - 15, day);
  }

  /// Returns the [stepIndex]-th (0-based) due date starting from [firstDueDate]
  /// according to [frequency].
  static DateTime dueDateAt(
    DateTime firstDueDate,
    int stepIndex,
    InstallmentFrequency frequency,
  ) {
    final base = DateTime(
      firstDueDate.year,
      firstDueDate.month,
      firstDueDate.day,
    );
    if (stepIndex <= 0) return base;
    switch (frequency) {
      case InstallmentFrequency.monthly:
        return addMonthsClamped(base, stepIndex);
      case InstallmentFrequency.biweekly:
        return DateTime(base.year, base.month, base.day + (stepIndex * 14));
      case InstallmentFrequency.semiMonthly:
        final (firstDay, secondDay) = semiMonthlyDayPair(base);
        final startSlot = base.day <= 15 ? 0 : 1;
        final absoluteSlot = startSlot + stepIndex;
        final monthOffset = absoluteSlot ~/ 2;
        final isSecondSlot = (absoluteSlot % 2) == 1;

        final totalMonths = (base.year * 12 + (base.month - 1)) + monthOffset;
        final targetYear = totalMonths ~/ 12;
        final targetMonth = (totalMonths % 12) + 1;
        final maxDay = DateTime(targetYear, targetMonth + 1, 0).day;
        final rawDay = isSecondSlot ? secondDay : firstDay;
        final clampedDay = rawDay > maxDay ? maxDay : rawDay;
        return DateTime(targetYear, targetMonth, clampedDay);
    }
  }

  /// Generates [termMonths] evenly-split minis starting at [firstDueDate]
  /// according to [frequency], rounding to centavos and putting any 1-centavo
  /// remainder on the last mini.
  static List<InstallmentMini> generateMinis({
    required double totalAmount,
    required int termMonths,
    required DateTime firstDueDate,
    InstallmentFrequency frequency = InstallmentFrequency.monthly,
    Set<int> initiallyPaidIndices = const {},
  }) {
    final count = termMonths < 1 ? 1 : termMonths;
    final totalCents = (totalAmount * 100).round();
    final baseCents = totalCents ~/ count;
    final remainder = totalCents - (baseCents * count);

    return List<InstallmentMini>.generate(count, (i) {
      final index = i + 1;
      final cents = i == count - 1 ? baseCents + remainder : baseCents;
      final due = dueDateAt(firstDueDate, i, frequency);
      final isPaid = initiallyPaidIndices.contains(index);
      return InstallmentMini(
        index: index,
        amount: cents / 100.0,
        dueDate: due,
        paid: isPaid,
        paidDate: isPaid ? due : null,
      );
    });
  }

  /// Adds [monthsToAdd] calendar months while clamping the day to the target
  /// month's last day (e.g. Jan 31 + 1 month → Feb 28/29).
  static DateTime addMonthsClamped(DateTime date, int monthsToAdd) {
    final totalMonths = (date.year * 12 + (date.month - 1)) + monthsToAdd;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final maxDay = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay = date.day > maxDay ? maxDay : date.day;
    return DateTime(targetYear, targetMonth, clampedDay);
  }

  Map<String, dynamic> toMap() => {
    'planId': planId,
    if (accountId != null && accountId!.isNotEmpty) 'accountId': accountId,
    if (providerName != null && providerName!.isNotEmpty)
      'providerName': providerName,
    'title': title,
    'currency': currency,
    'termMonths': termMonths,
    'frequency': frequency.key,
    'totalAmount': totalAmount,
    if (hasExcludedInterest) 'excludedInterestRatio': excludedInterestRatio,
    'alreadyInCardBalance': alreadyInCardBalance,
    'countsMiniPaymentAsSpending': countsMiniPaymentAsSpending,
    if (initialAdjustmentTxId != null)
      'initialAdjustmentTxId': initialAdjustmentTxId,
    if (categoryId != null) 'categoryId': categoryId,
    if (notes != null) 'notes': notes,
    'createdAt': createdAt.toIso8601String(),
    'minis': minis.map((m) => m.toMap()).toList(),
  };

  factory InstallmentPlan.fromMap(Map<String, dynamic> map) {
    final rawMinis = map['minis'] as List? ?? const [];
    final rawAcc = (map['accountId'] as String?)?.trim();
    final accId = (rawAcc != null && rawAcc.isNotEmpty) ? rawAcc : null;
    final alreadyInCard =
        accId == null ? false : (map['alreadyInCardBalance'] as bool? ?? false);
    return InstallmentPlan(
      planId: map['planId'] as String,
      accountId: accId,
      providerName: (map['providerName'] as String?)?.trim(),
      title: map['title'] as String? ?? 'Installment Plan',
      currency: (map['currency'] as String?) ?? CurrencyCatalog.defaultSymbol,
      termMonths: (map['termMonths'] as num?)?.toInt() ?? rawMinis.length,
      frequency: InstallmentFrequency.fromKey(map['frequency'] as String?),
      totalAmount: (map['totalAmount'] as num?)?.toDouble() ?? 0.0,
      excludedInterestRatio:
          (map['excludedInterestRatio'] as num?)?.toDouble() ?? 0.0,
      alreadyInCardBalance: alreadyInCard,
      countsMiniPaymentAsSpending:
          accId == null
          ? true
          : (map['countsMiniPaymentAsSpending'] as bool? ?? !alreadyInCard),
      initialAdjustmentTxId: map['initialAdjustmentTxId'] as String?,
      categoryId: map['categoryId'] as String?,
      notes: map['notes'] as String?,
      createdAt: map['createdAt'] != null
          ? DateTime.parse(map['createdAt'] as String)
          : DateTime.now(),
      minis: rawMinis
          .map(
            (e) => InstallmentMini.fromMap(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
    );
  }
}
