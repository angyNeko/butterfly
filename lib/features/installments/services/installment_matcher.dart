// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../finance/models/transaction_model.dart';
import '../models/installment_plan_model.dart';

enum InstallmentMatchKind { none, singleExact, multiFromPlan, combinedCycle }

class MatchedInstallmentMini {
  final InstallmentPlan plan;
  final InstallmentMini mini;

  const MatchedInstallmentMini({required this.plan, required this.mini});
}

class InstallmentMatchResult {
  final InstallmentMatchKind kind;
  final List<MatchedInstallmentMini> matches;

  const InstallmentMatchResult({required this.kind, required this.matches});

  static const empty = InstallmentMatchResult(
    kind: InstallmentMatchKind.none,
    matches: [],
  );

  bool get hasMatch => matches.isNotEmpty;

  /// True when at least one matched plan uses Option 1 spending recognition.
  bool get countsAsSpending =>
      matches.any((m) => m.plan.countsMiniPaymentAsSpending);

  String? get primaryPlanId =>
      matches.isEmpty ? null : matches.first.plan.planId;

  String? get primaryCategoryId =>
      matches.map((m) => m.plan.categoryId).whereType<String>().firstOrNull;
}

/// Matches incoming card/BNPL repayment notifications to unpaid installment
/// minis and prevents cross-app double-ticking (e.g. when both GCash and Atome
/// fire notifications seconds apart for the same payment).
class InstallmentMatcher {
  static const double defaultAmountTolerance = 1.0;
  static const Duration defaultCrossAppDedupeWindow = Duration(minutes: 10);

  /// Checks if a repayment transfer targeting [destinationAccountId] with a
  /// matching [amount] (±[tolerance]) was already recorded within [window] of
  /// [timestamp] — e.g. GCash fired first, then Atome/Luvit fired 8s later.
  static FinanceTransaction? findRecentDuplicateRepayment({
    required List<FinanceTransaction> existingTransactions,
    required String destinationAccountId,
    required double amount,
    required DateTime timestamp,
    double tolerance = defaultAmountTolerance,
    Duration window = defaultCrossAppDedupeWindow,
  }) {
    final candidates = existingTransactions.where((tx) {
      if (tx.status == TransactionStatus.ignored) return false;
      if (tx.type != TransactionType.transfer) return false;
      if (tx.toAccountId != destinationAccountId) return false;
      if ((tx.amount - amount).abs() > tolerance) return false;
      return tx.date.difference(timestamp).abs() <= window;
    }).toList();

    if (candidates.isEmpty) return null;
    candidates.sort(
      (a, b) => a.date
          .difference(timestamp)
          .abs()
          .compareTo(b.date.difference(timestamp).abs()),
    );
    return candidates.first;
  }

  /// Matches a card/BNPL repayment of [amount] on [accountId] at [paymentDate]
  /// against active [plans] using a 3-tier strategy:
  /// 1. **Exact Single Mini**: Earliest unpaid mini on [accountId] matching
  ///    [amount] within ±[tolerance].
  /// 2. **Multiple Minis on Same Plan**: Consecutive unpaid minis on a single
  ///    plan summing to [amount] (e.g. paying 2 minis or full payoff at once).
  /// 3. **Combined Billing-Cycle Bill**: Next unpaid mini from each active plan
  ///    on [accountId] due within 35 days summing to [amount].
  static InstallmentMatchResult matchMinisForPayment({
    required String accountId,
    required double amount,
    required DateTime paymentDate,
    required List<InstallmentPlan> plans,
    double tolerance = defaultAmountTolerance,
  }) {
    if (amount <= 0) return InstallmentMatchResult.empty;

    final activePlans = plans
        .where((p) => p.accountId == accountId && !p.isCompleted)
        .toList();
    if (activePlans.isEmpty) return InstallmentMatchResult.empty;

    // Tier 1: Exact single unpaid mini match (earliest due date wins — FIFO).
    final singleCandidates = <MatchedInstallmentMini>[];
    for (final plan in activePlans) {
      final unpaid = plan.minis.where((m) => !m.paid).toList()
        ..sort((a, b) {
          final cmp = a.dueDate.compareTo(b.dueDate);
          return cmp != 0 ? cmp : a.index.compareTo(b.index);
        });
      for (final mini in unpaid) {
        if ((mini.remainingAmount - amount).abs() <= tolerance) {
          singleCandidates.add(MatchedInstallmentMini(plan: plan, mini: mini));
          break; // Only consider the earliest matching mini per plan.
        }
      }
    }
    if (singleCandidates.isNotEmpty) {
      singleCandidates.sort((a, b) {
        final dateCmp = a.mini.dueDate.compareTo(b.mini.dueDate);
        if (dateCmp != 0) return dateCmp;
        final idxCmp = a.mini.index.compareTo(b.mini.index);
        if (idxCmp != 0) return idxCmp;
        return a.plan.createdAt.compareTo(b.plan.createdAt);
      });
      return InstallmentMatchResult(
        kind: InstallmentMatchKind.singleExact,
        matches: [singleCandidates.first],
      );
    }

    // Tier 2: Consecutive unpaid minis on the same plan (e.g., paying 2 minis
    // or paying off the remaining balance early in one transfer).
    for (final plan in activePlans) {
      final unpaid = plan.minis.where((m) => !m.paid).toList()
        ..sort((a, b) => a.index.compareTo(b.index));
      if (unpaid.length < 2) continue;
      var runningSum = 0.0;
      for (var i = 0; i < unpaid.length; i++) {
        runningSum += unpaid[i].remainingAmount;
        if (i >= 1 && (runningSum - amount).abs() <= tolerance) {
          return InstallmentMatchResult(
            kind: InstallmentMatchKind.multiFromPlan,
            matches: [
              for (var j = 0; j <= i; j++)
                MatchedInstallmentMini(plan: plan, mini: unpaid[j]),
            ],
          );
        }
      }
    }

    // Tier 3: Combined billing-cycle payment across multiple plans on the same
    // card/BNPL app (next unpaid mini from each plan due within +35 days).
    final cycleCutoff = paymentDate.add(const Duration(days: 35));
    final cycleMinis = <MatchedInstallmentMini>[];
    for (final plan in activePlans) {
      final next = plan.nextUnpaidMini;
      if (next != null && !next.dueDate.isAfter(cycleCutoff)) {
        cycleMinis.add(MatchedInstallmentMini(plan: plan, mini: next));
      }
    }
    if (cycleMinis.length >= 2) {
      final cycleSum = cycleMinis.fold<double>(
        0.0,
        (s, item) => s + item.mini.remainingAmount,
      );
      if ((cycleSum - amount).abs() <= tolerance) {
        return InstallmentMatchResult(
          kind: InstallmentMatchKind.combinedCycle,
          matches: cycleMinis,
        );
      }
    }

    return InstallmentMatchResult.empty;
  }

