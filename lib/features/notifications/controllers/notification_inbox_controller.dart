import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../finance/models/transaction_model.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../installments/services/installment_matcher.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../../receipts/models/receipt_summary.dart';
import '../../settings/controllers/settings_controller.dart';
import '../models/captured_notification.dart';
import '../models/merchant_rule_model.dart';
import '../services/account_matcher.dart';
import '../services/merchant_resolver.dart';
import '../services/notification_parser.dart';
import '../services/notification_platform_service.dart';
import 'notification_settings_controller.dart';

/// Tracks the most recent transaction captured live from the status bar so the
/// in-app test trigger screen can confirm capture immediately.
class LastCapturedNotificationNotifier extends Notifier<FinanceTransaction?> {
  @override
  FinanceTransaction? build() => null;

  void record(FinanceTransaction tx) => state = tx;
  void clear() => state = null;
}

final lastCapturedNotificationProvider =
    NotifierProvider<LastCapturedNotificationNotifier, FinanceTransaction?>(
      LastCapturedNotificationNotifier.new,
    );

/// Lists all learned merchant rules (newest first).
final merchantRulesProvider = FutureProvider<List<MerchantRule>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(dbProvider).getAllMerchantRules();
});

class NotificationInboxController
    extends AsyncNotifier<List<FinanceTransaction>> {
  @override
  Future<List<FinanceTransaction>> build() async {
    ref.watch(dataRevisionProvider);
    final db = ref.watch(dbProvider);
    return db.getPendingTransactions();
  }

  /// Drains any background-queued notifications from native Android storage and
  /// ingests them into Sembast. Returns the number of newly saved transactions.
  Future<int> drainNativeInbox() async {
    final lines = await NotificationPlatformService.drainInbox();
    if (lines.isEmpty) return 0;
    var ingested = 0;
    for (final line in lines) {
      final tx = await ingestRawJsonLine(line);
      if (tx != null) ingested++;
    }
    return ingested;
  }

  /// Parses and ingests a single raw JSON notification payload.
  /// Returns the newly created [FinanceTransaction], or `null` if it was noise,
  /// unparseable, or already deduplicated.
  Future<FinanceTransaction?> ingestRawJsonLine(String jsonLine) async {
    try {
      final captured = CapturedNotification.fromJsonString(jsonLine);
      return await ingestCapturedNotification(captured);
    } catch (_) {
      return null;
    }
  }

  /// Parses, deduplicates, matches wallet & category, and persists a captured
  /// notification.
  Future<FinanceTransaction?> ingestCapturedNotification(
    CapturedNotification captured,
  ) async {
    final db = ref.read(dbProvider);
    final defaultCurrency = ref.read(currencyProvider);

    final parsed = NotificationParser.parse(
      captured,
      defaultCurrency: defaultCurrency,
    );
    if (parsed == null) return null;

    // For real test triggers, append timestamp ms to dedupeKey so repeated
    // manual trigger tests aren't silently swallowed within the 2-minute bucket.
    final dedupeKey = parsed.isTestTrigger
        ? '${parsed.dedupeKey}|test|${captured.postTimeMillis}'
        : parsed.dedupeKey;

    final existing = await db.getTransactionByDedupeKey(dedupeKey);
    if (existing != null) return null;

    final accounts = await db.getActiveAccounts();
    final existingRule = parsed.normalizedMerchant.isNotEmpty
        ? await db.getMerchantRuleByNormalized(parsed.normalizedMerchant)
        : null;

    var resolution = MerchantResolver.resolveOffline(
      rawMerchant: parsed.merchant,
      type: parsed.type,
      existingRule: existingRule,
    );

    // Optional Tier C: Gemini merchant cleanup for unknown cryptic merchant names.
    final geminiAssistEnabled =
        (await db.getSetting(NotificationSettingsController.keyGeminiAssist)) ==
        'true';
    if (geminiAssistEnabled &&
        !resolution.matchedRule &&
        resolution.categoryId == null) {
      final apiKey = (await db.getSetting('gemini_api_key') ?? '').trim();
      if (apiKey.isNotEmpty) {
        final suggestion = await MerchantResolver.suggestMerchantWithGemini(
          rawMerchant: parsed.merchant,
          apiKey: apiKey,
        );
        if (suggestion != null) {
          final cleanName = suggestion.displayName ?? resolution.displayName;
          final cleanCat = suggestion.categoryId ?? resolution.categoryId;
          resolution = MerchantResolution(
            displayName: cleanName,
            categoryId: cleanCat,
            accountId: resolution.accountId,
            matchedRule: false,
          );
          if (parsed.normalizedMerchant.isNotEmpty) {
            await db.saveMerchantRule(
              MerchantRule(
                ruleId: const Uuid().v4(),
                normalizedMerchant: parsed.normalizedMerchant,
                displayName: suggestion.displayName,
                categoryId: cleanCat,
              ),
            );
          }
        }
      }
    }

    String? accountId;
    String? toAccountId;
    var title = resolution.displayName;

    if (parsed.type == TransactionType.transfer) {
      final transferMatch = AccountMatcher.matchTransferAccounts(
        parsed: parsed,
        activeAccounts: accounts,
      );
      accountId = transferMatch.source?.accountId;
      toAccountId = transferMatch.destination?.accountId;
      if (parsed.isCreditCardPayment && transferMatch.destination != null) {
        title = 'Pay ${transferMatch.destination!.name}';
      } else if (transferMatch.source != null &&
          transferMatch.destination != null) {
        title =
            '${transferMatch.source!.name} → ${transferMatch.destination!.name}';
      }
    } else {
      final matchedAccount = AccountMatcher.match(
        parsed: parsed,
        activeAccounts: accounts,
      );
      accountId = matchedAccount?.accountId ?? resolution.accountId;
    }

    // Cross-app duplicate guard for card/BNPL repayments:
    // If GCash fired "Paid ₱1,000 to Atome" and Atome fires "Payment of ₱1,000
    // received" seconds later (or vice versa), merge into the existing transfer
    // instead of creating a duplicate or double-ticking the next mini!
    if (parsed.type == TransactionType.transfer && toAccountId != null) {
      final allTxs = await db.getAllTransactions();
      final recentDup = InstallmentMatcher.findRecentDuplicateRepayment(
        existingTransactions: allTxs,
        destinationAccountId: toAccountId,
        amount: parsed.amount,
        timestamp: parsed.timestamp,
      );
      if (recentDup != null) {
        // Backfill the paying wallet if the BNPL app's notification arrived first
        // without a source wallet and the wallet app's notification arrived second.
        if ((recentDup.accountId == null || recentDup.accountId!.isEmpty) &&
            accountId != null &&
            accountId.isNotEmpty &&
            accountId != toAccountId) {
          recentDup.accountId = accountId;
          await db.saveTransaction(recentDup);
          ref.read(dataRevisionProvider.notifier).bump();
        }
        ref.read(lastCapturedNotificationProvider.notifier).record(recentDup);
        return recentDup;
      }
    }

    // Check if this transfer matches one or more unpaid installment minis on
    // the destination card/BNPL account.
    var installmentMatch = InstallmentMatchResult.empty;
    if (parsed.type == TransactionType.transfer && toAccountId != null) {
      final cardPlans = await db.getInstallmentPlansForAccount(toAccountId);
      installmentMatch = InstallmentMatcher.matchMinisForPayment(
        accountId: toAccountId,
        amount: parsed.amount,
        paymentDate: parsed.timestamp,
        plans: cardPlans,
      );
    }

    // Always require explicit user confirmation in the Notification Inbox
    // before any captured notification alters balances, spending, or
    // installment schedules. Smart wallet/category/merchant matching still
    // pre-fills the pending card for one-tap confirmation.
    final txId = const Uuid().v4();
    final txCategoryId = parsed.type == TransactionType.transfer
        ? null
        : resolution.categoryId;
    String? txNotes = parsed.isTestTrigger ? 'Test notification capture' : null;

    if (installmentMatch.hasMatch) {
      if (installmentMatch.matches.length == 1) {
        final m = installmentMatch.matches.first;
        title = '${m.plan.title} (${m.mini.index}/${m.plan.termMonths})';
        txNotes =
            'Matches installment ${m.mini.index}/${m.plan.termMonths} (confirm to tick paid)';
      } else {
        final firstPlan = installmentMatch.matches.first.plan;
        final distinctPlans = installmentMatch.matches
            .map((m) => m.plan.planId)
            .toSet();
        title = distinctPlans.length == 1
            ? '${firstPlan.title} (${installmentMatch.matches.length} minis paid)'
            : '$title (${installmentMatch.matches.length} minis paid)';
        txNotes =
            'Matches ${installmentMatch.matches.length} installment minis (confirm to tick paid)';
      }
    }

    final tx = FinanceTransaction(
      txId: txId,
      type: parsed.type,
      amount: parsed.amount,
      currency: parsed.currency,
      categoryId: txCategoryId,
      accountId: accountId,
      toAccountId: toAccountId,
      title: title,
      merchant: parsed.merchant,
      notes: txNotes,
      date: parsed.timestamp,
      source: TransactionSource.notification,
      status: TransactionStatus.pending,
      excludeFromDailySpend: parsed.excludeFromDailySpend,
      notificationPackage: parsed.packageName,
      rawNotificationText: parsed.rawText,
      dedupeKey: dedupeKey,
    );

    await db.saveTransaction(tx);

    ref.read(dataRevisionProvider.notifier).bump();
    ref.read(lastCapturedNotificationProvider.notifier).record(tx);
    return tx;
  }

  /// Marks every mini in [match] as paid and persists the updated plans.
  Future<void> _applyInstallmentMatch({
    required InstallmentMatchResult match,
    required String paidTxId,
    required DateTime paidDate,
  }) async {
    final db = ref.read(dbProvider);
    final updatedPlans = <String, InstallmentPlan>{};
    for (final item in match.matches) {
      final plan = updatedPlans.putIfAbsent(item.plan.planId, () => item.plan);
      final idx = plan.minis.indexWhere((m) => m.index == item.mini.index);
      if (idx != -1 && !plan.minis[idx].paid) {
        plan.minis[idx] = plan.minis[idx].copyWith(
          paid: true,
          paidDate: paidDate,
          paidTxId: paidTxId,
        );
      }
    }
    for (final plan in updatedPlans.values) {
      await db.saveInstallmentPlan(plan);
    }
  }

  /// Confirms a pending notification into the Finance ledger and saves/updates
  /// a [MerchantRule] so future notifications from the same merchant auto-fill.
  Future<void> confirmTransaction(
    FinanceTransaction tx, {
    String? title,
    String? categoryId,
    bool updateCategory = false,
    String? accountId,
    bool updateAccount = false,
    String? toAccountId,
    bool updateToAccount = false,
    double? amount,
    TransactionType? type,
    String? notes,
  }) async {
    final db = ref.read(dbProvider);
    final effectiveType = type ?? tx.type;
    final effectiveToAccountId = effectiveType == TransactionType.transfer
        ? (updateToAccount ? toAccountId : (toAccountId ?? tx.toAccountId))
        : null;
    final effectiveAmount = amount ?? tx.amount;

    var installmentMatch = InstallmentMatchResult.empty;
    if (effectiveType == TransactionType.transfer &&
        effectiveToAccountId != null &&
        tx.linkedInstallmentPlanId == null) {
      final cardPlans = await db.getInstallmentPlansForAccount(
        effectiveToAccountId,
      );
      installmentMatch = InstallmentMatcher.matchMinisForPayment(
        accountId: effectiveToAccountId,
        amount: effectiveAmount,
        paymentDate: tx.date,
        plans: cardPlans,
      );
    }

    final countsAsInstallmentSpend =
        tx.countsAsInstallmentSpending ||
        (installmentMatch.hasMatch && installmentMatch.countsAsSpending);

    final updated = FinanceTransaction(
      txId: tx.txId,
      type: effectiveType,
      amount: effectiveAmount,
      currency: tx.currency,
      categoryId: effectiveType == TransactionType.transfer
          ? (countsAsInstallmentSpend
                ? (installmentMatch.primaryCategoryId ?? tx.categoryId)
                : null)
          : (updateCategory ? categoryId : (categoryId ?? tx.categoryId)),
      accountId: updateAccount ? accountId : (accountId ?? tx.accountId),
      toAccountId: effectiveToAccountId,
      title: (title != null && title.trim().isNotEmpty)
          ? title.trim()
          : tx.title,
      merchant: tx.merchant,
      notes: notes ?? tx.notes,
      date: tx.date,
      source: tx.source,
      status: TransactionStatus.confirmed,
      linkedReceiptId: tx.linkedReceiptId,
      linkedSettlementId: tx.linkedSettlementId,
      linkedInstallmentPlanId:
          tx.linkedInstallmentPlanId ?? installmentMatch.primaryPlanId,
      linkedInstallmentIndices: tx.linkedInstallmentIndices.isNotEmpty
          ? tx.linkedInstallmentIndices
          : installmentMatch.matches.map((m) => m.mini.index).toList(),
      countsAsInstallmentSpending: countsAsInstallmentSpend,
      excludeFromDailySpend: tx.excludeFromDailySpend,
      notificationPackage: tx.notificationPackage,
      rawNotificationText: tx.rawNotificationText,
      dedupeKey: tx.dedupeKey,
    );

    await db.saveTransaction(updated);

    if (installmentMatch.hasMatch) {
      await _applyInstallmentMatch(
        match: installmentMatch,
        paidTxId: updated.txId,
        paidDate: updated.date,
      );
    }

    // Learn/update MerchantRule from user confirmation (non-transfer only).
    if (effectiveType != TransactionType.transfer) {
      final rawMerchant = tx.merchant ?? tx.title;
      final norm = NotificationParser.normalizeMerchant(rawMerchant);
      if (norm.isNotEmpty) {
        final existingRule = await db.getMerchantRuleByNormalized(norm);
        final rule = MerchantRule(
          ruleId: existingRule?.ruleId ?? const Uuid().v4(),
          normalizedMerchant: norm,
          displayName: updated.title,
          categoryId: updated.categoryId ?? existingRule?.categoryId,
          accountId: updated.accountId ?? existingRule?.accountId,
          updatedAt: DateTime.now(),
        );
        await db.saveMerchantRule(rule);
      }
    }

    ref.read(dataRevisionProvider.notifier).bump();
  }

  /// Dismisses a pending notification so it never counts in spending or wallets.
  Future<void> ignoreTransaction(FinanceTransaction tx) async {
    tx.status = TransactionStatus.ignored;
    await ref.read(dbProvider).saveTransaction(tx);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> deleteMerchantRule(String ruleId) async {
    await ref.read(dbProvider).deleteMerchantRule(ruleId);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  static int _calendarDayDiff(DateTime a, DateTime b) {
    final da = DateTime(a.year, a.month, a.day);
    final db = DateTime(b.year, b.month, b.day);
    return da.difference(db).inDays.abs();
  }

  /// Finds recent unlinked notification transactions that closely match a
  /// scanned/manual receipt (within ±3 calendar days and ±1% of total amount).
  Future<List<FinanceTransaction>> findMatchingTransactionsForReceipt({
    required DateTime receiptDate,
    required double receiptTotal,
    required String receiptCurrency,
  }) async {
    if (receiptTotal <= 0) return const [];
    final all = await ref.read(dbProvider).getAllTransactions();
    final tolerance = (receiptTotal * 0.01).clamp(0.05, double.infinity);

    final matches = all.where((tx) {
      if (tx.source != TransactionSource.notification) return false;
      if (tx.status == TransactionStatus.ignored) return false;
      if (tx.type != TransactionType.expense) return false;
      if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
        return false;
      }
      if (tx.currency.trim().isNotEmpty &&
          receiptCurrency.trim().isNotEmpty &&
          tx.currency.trim() != receiptCurrency.trim()) {
        return false;
      }
      if ((tx.amount - receiptTotal).abs() > tolerance) return false;
      return _calendarDayDiff(tx.date, receiptDate) <= 3;
    }).toList();

    matches.sort((a, b) {
      // Pending inbox notifications first so they get resolved immediately.
      if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
      return a.date
          .difference(receiptDate)
          .abs()
          .compareTo(b.date.difference(receiptDate).abs());
    });
    return matches;
  }

  /// Convenience helper for views: loads the receipt's items to compute its
  /// total and searches for matching unlinked payment notifications.
  Future<List<FinanceTransaction>> findMatchingTransactionsForReceiptModel(
    Receipt receipt,
  ) async {
    final items = await ref
        .read(dbProvider)
        .getItemsForReceipt(receipt.receiptId);
    final total = items.fold<double>(
      0.0,
      (sum, item) => sum + (item.itemPrice * item.itemQty),
    );
    final currency = (receipt.currency?.isNotEmpty == true)
        ? receipt.currency!
        : ref.read(currencyProvider);
    return findMatchingTransactionsForReceipt(
      receiptDate: receipt.date,
      receiptTotal: total,
      receiptCurrency: currency,
    );
  }

  /// Returns both close auto-matches and other recent unlinked payment
  /// transactions (pending notifications & confirmed card/wallet expenses
  /// within ±14 days) so users can manually reconcile any receipt.
  Future<ReceiptReconcileCandidates> findReconcilableTransactionsForReceipt(
    Receipt receipt,
  ) async {
    final db = ref.read(dbProvider);
    final results = await Future.wait([
      db.getItemsForReceipt(receipt.receiptId),
      db.getAllTransactions(),
    ]);
    final items = results[0] as List<Item>;
    final all = results[1] as List<FinanceTransaction>;
    final total = items.fold<double>(
      0.0,
      (sum, item) => sum + (item.itemPrice * item.itemQty),
    );
    final currency = (receipt.currency?.isNotEmpty == true)
        ? receipt.currency!
        : ref.read(currencyProvider);
    final tolerance = (total * 0.01).clamp(0.05, double.infinity);

    FinanceTransaction? currentlyLinked;
    final exactMatches = <FinanceTransaction>[];
    final otherRecent = <FinanceTransaction>[];

    for (final tx in all) {
      if (tx.linkedReceiptId == receipt.receiptId) {
        currentlyLinked = tx;
        continue;
      }
      if (tx.status == TransactionStatus.ignored) continue;
      if (tx.type != TransactionType.expense) continue;
      if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
        continue;
      }
      if (tx.currency.trim().isNotEmpty &&
          currency.trim().isNotEmpty &&
          tx.currency.trim() != currency.trim()) {
        continue;
      }
      final dayDiff = _calendarDayDiff(tx.date, receipt.date);
      if (total > 0 &&
          tx.source == TransactionSource.notification &&
          (tx.amount - total).abs() <= tolerance &&
          dayDiff <= 3) {
        exactMatches.add(tx);
      } else if (dayDiff <= 14) {
        otherRecent.add(tx);
      }
    }

    int compareCandidates(FinanceTransaction a, FinanceTransaction b) {
      if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
      final aNotif = a.source == TransactionSource.notification;
      final bNotif = b.source == TransactionSource.notification;
      if (aNotif != bNotif) return aNotif ? -1 : 1;
      return a.date
          .difference(receipt.date)
          .abs()
          .compareTo(b.date.difference(receipt.date).abs());
    }

    exactMatches.sort(compareCandidates);
    otherRecent.sort(compareCandidates);

    return ReceiptReconcileCandidates(
      currentlyLinked: currentlyLinked,
      exactMatches: exactMatches,
      otherRecent: otherRecent,
    );
  }

  /// Reverse lookup: finds existing unlinked receipts that match a payment
  /// notification (within ±3 calendar days and ±1% of amount) plus other
  /// recent unlinked receipts for manual linking from the Notification Inbox.
  Future<TransactionReceiptCandidates> findLinkableReceiptsForTransaction(
    FinanceTransaction tx,
  ) async {
    final db = ref.read(dbProvider);
    final defaultCurrency = ref.read(currencyProvider);
    final results = await Future.wait([
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllTransactions(),
    ]);
    final receipts = results[0] as List<Receipt>;
    final allItems = results[1] as List<Item>;
    final allTxs = results[2] as List<FinanceTransaction>;

    final linkedReceiptIds = <String>{
      for (final t in allTxs)
        if (t.linkedReceiptId != null &&
            t.linkedReceiptId!.isNotEmpty &&
            t.txId != tx.txId)
          t.linkedReceiptId!,
    };

    final totals = <String, double>{};
    final counts = <String, int>{};
    final untaggedCounts = <String, int>{};
    for (final item in allItems) {
      totals[item.receiptId] =
          (totals[item.receiptId] ?? 0.0) + (item.itemPrice * item.itemQty);
      counts[item.receiptId] = (counts[item.receiptId] ?? 0) + 1;
      if (item.assignedPersonIds.isEmpty) {
        untaggedCounts[item.receiptId] =
            (untaggedCounts[item.receiptId] ?? 0) + 1;
      }
    }

    final txCur = tx.currency.trim().isEmpty
        ? defaultCurrency
        : tx.currency.trim();
    final tolerance = (tx.amount * 0.01).clamp(0.05, double.infinity);

    final exactMatches = <ReceiptSummary>[];
    final otherRecent = <ReceiptSummary>[];

    for (final receipt in receipts) {
      if (linkedReceiptIds.contains(receipt.receiptId)) continue;
      final rCur = (receipt.currency?.trim().isNotEmpty == true)
          ? receipt.currency!.trim()
          : defaultCurrency;
      if (rCur != txCur) continue;

      final total = totals[receipt.receiptId] ?? 0.0;
      final summary = ReceiptSummary(
        receipt: receipt,
        total: total,
        itemCount: counts[receipt.receiptId] ?? 0,
        untaggedCount: untaggedCounts[receipt.receiptId] ?? 0,
      );
      final dayDiff = _calendarDayDiff(receipt.date, tx.date);
      if (total > 0 && (total - tx.amount).abs() <= tolerance && dayDiff <= 3) {
        exactMatches.add(summary);
      } else if (dayDiff <= 30) {
        otherRecent.add(summary);
      }
    }

    exactMatches.sort(
      (a, b) => a.receipt.date
          .difference(tx.date)
          .abs()
          .compareTo(b.receipt.date.difference(tx.date).abs()),
    );
    otherRecent.sort((a, b) => b.receipt.date.compareTo(a.receipt.date));

    return TransactionReceiptCandidates(
      exactMatches: exactMatches,
      otherRecent: otherRecent,
    );
  }

  /// Links a captured payment notification to a [Receipt] so spending and
  /// wallet/card balances never double-count:
  /// - The card/wallet on [receipt.accountId] is deducted once for the FULL
  ///   receipt total (including items friends will pay back later).
  /// - Personal Daily/Monthly Spend only counts your tagged `"Me"` items.
  Future<void> linkTransactionToReceipt({
    required FinanceTransaction tx,
    required Receipt receipt,
    bool adoptTransactionAccount = false,
  }) async {
    final db = ref.read(dbProvider);

    // Ensure no other transaction remains linked to the same receipt.
    final allTxs = await db.getAllTransactions();
    for (final other in allTxs) {
      if (other.txId != tx.txId && other.linkedReceiptId == receipt.receiptId) {
        other.linkedReceiptId = null;
        await db.saveTransaction(other);
      }
    }

    tx.linkedReceiptId = receipt.receiptId;
    tx.status = TransactionStatus.confirmed;
    await db.saveTransaction(tx);

    var receiptChanged = false;
    if (receipt.isPaidBySelf &&
        tx.accountId != null &&
        tx.accountId!.isNotEmpty &&
        (adoptTransactionAccount ||
            receipt.accountId == null ||
            receipt.accountId!.isEmpty)) {
      receipt.accountId = tx.accountId;
      receiptChanged = true;
    }
    if ((receipt.categoryId == null || receipt.categoryId!.isEmpty) &&
        tx.categoryId != null &&
        tx.categoryId!.isNotEmpty) {
      receipt.categoryId = tx.categoryId;
      receiptChanged = true;
    }
    if (receiptChanged) {
      await db.saveReceipt(receipt);
    }

    ref.read(dataRevisionProvider.notifier).bump();
  }

  /// Removes the reconciliation link between [tx] and its receipt.
  Future<void> unlinkTransactionFromReceipt(FinanceTransaction tx) async {
    tx.linkedReceiptId = null;
    await ref.read(dbProvider).saveTransaction(tx);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }
}

