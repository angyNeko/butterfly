// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../accounts/models/account_model.dart';
import '../../categories/controllers/categories_controller.dart';
import '../../categories/models/category_model.dart';
import '../../finance/controllers/finance_controller.dart';
import '../../finance/models/finance_summary.dart';
import '../../finance/models/transaction_model.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../../recurring/controllers/recurring_controller.dart';
import '../../recurring/models/recurring_rule_model.dart';
import '../models/budget_model.dart';

class BudgetsController extends AsyncNotifier<List<BudgetProgress>> {
  @override
  Future<List<BudgetProgress>> build() async {
    ref.watch(dataRevisionProvider);
    final db = ref.watch(dbProvider);
    final month = ref.watch(selectedMonthProvider);
    final summary = await ref.watch(financeControllerProvider.future);
    final categoriesMap = await ref.watch(categoriesMapProvider.future);
    final recurringRules = await ref.watch(recurringControllerProvider.future);
    final budgets = await db.getAllBudgets();

    return computeBudgetProgress(
      budgets: budgets,
      summary: summary,
      categoriesMap: categoriesMap,
      recurringRules: recurringRules,
      month: month,
      now: DateTime.now(),
    );
  }

  /// Pure computation of monthly [BudgetProgress] for every saved [Budget].
  static List<BudgetProgress> computeBudgetProgress({
    required List<Budget> budgets,
    required FinanceSummary summary,
    required Map<String, FinanceCategory> categoriesMap,
    required List<RecurringRule> recurringRules,
    required DateTime month,
    required DateTime now,
  }) {
    final daysRemaining = computeDaysRemainingInMonth(month: month, now: now);

    // Map categoryId -> spent amount per currency from FinanceSummary.
    final catSpendById = <String, CategorySpend>{
      for (final cs in summary.categoryBreakdown) cs.category.categoryId: cs,
    };

    final list = <BudgetProgress>[];
    for (final budget in budgets) {
      if (budget.isOverall) {
        final spent = summary.spendingTotals.amountFor(budget.currency);
        final upcomingBills = RecurringController.computeUpcomingMonthlyBills(
          rules: recurringRules,
          month: month,
          now: now,
          currency: budget.currency,
        );
        list.add(
          BudgetProgress(
            budget: budget,
            spent: spent,
            upcomingBills: upcomingBills,
            daysRemainingInMonth: daysRemaining,
          ),
        );
      } else {
        final cat = categoriesMap[budget.categoryId!];
        final spent =
            catSpendById[budget.categoryId!]?.totals.amountFor(
              budget.currency,
            ) ??
            0.0;
        list.add(
          BudgetProgress(
            budget: budget,
            category: cat,
            spent: spent,
            daysRemainingInMonth: daysRemaining,
          ),
        );
      }
    }

    // Overall budget always first; then category budgets ordered by highest
    // utilization so warnings & exceeded categories surface immediately.
    list.sort((a, b) {
      if (a.budget.isOverall != b.budget.isOverall) {
        return a.budget.isOverall ? -1 : 1;
      }
      final utilCmp = b.utilization.compareTo(a.utilization);
      if (utilCmp != 0) return utilCmp;
      return a.displayName.compareTo(b.displayName);
    });
    return list;
  }

  /// Days remaining in [month] inclusive of today (for current month), full
  /// month days for future months, or 0 for past months.
  static int computeDaysRemainingInMonth({
    required DateTime month,
    required DateTime now,
  }) {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final targetKey = month.year * 12 + month.month;
    final nowKey = now.year * 12 + now.month;
    if (targetKey < nowKey) return 0;
    if (targetKey > nowKey) return daysInMonth;
    return (daysInMonth - now.day + 1).clamp(1, daysInMonth);
  }

  /// Creates or updates a monthly budget. If a budget already exists for the
  /// same `(categoryId, currency)` pair, updates its amount in place so there
  /// are never duplicate budgets for the same scope.
  Future<Budget> saveBudget({
    String? existingBudgetId,
    String? categoryId,
    required double amount,
    required String currency,
  }) async {
    final db = ref.read(dbProvider);
    final normalizedCat = (categoryId != null && categoryId.trim().isNotEmpty)
        ? categoryId.trim()
        : null;
    final cleanAmount = double.parse(amount.toStringAsFixed(2));

    var idToUse = existingBudgetId;
    if (idToUse == null) {
      final all = await db.getAllBudgets();
      for (final b in all) {
        if (b.categoryId == normalizedCat && b.currency == currency) {
          idToUse = b.budgetId;
          break;
        }
      }
    }

    final budget = Budget(
      budgetId: idToUse ?? const Uuid().v4(),
      categoryId: normalizedCat,
      amount: cleanAmount,
      currency: currency,
      updatedAt: DateTime.now(),
    );
    await db.saveBudget(budget);
    ref.read(dataRevisionProvider.notifier).bump();
    return budget;
  }

  Future<void> deleteBudget(String budgetId) async {
    final db = ref.read(dbProvider);
    await db.deleteBudget(budgetId);
    ref.read(dataRevisionProvider.notifier).bump();
  }
}

final budgetsControllerProvider =
    AsyncNotifierProvider<BudgetsController, List<BudgetProgress>>(
      BudgetsController.new,
    );

/// Current-month Overall Monthly Budget progress (if configured), used by
/// `DashboardView` to show remaining monthly headroom & safe daily allowance.
final currentMonthOverallBudgetProvider = FutureProvider<BudgetProgress?>((
  ref,
) async {
  ref.watch(dataRevisionProvider);
  final db = ref.watch(dbProvider);
  final budgets = await db.getAllBudgets();
  final overallList = budgets.where((b) => b.isOverall).toList();
  if (overallList.isEmpty) return null;

  final now = DateTime.now();
  final currentMonth = DateTime(now.year, now.month);
  final selectedMonth = ref.watch(selectedMonthProvider);

  // Reuse already-computed FinanceSummary if Finance tab is on current month,
  // otherwise compute directly for current month without mutating selectedMonth.
  final FinanceSummary summary;
  if (selectedMonth.year == currentMonth.year &&
      selectedMonth.month == currentMonth.month) {
    summary = await ref.watch(financeControllerProvider.future);
  } else {
    final results = await Future.wait([
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllTransactions(),
      db.getAllCategories(),
      db.getAllAccounts(),
    ]);
    summary = FinanceController.computeMonthlySummary(
      month: currentMonth,
      defaultCurrency: overallList.first.currency,
      receipts: results[0] as List<Receipt>,
      items: results[1] as List<Item>,
      transactions: results[2] as List<FinanceTransaction>,
      categories: results[3] as List<FinanceCategory>,
      accounts: results[4] as List<Account>,
    );
  }

  final categoriesMap = await ref.watch(categoriesMapProvider.future);
  final recurringRules = await ref.watch(recurringControllerProvider.future);
  final progressList = BudgetsController.computeBudgetProgress(
    budgets: overallList,
    summary: summary,
    categoriesMap: categoriesMap,
    recurringRules: recurringRules,
    month: currentMonth,
    now: now,
  );
  return progressList.isEmpty ? null : progressList.first;
});
