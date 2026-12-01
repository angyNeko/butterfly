// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../finance/models/transaction_model.dart';
import '../models/recurring_rule_model.dart';

class RecurringController extends AsyncNotifier<List<RecurringRule>> {
  @override
  Future<List<RecurringRule>> build() async {
    ref.watch(dataRevisionProvider);
    final db = ref.watch(dbProvider);
    final rules = await db.getAllRecurringRules();
    rules.sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      final dateCmp = a.nextDueDate.compareTo(b.nextDueDate);
      if (dateCmp != 0) return dateCmp;
      final typeCmp = _paydayOrder(a.type).compareTo(_paydayOrder(b.type));
      if (typeCmp != 0) return typeCmp;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return rules;
  }

  static int _paydayOrder(TransactionType type) {
    switch (type) {
      case TransactionType.income:
      case TransactionType.collection:
        return 0;
      case TransactionType.transfer:
        return 1;
      case TransactionType.expense:
      case TransactionType.adjustment:
        return 2;
    }
  }

  Future<RecurringRule> createRule({
    required String title,
    required TransactionType type,
    required double amount,
    required String currency,
    String? categoryId,
    String? accountId,
    String? toAccountId,
    required RecurringFrequency frequency,
    required DateTime nextDueDate,
    bool autoLog = false,
    bool? excludeFromDailySpend,
    String? notes,
  }) async {
    final db = ref.read(dbProvider);
    final rule = RecurringRule(
      ruleId: const Uuid().v4(),
      title: title.trim().isEmpty ? type.label : title.trim(),
      type: type,
      amount: double.parse(amount.toStringAsFixed(2)),
      currency: currency,
      categoryId: type == TransactionType.transfer ? null : categoryId,
      accountId: accountId,
      toAccountId: type == TransactionType.transfer ? toAccountId : null,
      frequency: frequency,
      nextDueDate: nextDueDate,
      autoLog: autoLog,
      active: true,
      excludeFromDailySpend:
          excludeFromDailySpend ?? (type == TransactionType.expense),
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
    );
    await db.saveRecurringRule(rule);
    ref.read(dataRevisionProvider.notifier).bump();
    return rule;
  }

