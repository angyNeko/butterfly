// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';
import 'package:flutter/services.dart';

import '../../db/app_db.dart';
import '../../db/syncable.dart';
import '../../repos/entity_repos.dart';
import 'notification_parser_v2.dart';

/// Connects Android's `TransactionNotificationListener` & `BackgroundKeepAliveService`
/// to Drift's `staged_events`, `provider_packages`, `merchant_aliases`, and
/// `LedgerRepository`.
class MobileNotificationCaptureService
    implements NotificationCaptureBridgeContract {
  static const MethodChannel _channel = MethodChannel(
    'com.angyorg.butterfly/notifications',
  );

  final AppDatabase db;
  final LedgerRepository ledgerRepo;
  final ProviderRepository providerRepo;
  final MerchantRepository merchantRepo;
  final StagedEventRepository stagedEventRepo;
  final AppPreferencesRepository preferencesRepo;

  bool _listenerAttached = false;

  MobileNotificationCaptureService({
    required this.db,
    required this.ledgerRepo,
    required this.providerRepo,
    required this.merchantRepo,
    required this.stagedEventRepo,
    required this.preferencesRepo,
  });

  bool get _isAndroid => Platform.isAndroid;

  /// Starts listening for live captured notifications and drains any queued
  /// background captures from `notif_inbox.jsonl`.
  Future<void> initializeLiveCapture() async {
    if (!_isAndroid) return;
    if (!_listenerAttached) {
      _listenerAttached = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onNotificationCaptured') {
          final line = call.arguments;
          if (line is String && line.trim().isNotEmpty) {
            await ingestJsonLines([line]);
          }
        }
      });
    }
    await syncMonitoredPackagesFromDb();
    final queued = await _drainNativeInbox();
    if (queued.isNotEmpty) {
      await ingestJsonLines(queued);
    }
  }

  @override
  Future<NotificationBridgeStatus> getStatus() async {
    if (!_isAndroid) return const NotificationBridgeStatus();
    try {
      final results = await Future.wait<bool>([
        _invokeBool('isNotificationAccessGranted'),
        _invokeBool('isIgnoringBatteryOptimizations', fallback: true),
        _invokeBool('hasPostNotificationPermission', fallback: true),
        _invokeBool('isKeepAliveEnabled'),
        _invokeBool('isKeepAliveRunning'),
      ]);
      return NotificationBridgeStatus(
        hasNotificationAccess: results[0],
        isIgnoringBatteryOptimizations: results[1],
        hasPostNotificationPermission: results[2],
        isKeepAliveEnabled: results[3],
        isKeepAliveRunning: results[4],
      );
    } catch (_) {
      return const NotificationBridgeStatus();
    }
  }

  Future<bool> _invokeBool(String method, {bool fallback = false}) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? fallback;
    } on MissingPluginException {
      return fallback;
    } on PlatformException {
      return fallback;
    }
  }

  @override
  Future<void> openNotificationAccessSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('openNotificationAccessSettings');
    } catch (_) {}
  }

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  @override
  Future<void> openAutostartSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod('openAutostartSettings');
    } catch (_) {}
  }

  @override
  Future<bool> requestPostNotificationPermission() async {
    if (!_isAndroid) return true;
    return _invokeBool('requestPostNotificationPermission', fallback: true);
  }

  @override
  Future<bool> setKeepAliveEnabled(bool enabled) async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'setKeepAliveEnabled',
            {'enabled': enabled},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> syncMonitoredPackagesFromDb() async {
    if (!_isAndroid) return;
    final activePackages = await providerRepo.watchPackages().first;
    final pkgSet = <String>{
      for (final p in activePackages)
        if (p.active) p.androidPackage,
      ...NotificationParserV2.smsPackages,
    };
    if (pkgSet.isEmpty) return;
    try {
      await _channel.invokeMethod('setEnabledPackages', {
        'packages': pkgSet.toList(),
      });
    } catch (_) {}
  }

  Future<List<String>> _drainNativeInbox() async {
    if (!_isAndroid) return const [];
    try {
      return await _channel.invokeListMethod<String>('drainInbox') ?? const [];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<int> scanStatusBarNow() async {
    if (!_isAndroid) return 0;
    await syncMonitoredPackagesFromDb();
    final drained = await _drainNativeInbox();
    List<String> active = const [];
    try {
      active = await _channel.invokeListMethod<String>(
            'scanActiveNotifications',
          ) ??
          const [];
    } catch (_) {}
    final combined = [...drained, ...active];
    if (combined.isEmpty) return 0;
    return ingestJsonLines(combined);
  }

  @override
  Future<bool> postTestNotification() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('postTestNotification', {
            'title': 'Maya Payment Successful',
            'text': 'You paid PHP 245.50 at Jollibee using Maya Card •••• 1234',
            'bigText':
                'You paid PHP 245.50 at Jollibee using Maya Card •••• 1234. Ref #TEST991.',
            'simulatedPackage': 'com.paymaya',
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Parses raw JSON notification lines, enforces cross-package priority dedupe
  /// from Drift `provider_packages` (higher priority upgrades/replaces lower),
  /// resolves merchant aliases read-only, and inserts new rows into `staged_events`.
  Future<int> ingestJsonLines(List<String> jsonLines) async {
    final prefs = await preferencesRepo.load();
    final pkgRows = await providerRepo.watchPackages().first;
    final pkgByAndroidName = {
      for (final p in pkgRows)
        if (p.active) p.androidPackage: p,
    };

    var insertedCount = 0;
    for (final line in jsonLines) {
      final raw = RawAndroidNotification.tryParseJsonLine(line);
      if (raw == null) continue;

      final parsed = NotificationParserV2.parse(
        raw,
        defaultCurrencyCode: prefs.activeCurrencyCode,
      );
      if (parsed == null) continue;

      final providerPkg = pkgByAndroidName[parsed.effectivePackage];
      final incomingPriority = providerPkg?.priority ?? 10;

      // Cross-package priority dedupe: check if another pending staged event
      // shares the same `dedupe_hash` within the 2-minute window.
      final existingByHash = await (db.select(db.stagedEvents)
            ..where((t) => t.dedupeHash.equals(parsed.dedupeHash))
            ..limit(1))
          .getSingleOrNull();

      if (existingByHash != null) {
        final existingPriority =
            pkgByAndroidName[existingByHash.androidPackage]?.priority ?? 10;
        if (existingByHash.status == StagedEventStatus.pending.dbValue &&
            incomingPriority > existingPriority) {
          // Higher-priority native bank/e-wallet app (e.g. Maya > Google Wallet)
          // upgrades the pending staged event in place without duplicating it.
          await (db.update(db.stagedEvents)
                ..where((t) => t.uuid.equals(existingByHash.uuid)))
              .write(
            StagedEventsCompanion(
              androidPackage: Value(parsed.effectivePackage),
              rawTitle: Value(raw.title),
              rawBody: Value(raw.primaryBody),
              resolvedProviderUuid: Value(providerPkg?.providerUuid),
              notificationKey: Value(raw.notificationKey ?? existingByHash.notificationKey),
            ),
          );
        }
        continue;
      }

      // Read-only alias lookup (never writes to `merchant_aliases` until Confirm!).
      final alias = await merchantRepo.resolveByRawPattern(
        parsed.normalizedMerchant,
      );

      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: raw.postTimeMillis,
        androidPackage: parsed.effectivePackage,
        rawTitle: raw.title.isEmpty ? parsed.merchantLabel : raw.title,
        rawBody: raw.primaryBody.isEmpty ? raw.combinedText : raw.primaryBody,
        parsedAmountMinor: parsed.amountMinor,
        parsedCurrency: parsed.currencyCode,
        resolvedProviderUuid: providerPkg?.providerUuid,
        resolvedMerchantUuid: alias?.merchantUuid,
        dedupeHash: parsed.dedupeHash,
        notificationKey: raw.notificationKey,
        status: StagedEventStatus.pending,
      );

      final inserted = await stagedEventRepo.insertIfNew(event);
      if (inserted) insertedCount++;
    }
    return insertedCount;
  }

  @override
  Future<List<StagedEventReceiptMatch>> findReceiptMatches(
    StagedEvent event,
  ) async {
    final amount = event.parsedAmountMinor;
    if (amount == null || amount <= 0) return const [];
    final eventDate = DateTime.fromMillisecondsSinceEpoch(event.receivedAt);
    final start = eventDate.subtract(const Duration(days: 3));
    final end = eventDate.add(const Duration(days: 2));
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final feed = await ledgerRepo
        .watchActivityFeed(
          ActivityFilter(
            kind: EntryKind.receipt,
            startDate: fmt(start),
            endDate: fmt(end),
          ),
        )
        .first;

    final matches = <StagedEventReceiptMatch>[];
    for (final detail in feed) {
      if (detail.entry.status != EntryStatus.posted) continue;
      final totalMinor = detail.totalDebitMinor;
      // Match within ±50 centavos tolerance for rounding differences.
      if ((totalMinor - amount).abs() <= 50) {
        matches.add(
          StagedEventReceiptMatch(
            entryUuid: detail.entry.uuid,
            title: detail.entry.memo ?? detail.merchantName ?? 'Split Receipt',
            date: detail.entry.date,
            amountMinor: totalMinor,
            currencyCode:
                detail.postings.firstOrNull?.currencyCode ??
                    event.parsedCurrency ??
                    'PHP',
          ),
        );
      }
    }
    return matches;
  }

  @override
  Future<String> confirmStagedEvent({
    required StagedEvent event,
    String? expenseOrIncomeAccountUuid,
    String? paymentAccountUuid,
    String? transferToAccountUuid,
    String? merchantName,
    bool isIncome = false,
    bool isTransfer = false,
    String? linkToExistingEntryUuid,
  }) async {
    // One-tap Receipt match reconciliation: link without creating duplicate posting!
    if (linkToExistingEntryUuid != null && linkToExistingEntryUuid.isNotEmpty) {
      await stagedEventRepo.updateStatus(
        event.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: linkToExistingEntryUuid,
      );
      return linkToExistingEntryUuid;
    }

    final amount = event.parsedAmountMinor ?? 0;
    if (amount <= 0) {
      throw const InvalidPostingException('Notification has no valid amount.');
    }
    final currency = (event.parsedCurrency ?? 'PHP').toUpperCase();
    final d = DateTime.fromMillisecondsSinceEpoch(event.receivedAt);
    final dateIso =
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    String? merchantUuid = event.resolvedMerchantUuid;
    final cleanMerchant = (merchantName ?? event.rawTitle).trim();

    // Learn merchant alias STRICTLY on user Confirm!
    if (cleanMerchant.isNotEmpty && !isTransfer) {
      final existingMerchants = await merchantRepo.watchAll().first;
      final matchedMerchant = existingMerchants
          .where((m) => m.name.toLowerCase() == cleanMerchant.toLowerCase())
          .firstOrNull;
      if (matchedMerchant != null) {
        merchantUuid = matchedMerchant.uuid;
      } else {
        merchantUuid = newUuidV7();
        await merchantRepo.upsert(
          Merchant(
            uuid: merchantUuid,
            name: cleanMerchant,
            defaultExpenseAccountUuid:
                !isIncome ? expenseOrIncomeAccountUuid : null,
            sync: SyncMeta(updatedAt: nowEpochMs()),
          ),
        );
      }
      final rawPattern = NotificationParserV2.normalizeMerchant(event.rawTitle);
      if (rawPattern.length >= 3) {
        await merchantRepo.upsertAlias(
          MerchantAlias(
            uuid: newUuidV7(),
            merchantUuid: merchantUuid,
            rawPattern: rawPattern,
            defaultAccountUuid: paymentAccountUuid,
            sync: SyncMeta(updatedAt: nowEpochMs()),
          ),
        );
      }
    }

    late final String entryUuid;
    if (isTransfer) {
      if (paymentAccountUuid == null || transferToAccountUuid == null) {
        throw const InvalidPostingException(
          'Select both From and To wallets for a transfer.',
        );
      }
      entryUuid = await ledgerRepo.postTransfer(
        date: dateIso,
        fromAccountUuid: paymentAccountUuid,
        toAccountUuid: transferToAccountUuid,
        amountMinor: amount,
        currencyCode: currency,
        memo: cleanMerchant.isEmpty ? 'Transfer' : cleanMerchant,
        externalRef: 'notif:${event.uuid}',
      );
    } else if (isIncome) {
      if (paymentAccountUuid == null || expenseOrIncomeAccountUuid == null) {
        throw const InvalidPostingException(
          'Select a wallet and income category.',
        );
      }
      entryUuid = await ledgerRepo.postEntry(
        EntryDraft(
          date: dateIso,
          kind: EntryKind.income,
          merchantUuid: merchantUuid,
          memo: cleanMerchant.isEmpty ? 'Money Received' : cleanMerchant,
          externalRef: 'notif:${event.uuid}',
          postings: [
            PostingDraft.debit(
              accountUuid: paymentAccountUuid,
              amountMinor: amount,
              currencyCode: currency,
            ),
            PostingDraft.credit(
              accountUuid: expenseOrIncomeAccountUuid,
              amountMinor: amount,
              currencyCode: currency,
            ),
          ],
        ),
      );
    } else {
      if (paymentAccountUuid == null || expenseOrIncomeAccountUuid == null) {
        throw const InvalidPostingException(
          'Select a wallet and spending category.',
        );
      }
      entryUuid = await ledgerRepo.postExpense(
        date: dateIso,
        expenseAccountUuid: expenseOrIncomeAccountUuid,
        paymentAccountUuid: paymentAccountUuid,
        amountMinor: amount,
        currencyCode: currency,
        merchantUuid: merchantUuid,
        memo: cleanMerchant.isEmpty ? 'Expense' : cleanMerchant,
        externalRef: 'notif:${event.uuid}',
      );
    }

    await stagedEventRepo.updateStatus(
      event.uuid,
      StagedEventStatus.confirmed,
      linkedEntryUuid: entryUuid,
    );
    return entryUuid;
  }

  @override
  Future<void> ignoreStagedEvent(String uuid) async {
    // Strictly never writes to `merchant_aliases` on Ignore.
    await stagedEventRepo.updateStatus(uuid, StagedEventStatus.ignored);
  }
}

/// Helper to suggest the best wallet for a staged notification in the UI.
Future<LedgerAccount?> suggestAccountForStagedEvent(
  AppDatabase db,
  StagedEvent event,
) async {
  final accounts = await DriftAccountRepository(db).watchAll().first;
  final parsed = NotificationParserV2.parse(
    RawAndroidNotification(
      packageName: event.androidPackage,
      title: event.rawTitle,
      text: event.rawBody,
      postTimeMillis: event.receivedAt,
      notificationKey: event.notificationKey,
    ),
    defaultCurrencyCode: event.parsedCurrency ?? 'PHP',
  );
  if (parsed == null) return null;
  return NotificationParserV2.matchAccount(
    parsed: parsed,
    rawText: '${event.rawTitle} ${event.rawBody}',
    accounts: accounts,
    resolvedProviderUuid: event.resolvedProviderUuid,
  );
}
