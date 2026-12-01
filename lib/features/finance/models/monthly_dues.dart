// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../accounts/models/account_model.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../recurring/models/recurring_rule_model.dart';
import 'transaction_model.dart';

enum MonthlyDueKind { installment, recurring, split }

/// One bill, installment mini, or group split due within a calendar month,
/// annotated with its parent financial Source (e.g., Maya, Atome, BPI) and
/// specific wallet/card account.
class MonthlyDueItem {
  final String id;
  final MonthlyDueKind kind;
  final String title;
  final String sourceName;
  final String? accountId;
  final String? accountName;
  final Color accentColor;
  final DateTime dueDate;
  final double totalAmount;
  final double paidAmount;
  final double remainingAmount;
  final String currency;
  final bool isPaid;
  final bool isProjected;
  final String? detailLabel;
  final InstallmentPlan? installmentPlan;
  final InstallmentMini? installmentMini;
  final RecurringRule? recurringRule;

  const MonthlyDueItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.sourceName,
    this.accountId,
    this.accountName,
    required this.accentColor,
    required this.dueDate,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.currency,
    required this.isPaid,
    this.isProjected = false,
    this.detailLabel,
    this.installmentPlan,
    this.installmentMini,
    this.recurringRule,
  });

  bool get hasPartialPayment => !isPaid && paidAmount > 0.005;

  bool isOverdue(DateTime now) {
    if (isPaid || isProjected) return false;
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.isBefore(today);
  }

  bool isDueSoon(DateTime now) {
    if (isPaid || isProjected || isOverdue(now)) return false;
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final days = due.difference(today).inDays;
    return days >= 0 && days <= 5;
  }
}

/// All monthly dues grouped under a single financial Source (e.g. `Maya`,
/// `Atome`, `BillEase`, `BPI`, `Recurring Bills`, `Friends & Splits`).
class SourceDuesGroup {
  final String sourceName;
  final Color accentColor;
  final List<String> accountNames;
  final List<MonthlyDueItem> items;
  final double totalAmount;
  final double paidAmount;
  final double remainingAmount;
  final int unpaidCount;
  final int paidCount;

  const SourceDuesGroup({
    required this.sourceName,
    required this.accentColor,
    required this.accountNames,
    required this.items,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.unpaidCount,
    required this.paidCount,
  });

  bool get isFullyPaid => unpaidCount == 0 && items.isNotEmpty;

  double get paidProgress => totalAmount > 0.005
      ? (paidAmount / totalAmount).clamp(0.0, 1.0)
      : (remainingAmount <= 0.005 ? 1.0 : 0.0);
}

/// Complete monthly dues breakdown for a specific calendar month, grouped both
/// by Source and in chronological due-date order.
class MonthlyDuesSnapshot {
  final DateTime month;
  final String currency;
  final List<MonthlyDueItem> items;
  final List<SourceDuesGroup> bySource;
  final double totalAmount;
  final double paidAmount;
  final double remainingAmount;
  final double installmentsRemaining;
  final double recurringRemaining;
  final double splitsRemaining;
  final int unpaidCount;
  final int paidCount;

  const MonthlyDuesSnapshot({
    required this.month,
    required this.currency,
    required this.items,
    required this.bySource,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.installmentsRemaining,
    required this.recurringRemaining,
    required this.splitsRemaining,
    required this.unpaidCount,
    required this.paidCount,
  });

  int get totalCount => items.length;

  double get paidProgress {
    if (totalAmount <= 0.005) {
      return remainingAmount <= 0.005 ? 1.0 : 0.0;
    }
    return (paidAmount / totalAmount).clamp(0.0, 1.0);
  }

