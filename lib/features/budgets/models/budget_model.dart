// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../categories/models/category_model.dart';

/// Monthly spending ceiling — either an overall monthly budget
/// (`categoryId == null`) or a per-category budget.
class Budget {
  static const String periodMonthly = 'monthly';

  final String budgetId;
  final String? categoryId;
  double amount;
  String currency;
  String period;
  DateTime updatedAt;

  Budget({
    required this.budgetId,
    this.categoryId,
    required this.amount,
    this.currency = '₱',
    this.period = periodMonthly,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  bool get isOverall => categoryId == null || categoryId!.trim().isEmpty;

  Budget copyWith({
    String? budgetId,
    String? categoryId,
    bool clearCategory = false,
    double? amount,
    String? currency,
    String? period,
    DateTime? updatedAt,
  }) {
    return Budget(
      budgetId: budgetId ?? this.budgetId,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      period: period ?? this.period,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'budgetId': budgetId,
      'categoryId': categoryId,
      'amount': amount,
      'currency': currency,
      'period': period,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory Budget.fromMap(Map<String, dynamic> map) {
    final rawCat = map['categoryId'] as String?;
    return Budget(
      budgetId: map['budgetId'] as String,
      categoryId: (rawCat != null && rawCat.trim().isNotEmpty) ? rawCat : null,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      currency: (map['currency'] as String?)?.isNotEmpty == true
          ? map['currency'] as String
          : '₱',
      period: (map['period'] as String?) ?? periodMonthly,
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Live computed utilization snapshot for a single [Budget] in a given month.
class BudgetProgress {
  final Budget budget;
  final FinanceCategory? category;
  final double spent;
  final double upcomingBills;
  final int daysRemainingInMonth;

  const BudgetProgress({
    required this.budget,
    this.category,
    required this.spent,
    this.upcomingBills = 0.0,
    required this.daysRemainingInMonth,
  });

  double get remaining => budget.amount - spent;

  double get remainingAfterBills => budget.amount - spent - upcomingBills;

  double get utilization => budget.amount > 0 ? (spent / budget.amount) : 0.0;

  bool get isWarning => utilization >= 0.80 && utilization < 1.0;

  bool get isExceeded => utilization >= 1.0;

  /// Safe daily spending allowance for the rest of the month after reserving
  /// any scheduled upcoming recurring bills (only applied to overall budgets).
  double get dailySafeToSpend {
    if (daysRemainingInMonth <= 0) return 0.0;
    final available = budget.isOverall ? remainingAfterBills : remaining;
    if (available <= 0) return 0.0;
    return available / daysRemainingInMonth;
  }

  String get displayName => budget.isOverall
      ? 'Overall Monthly Budget'
      : (category?.name ?? 'Category');
}
