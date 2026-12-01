// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../finance/models/transaction_model.dart';

enum RecurringFrequency {
  weekly('weekly', 'Weekly', 'wk'),
  biweekly('biweekly', 'Bi-weekly', '2w'),
  semiMonthly('semi_monthly', '15th & 30th', '2x/mo'),
  monthly('monthly', 'Monthly', 'mo'),
  yearly('yearly', 'Yearly', 'yr');

  final String key;
  final String label;
  final String shortLabel;

  const RecurringFrequency(this.key, this.label, this.shortLabel);

  static RecurringFrequency fromKey(String? raw) {
    return RecurringFrequency.values.firstWhere(
      (f) => f.key == raw,
      orElse: () => RecurringFrequency.monthly,
    );
  }
}

/// Scheduled recurring bill, subscription, transfer, or income rule.
class RecurringRule {
  final String ruleId;
  String title;
  TransactionType type;
  double amount;
  String currency;
  String? categoryId;
  String? accountId;
  String? toAccountId;
  RecurringFrequency frequency;
  DateTime nextDueDate;
  bool autoLog;
  bool active;

  /// When `true` on an expense bill/debt rule, logged transactions do not spike
  /// the Home Daily Spend Gauge (they still count in Monthly Spending, Bills &
  /// Debt Paid, and Wallet Balances). Defaults to `true` for expense rules.
  bool excludeFromDailySpend;

  /// Cumulative advance / partial payments logged toward the current
  /// [nextDueDate] cycle (e.g., paying Lazada partially in advance). Resets to
  /// `0.0` when the cycle completes or is skipped.
  double paidThisCycle;

  DateTime? lastLoggedAt;
  String? notes;

  RecurringRule({
    required this.ruleId,
    required this.title,
    this.type = TransactionType.expense,
    required this.amount,
    this.currency = '₱',
    this.categoryId,
    this.accountId,
    this.toAccountId,
    this.frequency = RecurringFrequency.monthly,
    required DateTime nextDueDate,
    this.autoLog = false,
    this.active = true,
    bool? excludeFromDailySpend,
    this.paidThisCycle = 0.0,
    this.lastLoggedAt,
    this.notes,
  }) : nextDueDate = dateOnly(nextDueDate),
       excludeFromDailySpend =
           excludeFromDailySpend ?? (type == TransactionType.expense);

  double get remainingThisCycle => (amount - paidThisCycle).clamp(0.0, amount);

  bool get hasPartialPayment => paidThisCycle > 0.005;

  double get cycleProgress =>
      amount > 0.005 ? (paidThisCycle / amount).clamp(0.0, 1.0) : 0.0;

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Advances [from] by one [frequency] period, clamping month-end dates safely
  /// (e.g., Jan 31 + 1 month -> Feb 28/29; Feb 29 + 1 year -> Feb 28;
  /// semi-monthly alternates between the 15th and 30th/end-of-February).
  static DateTime advanceDueDate(DateTime from, RecurringFrequency frequency) {
    final base = dateOnly(from);
    switch (frequency) {
      case RecurringFrequency.weekly:
        return DateTime(base.year, base.month, base.day + 7);
      case RecurringFrequency.biweekly:
        return DateTime(base.year, base.month, base.day + 14);
      case RecurringFrequency.semiMonthly:
        if (base.day <= 15) {
          final daysInCurrent = DateTime(base.year, base.month + 1, 0).day;
          final endCutoff = daysInCurrent < 30 ? daysInCurrent : 30;
          return DateTime(base.year, base.month, endCutoff);
        }
        final nextYear = base.year + (base.month == 12 ? 1 : 0);
        final nextMonth = base.month == 12 ? 1 : base.month + 1;
        return DateTime(nextYear, nextMonth, 15);
      case RecurringFrequency.monthly:
        final targetYear = base.year + (base.month == 12 ? 1 : 0);
        final targetMonth = base.month == 12 ? 1 : base.month + 1;
        final daysInTarget = DateTime(targetYear, targetMonth + 1, 0).day;
        final clampedDay = base.day > daysInTarget ? daysInTarget : base.day;
        return DateTime(targetYear, targetMonth, clampedDay);
      case RecurringFrequency.yearly:
        final targetYear = base.year + 1;
        final daysInTarget = DateTime(targetYear, base.month + 1, 0).day;
        final clampedDay = base.day > daysInTarget ? daysInTarget : base.day;
        return DateTime(targetYear, base.month, clampedDay);
    }
  }