  /// Matches an outgoing payment notification (either `expense` or `transfer`)
  /// against ANY active installment or standalone loan plan by provider/title
  /// similarity and/or mini amount (±5%, min ±1.00) so users can one-tap apply
  /// outgoing payments (e.g., BillEase, Home Credit, GLoan, Atome) to open
  /// minis directly from the Notification Inbox.
  static MatchedInstallmentMini? matchMiniForOutgoingNotification({
    required double amount,
    required DateTime paymentDate,
    required List<InstallmentPlan> plans,
    String? toAccountId,
    String? titleOrMerchant,
    String? rawText,
    double amountToleranceFraction = 0.05,
  }) {
    if (amount <= 0.005) return null;

    // 1. If a destination card/BNPL account is known, prefer exact card match.
    if (toAccountId != null && toAccountId.isNotEmpty) {
      final cardMatch = matchMinisForPayment(
        accountId: toAccountId,
        amount: amount,
        paymentDate: paymentDate,
        plans: plans,
      );
      if (cardMatch.hasMatch) return cardMatch.matches.first;
    }

    final activePlans = plans.where((p) => !p.isCompleted).toList();
    if (activePlans.isEmpty) return null;

    final haystack = '${titleOrMerchant ?? ''} ${rawText ?? ''}'
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    bool mentionsPlan(InstallmentPlan plan) {
      if (haystack.isEmpty) return false;
      final candidates = <String>{
        plan.title.toLowerCase(),
        plan.effectiveProviderName.toLowerCase(),
        if (plan.providerName != null) plan.providerName!.toLowerCase(),
      };
      for (final raw in candidates) {
        final clean = raw
            .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (clean.length < 3) continue;
        if (clean == 'loan' || clean == 'installment' || clean == 'installment plan') {
          continue;
        }
        if (haystack.contains(clean)) return true;
        // Also match significant tokens (>=4 chars, e.g., "billease", "atome", "xiaomi", "gloan")
        for (final token in clean.split(' ')) {
          if (token.length >= 4 &&
              token != 'loan' &&
              token != 'plan' &&
              token != 'auto' &&
              token != 'maya' &&
              token != 'installment' &&
              haystack.contains(token)) {
            return true;
          }
        }
      }
      return false;
    }

    // 2. Provider/title match + amount within ±5% (or min ±1.00)
    MatchedInstallmentMini? bestNamed;
    double bestNamedScore = double.infinity;
    for (final plan in activePlans) {
      if (!mentionsPlan(plan)) continue;
      final unpaid = plan.minis.where((m) => !m.paid).toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
      for (final mini in unpaid) {
        final rem = mini.remainingAmount;
        final tol = (rem * amountToleranceFraction).clamp(1.0, double.infinity);
        final diff = (rem - amount).abs();
        if (diff <= tol) {
          final dayDist = mini.dueDate.difference(paymentDate).inDays.abs();
          final score = diff + (dayDist * 0.01);
          if (score < bestNamedScore) {
            bestNamedScore = score;
            bestNamed = MatchedInstallmentMini(plan: plan, mini: mini);
          }
          break;
        }
      }
    }
    if (bestNamed != null) return bestNamed;

    // 3. Unique exact amount match (±1.00) on a mini due within ±35 days
    final exactMatches = <MatchedInstallmentMini>[];
    for (final plan in activePlans) {
      final next = plan.nextUnpaidMini;
      if (next == null) continue;
      if ((next.remainingAmount - amount).abs() <= defaultAmountTolerance &&
          next.dueDate.difference(paymentDate).inDays.abs() <= 35) {
        exactMatches.add(MatchedInstallmentMini(plan: plan, mini: next));
      }
    }
    if (exactMatches.length == 1) return exactMatches.first;

    return null;
  }
}