  Future<void> updateRule(RecurringRule rule) async {
    final db = ref.read(dbProvider);
    await db.saveRecurringRule(rule);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> toggleActive(RecurringRule rule) async {
    await updateRule(rule.copyWith(active: !rule.active));
  }

  Future<void> deleteRule(String ruleId) async {
    final db = ref.read(dbProvider);
    await db.deleteRecurringRule(ruleId);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  /// Logs one confirmed transaction for [rule] (paying only
  /// [RecurringRule.remainingThisCycle] when partially paid in advance),
  /// resets `paidThisCycle = 0`, and advances `nextDueDate` by **exactly one**
  /// cycle from the persisted rule's current `nextDueDate`.
  ///
  /// Re-reads the latest persisted rule from Sembast so stale UI snapshots or
  /// rapid double-taps can never double-advance `nextDueDate` (e.g., logging a
  /// Dec 17 cycle early on Dec 1 always advances strictly to Jan 17, never
  /// Feb 17).
  Future<FinanceTransaction> logRuleNow(
    RecurringRule rule, {
    DateTime? loggedAt,
  }) async {
    final db = ref.read(dbProvider);
    final now = loggedAt ?? DateTime.now();
    final persisted = (await db.getAllRecurringRules())
        .where((r) => r.ruleId == rule.ruleId)
        .firstOrNull;
    final current = persisted ?? rule;

    final effectiveAmount = current.hasPartialPayment
        ? current.remainingThisCycle
        : current.amount;

    final tx = FinanceTransaction(
      txId: const Uuid().v4(),
      type: current.type,
      amount: double.parse(effectiveAmount.toStringAsFixed(2)),
      currency: current.currency,
      categoryId: current.type == TransactionType.transfer
          ? null
          : current.categoryId,
      accountId: current.accountId,
      toAccountId: current.type == TransactionType.transfer
          ? current.toAccountId
          : null,
      title: current.title,
      notes: current.hasPartialPayment
          ? 'Final balance (${current.frequency.label})'
          : (current.notes ?? 'Recurring (${current.frequency.label})'),
      date: now,
      source: TransactionSource.recurring,
      status: TransactionStatus.confirmed,
      excludeFromDailySpend: current.excludeFromDailySpend,
    );
    await db.saveTransaction(tx);

    final advanced = current.copyWith(
      nextDueDate: RecurringRule.advanceDueDate(
        current.nextDueDate,
        current.frequency,
      ),
      paidThisCycle: 0.0,
      lastLoggedAt: now,
    );
    await db.saveRecurringRule(advanced);
    ref.read(dataRevisionProvider.notifier).bump();
    return tx;
  }

  /// Logs a partial / advance payment toward the current cycle of [rule]
  /// (e.g. paying part of a Lazada bill in advance without paying the full
  /// month).
  ///
  /// - Deducts the wallet and counts toward **Bills & Debt Paid** immediately.
  /// - While `paidThisCycle + amountPaid < rule.amount`, keeps `nextDueDate`
  ///   in the current cycle and updates `paidThisCycle`.
  /// - Once `paidThisCycle + amountPaid >= rule.amount - 0.01`, completes the
  ///   cycle, resets `paidThisCycle = 0`, and advances `nextDueDate` by exactly
  ///   one period.
  Future<
    ({
      FinanceTransaction transaction,
      RecurringRule updatedRule,
      bool cycleCompleted,
    })
  >
  logPartialPayment(
    RecurringRule rule, {
    required double amountPaid,
    String? accountId,
    DateTime? paidAt,
    String? notes,
  }) async {
    final db = ref.read(dbProvider);
    final now = paidAt ?? DateTime.now();
    final persisted = (await db.getAllRecurringRules())
        .where((r) => r.ruleId == rule.ruleId)
        .firstOrNull;
    final current = persisted ?? rule;

    final cleanAmount = double.parse(amountPaid.toStringAsFixed(2));
    final newPaidTotal = double.parse(
      (current.paidThisCycle + cleanAmount).toStringAsFixed(2),
    );
    final completesCycle = newPaidTotal >= current.amount - 0.01;

    final tx = FinanceTransaction(
      txId: const Uuid().v4(),
      type: current.type,
      amount: cleanAmount,
      currency: current.currency,
      categoryId: current.type == TransactionType.transfer
          ? null
          : current.categoryId,
      accountId: (accountId != null && accountId.isNotEmpty)
          ? accountId
          : current.accountId,
      toAccountId: current.type == TransactionType.transfer
          ? current.toAccountId
          : null,
      title: completesCycle ? current.title : '${current.title} (Advance)',
      notes: (notes != null && notes.trim().isNotEmpty)
          ? notes.trim()
          : (completesCycle
                ? 'Cycle completed (${current.frequency.label})'
                : 'Advance payment toward ${current.title}'),
      date: now,
      source: TransactionSource.recurring,
      status: TransactionStatus.confirmed,
      excludeFromDailySpend: current.excludeFromDailySpend,
    );
    await db.saveTransaction(tx);

    final updated = completesCycle
        ? current.copyWith(
            nextDueDate: RecurringRule.advanceDueDate(
              current.nextDueDate,
              current.frequency,
            ),
            paidThisCycle: 0.0,
            lastLoggedAt: now,
          )
        : current.copyWith(paidThisCycle: newPaidTotal, lastLoggedAt: now);
    await db.saveRecurringRule(updated);
    ref.read(dataRevisionProvider.notifier).bump();
    return (
      transaction: tx,
      updatedRule: updated,
      cycleCompleted: completesCycle,
    );
  }

  /// Logs every rule in [rules] in payday order (Income -> Transfer -> Expense)
  /// and advances each rule's `nextDueDate` cleanly in a single refresh cycle.
  Future<int> logRulesBatch(
    List<RecurringRule> rules, {
    DateTime? loggedAt,
  }) async {
    if (rules.isEmpty) return 0;
    final db = ref.read(dbProvider);
    final now = loggedAt ?? DateTime.now();
    final ordered = [...rules]
      ..sort((a, b) {
        final typeCmp = _paydayOrder(a.type).compareTo(_paydayOrder(b.type));
        if (typeCmp != 0) return typeCmp;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });

    for (final rule in ordered) {
      final effectiveAmount = rule.hasPartialPayment
          ? rule.remainingThisCycle
          : rule.amount;
      final tx = FinanceTransaction(
        txId: const Uuid().v4(),
        type: rule.type,
        amount: double.parse(effectiveAmount.toStringAsFixed(2)),
        currency: rule.currency,
        categoryId: rule.type == TransactionType.transfer
            ? null
            : rule.categoryId,
        accountId: rule.accountId,
        toAccountId: rule.type == TransactionType.transfer
            ? rule.toAccountId
            : null,
        title: rule.title,
        notes: rule.hasPartialPayment
            ? 'Final balance (${rule.frequency.label})'
            : (rule.notes ?? 'Recurring (${rule.frequency.label})'),
        date: now,
        source: TransactionSource.recurring,
        status: TransactionStatus.confirmed,
        excludeFromDailySpend: rule.excludeFromDailySpend,
      );
      await db.saveTransaction(tx);
      final advanced = rule.copyWith(
        nextDueDate: RecurringRule.advanceDueDate(
          rule.nextDueDate,
          rule.frequency,
        ),
        paidThisCycle: 0.0,
        lastLoggedAt: now,
      );
      await db.saveRecurringRule(advanced);
    }
    ref.read(dataRevisionProvider.notifier).bump();
    return ordered.length;
  }

  /// Skips the current due cycle for [rule] without creating a transaction.
  Future<RecurringRule> skipNextOccurrence(RecurringRule rule) async {
    final db = ref.read(dbProvider);
    final advanced = rule.copyWith(
      nextDueDate: RecurringRule.advanceDueDate(
        rule.nextDueDate,
        rule.frequency,
      ),
      paidThisCycle: 0.0,
    );
    await db.saveRecurringRule(advanced);
    ref.read(dataRevisionProvider.notifier).bump();
    return advanced;
  }

  /// Automatically logs all due active rules where `autoLog == true`.
  /// Safe to call repeatedly on app open/resume (advances `nextDueDate`
  /// atomically per logged cycle, capped at 12 catch-up cycles per rule).
  Future<int> processAutoLogDueRules({DateTime? now}) async {
    final db = ref.read(dbProvider);
    final today = RecurringRule.dateOnly(now ?? DateTime.now());
    final rules = await db.getAllRecurringRules();
    var loggedCount = 0;

    for (final rule in rules) {
      if (!rule.active || !rule.autoLog) continue;
      var current = rule;
      var cycles = 0;
      while (current.isDueOnOrBefore(today) && cycles < 12) {
        cycles++;
        final effectiveAmount = current.hasPartialPayment
            ? current.remainingThisCycle
            : current.amount;
        final tx = FinanceTransaction(
          txId: const Uuid().v4(),
          type: current.type,
          amount: double.parse(effectiveAmount.toStringAsFixed(2)),
          currency: current.currency,
          categoryId: current.type == TransactionType.transfer
              ? null
              : current.categoryId,
          accountId: current.accountId,
          toAccountId: current.type == TransactionType.transfer
              ? current.toAccountId
              : null,
          title: current.title,
          notes: current.notes ?? 'Auto-logged (${current.frequency.label})',
          date: current.nextDueDate,
          source: TransactionSource.recurring,
          status: TransactionStatus.confirmed,
          excludeFromDailySpend: current.excludeFromDailySpend,
        );
        await db.saveTransaction(tx);
        loggedCount++;
        current = current.copyWith(
          nextDueDate: RecurringRule.advanceDueDate(
            current.nextDueDate,
            current.frequency,
          ),
          paidThisCycle: 0.0,
          lastLoggedAt: now ?? DateTime.now(),
        );
      }
      if (cycles > 0) {
        await db.saveRecurringRule(current);
      }
    }

    if (loggedCount > 0) {
      ref.read(dataRevisionProvider.notifier).bump();
    }
    return loggedCount;
  }

  /// Computes total upcoming recurring *expense* amount remaining in [month]
  /// (from [now] through the last day of [month]) in [currency], accounting for
  /// any partial / advance payments already made toward the current cycle.
  static double computeUpcomingMonthlyBills({
    required List<RecurringRule> rules,
    required DateTime month,
    required DateTime now,
    required String currency,
  }) {
    var total = 0.0;
    for (final rule in rules) {
      if (!rule.active || rule.type != TransactionType.expense) continue;
      if (rule.currency != currency) continue;
      final occ = rule.remainingOccurrencesInMonth(month: month, fromDate: now);
      if (occ > 0) {
        total += rule.remainingThisCycle + (rule.amount * (occ - 1));
      }
    }
    return double.parse(total.toStringAsFixed(2));
  }
}

final recurringControllerProvider =
    AsyncNotifierProvider<RecurringController, List<RecurringRule>>(
      RecurringController.new,
    );

/// Active manual recurring rules due today or overdue (surfaced for one-tap
/// "Log Now" / "Skip" on Home and Finance).
final dueManualRecurringRulesProvider = Provider<List<RecurringRule>>((ref) {
  final rules =
      ref.watch(recurringControllerProvider).asData?.value ?? const [];
  final today = RecurringRule.dateOnly(DateTime.now());
  return rules
      .where((r) => r.active && !r.autoLog && r.isDueOnOrBefore(today))
      .toList();
});