  bool isDueOnOrBefore(DateTime reference) {
    if (!active) return false;
    return !dateOnly(nextDueDate).isAfter(dateOnly(reference));
  }

  int daysUntilDue(DateTime reference) {
    return dateOnly(nextDueDate).difference(dateOnly(reference)).inDays;
  }

  /// Counts how many scheduled occurrences of this rule fall within the
  /// calendar month of [month] (on or after [fromDate], up to end of [month]).
  int remainingOccurrencesInMonth({
    required DateTime month,
    required DateTime fromDate,
  }) {
    if (!active) return 0;
    final monthEnd = DateTime(month.year, month.month + 1, 0);
    final floorDate = dateOnly(fromDate);
    var cursor = dateOnly(nextDueDate);

    // If overdue from an earlier month, still count the pending due occurrence
    // as falling in the current month if we are viewing the current month.
    var count = 0;
    var guard = 0;
    while (!cursor.isAfter(monthEnd) && guard < 64) {
      guard++;
      final inMonth = cursor.year == month.year && cursor.month == month.month;
      final isOverdueInCurrentMonth =
          cursor.isBefore(floorDate) &&
          floorDate.year == month.year &&
          floorDate.month == month.month;
      if ((inMonth && !cursor.isBefore(floorDate)) || isOverdueInCurrentMonth) {
        count++;
      }
      cursor = advanceDueDate(cursor, frequency);
    }
    return count;
  }

  RecurringRule copyWith({
    String? ruleId,
    String? title,
    TransactionType? type,
    double? amount,
    String? currency,
    String? categoryId,
    bool clearCategory = false,
    String? accountId,
    bool clearAccount = false,
    String? toAccountId,
    bool clearToAccount = false,
    RecurringFrequency? frequency,
    DateTime? nextDueDate,
    bool? autoLog,
    bool? active,
    bool? excludeFromDailySpend,
    double? paidThisCycle,
    DateTime? lastLoggedAt,
    String? notes,
  }) {
    return RecurringRule(
      ruleId: ruleId ?? this.ruleId,
      title: title ?? this.title,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      accountId: clearAccount ? null : (accountId ?? this.accountId),
      toAccountId: clearToAccount ? null : (toAccountId ?? this.toAccountId),
      frequency: frequency ?? this.frequency,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      autoLog: autoLog ?? this.autoLog,
      active: active ?? this.active,
      excludeFromDailySpend:
          excludeFromDailySpend ?? this.excludeFromDailySpend,
      paidThisCycle: paidThisCycle ?? this.paidThisCycle,
      lastLoggedAt: lastLoggedAt ?? this.lastLoggedAt,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'ruleId': ruleId,
      'title': title,
      'type': type.name,
      'amount': amount,
      'currency': currency,
      'categoryId': categoryId,
      'accountId': accountId,
      'toAccountId': toAccountId,
      'frequency': frequency.key,
      'nextDueDate': dateOnly(nextDueDate).toIso8601String(),
      'autoLog': autoLog,
      'active': active,
      'excludeFromDailySpend': excludeFromDailySpend,
      if (paidThisCycle > 0.005) 'paidThisCycle': paidThisCycle,
      'lastLoggedAt': lastLoggedAt?.toIso8601String(),
      'notes': notes,
    };
  }

  factory RecurringRule.fromMap(Map<String, dynamic> map) {
    final type = TransactionType.fromString(map['type'] as String?);
    return RecurringRule(
      ruleId: map['ruleId'] as String,
      title: (map['title'] as String?) ?? 'Recurring Entry',
      type: type,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      currency: (map['currency'] as String?)?.isNotEmpty == true
          ? map['currency'] as String
          : '₱',
      categoryId: map['categoryId'] as String?,
      accountId: map['accountId'] as String?,
      toAccountId: map['toAccountId'] as String?,
      frequency: RecurringFrequency.fromKey(map['frequency'] as String?),
      nextDueDate: map['nextDueDate'] != null
          ? DateTime.tryParse(map['nextDueDate'] as String) ?? DateTime.now()
          : DateTime.now(),
      autoLog: (map['autoLog'] as bool?) ?? false,
      active: (map['active'] as bool?) ?? true,
      excludeFromDailySpend:
          map['excludeFromDailySpend'] as bool? ??
          (type == TransactionType.expense),
      paidThisCycle: (map['paidThisCycle'] as num?)?.toDouble() ?? 0.0,
      lastLoggedAt: map['lastLoggedAt'] != null
          ? DateTime.tryParse(map['lastLoggedAt'] as String)
          : null,
      notes: map['notes'] as String?,
    );
  }
}