class ReceiptReconcileCandidates {
  final FinanceTransaction? currentlyLinked;
  final List<FinanceTransaction> exactMatches;
  final List<FinanceTransaction> otherRecent;

  const ReceiptReconcileCandidates({
    this.currentlyLinked,
    this.exactMatches = const [],
    this.otherRecent = const [],
  });
}

class TransactionReceiptCandidates {
  final List<ReceiptSummary> exactMatches;
  final List<ReceiptSummary> otherRecent;

  const TransactionReceiptCandidates({
    this.exactMatches = const [],
    this.otherRecent = const [],
  });
}

final notificationInboxControllerProvider =
    AsyncNotifierProvider<
      NotificationInboxController,
      List<FinanceTransaction>
    >(NotificationInboxController.new);

/// The payment transaction currently reconciled/linked to `receiptId`, if any.
final linkedTransactionForReceiptProvider =
    FutureProvider.family<FinanceTransaction?, String>((ref, receiptId) async {
      ref.watch(dataRevisionProvider);
      final all = await ref.watch(dbProvider).getAllTransactions();
      for (final tx in all) {
        if (tx.linkedReceiptId == receiptId &&
            tx.status != TransactionStatus.ignored) {
          return tx;
        }
      }
      return null;
    });

/// Unlinked notification transactions closely matching `receiptId` (±1%, ±3d).
final matchingTransactionsForReceiptProvider =
    FutureProvider.family<List<FinanceTransaction>, String>((
      ref,
      receiptId,
    ) async {
      ref.watch(dataRevisionProvider);
      final db = ref.watch(dbProvider);
      final receipt = await db.getReceiptById(receiptId);
      if (receipt == null) return const [];
      return ref
          .read(notificationInboxControllerProvider.notifier)
          .findMatchingTransactionsForReceiptModel(receipt);
    });