  static MonthlyDuesSnapshot compute({
    required DateTime month,
    required List<InstallmentPlan> installmentPlans,
    required List<RecurringRule> recurringRules,
    required Map<String, Account> accountsMap,
    required double splitsYouOwe,
    required String currency,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final targetMonth = DateTime(month.year, month.month);
    final isCurrentMonth =
        targetMonth.year == refNow.year && targetMonth.month == refNow.month;
    final items = <MonthlyDueItem>[];

    // 1. Installment / Split-bill / Standalone Loan minis falling in targetMonth
    for (final plan in installmentPlans) {
      if (plan.currency != currency) continue;
      final account = plan.accountId != null
          ? accountsMap[plan.accountId!]
          : null;
      final sourceName = plan.isStandaloneLoan
          ? plan.effectiveProviderName
          : (account?.effectiveSourceName ?? 'Installments');
      final suggestedColor = plan.isStandaloneLoan
          ? Account.suggestColorForName(plan.effectiveProviderName)
          : null;
      final accent =
          account?.color ??
          (suggestedColor != null
              ? Color(suggestedColor)
              : const Color(0xFFF59E0B));

      for (final mini in plan.minis) {
        if (mini.dueDate.year != targetMonth.year ||
            mini.dueDate.month != targetMonth.month) {
          continue;
        }
        final paidAmt = mini.effectivePaidAmount;
        final remAmt = mini.remainingAmount;
        final isPaid = mini.paid || remAmt <= 0.005;

        items.add(
          MonthlyDueItem(
            id: 'inst_${plan.planId}_${mini.index}',
            kind: MonthlyDueKind.installment,
            title: plan.title,
            sourceName: sourceName,
            accountId: account?.accountId ?? plan.accountId,
            accountName:
                account?.name ??
                (plan.isStandaloneLoan ? 'Standalone Loan' : null),
            accentColor: accent,
            dueDate: mini.dueDate,
            totalAmount: mini.amount,
            paidAmount: paidAmt,
            remainingAmount: isPaid ? 0.0 : remAmt,
            currency: currency,
            isPaid: isPaid,
            detailLabel: 'Mini ${mini.index}/${plan.termMonths}',
            installmentPlan: plan,
            installmentMini: mini,
          ),
        );
      }
    }

    // 2. Recurring expense bills falling in targetMonth (live for current cycle,
    // projected forward for upcoming months)
    final monthStart = DateTime(targetMonth.year, targetMonth.month, 1);
    final monthEnd = DateTime(targetMonth.year, targetMonth.month + 1, 0);

    for (final rule in recurringRules) {
      if (!rule.active ||
          rule.type != TransactionType.expense ||
          rule.currency != currency) {
        continue;
      }

      final account = rule.accountId != null
          ? accountsMap[rule.accountId!]
          : null;
      final sourceName = account?.effectiveSourceName ?? 'Recurring Bills';
      final accent = account?.color ?? const Color(0xFF6366F1);

      final nextDue = RecurringRule.dateOnly(rule.nextDueDate);
      if (nextDue.year == targetMonth.year &&
          nextDue.month == targetMonth.month) {
        final paidAmt = rule.paidThisCycle.clamp(0.0, rule.amount);
        final remAmt = rule.remainingThisCycle;
        final isPaid = remAmt <= 0.005;
        items.add(
          MonthlyDueItem(
            id: 'rec_${rule.ruleId}_${nextDue.toIso8601String()}',
            kind: MonthlyDueKind.recurring,
            title: rule.title,
            sourceName: sourceName,
            accountId: account?.accountId,
            accountName: account?.name,
            accentColor: accent,
            dueDate: nextDue,
            totalAmount: rule.amount,
            paidAmount: paidAmt,
            remainingAmount: isPaid ? 0.0 : remAmt,
            currency: currency,
            isPaid: isPaid,
            detailLabel: rule.frequency.label,
            recurringRule: rule,
          ),
        );
      } else if (nextDue.isBefore(monthStart)) {
        // Project scheduled occurrences into future months so users can
        // forecast upcoming monthly dues cleanly.
        var cursor = nextDue;
        var guard = 0;
        while (!cursor.isAfter(monthEnd) && guard < 64) {
          guard++;
          if (cursor.year == targetMonth.year &&
              cursor.month == targetMonth.month) {
            items.add(
              MonthlyDueItem(
                id: 'rec_proj_${rule.ruleId}_${cursor.toIso8601String()}',
                kind: MonthlyDueKind.recurring,
                title: rule.title,
                sourceName: sourceName,
                accountId: account?.accountId,
                accountName: account?.name,
                accentColor: accent,
                dueDate: cursor,
                totalAmount: rule.amount,
                paidAmount: 0.0,
                remainingAmount: rule.amount,
                currency: currency,
                isPaid: false,
                isProjected: true,
                detailLabel: '${rule.frequency.label} · Projected',
                recurringRule: rule,
              ),
            );
          }
          cursor = RecurringRule.advanceDueDate(cursor, rule.frequency);
        }
      }
    }

    // 3. Group splits owed (current month only, matches Home KPI card)
    if (isCurrentMonth && splitsYouOwe > 0.005) {
      items.add(
        MonthlyDueItem(
          id: 'splits_you_owe',
          kind: MonthlyDueKind.split,
          title: 'Shared Receipt Splits',
          sourceName: 'Friends & Splits',
          accentColor: const Color(0xFFEC4899),
          dueDate: DateTime(refNow.year, refNow.month, refNow.day),
          totalAmount: splitsYouOwe,
          paidAmount: 0.0,
          remainingAmount: splitsYouOwe,
          currency: currency,
          isPaid: false,
          detailLabel: 'Group balances you owe',
        ),
      );
    }

    // Sort chronologically: unpaid first, then earliest due date, then title
    items.sort((a, b) {
      if (a.isPaid != b.isPaid) return a.isPaid ? 1 : -1;
      final dateCmp = a.dueDate.compareTo(b.dueDate);
      if (dateCmp != 0) return dateCmp;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

    // Group by Source (case-insensitive key, preserving display casing)
    final groupedMap = <String, List<MonthlyDueItem>>{};
    final displayNames = <String, String>{};
    for (final item in items) {
      final key = item.sourceName.trim().toLowerCase();
      displayNames.putIfAbsent(key, () => item.sourceName);
      groupedMap.putIfAbsent(key, () => []).add(item);
    }

    final bySource = <SourceDuesGroup>[];
    for (final entry in groupedMap.entries) {
      final list = entry.value;
      var srcTotal = 0.0;
      var srcPaid = 0.0;
      var srcRem = 0.0;
      var srcUnpaid = 0;
      var srcPaidCount = 0;
      final acctNames = <String>{};

      for (final item in list) {
        srcTotal += item.totalAmount;
        srcPaid += item.paidAmount;
        srcRem += item.remainingAmount;
        if (item.isPaid) {
          srcPaidCount++;
        } else {
          srcUnpaid++;
        }
        if (item.accountName != null && item.accountName!.trim().isNotEmpty) {
          acctNames.add(item.accountName!.trim());
        }
      }

      bySource.add(
        SourceDuesGroup(
          sourceName: displayNames[entry.key]!,
          accentColor: list.first.accentColor,
          accountNames: acctNames.toList(),
          items: list,
          totalAmount: srcTotal,
          paidAmount: srcPaid,
          remainingAmount: srcRem,
          unpaidCount: srcUnpaid,
          paidCount: srcPaidCount,
        ),
      );
    }

    // Sort sources: highest remaining due first, then highest total, then name
    bySource.sort((a, b) {
      final remCmp = b.remainingAmount.compareTo(a.remainingAmount);
      if (remCmp != 0) return remCmp;
      final totCmp = b.totalAmount.compareTo(a.totalAmount);
      if (totCmp != 0) return totCmp;
      return a.sourceName.toLowerCase().compareTo(b.sourceName.toLowerCase());
    });

    var totalAmt = 0.0;
    var paidAmt = 0.0;
    var remAmt = 0.0;
    var instRem = 0.0;
    var recRem = 0.0;
    var splitRem = 0.0;
    var unpaidCnt = 0;
    var paidCnt = 0;

    for (final item in items) {
      totalAmt += item.totalAmount;
      paidAmt += item.paidAmount;
      remAmt += item.remainingAmount;
      if (item.isPaid) {
        paidCnt++;
      } else {
        unpaidCnt++;
        switch (item.kind) {
          case MonthlyDueKind.installment:
            instRem += item.remainingAmount;
            break;
          case MonthlyDueKind.recurring:
            recRem += item.remainingAmount;
            break;
          case MonthlyDueKind.split:
            splitRem += item.remainingAmount;
            break;
        }
      }
    }

    return MonthlyDuesSnapshot(
      month: targetMonth,
      currency: currency,
      items: items,
      bySource: bySource,
      totalAmount: totalAmt,
      paidAmount: paidAmt,
      remainingAmount: remAmt,
      installmentsRemaining: instRem,
      recurringRemaining: recRem,
      splitsRemaining: splitRem,
      unpaidCount: unpaidCnt,
      paidCount: paidCnt,
    );
  }
}
