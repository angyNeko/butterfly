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
}