/// Maps pending expense notification `txId` -> best matching unlinked receipt
/// so the Notification Inbox can surface 1-tap "Link to Receipt" actions.
final pendingNotificationReceiptMatchesProvider =
    FutureProvider<Map<String, ReceiptSummary>>((ref) async {
      ref.watch(dataRevisionProvider);
      final db = ref.watch(dbProvider);
      final defaultCurrency = ref.watch(currencyProvider);
      final results = await Future.wait([
        db.getPendingTransactions(),
        db.getAllReceipts(),
        db.getAllItems(),
        db.getAllTransactions(),
      ]);
      final pending = results[0] as List<FinanceTransaction>;
      final receipts = results[1] as List<Receipt>;
      final allItems = results[2] as List<Item>;
      final allTxs = results[3] as List<FinanceTransaction>;

      final linkedReceiptIds = <String>{
        for (final t in allTxs)
          if (t.linkedReceiptId != null && t.linkedReceiptId!.isNotEmpty)
            t.linkedReceiptId!,
      };
      final totals = <String, double>{};
      final counts = <String, int>{};
      final untagged = <String, int>{};
      for (final item in allItems) {
        totals[item.receiptId] =
            (totals[item.receiptId] ?? 0.0) + (item.itemPrice * item.itemQty);
        counts[item.receiptId] = (counts[item.receiptId] ?? 0) + 1;
        if (item.assignedPersonIds.isEmpty) {
          untagged[item.receiptId] = (untagged[item.receiptId] ?? 0) + 1;
        }
      }

      final matches = <String, ReceiptSummary>{};
      for (final tx in pending) {
        if (tx.type != TransactionType.expense) continue;
        if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
          continue;
        }
        final txCur = tx.currency.trim().isEmpty
            ? defaultCurrency
            : tx.currency.trim();
        final tolerance = (tx.amount * 0.01).clamp(0.05, double.infinity);

        ReceiptSummary? best;
        int bestDayDiff = 999;
        for (final receipt in receipts) {
          if (linkedReceiptIds.contains(receipt.receiptId)) continue;
          final rCur = (receipt.currency?.trim().isNotEmpty == true)
              ? receipt.currency!.trim()
              : defaultCurrency;
          if (rCur != txCur) continue;
          final total = totals[receipt.receiptId] ?? 0.0;
          if (total <= 0) continue;
          if ((total - tx.amount).abs() > tolerance) continue;
          final dayDiff = NotificationInboxController._calendarDayDiff(
            receipt.date,
            tx.date,
          );
          if (dayDiff <= 3 && dayDiff < bestDayDiff) {
            bestDayDiff = dayDiff;
            best = ReceiptSummary(
              receipt: receipt,
              total: total,
              itemCount: counts[receipt.receiptId] ?? 0,
              untaggedCount: untagged[receipt.receiptId] ?? 0,
            );
          }
        }
        if (best != null) {
          matches[tx.txId] = best;
        }
      }
      return matches;
    });
