import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../finance/models/transaction_model.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../installments/services/installment_matcher.dart';
import '../../receipts/models/receipt_model.dart';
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

    final autoConfirmTransfers =
        (await db.getSetting(
          NotificationSettingsController.keyAutoConfirmTransfers,
        )) !=
        'false';
    final realTimeAllMatched =
        (await db.getSetting(
          NotificationSettingsController.keyRealTimeAllMatched,
        )) ==
        'true';
    final autoConfirmKnown =
        (await db.getSetting(NotificationSettingsController.keyAutoConfirm)) ==
        'true';

    final isCompleteTransfer =
        parsed.type == TransactionType.transfer &&
        accountId != null &&
        toAccountId != null &&
        accountId != toAccountId;
    final isMatchedBnplRepayment =
        parsed.type == TransactionType.transfer &&
        parsed.isCreditCardPayment &&
        toAccountId != null &&
        installmentMatch.hasMatch;

    final shouldAutoConfirm =
        ((isCompleteTransfer || isMatchedBnplRepayment) &&
            autoConfirmTransfers) ||
        (realTimeAllMatched && accountId != null) ||
        (autoConfirmKnown && resolution.matchedRule && !parsed.isTestTrigger);

    final txId = const Uuid().v4();
    String? linkedPlanId;
    List<int> linkedIndices = const [];
    var countsAsInstallmentSpend = false;
    String? txCategoryId = parsed.type == TransactionType.transfer
        ? null
        : resolution.categoryId;
    String? txNotes = parsed.isTestTrigger ? 'Test notification capture' : null;

    if (shouldAutoConfirm && installmentMatch.hasMatch) {
      linkedPlanId = installmentMatch.primaryPlanId;
      linkedIndices = installmentMatch.matches
          .map((m) => m.mini.index)
          .toList();
      countsAsInstallmentSpend = installmentMatch.countsAsSpending;
      if (countsAsInstallmentSpend) {
        txCategoryId = installmentMatch.primaryCategoryId;
      }
      if (installmentMatch.matches.length == 1) {
        final m = installmentMatch.matches.first;
        title = '${m.plan.title} (${m.mini.index}/${m.plan.termMonths})';
        txNotes = 'Auto-ticked mini ${m.mini.index}/${m.plan.termMonths}';
      } else {
        final firstPlan = installmentMatch.matches.first.plan;
        final distinctPlans = installmentMatch.matches
            .map((m) => m.plan.planId)
            .toSet();
        title = distinctPlans.length == 1
            ? '${firstPlan.title} (${installmentMatch.matches.length} minis paid)'
            : '$title (${installmentMatch.matches.length} minis paid)';
        txNotes =
            'Auto-ticked ${installmentMatch.matches.length} installment minis';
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
      status: shouldAutoConfirm
          ? TransactionStatus.confirmed
          : TransactionStatus.pending,
      linkedInstallmentPlanId: linkedPlanId,
      linkedInstallmentIndices: linkedIndices,
      countsAsInstallmentSpending: countsAsInstallmentSpend,
      excludeFromDailySpend: parsed.excludeFromDailySpend,
      notificationPackage: parsed.packageName,
      rawNotificationText: parsed.rawText,
      dedupeKey: dedupeKey,
    );

    await db.saveTransaction(tx);

    // Tick matched installment minis as Paid in Sembast.
    if (shouldAutoConfirm && installmentMatch.hasMatch) {
      await _applyInstallmentMatch(
        match: installmentMatch,
        paidTxId: tx.txId,
        paidDate: tx.date,
      );
    }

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

  /// Finds recent unlinked notification transactions that closely match a
  /// scanned/manual receipt (within ±24 hours and ±1% of total amount).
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
      final hourDiff = tx.date.difference(receiptDate).inHours.abs();
      return hourDiff <= 24;
    }).toList();

    matches.sort(
      (a, b) => a.date
          .difference(receiptDate)
          .abs()
          .compareTo(b.date.difference(receiptDate).abs()),
    );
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

  /// Links a captured payment notification to a [Receipt] so spending and
  /// wallet balances never double-count.
  Future<void> linkTransactionToReceipt({
    required FinanceTransaction tx,
    required Receipt receipt,
  }) async {
    final db = ref.read(dbProvider);
    tx.linkedReceiptId = receipt.receiptId;
    tx.status = TransactionStatus.confirmed;
    await db.saveTransaction(tx);

    var receiptChanged = false;
    if (receipt.isPaidBySelf &&
        (receipt.accountId == null || receipt.accountId!.isEmpty) &&
        tx.accountId != null &&
        tx.accountId!.isNotEmpty) {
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

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }
}

final notificationInboxControllerProvider =
    AsyncNotifierProvider<
      NotificationInboxController,
      List<FinanceTransaction>
    >(NotificationInboxController.new);
