// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/database/sembast_service.dart';
import '../../../core/utils/money_format.dart';
import '../../categories/models/category_model.dart';
import '../../finance/models/transaction_model.dart';
import '../../installments/models/installment_plan_model.dart';
import '../../installments/services/installment_matcher.dart';
import '../../people/models/person_model.dart';
import '../../people/models/settlement_model.dart';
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
  /// Per-database FIFO serialization tail shared across provider rebuilds so
  /// live listener callbacks, native inbox drains, and status-bar rescans can
  /// never race past deduplication checks (even when `dataRevisionProvider`
  /// rebuilds this `AsyncNotifier` mid-batch).
  static final Map<SembastService, Future<void>> _ingestQueues = {};

  @override
  Future<List<FinanceTransaction>> build() async {
    ref.watch(dataRevisionProvider);
    final db = ref.watch(dbProvider);
    return db.getPendingTransactions();
  }

  /// Serializes all notification ingestion for [db] so concurrent calls for
  /// the same alert execute strictly one at a time.
  static Future<T> _serializedIngest<T>(
    SembastService db,
    Future<T> Function() action,
  ) {
    final previous = _ingestQueues[db] ?? Future<void>.value();
    final completer = Completer<T>();
    late final Future<void> next;
    next = previous.then((_) async {
      try {
        final result = await action();
        completer.complete(result);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      } finally {
        if (identical(_ingestQueues[db], next)) {
          _ingestQueues.remove(db);
        }
      }
    });
    _ingestQueues[db] = next;
    return completer.future;
  }

  /// Drains any background-queued notifications from native Android storage and
  /// ingests them into Sembast. Returns the number of newly saved transactions.
  Future<int> drainNativeInbox() async {
    final db = ref.read(dbProvider);
    final defaultCurrency = ref.read(currencyProvider);
    final revision = ref.read(dataRevisionProvider.notifier);
    final lastCaptured = ref.read(lastCapturedNotificationProvider.notifier);

    final lines = await NotificationPlatformService.drainInbox();
    if (lines.isEmpty) return 0;
    return _ingestRawLinesBatch(
      lines: lines,
      db: db,
      defaultCurrency: defaultCurrency,
      revision: revision,
      lastCaptured: lastCaptured,
    );
  }

  /// Actively rescans financial notifications currently sitting in the Android
  /// status bar and ingests any that have not yet been captured. Returns the
  /// number of newly saved transactions (upgrades/merges of existing rows are
  /// not double-counted).
  Future<int> rescanActiveNotifications() async {
    final db = ref.read(dbProvider);
    final defaultCurrency = ref.read(currencyProvider);
    final revision = ref.read(dataRevisionProvider.notifier);
    final lastCaptured = ref.read(lastCapturedNotificationProvider.notifier);

    final lines = await NotificationPlatformService.scanActiveNotifications();
    if (lines.isEmpty) return 0;
    return _ingestRawLinesBatch(
      lines: lines,
      db: db,
      defaultCurrency: defaultCurrency,
      revision: revision,
      lastCaptured: lastCaptured,
    );
  }

  /// Drains queued background captures first, then rescans live status-bar
  /// notifications so pull-to-refresh picks up any missed movements without
  /// duplicating existing or newly arriving alerts.
  Future<int> syncFromDeviceNotifications() async {
    final db = ref.read(dbProvider);
    final defaultCurrency = ref.read(currencyProvider);
    final revision = ref.read(dataRevisionProvider.notifier);
    final lastCaptured = ref.read(lastCapturedNotificationProvider.notifier);

    final drainedLines = await NotificationPlatformService.drainInbox();
    final drained = await _ingestRawLinesBatch(
      lines: drainedLines,
      db: db,
      defaultCurrency: defaultCurrency,
      revision: revision,
      lastCaptured: lastCaptured,
    );
    final activeLines =
        await NotificationPlatformService.scanActiveNotifications();
    final rescanned = await _ingestRawLinesBatch(
      lines: activeLines,
      db: db,
      defaultCurrency: defaultCurrency,
      revision: revision,
      lastCaptured: lastCaptured,
    );
    return drained + rescanned;
  }

  Future<int> _ingestRawLinesBatch({
    required List<String> lines,
    required SembastService db,
    required String defaultCurrency,
    required DataRevisionNotifier revision,
    required LastCapturedNotificationNotifier lastCaptured,
  }) async {
    if (lines.isEmpty) return 0;
    var ingested = 0;
    for (final line in lines) {
      CapturedNotification captured;
      try {
        captured = CapturedNotification.fromJsonString(line);
      } catch (_) {
        continue;
      }
      final result = await _serializedIngest(
        db,
        () => _ingestCapturedNotificationLocked(
          captured: captured,
          db: db,
          defaultCurrency: defaultCurrency,
          revision: revision,
          lastCaptured: lastCaptured,
        ),
      );
      if (result.isNew) ingested++;
    }
    return ingested;
  }

  /// Parses and ingests a single raw JSON notification payload.
  /// Returns the newly created (or merged/upgraded) [FinanceTransaction], or
  /// `null` if it was noise, unparseable, or already deduplicated.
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
    final revision = ref.read(dataRevisionProvider.notifier);
    final lastCaptured = ref.read(lastCapturedNotificationProvider.notifier);

    final result = await _serializedIngest(
      db,
      () => _ingestCapturedNotificationLocked(
        captured: captured,
        db: db,
        defaultCurrency: defaultCurrency,
        revision: revision,
        lastCaptured: lastCaptured,
      ),
    );
    return result.tx;
  }

  Future<({FinanceTransaction? tx, bool isNew})>
  _ingestCapturedNotificationLocked({
    required CapturedNotification captured,
    required SembastService db,
    required String defaultCurrency,
    required DataRevisionNotifier revision,
    required LastCapturedNotificationNotifier lastCaptured,
  }) async {
    final parsed = NotificationParser.parse(
      captured,
      defaultCurrency: defaultCurrency,
    );
    if (parsed == null) return (tx: null, isNew: false);

    final accounts = await db.getActiveAccounts();
    final existingRule =
        MerchantResolver.isValidMerchantRuleKey(parsed.normalizedMerchant)
        ? await db.getMerchantRuleByNormalized(parsed.normalizedMerchant)
        : null;

    var resolution = MerchantResolver.resolveOffline(
      rawMerchant: parsed.merchant,
      type: parsed.type,
      existingRule: existingRule,
    );

    // Sandbox test captures strictly in-memory: never persist to Sembast
    // transactions or MerchantRule stores.
    if (parsed.isTestTrigger) {
      String? testAccountId;
      String? testToAccountId;
      var testTitle = resolution.displayName;
      if (parsed.type == TransactionType.transfer) {
        final transferMatch = AccountMatcher.matchTransferAccounts(
          parsed: parsed,
          activeAccounts: accounts,
        );
        testAccountId = transferMatch.source?.accountId;
        testToAccountId = transferMatch.destination?.accountId;
        if (parsed.isCreditCardPayment && transferMatch.destination != null) {
          testTitle = 'Pay ${transferMatch.destination!.name}';
        } else if (transferMatch.source != null &&
            transferMatch.destination != null) {
          testTitle =
              '${transferMatch.source!.name} → ${transferMatch.destination!.name}';
        }
      } else {
        final matchedAccount = AccountMatcher.match(
          parsed: parsed,
          activeAccounts: accounts,
        );
        testAccountId = matchedAccount?.accountId ?? resolution.accountId;
      }

      final previewTx = FinanceTransaction(
        txId: 'test_${captured.postTimeMillis}',
        type: parsed.type,
        amount: parsed.amount,
        currency: parsed.currency,
        categoryId: parsed.type == TransactionType.transfer
            ? null
            : resolution.categoryId,
        accountId: testAccountId,
        toAccountId: testToAccountId,
        title: testTitle,
        merchant: parsed.merchant,
        notes: 'Test notification capture (sandbox)',
        date: parsed.timestamp,
        source: TransactionSource.notification,
        status: TransactionStatus.pending,
        excludeFromDailySpend: parsed.excludeFromDailySpend,
        notificationPackage: parsed.packageName,
        rawNotificationText: parsed.rawText,
        dedupeKey: '${parsed.dedupeKey}|test|${captured.postTimeMillis}',
        notificationKey: parsed.notificationKey,
      );
      lastCaptured.record(previewTx);
      return (tx: previewTx, isNew: false);
    }

    final dedupeKey = parsed.dedupeKey;
    final existing = await db.getTransactionByDedupeKey(dedupeKey);
    if (existing != null) return (tx: null, isNew: false);

    // Optional Tier C: Gemini merchant cleanup for unknown cryptic merchant names.
    // Suggestions only pre-fill the pending notification; MerchantRules are
    // persisted strictly when the user Confirms the transaction.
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

    final allTxs = await db.getAllTransactions();

    // Same-slot status-bar update guard: if Android/app refreshed the exact
    // same status-bar notification in place (`sbn.key` + identical raw text +
    // identical amount within 30 min) with a bumped `postTime`, fold its new
    // dedupeKey onto the existing transaction instead of creating a duplicate.
    final slotDup = _findSameNotificationSlotDuplicate(
      existingTransactions: allTxs,
      parsed: parsed,
    );
    if (slotDup != null) {
      if (_recordMergedDedupeKey(slotDup, dedupeKey)) {
        await db.saveTransaction(slotDup);
      }
      return (tx: null, isNew: false);
    }

    // Cross-app duplicate guard for card/BNPL repayments:
    // If GCash fired "Paid ₱1,000 to Atome" and Atome fires "Payment of ₱1,000
    // received" seconds later (or vice versa), merge into the existing transfer
    // instead of creating a duplicate or double-ticking the next mini!
    if (parsed.type == TransactionType.transfer && toAccountId != null) {
      final recentDup = InstallmentMatcher.findRecentDuplicateRepayment(
        existingTransactions: allTxs,
        destinationAccountId: toAccountId,
        amount: parsed.amount,
        timestamp: parsed.timestamp,
      );
      if (recentDup != null) {
        var changed = _recordMergedDedupeKey(recentDup, dedupeKey);
        // Backfill the paying wallet if the BNPL app's notification arrived first
        // without a source wallet and the wallet app's notification arrived second.
        if ((recentDup.accountId == null || recentDup.accountId!.isEmpty) &&
            accountId != null &&
            accountId.isNotEmpty &&
            accountId != toAccountId) {
          recentDup.accountId = accountId;
          changed = true;
        }
        if (changed) {
          await db.saveTransaction(recentDup);
          revision.bump();
        }
        lastCaptured.record(recentDup);
        return (tx: recentDup, isNew: false);
      }
    }

    // Cross-package deduplication for identical card taps / alerts within ±2 min
    // (e.g. com.paymaya vs com.google.android.apps.walletnfcrel).
    final crossDup = _findCrossPackageDuplicate(
      existingTransactions: allTxs,
      parsed: parsed,
      resolvedTitle: title,
    );
    if (crossDup != null) {
      final incomingPriority = SupportedFinanceApp.sourcePriority(
        parsed.packageName,
      );
      final existingPriority = SupportedFinanceApp.sourcePriority(
        crossDup.notificationPackage,
      );
      if (incomingPriority > existingPriority && crossDup.isPending) {
        // Upgrade lower-priority pending notification (e.g. Google Wallet) in
        // place with the higher-priority native bank/e-wallet notification,
        // preserving the prior dedupe key(s) so future status-bar rescans
        // never re-import the lower-priority alert.
        final combinedMergedKeys = <String>{
          ...crossDup.mergedDedupeKeys,
          if (crossDup.dedupeKey != null &&
              crossDup.dedupeKey!.isNotEmpty &&
              crossDup.dedupeKey != dedupeKey)
            crossDup.dedupeKey!,
        }.toList();
        final upgraded = FinanceTransaction(
          txId: crossDup.txId,
          type: parsed.type,
          amount: parsed.amount,
          currency: parsed.currency,
          categoryId: parsed.type == TransactionType.transfer
              ? null
              : (resolution.categoryId ?? crossDup.categoryId),
          accountId: accountId ?? crossDup.accountId,
          toAccountId: toAccountId ?? crossDup.toAccountId,
          title: title,
          merchant: parsed.merchant,
          notes: crossDup.notes,
          date: parsed.timestamp,
          source: TransactionSource.notification,
          status: TransactionStatus.pending,
          linkedReceiptId: crossDup.linkedReceiptId,
          linkedSettlementId: crossDup.linkedSettlementId,
          linkedInstallmentPlanId: crossDup.linkedInstallmentPlanId,
          linkedInstallmentIndices: crossDup.linkedInstallmentIndices,
          countsAsInstallmentSpending: crossDup.countsAsInstallmentSpending,
          excludeFromDailySpend: parsed.excludeFromDailySpend,
          notificationPackage: parsed.packageName,
          rawNotificationText: parsed.rawText,
          dedupeKey: dedupeKey,
          notificationKey: parsed.notificationKey ?? crossDup.notificationKey,
          mergedDedupeKeys: combinedMergedKeys,
        );
        await db.saveTransaction(upgraded);
        revision.bump();
        lastCaptured.record(upgraded);
        return (tx: upgraded, isNew: false);
      }
      // Existing notification already has equal/higher priority (or is already
      // confirmed/ignored): fold the duplicate's dedupeKey so future rescans
      // skip it in O(1), and drop the incoming duplicate.
      var changed = _recordMergedDedupeKey(crossDup, dedupeKey);
      if (crossDup.isPending &&
          (crossDup.accountId == null || crossDup.accountId!.isEmpty) &&
          accountId != null &&
          accountId.isNotEmpty) {
        crossDup.accountId = accountId;
        changed = true;
      }
      if (changed) {
        await db.saveTransaction(crossDup);
        revision.bump();
      }
      return (tx: null, isNew: false);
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
    String? txNotes;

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
      notificationKey: parsed.notificationKey,
    );

    await db.saveTransaction(tx);

    revision.bump();
    lastCaptured.record(tx);
    return (tx: tx, isNew: true);
  }

  static bool _recordMergedDedupeKey(FinanceTransaction tx, String key) {
    if (key.isEmpty ||
        tx.dedupeKey == key ||
        tx.mergedDedupeKeys.contains(key)) {
      return false;
    }
    tx.mergedDedupeKeys.add(key);
    return true;
  }

  static bool _areTypesCompatibleForDedupe(
    TransactionType existingType,
    TransactionType incomingType,
  ) {
    if (existingType == incomingType) return true;
    const inflows = {TransactionType.income, TransactionType.collection};
    if (inflows.contains(existingType) && inflows.contains(incomingType)) {
      return true;
    }
    const outflows = {TransactionType.expense, TransactionType.transfer};
    if (outflows.contains(existingType) && outflows.contains(incomingType)) {
      return true;
    }
    return false;
  }

  /// Detects an in-place status-bar refresh of an already captured
  /// notification (`sbn.key` + identical body + matching amount within 30 min)
  /// whose `postTime` shifted across a 2-minute dedupe bucket.
  static FinanceTransaction? _findSameNotificationSlotDuplicate({
    required List<FinanceTransaction> existingTransactions,
    required ParsedNotification parsed,
  }) {
    final incomingKey = parsed.notificationKey?.trim();
    if (incomingKey == null || incomingKey.isEmpty) return null;
    const maxSlotShiftMs = 30 * 60 * 1000;
    final incomingRaw = parsed.rawText.trim();

    for (final existing in existingTransactions) {
      if (existing.source != TransactionSource.notification) continue;
      if (existing.notificationKey?.trim() != incomingKey) continue;
      if ((existing.amount - parsed.amount).abs() > 0.01) continue;
      if (existing.currency.trim().isNotEmpty &&
          parsed.currency.trim().isNotEmpty &&
          existing.currency.trim() != parsed.currency.trim()) {
        continue;
      }
      final diffMs = existing.date
          .difference(parsed.timestamp)
          .inMilliseconds
          .abs();
      if (diffMs > maxSlotShiftMs) continue;

      final existingRaw = existing.rawNotificationText?.trim() ?? '';
      if (existingRaw.isNotEmpty && existingRaw == incomingRaw) {
        return existing;
      }
    }
    return null;
  }

  /// Finds a recent notification transaction within ±2 minutes matching the
  /// exact amount (±0.01) and similar merchant across packages so Google Wallet
  /// pass-through alerts never duplicate native bank/e-wallet alerts — even if
  /// the existing entry was already confirmed, renamed, converted to a
  /// collection, or applied to an installment plan.
  static FinanceTransaction? _findCrossPackageDuplicate({
    required List<FinanceTransaction> existingTransactions,
    required ParsedNotification parsed,
    required String resolvedTitle,
  }) {
    const windowMs = 2 * 60 * 1000;
    for (final existing in existingTransactions) {
      if (existing.source != TransactionSource.notification) continue;
      if (!_areTypesCompatibleForDedupe(existing.type, parsed.type)) continue;
      if (existing.currency.trim().isNotEmpty &&
          parsed.currency.trim().isNotEmpty &&
          existing.currency.trim() != parsed.currency.trim()) {
        continue;
      }
      if ((existing.amount - parsed.amount).abs() > 0.01) continue;
      final diffMs = existing.date
          .difference(parsed.timestamp)
          .inMilliseconds
          .abs();
      if (diffMs > windowMs) continue;

      final existingMerchant = existing.merchant ?? existing.title;
      final existingRawNorm = existing.rawNotificationText != null
          ? NotificationParser.normalizeMerchant(existing.rawNotificationText!)
          : '';
      final rawContainsMerchant =
          parsed.normalizedMerchant.length >= 4 &&
          existingRawNorm.contains(parsed.normalizedMerchant);
      final merchantMatch =
          NotificationParser.areMerchantsSimilar(
            existingMerchant,
            parsed.merchant,
          ) ||
          NotificationParser.areMerchantsSimilar(
            existing.title,
            resolvedTitle,
          ) ||
          NotificationParser.areMerchantsSimilar(
            existing.title,
            parsed.merchant,
          ) ||
          NotificationParser.areMerchantsSimilar(
            existingMerchant,
            resolvedTitle,
          ) ||
          rawContainsMerchant;
      if (merchantMatch) return existing;
    }
    return null;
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
    final resolvedInstallmentCategoryId =
        installmentMatch.primaryCategoryId ??
        tx.categoryId ??
        FinanceCategory.billsUtilitiesId;

    final updated = FinanceTransaction(
      txId: tx.txId,
      type: effectiveType,
      amount: effectiveAmount,
      currency: tx.currency,
      categoryId: effectiveType == TransactionType.transfer
          ? ((installmentMatch.hasMatch || countsAsInstallmentSpend)
                ? resolvedInstallmentCategoryId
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
      excludeFromDailySpend:
          tx.excludeFromDailySpend || installmentMatch.hasMatch,
      notificationPackage: tx.notificationPackage,
      rawNotificationText: tx.rawNotificationText,
      dedupeKey: tx.dedupeKey,
      notificationKey: tx.notificationKey,
      mergedDedupeKeys: tx.mergedDedupeKeys,
    );

    await db.saveTransaction(updated);

    if (installmentMatch.hasMatch) {
      await _applyInstallmentMatch(
        match: installmentMatch,
        paidTxId: updated.txId,
        paidDate: updated.date,
      );
    }

    // Learn/update MerchantRule strictly from user confirmation (non-transfer
    // only, rejecting boilerplate/stopwords/promo keys).
    if (effectiveType != TransactionType.transfer) {
      final rawMerchant = tx.merchant ?? tx.title;
      final norm = NotificationParser.normalizeMerchant(rawMerchant);
      if (MerchantResolver.isValidMerchantRuleKey(norm)) {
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

  /// Applies an outgoing payment notification (expense or transfer) directly to
  /// an open [InstallmentMini] on either a card-backed plan or a standalone
  /// loan, confirming the transaction with `fixed_bill` + `Bills & Utilities`
  /// and marking the mini paid (or advancing its partial `paidAmount`).
  Future<void> applyNotificationToInstallmentMini({
    required FinanceTransaction tx,
    required InstallmentPlan plan,
    required InstallmentMini mini,
    String? fromAccountId,
  }) async {
    final db = ref.read(dbProvider);
    final idx = plan.minis.indexWhere((m) => m.index == mini.index);
    if (idx == -1) return;
    final targetMini = plan.minis[idx];
    if (targetMini.paid) return;

    final effectiveCategoryId =
        plan.categoryId ?? FinanceCategory.billsUtilitiesId;
    final isStandalone = plan.isStandaloneLoan;
    final coversRemaining =
        tx.amount >= targetMini.remainingAmount - 0.01 ||
        (targetMini.paidAmount + tx.amount) >= targetMini.amount - 0.01;

    final updatedTx = FinanceTransaction(
      txId: tx.txId,
      type: isStandalone ? TransactionType.expense : TransactionType.transfer,
      amount: tx.amount,
      currency: tx.currency.trim().isEmpty ? plan.currency : tx.currency,
      categoryId: effectiveCategoryId,
      accountId: fromAccountId ?? tx.accountId,
      toAccountId: isStandalone ? null : plan.accountId,
      title: coversRemaining
          ? '${plan.title} (${targetMini.index}/${plan.termMonths})'
          : '${plan.title} (${targetMini.index}/${plan.termMonths} · Advance)',
      merchant: tx.merchant,
      notes: tx.notes ?? 'Applied from notification to ${plan.title}',
      date: tx.date,
      source: tx.source,
      status: TransactionStatus.confirmed,
      linkedReceiptId: tx.linkedReceiptId,
      linkedSettlementId: tx.linkedSettlementId,
      linkedInstallmentPlanId: plan.planId,
      linkedInstallmentIndices: [targetMini.index],
      countsAsInstallmentSpending:
          isStandalone || plan.countsMiniPaymentAsSpending,
      excludeFromDailySpend: true,
      notificationPackage: tx.notificationPackage,
      rawNotificationText: tx.rawNotificationText,
      dedupeKey: tx.dedupeKey,
      notificationKey: tx.notificationKey,
      mergedDedupeKeys: tx.mergedDedupeKeys,
    );

    if (coversRemaining) {
      plan.minis[idx] = targetMini.copyWith(
        paid: true,
        paidAmount: targetMini.amount,
        paidDate: tx.date,
        paidTxId: updatedTx.txId,
      );
    } else {
      final newPaid = double.parse(
        (targetMini.paidAmount + tx.amount).toStringAsFixed(2),
      );
      plan.minis[idx] = targetMini.copyWith(
        paid: false,
        paidAmount: newPaid,
        partialTxIds: [...targetMini.partialTxIds, updatedTx.txId],
      );
    }

    await db.saveTransaction(updatedTx);
    await db.saveInstallmentPlan(plan);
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

  /// Deterministic ID for the auto-created rounding/truth adjustment when a
  /// payment notification differs from the settlement's exact item total.
  static String settlementAdjustmentTxId(String settlementId) =>
      'adj_settlement_$settlementId';

  /// Tolerance for matching split-bill paybacks against bank/e-wallet
  /// notifications. Friends commonly round up centavos (e.g. ₱460.40 → ₱461.00
  /// or ₱49.50 → ₱50.00), so allow ±2% with a floor of 2.00 currency units.
  static double settlementAmountTolerance(double amount) =>
      (amount.abs() * 0.02).clamp(2.0, double.infinity);

  static bool _matchesSettlementDirection(
    TransactionType txType,
    double signedAmount,
  ) {
    if (signedAmount > 0) {
      return txType == TransactionType.income ||
          txType == TransactionType.collection;
    }
    return txType == TransactionType.expense;
  }

  /// Finds unlinked income/collection (when [signedAmount] > 0) or expense
  /// (when [signedAmount] < 0) transactions — both pending notifications and
  /// already confirmed wallet entries — that closely match a split-bill
  /// settlement within ±[maxDayDiff] calendar days and
  /// [settlementAmountTolerance].
  static List<FinanceTransaction> matchTransactionsForSettlement({
    required List<FinanceTransaction> allTransactions,
    required double signedAmount,
    required DateTime settlementDate,
    required String currency,
    String? accountId,
    int maxDayDiff = 3,
  }) {
    if (signedAmount.abs() < 0.005) return const [];
    final targetAmount = signedAmount.abs();
    final tolerance = settlementAmountTolerance(targetAmount);

    final matches = allTransactions.where((tx) {
      if (tx.status == TransactionStatus.ignored) return false;
      if (!_matchesSettlementDirection(tx.type, signedAmount)) return false;
      if (tx.linkedSettlementId != null && tx.linkedSettlementId!.isNotEmpty) {
        return false;
      }
      if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
        return false;
      }
      if (tx.currency.trim().isNotEmpty &&
          currency.trim().isNotEmpty &&
          tx.currency.trim() != currency.trim()) {
        return false;
      }
      if ((tx.amount - targetAmount).abs() > tolerance) return false;
      return _calendarDayDiff(tx.date, settlementDate) <= maxDayDiff;
    }).toList();

    matches.sort((a, b) {
      if (accountId != null && accountId.isNotEmpty) {
        final aSameAcc = a.accountId == accountId;
        final bSameAcc = b.accountId == accountId;
        if (aSameAcc != bSameAcc) return aSameAcc ? -1 : 1;
      }
      if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
      final aAmtDiff = (a.amount - targetAmount).abs();
      final bAmtDiff = (b.amount - targetAmount).abs();
      if ((aAmtDiff - bAmtDiff).abs() > 0.005) {
        return aAmtDiff.compareTo(bAmtDiff);
      }
      return a.date
          .difference(settlementDate)
          .abs()
          .compareTo(b.date.difference(settlementDate).abs());
    });
    return matches;
  }

  /// Finds existing unlinked transactions closely matching a settlement
  /// (used in Settle Balance dialog and Account Ledger reconciliation).
  Future<List<FinanceTransaction>> findMatchingTransactionsForSettlement({
    required double signedAmount,
    required DateTime settlementDate,
    required String currency,
    String? accountId,
    int maxDayDiff = 3,
  }) async {
    final all = await ref.read(dbProvider).getAllTransactions();
    return matchTransactionsForSettlement(
      allTransactions: all,
      signedAmount: signedAmount,
      settlementDate: settlementDate,
      currency: currency,
      accountId: accountId,
      maxDayDiff: maxDayDiff,
    );
  }

  /// Returns the currently linked transaction (if any), close auto-matches,
  /// and other recent unlinked transactions for manually reconciling an
  /// existing [Settlement] from the Account Ledger.
  Future<SettlementReconcileCandidates>
  findReconcilableTransactionsForSettlement(Settlement settlement) async {
    final all = await ref.read(dbProvider).getAllTransactions();
    final defaultCurrency = ref.read(currencyProvider);
    final currency = (settlement.currency?.trim().isNotEmpty == true)
        ? settlement.currency!.trim()
        : defaultCurrency;
    final targetAmount = settlement.amount.abs();
    final tolerance = settlementAmountTolerance(targetAmount);

    FinanceTransaction? currentlyLinked;
    final exactMatches = <FinanceTransaction>[];
    final otherRecent = <FinanceTransaction>[];

    for (final tx in all) {
      if (tx.type == TransactionType.adjustment) continue;
      if (tx.linkedSettlementId == settlement.settlementId) {
        currentlyLinked = tx;
        continue;
      }
      if (tx.status == TransactionStatus.ignored) continue;
      if (!_matchesSettlementDirection(tx.type, settlement.amount)) continue;
      if (tx.linkedSettlementId != null && tx.linkedSettlementId!.isNotEmpty) {
        continue;
      }
      if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
        continue;
      }
      if (tx.currency.trim().isNotEmpty &&
          currency.trim().isNotEmpty &&
          tx.currency.trim() != currency.trim()) {
        continue;
      }
      final dayDiff = _calendarDayDiff(tx.date, settlement.date);
      if (targetAmount >= 0.005 &&
          (tx.amount - targetAmount).abs() <= tolerance &&
          dayDiff <= 3) {
        exactMatches.add(tx);
      } else if (dayDiff <= 14) {
        otherRecent.add(tx);
      }
    }

    int compareCandidates(FinanceTransaction a, FinanceTransaction b) {
      if (settlement.accountId != null && settlement.accountId!.isNotEmpty) {
        final aSame = a.accountId == settlement.accountId;
        final bSame = b.accountId == settlement.accountId;
        if (aSame != bSame) return aSame ? -1 : 1;
      }
      if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
      return a.date
          .difference(settlement.date)
          .abs()
          .compareTo(b.date.difference(settlement.date).abs());
    }

    exactMatches.sort(compareCandidates);
    otherRecent.sort(compareCandidates);

    return SettlementReconcileCandidates(
      currentlyLinked: currentlyLinked,
      exactMatches: exactMatches,
      otherRecent: otherRecent,
    );
  }

  /// Merges a payment transaction (pending notification or confirmed income /
  /// collection / expense) with a [Settlement] so the two line items collapse
  /// into one ledger entry, and creates a `TransactionType.adjustment` for any
  /// difference so the notification's amount is treated as the wallet "truth".
  Future<void> linkTransactionToSettlement({
    required FinanceTransaction tx,
    required Settlement settlement,
    bool adoptTransactionAccount = false,
  }) async {
    final db = ref.read(dbProvider);
    final defaultCurrency = ref.read(currencyProvider);

    // Ensure no other non-adjustment transaction remains linked to the same
    // settlement.
    final allTxs = await db.getAllTransactions();
    for (final other in allTxs) {
      if (other.txId != tx.txId &&
          other.type != TransactionType.adjustment &&
          other.linkedSettlementId == settlement.settlementId) {
        other.linkedSettlementId = null;
        await db.saveTransaction(other);
      }
    }

    // Incoming split paybacks become `TransactionType.collection` so they are
    // tracked as collections rather than personal income.
    if (settlement.amount > 0) {
      tx.type = TransactionType.collection;
    }
    tx.linkedSettlementId = settlement.settlementId;
    tx.status = TransactionStatus.confirmed;
    await db.saveTransaction(tx);

    var effectiveAccountId = settlement.accountId;
    if (tx.accountId != null &&
        tx.accountId!.isNotEmpty &&
        (adoptTransactionAccount ||
            settlement.accountId == null ||
            settlement.accountId!.isEmpty) &&
        settlement.accountId != tx.accountId) {
      effectiveAccountId = tx.accountId;
      final updatedSettlement = Settlement(
        settlementId: settlement.settlementId,
        personId: settlement.personId,
        amount: settlement.amount,
        date: settlement.date,
        itemIds: settlement.itemIds,
        selfSettledItemIds: settlement.selfSettledItemIds,
        currency: settlement.currency,
        accountId: effectiveAccountId,
        note: settlement.note,
        batchId: settlement.batchId,
      );
      await db.saveSettlement(updatedSettlement);
    }

    // Treat the payment notification's amount as the truth for the wallet
    // balance: if it differs from the settlement's exact item total (e.g.
    // friend rounded ₱460.40 up to ₱461.00), post an explicit Adjustment for
    // the exact difference (+₱0.60).
    final adjId = settlementAdjustmentTxId(settlement.settlementId);
    final truthSigned = settlement.amount >= 0 ? tx.amount : -tx.amount;
    final diff = double.parse(
      (truthSigned - settlement.amount).toStringAsFixed(2),
    );
    if (diff.abs() >= 0.005 &&
        effectiveAccountId != null &&
        effectiveAccountId.isNotEmpty) {
      final cur = tx.currency.trim().isNotEmpty
          ? tx.currency.trim()
          : ((settlement.currency?.trim().isNotEmpty == true)
                ? settlement.currency!.trim()
                : defaultCurrency);
      final adjTx = FinanceTransaction(
        txId: adjId,
        type: TransactionType.adjustment,
        amount: diff,
        currency: cur,
        accountId: effectiveAccountId,
        title: 'Collection Adjustment',
        notes:
            'Adjusted from ${formatMoney(settlement.amount.abs(), cur)} to ${formatMoney(tx.amount, cur)} (${tx.title})',
        date: tx.date,
        source: TransactionSource.manual,
        status: TransactionStatus.confirmed,
        linkedSettlementId: settlement.settlementId,
      );
      await db.saveTransaction(adjTx);
    } else {
      await db.deleteTransaction(adjId);
    }

    ref.read(dataRevisionProvider.notifier).bump();
  }

  /// Removes the reconciliation link between [tx] and its settlement, and
  /// deletes any auto-created rounding/truth adjustment for that settlement.
  Future<void> unlinkTransactionFromSettlement(FinanceTransaction tx) async {
    final db = ref.read(dbProvider);
    final linkedId = tx.linkedSettlementId;
    if (linkedId != null && linkedId.isNotEmpty) {
      await db.deleteTransaction(settlementAdjustmentTxId(linkedId));
    }
    tx.linkedSettlementId = null;
    await db.saveTransaction(tx);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  /// Settles [person]'s open `Owed to You` balance directly from an incoming
  /// `Income`/`Collection` notification in one tap: marks their unpaid items
  /// settled, converts the notification to `TransactionType.collection`, links
  /// them together, and posts any rounding/truth adjustment cleanly.
  Future<Settlement?> settlePersonFromNotification({
    required FinanceTransaction tx,
    required Person person,
    String? accountId,
  }) async {
    final db = ref.read(dbProvider);
    final defaultCurrency = ref.read(currencyProvider);
    final effectiveAccountId = accountId ?? tx.accountId;

    final settlements = await db.settlePerson(
      person.personId,
      defaultCurrency: defaultCurrency,
      accountId: effectiveAccountId,
      settledDate: tx.date,
      note: 'Matched from notification: ${tx.title}',
    );
    if (settlements.isEmpty) return null;

    final txCur = tx.currency.trim().isEmpty
        ? defaultCurrency
        : tx.currency.trim();
    final targetSettlement =
        settlements
            .where((s) => (s.currency ?? defaultCurrency) == txCur)
            .firstOrNull ??
        settlements.first;

    await linkTransactionToSettlement(
      tx: tx,
      settlement: targetSettlement,
      adoptTransactionAccount: true,
    );
    return targetSettlement;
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

class SettlementReconcileCandidates {
  final FinanceTransaction? currentlyLinked;
  final List<FinanceTransaction> exactMatches;
  final List<FinanceTransaction> otherRecent;

  const SettlementReconcileCandidates({
    this.currentlyLinked,
    this.exactMatches = const [],
    this.otherRecent = const [],
  });
}

class SettlementMatch {
  final Settlement settlement;
  final String personName;

  const SettlementMatch({required this.settlement, required this.personName});
}

/// Maps pending income/expense notification `txId` -> best matching unlinked
/// [Settlement] so the Notification Inbox can surface 1-tap "Link to Split
/// Payback" actions and prevent wallet double-counting.
final pendingNotificationSettlementMatchesProvider =
    FutureProvider<Map<String, SettlementMatch>>((ref) async {
      ref.watch(dataRevisionProvider);
      final db = ref.watch(dbProvider);
      final defaultCurrency = ref.watch(currencyProvider);
      final results = await Future.wait([
        db.getPendingTransactions(),
        db.getAllSettlements(),
        db.getAllPeople(),
        db.getAllTransactions(),
      ]);
      final pending = results[0] as List<FinanceTransaction>;
      final settlements = results[1] as List<Settlement>;
      final people = results[2] as List<Person>;
      final allTxs = results[3] as List<FinanceTransaction>;

      final peopleMap = {for (final p in people) p.personId: p.name};
      final linkedSettlementIds = <String>{
        for (final t in allTxs)
          if (t.type != TransactionType.adjustment &&
              t.linkedSettlementId != null &&
              t.linkedSettlementId!.isNotEmpty &&
              t.status != TransactionStatus.ignored)
            t.linkedSettlementId!,
      };

      final matches = <String, SettlementMatch>{};
      for (final tx in pending) {
        if (tx.type != TransactionType.income &&
            tx.type != TransactionType.collection &&
            tx.type != TransactionType.expense) {
          continue;
        }
        if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
          continue;
        }
        if (tx.linkedSettlementId != null &&
            tx.linkedSettlementId!.isNotEmpty) {
          continue;
        }

        final txCur = tx.currency.trim().isEmpty
            ? defaultCurrency
            : tx.currency.trim();
        final isInflow =
            tx.type == TransactionType.income ||
            tx.type == TransactionType.collection;

        Settlement? best;
        int bestDayDiff = 999;
        double bestAmtDiff = double.infinity;

        for (final s in settlements) {
          if (linkedSettlementIds.contains(s.settlementId)) continue;
          if (s.isMutualOffset) continue;
          if (isInflow && s.amount <= 0) continue;
          if (!isInflow && s.amount >= 0) continue;

          final sCur = (s.currency?.trim().isNotEmpty == true)
              ? s.currency!.trim()
              : defaultCurrency;
          if (sCur != txCur) continue;

          final tolerance =
              NotificationInboxController.settlementAmountTolerance(s.amount);
          final amtDiff = (s.amount.abs() - tx.amount).abs();
          if (amtDiff > tolerance) continue;

          final dayDiff = NotificationInboxController._calendarDayDiff(
            s.date,
            tx.date,
          );
          if (dayDiff > 3) continue;

          if (dayDiff < bestDayDiff ||
              (dayDiff == bestDayDiff && amtDiff < bestAmtDiff)) {
            bestDayDiff = dayDiff;
            bestAmtDiff = amtDiff;
            best = s;
          }
        }

        if (best != null) {
          matches[tx.txId] = SettlementMatch(
            settlement: best,
            personName: peopleMap[best.personId] ?? 'Friend',
          );
        }
      }
      return matches;
    });

/// Maps pending outgoing notification `txId` (expense or transfer) -> best
/// matching unpaid installment/loan mini (card-backed OR standalone loan) so
/// the Notification Inbox can surface 1-tap "Apply to Installment Mini" actions.
final pendingNotificationInstallmentMatchesProvider =
    FutureProvider<Map<String, MatchedInstallmentMini>>((ref) async {
      ref.watch(dataRevisionProvider);
      final db = ref.watch(dbProvider);
      final defaultCurrency = ref.watch(currencyProvider);
      final results = await Future.wait([
        db.getPendingTransactions(),
        db.getAllInstallmentPlans(),
      ]);
      final pending = results[0] as List<FinanceTransaction>;
      final plans = results[1] as List<InstallmentPlan>;
      final activePlans = plans.where((p) => !p.isCompleted).toList();
      if (activePlans.isEmpty) return const {};

      final matches = <String, MatchedInstallmentMini>{};
      for (final tx in pending) {
        if (tx.type != TransactionType.expense &&
            tx.type != TransactionType.transfer) {
          continue;
        }
        if (tx.linkedInstallmentPlanId != null &&
            tx.linkedInstallmentPlanId!.isNotEmpty) {
          continue;
        }
        if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
          continue;
        }
        final txCur = tx.currency.trim().isEmpty
            ? defaultCurrency
            : tx.currency.trim();
        final curPlans = activePlans
            .where((p) => p.currency.trim() == txCur)
            .toList();
        if (curPlans.isEmpty) continue;

        final match = InstallmentMatcher.matchMiniForOutgoingNotification(
          amount: tx.amount,
          paymentDate: tx.date,
          plans: curPlans,
          toAccountId: tx.toAccountId,
          titleOrMerchant: '${tx.title} ${tx.merchant ?? ''}',
          rawText: tx.rawNotificationText,
        );
        if (match != null) {
          matches[tx.txId] = match;
        }
      }
      return matches;
    });

class PersonBalanceMatch {
  final Person person;
  final double owedAmount;
  final String currency;

  const PersonBalanceMatch({
    required this.person,
    required this.owedAmount,
    required this.currency,
  });
}

/// Maps pending incoming (`Income` / `Collection`) notification `txId` ->
/// matching person with an open `Owed to You` balance so the user can settle
/// and reconcile split paybacks directly from the Notification Inbox in 1 tap.
final pendingNotificationPersonBalanceMatchesProvider =
    FutureProvider<Map<String, PersonBalanceMatch>>((ref) async {
      ref.watch(dataRevisionProvider);
      final db = ref.watch(dbProvider);
      final defaultCurrency = ref.watch(currencyProvider);
      final results = await Future.wait([
        db.getPendingTransactions(),
        db.getOtherActivePeople(),
        db.getAllItems(),
        db.getAllReceipts(),
      ]);
      final pending = results[0] as List<FinanceTransaction>;
      final people = results[1] as List<Person>;
      final allItems = results[2] as List<Item>;
      final allReceipts = results[3] as List<Receipt>;
      if (pending.isEmpty || people.isEmpty) return const {};

      final receiptsMap = {for (final r in allReceipts) r.receiptId: r};
      final rawBalances = SembastService.computePersonBalancesByCurrency(
        allItems,
        receiptsMap,
        defaultCurrency,
      );

      final matches = <String, PersonBalanceMatch>{};
      for (final tx in pending) {
        if (tx.type != TransactionType.income &&
            tx.type != TransactionType.collection) {
          continue;
        }
        if (tx.linkedSettlementId != null &&
            tx.linkedSettlementId!.isNotEmpty) {
          continue;
        }
        final txCur = tx.currency.trim().isEmpty
            ? defaultCurrency
            : tx.currency.trim();
        final haystack =
            '${tx.title} ${tx.merchant ?? ''} ${tx.rawNotificationText ?? ''}'
                .toLowerCase();

        PersonBalanceMatch? best;
        double bestScore = double.infinity;

        for (final person in people) {
          final owed = rawBalances[person.personId]?[txCur] ?? 0.0;
          if (owed <= 0.005) continue;
          final tolerance =
              NotificationInboxController.settlementAmountTolerance(owed);
          final diff = (owed - tx.amount).abs();
          if (diff > tolerance) continue;

          // Boost match when sender name or first name appears in notification.
          final nameTokens = person.name
              .toLowerCase()
              .split(RegExp(r'\s+'))
              .where((t) => t.length >= 2);
          final nameMatched = nameTokens.any(haystack.contains);
          final score = diff - (nameMatched ? 100.0 : 0.0);
          if (score < bestScore) {
            bestScore = score;
            best = PersonBalanceMatch(
              person: person,
              owedAmount: owed,
              currency: txCur,
            );
          }
        }

        if (best != null) {
          matches[tx.txId] = best;
        }
      }
      return matches;
    });
