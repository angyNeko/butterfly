// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../db/app_db.dart';
import '../../db/seeder.dart';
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
  final HyperIslandBridgeContract? hyperIslandBridge;

  bool _listenerAttached = false;
  bool _genericAliasesPurged = false;
  Future<int>? _inFlightScan;
  Future<void> _ingestQueue = Future<void>.value();

  MobileNotificationCaptureService({
    required this.db,
    required this.ledgerRepo,
    required this.providerRepo,
    required this.merchantRepo,
    required this.stagedEventRepo,
    required this.preferencesRepo,
    this.hyperIslandBridge,
  });

  bool get _isAndroid => Platform.isAndroid;

  static const String _kProviderRepairKey =
      'butterfly_provider_packages_repaired_v275';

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
    try {
      await repairDefaultCurrencies(db);
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_kProviderRepairKey) != true) {
        await repairDefaultProviderPackages(db);
        await prefs.setBool(_kProviderRepairKey, true);
      }
    } catch (_) {
      // Best-effort repair; never block live notification capture startup.
    }
    await syncMonitoredPackagesFromDb();
    await scanStatusBarNow();
  }

  @override
  Future<NotificationBridgeStatus> getStatus() async {
    if (!_isAndroid) return const NotificationBridgeStatus();
    try {
      final results = await Future.wait<bool>([
        _invokeBool('isNotificationAccessGranted'),
        _invokeBool('isListenerConnected'),
        _invokeBool('isIgnoringBatteryOptimizations', fallback: true),
        _invokeBool('hasPostNotificationPermission', fallback: true),
        _invokeBool('isKeepAliveEnabled'),
        _invokeBool('isKeepAliveRunning'),
      ]);
      return NotificationBridgeStatus(
        hasNotificationAccess: results[0],
        isListenerConnected: results[1],
        isIgnoringBatteryOptimizations: results[2],
        hasPostNotificationPermission: results[3],
        isKeepAliveEnabled: results[4],
        isKeepAliveRunning: results[5],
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
  Future<int> scanStatusBarNow() {
    if (!_isAndroid) return Future<int>.value(0);
    final active = _inFlightScan;
    if (active != null) return active;

    final future = _scanStatusBarNowImpl();
    _inFlightScan = future;
    return future.whenComplete(() {
      if (identical(_inFlightScan, future)) {
        _inFlightScan = null;
      }
    });
  }

  Future<int> _scanStatusBarNowImpl() async {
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
  ///
  /// Serialized via [_ingestQueue] so concurrent live pushes and status-bar
  /// catch-up scans never race on cross-package priority dedupe.
  Future<int> ingestJsonLines(List<String> jsonLines) {
    final run = _ingestQueue.then((_) => _ingestJsonLinesSerial(jsonLines));
    _ingestQueue = run.then((_) {}, onError: (_, _) {});
    return run;
  }

  Future<void> _ensureGenericAliasesPurged() async {
    if (_genericAliasesPurged) return;
    _genericAliasesPurged = true;
    try {
      final rows = await (db.select(db.merchantAliases)
            ..where((t) => t.deletedAt.isNull()))
          .get();
      final now = nowEpochMs();
      for (final row in rows) {
        if (NotificationParserV2.isGenericAliasPattern(row.rawPattern)) {
          await (db.update(db.merchantAliases)
                ..where((t) => t.uuid.equals(row.uuid)))
              .write(
            MerchantAliasesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
        }
      }
    } catch (_) {
      // Best-effort cleanup; never block notification ingestion or review.
    }
  }

  Future<int> _ingestJsonLinesSerial(List<String> jsonLines) async {
    await _ensureGenericAliasesPurged();
    final prefs = await preferencesRepo.load();
    final pkgRows = await providerRepo.watchPackages().first;
    final pkgByAndroidName = {
      for (final p in pkgRows)
        if (p.active) p.androidPackage: p,
    };
    final allMerchants = await merchantRepo.watchAll().first;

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
      String? resolvedMerchantUuid;
      if (!NotificationParserV2.isGenericAliasPattern(parsed.normalizedMerchant)) {
        final alias = await merchantRepo.resolveByRawPattern(
          parsed.normalizedMerchant,
        );
        resolvedMerchantUuid = alias?.merchantUuid;
      }
      if (resolvedMerchantUuid == null &&
          !NotificationParserV2.isGenericAliasPattern(parsed.merchantLabel)) {
        final normLabel =
            NotificationParserV2.normalizeMerchant(parsed.merchantLabel);
        final byName = allMerchants
            .where(
              (m) =>
                  !m.archived &&
                  NotificationParserV2.normalizeMerchant(m.name) == normLabel,
            )
            .firstOrNull;
        resolvedMerchantUuid = byName?.uuid;
      }

      final event = StagedEvent(
        uuid: newUuidV7(),
        receivedAt: raw.postTimeMillis,
        androidPackage: parsed.effectivePackage,
        rawTitle: raw.title.isEmpty ? parsed.merchantLabel : raw.title,
        rawBody: raw.primaryBody.isEmpty ? raw.combinedText : raw.primaryBody,
        parsedAmountMinor: parsed.amountMinor,
        parsedCurrency: parsed.currencyCode,
        resolvedProviderUuid: providerPkg?.providerUuid,
        resolvedMerchantUuid: resolvedMerchantUuid,
        dedupeHash: parsed.dedupeHash,
        notificationKey: raw.notificationKey,
        status: StagedEventStatus.pending,
      );

      final inserted = await stagedEventRepo.insertIfNew(event);
      if (inserted) {
        insertedCount++;
        final island = hyperIslandBridge;
        if (island != null && island.isSupported) {
          final pendingList =
              await stagedEventRepo.watchAll(status: StagedEventStatus.pending).first;
          final upperCode = parsed.currencyCode.toUpperCase();
          final ccySpec = switch (upperCode) {
            'PHP' => CurrencySpec.php,
            'USD' => CurrencySpec.usd,
            'JPY' => CurrencySpec.jpy,
            _ => CurrencySpec(code: upperCode, symbol: '$upperCode '),
          };
          final amountText = parsed.amountMinor > 0
              ? Money(parsed.amountMinor, ccySpec.code).format(ccySpec)
              : '';
          final isInflow = parsed.isIncome || parsed.isRefund;
          final signedChip = amountText.isEmpty
              ? parsed.merchantLabel
              : '${isInflow ? '+' : '-'}$amountText';
          final merchantTitle = parsed.merchantLabel.isNotEmpty
              ? parsed.merchantLabel
              : (raw.title.isNotEmpty ? raw.title : 'Captured Payment');
          await island.showCapturedPayment(
            title: amountText.isEmpty
                ? merchantTitle
                : '$merchantTitle · $signedChip',
            subtitle: raw.primaryBody.isNotEmpty
                ? raw.primaryBody
                : 'Tap Review to confirm or categorize',
            chipText: signedChip,
            pendingCount: pendingList.length,
            isInflow: isInflow,
            onlyAlertOnce: true,
          );
        }
      }
    }
    return insertedCount;
  }

  static int _roundingToleranceMinor(int amountMinor) {
    final pct = (amountMinor * 0.02).round();
    return pct > 500 ? pct : 500;
  }

  static String _fmtIsoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  ParsedNotificationV2? _parseStagedEvent(StagedEvent event) {
    return NotificationParserV2.parse(
      RawAndroidNotification(
        packageName: event.androidPackage,
        title: event.rawTitle,
        text: event.rawBody,
        postTimeMillis: event.receivedAt,
        notificationKey: event.notificationKey,
      ),
      defaultCurrencyCode: event.parsedCurrency ?? 'PHP',
    );
  }

  /// Extracts the cash/wallet movement (amount + direction + wallet UUID) of a
  /// posted ledger entry so e-wallet notifications can be matched apples-to-apples
  /// against receipts, collection payments, expenses, income, or transfers.
  ({int amountMinor, bool isInflow, String? accountUuid})? _entryCashMovement(
    EntryWithDetails detail,
    Map<String, LedgerAccount> accById,
    String currency,
  ) {
    var inflow = 0;
    var outflow = 0;
    String? inflowAcc;
    String? outflowAcc;

    for (final p in detail.postings) {
      if (p.currencyCode.toUpperCase() != currency) continue;
      final acc = accById[p.accountUuid];
      if (acc == null || acc.isSystem) continue;
      if (acc.nature == AccountNature.asset ||
          acc.nature == AccountNature.liability) {
        if (p.debitMinor > 0) {
          inflow += p.debitMinor;
          inflowAcc ??= acc.uuid;
        }
        if (p.creditMinor > 0) {
          outflow += p.creditMinor;
          outflowAcc ??= acc.uuid;
        }
      }
    }

    if (detail.entry.kind == EntryKind.transfer) {
      final amt = outflow > 0 ? outflow : inflow;
      if (amt <= 0) return null;
      return (amountMinor: amt, isInflow: false, accountUuid: outflowAcc ?? inflowAcc);
    }
    if (outflow > 0 && inflow == 0) {
      return (amountMinor: outflow, isInflow: false, accountUuid: outflowAcc);
    }
    if (inflow > 0 && outflow == 0) {
      return (amountMinor: inflow, isInflow: true, accountUuid: inflowAcc);
    }
    // Entries with no wallet/card movement (e.g. a receipt paid by someone
    // else -> DR Expense / CR SYS_AP) cannot correspond to your e-wallet alert.
    return null;
  }

  @override
  Future<List<StagedEventReceiptMatch>> findReceiptMatches(
    StagedEvent event,
  ) async {
    final amount = event.parsedAmountMinor;
    if (amount == null || amount <= 0) return const [];
    final currency = (event.parsedCurrency ?? 'PHP').toUpperCase();
    final tolerance = _roundingToleranceMinor(amount);
    final parsed = _parseStagedEvent(event);
    final alertIsIncome =
        (parsed?.isIncome ?? false) || (parsed?.isRefund ?? false);
    final alertIsTransfer = parsed?.isTransfer ?? false;

    final eventDate = DateTime.fromMillisecondsSinceEpoch(event.receivedAt);
    final start = eventDate.subtract(const Duration(days: 3));
    final end = eventDate.add(const Duration(days: 2));

    final accounts = await DriftAccountRepository(db).watchAll().first;
    final accById = {for (final a in accounts) a.uuid: a};
    final people = await DriftPersonRepository(db).watchAll().first;
    final personById = {for (final p in people) p.uuid: p};

    final feed = await ledgerRepo
        .watchActivityFeed(
          ActivityFilter(
            startDate: _fmtIsoDate(start),
            endDate: _fmtIsoDate(end),
          ),
        )
        .first;

    final prefs = await preferencesRepo.load();
    final activeCurrency = prefs.activeCurrencyCode.toUpperCase();
    final hasFxFallback = activeCurrency != currency;
    int? convertedActiveAmount;
    int? convertedTolerance;
    if (hasFxFallback) {
      final rate = CurrencyConverter.resolveRate(
        currency,
        activeCurrency,
        prefs.fxRates,
      );
      if (rate != null) {
        final currencies = await DriftCurrencyRepository(db).watchAll().first;
        convertedActiveAmount = CurrencyConverter.convertMinor(
          sourceMinor: amount,
          sourceSpec: CurrencyConverter.specForCode(currency, currencies),
          targetSpec: CurrencyConverter.specForCode(activeCurrency, currencies),
          rate: rate,
        );
        // Allow ±6% spread for bank/card foreign transaction markups.
        final fxTol = (convertedActiveAmount * 0.06).round();
        convertedTolerance = fxTol > 1500 ? fxTol : 1500;
      }
    }

    final matches = <StagedEventReceiptMatch>[];
    for (final detail in feed) {
      if (detail.entry.status != EntryStatus.posted ||
          detail.entry.reversedEntryUuid != null) {
        continue;
      }
      final kind = detail.entry.kind;
      if (kind != EntryKind.receipt &&
          kind != EntryKind.payment &&
          kind != EntryKind.expense &&
          kind != EntryKind.income &&
          kind != EntryKind.refund &&
          kind != EntryKind.transfer) {
        continue;
      }
      // Skip entries already linked to this exact notification.
      if (detail.entry.externalRef == 'notif:${event.uuid}') continue;

      var matchedCurrency = currency;
      var targetAmount = amount;
      var activeTolerance = tolerance;
      var movement = _entryCashMovement(detail, accById, currency);
      if ((movement == null || movement.amountMinor <= 0) &&
          convertedActiveAmount != null &&
          convertedTolerance != null) {
        movement = _entryCashMovement(detail, accById, activeCurrency);
        matchedCurrency = activeCurrency;
        targetAmount = convertedActiveAmount;
        activeTolerance = convertedTolerance;
      }
      if (movement == null || movement.amountMinor <= 0) continue;

      // Enforce direction compatibility except for receipts/transfers where
      // bank alert phrasing can occasionally be ambiguous.
      if (kind == EntryKind.payment ||
          kind == EntryKind.expense ||
          kind == EntryKind.income ||
          kind == EntryKind.refund) {
        if (!alertIsTransfer && movement.isInflow != alertIsIncome) {
          continue;
        }
      }

      final diff = targetAmount - movement.amountMinor;
      if (diff.abs() > activeTolerance) continue;

      String? personUuid;
      String? personName;
      if (kind == EntryKind.payment) {
        for (final p in detail.postings) {
          if (p.personUuid != null) {
            personUuid = p.personUuid;
            personName = personById[p.personUuid]?.name;
            break;
          }
        }
      }

      matches.add(
        StagedEventReceiptMatch(
          entryUuid: detail.entry.uuid,
          title: detail.entry.memo ??
              detail.merchantName ??
              (kind == EntryKind.payment
                  ? (personName != null
                      ? 'Collection · $personName'
                      : 'Collection Payment')
                  : kind == EntryKind.receipt
                      ? 'Split Receipt'
                      : kind == EntryKind.transfer
                          ? 'Wallet Transfer'
                          : kind == EntryKind.refund
                              ? 'Refund'
                              : 'Transaction'),
          date: detail.entry.date,
          amountMinor: movement.amountMinor,
          currencyCode: matchedCurrency,
          kind: kind,
          differenceMinor: diff,
          personUuid: personUuid,
          personName: personName,
          accountUuid: movement.accountUuid,
        ),
      );
    }

    int kindPriority(EntryKind k) => switch (k) {
          EntryKind.payment => 0,
          EntryKind.receipt => 1,
          EntryKind.transfer => 2,
          EntryKind.refund || EntryKind.expense || EntryKind.income => 3,
          _ => 4,
        };

    matches.sort((a, b) {
      final byDiff = a.differenceMinor.abs().compareTo(b.differenceMinor.abs());
      if (byDiff != 0) return byDiff;
      return kindPriority(a.kind).compareTo(kindPriority(b.kind));
    });
    return matches;
  }

  /// Returns the expense category UUID from the most recent posted non-reversal
  /// expense entry for [merchantUuid], so void-and-repost corrections take
  /// precedence over a stale `defaultExpenseAccountUuid`.
  Future<String?> _latestExpenseCategoryForMerchant(String merchantUuid) async {
    final recentEntries = await (db.select(db.entries)
          ..where(
            (t) =>
                t.merchantUuid.equals(merchantUuid) &
                t.status.equals(EntryStatus.posted.dbValue) &
                t.kind.equals(EntryKind.expense.dbValue) &
                t.deletedAt.isNull(),
          )
          ..orderBy([
            (t) => OrderingTerm.desc(t.date),
            (t) => OrderingTerm.desc(t.updatedAt),
          ])
          ..limit(8))
        .get();
    for (final entry in recentEntries) {
      if ((entry.memo ?? '').toLowerCase().startsWith('reversal')) continue;
      final postings = await (db.select(db.postings)
            ..where(
              (t) =>
                  t.entryUuid.equals(entry.uuid) &
                  t.debitMinor.isBiggerThanValue(0) &
                  t.deletedAt.isNull(),
            ))
          .get();
      for (final p in postings) {
        final acc = await (db.select(db.accounts)
              ..where(
                (t) =>
                    t.uuid.equals(p.accountUuid) &
                    t.nature.equals(AccountNature.expense.dbValue) &
                    t.archived.equals(false) &
                    t.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
        if (acc != null) return acc.uuid;
      }
    }
    return null;
  }

  @override
  Future<StagedEventReviewSuggestion> prepareStagedEventReview(
    StagedEvent event,
  ) async {
    await _ensureGenericAliasesPurged();
    final amount = event.parsedAmountMinor ?? 0;
    final currency = (event.parsedCurrency ?? 'PHP').toUpperCase();
    final parsed = _parseStagedEvent(event);
    final rawText = '${event.rawTitle} ${event.rawBody}';
    final rawHaystack = rawText.toLowerCase();

    final accounts = await DriftAccountRepository(db).watchAll().first;
    final expenseCategories = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.expense,
        )
        .toList();
    final matchedWallet = parsed == null
        ? null
        : NotificationParserV2.matchAccount(
            parsed: parsed,
            rawText: rawText,
            accounts: accounts,
            resolvedProviderUuid: event.resolvedProviderUuid,
          );

    // Resolve merchant (explicit resolvedMerchantUuid -> normalized merchant name).
    Merchant? resolvedMerchant;
    String? suggestedMerchantName = parsed?.merchantLabel;
    if (event.resolvedMerchantUuid != null) {
      resolvedMerchant = await merchantRepo.getByUuid(event.resolvedMerchantUuid!);
    }
    if (resolvedMerchant == null &&
        parsed != null &&
        !NotificationParserV2.isGenericAliasPattern(parsed.merchantLabel)) {
      final allMerchants = await merchantRepo.watchAll().first;
      final normLabel =
          NotificationParserV2.normalizeMerchant(parsed.merchantLabel);
      resolvedMerchant = allMerchants
          .where(
            (m) =>
                !m.archived &&
                NotificationParserV2.normalizeMerchant(m.name) == normLabel,
          )
          .firstOrNull;
    }

    String? suggestedCategoryUuid;
    if (resolvedMerchant != null) {
      suggestedMerchantName = resolvedMerchant.name;
      // Prefer the most recently posted category (captures manual corrections)
      // before falling back to `defaultExpenseAccountUuid`.
      final latestCat =
          await _latestExpenseCategoryForMerchant(resolvedMerchant.uuid);
      suggestedCategoryUuid =
          latestCat ?? resolvedMerchant.defaultExpenseAccountUuid;
    }

    // Multi-category override: GrabFood alerts should suggest Food & Dining
    // even when generic "Grab" defaults to Transport.
    if (rawHaystack.contains('grabfood')) {
      final foodCat = expenseCategories
          .where((c) => c.name.toLowerCase().contains('food'))
          .firstOrNull;
      if (foodCat != null) {
        suggestedCategoryUuid = foodCat.uuid;
      }
    }

    final alertIsRefund = parsed?.isRefund ?? false;

    // For refund alerts, look up a recent posted purchase (last 60 days)
    // matching the same merchant or exact amount so we can pre-fill the
    // original expense category and wallet/card automatically.
    String? refundMatchedWalletUuid;
    if (alertIsRefund && amount > 0) {
      final eventDate = DateTime.fromMillisecondsSinceEpoch(event.receivedAt);
      final recentPurchases = await ledgerRepo
          .watchActivityFeed(
            ActivityFilter(
              startDate: _fmtIsoDate(
                eventDate.subtract(const Duration(days: 60)),
              ),
              endDate: _fmtIsoDate(eventDate.add(const Duration(days: 1))),
              limit: 80,
            ),
          )
          .first;
      final accById = {for (final a in accounts) a.uuid: a};
      final normSuggested = NotificationParserV2.normalizeMerchant(
        suggestedMerchantName ?? '',
      );
      EntryWithDetails? bestOriginal;
      var bestOriginalScore = 0;
      for (final detail in recentPurchases) {
        if (detail.entry.status != EntryStatus.posted ||
            detail.entry.reversedEntryUuid != null) {
          continue;
        }
        if (detail.entry.kind != EntryKind.expense &&
            detail.entry.kind != EntryKind.receipt) {
          continue;
        }
        final movement = _entryCashMovement(detail, accById, currency);
        if (movement == null || movement.isInflow) continue;
        var score = 0;
        if (movement.amountMinor == amount) score += 50;
        if (resolvedMerchant != null &&
            detail.entry.merchantUuid == resolvedMerchant.uuid) {
          score += 40;
        } else if (normSuggested.length >= 3) {
          final hay = NotificationParserV2.normalizeMerchant(
            '${detail.entry.memo ?? ''} ${detail.merchantName ?? ''}',
          );
          if (hay.contains(normSuggested) ||
              (hay.length >= 3 && normSuggested.contains(hay))) {
            score += 35;
          }
        }
        if (matchedWallet != null && movement.accountUuid == matchedWallet.uuid) {
          score += 20;
        }
        if (score > bestOriginalScore) {
          bestOriginalScore = score;
          bestOriginal = detail;
        }
      }
      if (bestOriginal != null && bestOriginalScore >= 40) {
        final expPosting = bestOriginal.postings
            .where((p) {
              final acc = accById[p.accountUuid];
              return p.debitMinor > 0 &&
                  acc != null &&
                  !acc.isSystem &&
                  !acc.archived &&
                  acc.nature == AccountNature.expense &&
                  acc.taxTag == TaxTag.none;
            })
            .firstOrNull;
        if (expPosting != null) {
          suggestedCategoryUuid = expPosting.accountUuid;
        }
        if (matchedWallet == null) {
          final movement = _entryCashMovement(bestOriginal, accById, currency);
          refundMatchedWalletUuid = movement?.accountUuid;
        }
      }
    }

    // Fallback for unseen merchants: PH keyword category classifier.
    if (suggestedCategoryUuid == null && !(parsed?.isIncome ?? false)) {
      final guessedCat = NotificationParserV2.suggestExpenseCategory(
        merchantLabel: suggestedMerchantName ?? '',
        rawText: rawText,
        expenseCategories: expenseCategories,
      );
      suggestedCategoryUuid = guessedCat?.uuid;
    }

    final existingMatches = await findReceiptMatches(event);

    // Score non-self people for a Collection suggestion using:
    // 1. Saved `person_channels` (senderAlias / accountNumber)
    // 2. Person name (or initialed name like "L. G") match in notification text
    // 3. Open AR/AP balance closeness within rounding tolerance
    final personRepo = DriftPersonRepository(db);
    final peopleBalances =
        await ledgerRepo.watchPeopleBalances(currencyCode: currency).first;
    final balByPerson = {
      for (final b in peopleBalances) b.person.uuid: b.netMinor,
    };
    final allPeople = (await personRepo.watchAll().first)
        .where((p) => !p.isSelf && !p.archived)
        .toList();
    final channelRows = await (db.select(db.personChannels)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    final channelsByPerson = <String, List<PersonChannelRow>>{};
    for (final ch in channelRows) {
      channelsByPerson.putIfAbsent(ch.personUuid, () => []).add(ch);
    }

    final alertIsIncome = parsed?.isIncome ?? false;
    final tolerance = amount > 0 ? _roundingToleranceMinor(amount) : 0;

    Person? bestPerson;
    var bestScore = 0;
    int? bestPersonBal;

    for (final person in allPeople) {
      var score = 0;
      final bal = balByPerson[person.uuid] ?? 0;

      // Channel alias / account number match
      final channels = channelsByPerson[person.uuid] ?? const [];
      for (final ch in channels) {
        final alias = ch.senderAlias?.trim().toLowerCase() ?? '';
        final acctNum = ch.accountNumber.trim().toLowerCase();
        if (alias.length >= 3 && rawHaystack.contains(alias)) {
          score += 60;
        }
        if (acctNum.length >= 4 && rawHaystack.contains(acctNum)) {
          score += 50;
        }
      }

      // Person name match
      final nameLower = person.name.trim().toLowerCase();
      if (nameLower.length >= 3 && rawHaystack.contains(nameLower)) {
        score += 45;
      } else {
        final tokens = nameLower
            .split(RegExp(r'\s+'))
            .where((t) => t.length >= 3)
            .toList();
        if (tokens.isNotEmpty && tokens.any(rawHaystack.contains)) {
          score += 25;
        }
      }

      // Open balance match in matching direction (positive = owes me, negative = I owe)
      final directionMatches =
          (alertIsIncome && bal > 0) || (!alertIsIncome && bal < 0);
      if (amount > 0 && directionMatches) {
        final diff = (bal.abs() - amount).abs();
        var balanceMatched = false;
        if (diff == 0) {
          score += 50;
          balanceMatched = true;
        } else if (diff <= tolerance) {
          score += 40;
          balanceMatched = true;
        } else {
          // Also check individual open split postings for this person.
          final openItems =
              await ledgerRepo.watchOpenReceivablesForPerson(person.uuid).first;
          final matchingOpen = openItems.any(
            (o) =>
                o.isReceivable == alertIsIncome &&
                (o.remainingMinor - amount).abs() <= tolerance,
          );
          if (matchingOpen) {
            score += 38;
            balanceMatched = true;
          }
        }
        // Initialed sender cue (e.g. "L. G" for "Lance") when open balance matches.
        if (balanceMatched && nameLower.isNotEmpty) {
          final firstInitial = nameLower[0];
          final initialPattern = RegExp(
            '\\b${RegExp.escape(firstInitial)}\\.?\\s+[a-z]\\.?\\b',
            caseSensitive: false,
          );
          if (initialPattern.hasMatch(rawHaystack)) {
            score += 25;
          }
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestPerson = person;
        bestPersonBal = bal;
      }
    }

    // Wallet-to-wallet transfer & Credit Card payment suggestions.
    final assetWallets = accounts
        .where(
          (a) => !a.isSystem && !a.archived && a.nature == AccountNature.asset,
        )
        .toList();
    final liabilityCards = accounts
        .where(
          (a) =>
              !a.isSystem && !a.archived && a.nature == AccountNature.liability,
        )
        .toList();

    String? suggestedWalletUuid =
        matchedWallet?.uuid ?? refundMatchedWalletUuid;
    String? suggestedToWalletUuid;
    List<CreditDueSettlementCandidate> candidateScheduleDues = const [];
    CreditDueSettlementCandidate? defaultSelectedScheduleDue;
    if (parsed?.isCardPayment == true &&
        assetWallets.isNotEmpty &&
        liabilityCards.isNotEmpty) {
      LedgerAccount? targetCard;
      // Dynamically match any active liability account by normalized name or
      // well-known BNPL merchant alias (longest match wins so "Maya Easy
      // Credit" beats "Maya").
      final sortedLiabilities = List<LedgerAccount>.of(liabilityCards)
        ..sort((a, b) => b.name.length.compareTo(a.name.length));
      for (final c in sortedLiabilities) {
        final lowerName = c.name.trim().toLowerCase();
        if (lowerName.length >= 3 && rawHaystack.contains(lowerName)) {
          targetCard = c;
          break;
        }
      }
      if (targetCard == null && rawHaystack.contains('lazada')) {
        targetCard = sortedLiabilities
            .where((c) => c.name.toLowerCase().contains('lazpaylater'))
            .firstOrNull;
      }
      targetCard ??= (matchedWallet != null &&
              matchedWallet.nature == AccountNature.liability)
          ? matchedWallet
          : (liabilityCards
                  .where(
                    (c) =>
                        c.providerUuid != null &&
                        c.providerUuid == event.resolvedProviderUuid &&
                        !c.name.toLowerCase().contains('easy credit') &&
                        !c.name.toLowerCase().contains('personal loan'),
                  )
                  .firstOrNull ??
              liabilityCards
                  .where(
                    (c) =>
                        c.providerUuid != null &&
                        c.providerUuid == event.resolvedProviderUuid,
                  )
                  .firstOrNull ??
              liabilityCards.firstOrNull);

      LedgerAccount? fromWallet;
      if (matchedWallet != null &&
          matchedWallet.nature == AccountNature.asset) {
        fromWallet = matchedWallet;
      } else {
        final providerAssets = assetWallets
            .where(
              (w) =>
                  w.providerUuid != null &&
                  (w.providerUuid == event.resolvedProviderUuid ||
                      w.providerUuid == targetCard?.providerUuid),
            )
            .toList();
        fromWallet = providerAssets
                .where((w) => w.name.toLowerCase().contains('wallet'))
                .firstOrNull ??
            providerAssets.firstOrNull ??
            assetWallets.firstOrNull;
      }
      suggestedWalletUuid = fromWallet?.uuid;
      suggestedToWalletUuid = targetCard?.uuid;

      if (targetCard != null) {
        final groups = await DriftAccountGroupRepository(db).watchAll().first;
        final groupById = {for (final g in groups) g.uuid: g};
        final schedRepo = DriftScheduleRepository(db);
        final schedList = await schedRepo.watchAll().first;
        final occList = await schedRepo.watchAllOccurrences().first;
        final duesResult = CreditPaymentReconciler.findCandidateDuesForLiability(
          liability: targetCard,
          allAccounts: accounts,
          groupById: groupById,
          schedules: schedList,
          occurrences: occList,
          paymentAmountMinor: amount,
        );
        candidateScheduleDues = duesResult.candidates;
        defaultSelectedScheduleDue = duesResult.defaultSelected;
      }
    } else if (parsed?.isTransfer == true && assetWallets.length >= 2) {
      final pair = NotificationParserV2.resolveTransferAccounts(
        parsed: parsed!,
        rawText: rawText,
        matchedWallet: matchedWallet,
        assetWallets: assetWallets,
        resolvedProviderUuid: event.resolvedProviderUuid,
      );
      suggestedWalletUuid = pair.from?.uuid ?? suggestedWalletUuid;
      suggestedToWalletUuid = pair.to?.uuid;
    }

    StagedEventActionKind suggestedAction;
    if (alertIsRefund) {
      suggestedAction = StagedEventActionKind.refund;
    } else if (parsed?.isCardPayment == true &&
        assetWallets.isNotEmpty &&
        liabilityCards.isNotEmpty) {
      suggestedAction = StagedEventActionKind.cardPayment;
    } else if (bestPerson != null && bestScore >= 38) {
      suggestedAction = StagedEventActionKind.collection;
    } else if (parsed?.isTransfer == true &&
        (matchedWallet == null || matchedWallet.nature == AccountNature.asset)) {
      suggestedAction = StagedEventActionKind.transfer;
    } else if (alertIsIncome) {
      suggestedAction = StagedEventActionKind.income;
    } else {
      suggestedAction = StagedEventActionKind.expense;
    }

    return StagedEventReviewSuggestion(
      suggestedAction: suggestedAction,
      collectionIsReceiving: alertIsIncome,
      suggestedWalletUuid: suggestedWalletUuid,
      suggestedToWalletUuid: suggestedToWalletUuid,
      suggestedCategoryUuid: suggestedCategoryUuid,
      suggestedMerchantName: suggestedMerchantName,
      suggestedPersonUuid: bestScore >= 25 ? bestPerson?.uuid : null,
      suggestedPersonName: bestScore >= 25 ? bestPerson?.name : null,
      suggestedPersonBalanceMinor: bestScore >= 25 ? bestPersonBal : null,
      existingEntryMatches: existingMatches,
      candidateScheduleDues: candidateScheduleDues,
      defaultSelectedScheduleDue: defaultSelectedScheduleDue,
    );
  }

  @override
  Future<List<CollectionAlertConflict>> findCollectionAlertConflicts({
    required String personUuid,
    required int expectedAmountMinor,
    required bool isReceiving,
    required String currencyCode,
  }) async {
    if (expectedAmountMinor <= 0) return const [];
    final currency = currencyCode.toUpperCase();
    final tolerance = _roundingToleranceMinor(expectedAmountMinor);
    final now = DateTime.now();
    final pendingCutoffMs =
        now.subtract(const Duration(days: 5)).millisecondsSinceEpoch;

    final accounts = await DriftAccountRepository(db).watchAll().first;
    final accById = {for (final a in accounts) a.uuid: a};

    final personRepo = DriftPersonRepository(db);
    final person = await personRepo.getByUuid(personUuid);
    final channelRows = await (db.select(db.personChannels)
          ..where(
            (t) => t.personUuid.equals(personUuid) & t.deletedAt.isNull(),
          ))
        .get();

    bool textMentionsPerson(String text) {
      final lower = text.toLowerCase();
      if (person != null) {
        final nameLower = person.name.trim().toLowerCase();
        if (nameLower.length >= 3 && lower.contains(nameLower)) return true;
        final tokens = nameLower
            .split(RegExp(r'\s+'))
            .where((t) => t.length >= 3);
        if (tokens.any(lower.contains)) return true;
      }
      for (final ch in channelRows) {
        final alias = ch.senderAlias?.trim().toLowerCase() ?? '';
        if (alias.length >= 3 && lower.contains(alias)) return true;
        final acctNum = ch.accountNumber.trim().toLowerCase();
        if (acctNum.length >= 4 && lower.contains(acctNum)) return true;
      }
      return false;
    }

    final conflicts = <CollectionAlertConflict>[];

    // Check A: Pending e-wallet alerts (not yet confirmed)
    final pendingEvents =
        await stagedEventRepo.watchAll(status: StagedEventStatus.pending).first;
    for (final ev in pendingEvents) {
      if (ev.receivedAt < pendingCutoffMs) continue;
      final amt = ev.parsedAmountMinor;
      if (amt == null || amt <= 0) continue;
      final evCcy = (ev.parsedCurrency ?? 'PHP').toUpperCase();
      if (evCcy != currency) continue;

      final parsed = _parseStagedEvent(ev);
      if (parsed != null &&
          (parsed.isRefund ||
              (!parsed.isTransfer && parsed.isIncome != isReceiving))) {
        continue;
      }
      final diff = (amt - expectedAmountMinor).abs();
      final mentions = textMentionsPerson('${ev.rawTitle} ${ev.rawBody}');
      if (diff > tolerance && !mentions) continue;

      final matchedWallet = parsed == null
          ? null
          : NotificationParserV2.matchAccount(
              parsed: parsed,
              rawText: '${ev.rawTitle} ${ev.rawBody}',
              accounts: accounts,
              resolvedProviderUuid: ev.resolvedProviderUuid,
            );
      final dt = DateTime.fromMillisecondsSinceEpoch(ev.receivedAt);

      conflicts.add(
        CollectionAlertConflict(
          pendingEvent: ev,
          alertAmountMinor: amt,
          currencyCode: evCcy,
          suggestedAccountUuid: matchedWallet?.uuid,
          title: ev.rawTitle,
          subtitle: ev.rawBody,
          date: _fmtIsoDate(dt),
        ),
      );
    }

    // Check B: Recently confirmed `notif:*` Expense/Income entries (last 3 days)
    final startIso = _fmtIsoDate(now.subtract(const Duration(days: 3)));
    final endIso = _fmtIsoDate(now.add(const Duration(days: 1)));
    final recentFeed = await ledgerRepo
        .watchActivityFeed(
          ActivityFilter(startDate: startIso, endDate: endIso),
        )
        .first;
    final confirmedStaged = await stagedEventRepo
        .watchAll(status: StagedEventStatus.confirmed)
        .first;
    final stagedByLinkedEntry = {
      for (final s in confirmedStaged)
        if (s.linkedEntryUuid != null) s.linkedEntryUuid!: s,
    };

    for (final detail in recentFeed) {
      if (detail.entry.status != EntryStatus.posted ||
          detail.entry.reversedEntryUuid != null) {
        continue;
      }
      final ext = detail.entry.externalRef ?? '';
      if (!ext.startsWith('notif:')) continue;
      final kind = detail.entry.kind;
      if (kind != EntryKind.expense && kind != EntryKind.income) continue;

      final movement = _entryCashMovement(detail, accById, currency);
      if (movement == null || movement.amountMinor <= 0) continue;
      if (movement.isInflow != isReceiving) continue;

      final diff = (movement.amountMinor - expectedAmountMinor).abs();
      final mentions = textMentionsPerson(
        '${detail.entry.memo ?? ''} ${detail.merchantName ?? ''}',
      );
      if (diff > tolerance && !mentions) continue;

      final stagedUuid = stagedByLinkedEntry[detail.entry.uuid]?.uuid ??
          (ext.length > 6 ? ext.substring(6) : null);

      conflicts.add(
        CollectionAlertConflict(
          confirmedAlertEntry: detail,
          confirmedStagedEventUuid: stagedUuid,
          alertAmountMinor: movement.amountMinor,
          currencyCode: currency,
          suggestedAccountUuid: movement.accountUuid,
          title: detail.entry.memo ?? detail.merchantName ?? 'Confirmed Alert',
          subtitle: 'Already logged via notification on ${detail.entry.date}',
          date: detail.entry.date,
        ),
      );
    }

    conflicts.sort((a, b) {
      // Pending alerts first, then closest amount match
      if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
      final dA = (a.alertAmountMinor - expectedAmountMinor).abs();
      final dB = (b.alertAmountMinor - expectedAmountMinor).abs();
      return dA.compareTo(dB);
    });
    return conflicts;
  }

  Future<void> _learnPersonSenderAlias({
    required String personUuid,
    required StagedEvent event,
  }) async {
    final providerUuid = event.resolvedProviderUuid;
    if (providerUuid == null || providerUuid.isEmpty) return;
    final parsed = _parseStagedEvent(event);
    final rawLabel = (parsed?.merchantLabel ?? event.rawTitle).trim();
    if (rawLabel.length < 3) return;
    final lower = rawLabel.toLowerCase();
    // Skip generic bank/e-wallet app titles so we don't pollute aliases.
    const generic = {
      'maya',
      'paymaya',
      'gcash',
      'bpi',
      'bdo',
      'seabank',
      'gotyme',
      'unionbank',
      'google wallet',
      'money received',
      'payment successful',
      'transfer successful',
    };
    if (generic.contains(lower)) return;

    final existing = await (db.select(db.personChannels)
          ..where(
            (t) =>
                t.personUuid.equals(personUuid) &
                t.deletedAt.isNull(),
          ))
        .get();
    final alreadyHas = existing.any(
      (c) => (c.senderAlias?.trim().toLowerCase() ?? '') == lower,
    );
    if (alreadyHas) return;

    await DriftPersonRepository(db).upsertChannel(
      PersonChannel(
        uuid: newUuidV7(),
        personUuid: personUuid,
        providerUuid: providerUuid,
        accountNumber: '',
        accountName: rawLabel,
        senderAlias: rawLabel,
        sync: SyncMeta(updatedAt: nowEpochMs()),
      ),
    );
  }

  @override
  Future<String> settleCollectionFromConflict({
    required CollectionAlertConflict conflict,
    required String date,
    required String personUuid,
    required String accountUuid,
    required int amountMinor,
    required String currencyCode,
    required bool isReceiving,
    int roundingWriteOffMinor = 0,
    String? targetPostingUuid,
    String? memo,
  }) async {
    if (conflict.pendingEvent != null) {
      final ev = conflict.pendingEvent!;
      final entryUuid = await ledgerRepo.postFriendPayment(
        date: date,
        personUuid: personUuid,
        accountUuid: accountUuid,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        isReceivingFromFriend: isReceiving,
        roundingWriteOffMinor: roundingWriteOffMinor,
        targetPostingUuid: targetPostingUuid,
        memo: memo,
        externalRef: 'notif:${ev.uuid}',
      );
      await stagedEventRepo.updateStatus(
        ev.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: entryUuid,
      );
      await _learnPersonSenderAlias(personUuid: personUuid, event: ev);
      return entryUuid;
    }

    if (conflict.confirmedAlertEntry != null) {
      final existingEntry = conflict.confirmedAlertEntry!.entry;
      // Atomically void the duplicate Expense/Income alert entry, then post
      // the single Collection payment with exact wallet amount + rounding.
      await ledgerRepo.voidAndRepost(existingEntry.uuid);
      final newEntryUuid = await ledgerRepo.postFriendPayment(
        date: date,
        personUuid: personUuid,
        accountUuid: accountUuid,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        isReceivingFromFriend: isReceiving,
        roundingWriteOffMinor: roundingWriteOffMinor,
        targetPostingUuid: targetPostingUuid,
        memo: memo,
        externalRef: existingEntry.externalRef,
      );
      if (conflict.confirmedStagedEventUuid != null) {
        await stagedEventRepo.updateStatus(
          conflict.confirmedStagedEventUuid!,
          StagedEventStatus.confirmed,
          linkedEntryUuid: newEntryUuid,
        );
      }
      return newEntryUuid;
    }

    return ledgerRepo.postFriendPayment(
      date: date,
      personUuid: personUuid,
      accountUuid: accountUuid,
      amountMinor: amountMinor,
      currencyCode: currencyCode,
      isReceivingFromFriend: isReceiving,
      roundingWriteOffMinor: roundingWriteOffMinor,
      targetPostingUuid: targetPostingUuid,
      memo: memo,
    );
  }

  @override
  Future<String> confirmStagedEvent({
    required StagedEvent event,
    String? expenseOrIncomeAccountUuid,
    String? paymentAccountUuid,
    String? transferToAccountUuid,
    String? merchantName,
    String? memo,
    int? overrideAmountMinor,
    String? overrideCurrencyCode,
    bool isIncome = false,
    bool isRefund = false,
    bool isTransfer = false,
    bool isCardPayment = false,
    int cardPaymentInterestMinor = 0,
    String? cardPaymentInterestAccountUuid,
    CreditDueSettlementSelection? dueSettlement,
    bool isCollection = false,
    bool collectionIsReceiving = true,
    String? collectionPersonUuid,
    int collectionRoundingWriteOffMinor = 0,
    String? linkToExistingEntryUuid,
    bool syncMatchedEntryAmount = false,
  }) async {
    // One-tap reconciliation link to an existing entry (zero duplicates!).
    if (linkToExistingEntryUuid != null && linkToExistingEntryUuid.isNotEmpty) {
      var finalLinkedUuid = linkToExistingEntryUuid;
      final alertAmount = overrideAmountMinor ?? (event.parsedAmountMinor ?? 0);

      if (syncMatchedEntryAmount && alertAmount > 0) {
        final existing =
            await ledgerRepo.watchEntryDetails(linkToExistingEntryUuid).first;
        if (existing != null &&
            existing.entry.status == EntryStatus.posted &&
            existing.entry.kind == EntryKind.payment) {
          final accounts = await DriftAccountRepository(db).watchAll().first;
          final accById = {for (final a in accounts) a.uuid: a};
          final currency =
              (overrideCurrencyCode ?? event.parsedCurrency ?? 'PHP')
                  .toUpperCase();
          final movement = _entryCashMovement(existing, accById, currency);

          // Locate AR/AP settled total & person from the existing payment.
          String? personUuid;
          var oldSettledTotal = 0;
          for (final p in existing.postings) {
            if (p.personUuid != null) {
              personUuid = p.personUuid;
              oldSettledTotal = p.creditMinor > 0 ? p.creditMinor : p.debitMinor;
              break;
            }
          }

          if (movement != null &&
              movement.accountUuid != null &&
              personUuid != null &&
              oldSettledTotal > 0 &&
              movement.amountMinor != alertAmount) {
            final newRounding = oldSettledTotal - alertAmount;
            await ledgerRepo.voidAndRepost(linkToExistingEntryUuid);
            finalLinkedUuid = await ledgerRepo.postFriendPayment(
              date: existing.entry.date,
              personUuid: personUuid,
              accountUuid: movement.accountUuid!,
              amountMinor: alertAmount,
              currencyCode: currency,
              isReceivingFromFriend: movement.isInflow,
              roundingWriteOffMinor: newRounding,
              memo: existing.entry.memo,
              externalRef: 'notif:${event.uuid}',
            );
            await _learnPersonSenderAlias(
              personUuid: personUuid,
              event: event,
            );
          }
        }
      }

      await stagedEventRepo.updateStatus(
        event.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: finalLinkedUuid,
      );
      return finalLinkedUuid;
    }

    final amount = overrideAmountMinor ?? (event.parsedAmountMinor ?? 0);
    if (amount <= 0) {
      throw const InvalidPostingException('Notification has no valid amount.');
    }
    final currency =
        (overrideCurrencyCode ?? event.parsedCurrency ?? 'PHP').toUpperCase();
    final d = DateTime.fromMillisecondsSinceEpoch(event.receivedAt);
    final dateIso = _fmtIsoDate(d);

    String? merchantUuid = event.resolvedMerchantUuid;
    final cleanMerchant = (merchantName ?? event.rawTitle).trim();
    final effectiveMemo =
        (memo != null && memo.trim().isNotEmpty) ? memo.trim() : cleanMerchant;

    // Collection settlement (reimbursements / friends AR & AP)
    if (isCollection) {
      if (collectionPersonUuid == null ||
          collectionPersonUuid.isEmpty ||
          paymentAccountUuid == null ||
          paymentAccountUuid.isEmpty) {
        throw const InvalidPostingException(
          'Select both a person and a wallet for a collection.',
        );
      }
      final entryUuid = await ledgerRepo.postFriendPayment(
        date: dateIso,
        personUuid: collectionPersonUuid,
        accountUuid: paymentAccountUuid,
        amountMinor: amount,
        currencyCode: currency,
        isReceivingFromFriend: collectionIsReceiving,
        roundingWriteOffMinor: collectionRoundingWriteOffMinor,
        memo: effectiveMemo.isEmpty
            ? (collectionIsReceiving ? 'Collection received' : 'Collection paid')
            : effectiveMemo,
        externalRef: 'notif:${event.uuid}',
      );
      await stagedEventRepo.updateStatus(
        event.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: entryUuid,
      );
      await _learnPersonSenderAlias(
        personUuid: collectionPersonUuid,
        event: event,
      );
      return entryUuid;
    }

    // Credit card payment (Asset wallet -> Liability card transfer).
    if (isCardPayment) {
      if (paymentAccountUuid == null ||
          transferToAccountUuid == null ||
          paymentAccountUuid == transferToAccountUuid) {
        throw const InvalidPostingException(
          'Select both a wallet to pay from and a credit card to pay.',
        );
      }
      final accountRepo = DriftAccountRepository(db);
      final fromAcc = await accountRepo.getByUuid(paymentAccountUuid);
      final toAcc = await accountRepo.getByUuid(transferToAccountUuid);
      if (fromAcc == null ||
          toAcc == null ||
          fromAcc.nature != AccountNature.asset ||
          toAcc.nature != AccountNature.liability) {
        throw const InvalidPostingException(
          'Card payments must be from an asset wallet to a credit card / liability.',
        );
      }
      if (cardPaymentInterestMinor < 0 || cardPaymentInterestMinor >= amount) {
        throw const InvalidPostingException(
          'Interest/fee portion must be less than the total payment amount.',
        );
      }
      final principalMinor = amount - cardPaymentInterestMinor;
      final entryUuid = await ledgerRepo.postCardPayment(
        date: dateIso,
        fromAccountUuid: paymentAccountUuid,
        cardAccountUuid: transferToAccountUuid,
        principalMinor: principalMinor,
        interestFeeMinor: cardPaymentInterestMinor,
        interestExpenseAccountUuid: cardPaymentInterestAccountUuid,
        currencyCode: currency,
        memo: effectiveMemo.isEmpty
            ? 'Payment to ${toAcc.name}'
            : effectiveMemo,
        externalRef: 'notif:${event.uuid}',
      );
      if (dueSettlement != null) {
        final schedRepo = DriftScheduleRepository(db);
        final cadenceRepo = DriftScheduleCadenceRepository(db);
        final schedList = await schedRepo.watchAll().first;
        final occList = await schedRepo.watchAllOccurrences().first;
        final cadenceList = await cadenceRepo.watchAll().first;
        await CreditPaymentReconciler.applyOccurrenceSettlement(
          scheduleRepo: schedRepo,
          schedules: schedList,
          occurrences: occList,
          cadences: cadenceList,
          selection: dueSettlement,
          entryUuid: entryUuid,
          paidTotalMinor: amount,
          paidDate: dateIso,
          currencyCode: currency,
        );
      }
      await stagedEventRepo.updateStatus(
        event.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: entryUuid,
      );
      return entryUuid;
    }

    // Wallet-to-wallet transfer ONLY (explicitly rejects credit cards / liabilities)
    if (isTransfer) {
      if (paymentAccountUuid == null ||
          transferToAccountUuid == null ||
          paymentAccountUuid == transferToAccountUuid) {
        throw const InvalidPostingException(
          'Select two different wallets for a transfer.',
        );
      }
      final accountRepo = DriftAccountRepository(db);
      final fromAcc = await accountRepo.getByUuid(paymentAccountUuid);
      final toAcc = await accountRepo.getByUuid(transferToAccountUuid);
      if (fromAcc == null ||
          toAcc == null ||
          fromAcc.nature != AccountNature.asset ||
          toAcc.nature != AccountNature.asset) {
        throw const InvalidPostingException(
          'Transfers are only for wallet-to-wallet movements, not credit card payments.',
        );
      }
      final entryUuid = await ledgerRepo.postTransfer(
        date: dateIso,
        fromAccountUuid: paymentAccountUuid,
        toAccountUuid: transferToAccountUuid,
        amountMinor: amount,
        currencyCode: currency,
        memo: effectiveMemo.isEmpty ? 'Wallet Transfer' : effectiveMemo,
        externalRef: 'notif:${event.uuid}',
      );
      await stagedEventRepo.updateStatus(
        event.uuid,
        StagedEventStatus.confirmed,
        linkedEntryUuid: entryUuid,
      );
      return entryUuid;
    }

    // Learn merchant alias STRICTLY on user Confirm for Expense / Money In!
    if (cleanMerchant.isNotEmpty) {
      final existingMerchants = await merchantRepo.watchAll().first;
      final matchedMerchant = existingMerchants
          .where((m) => m.name.toLowerCase() == cleanMerchant.toLowerCase())
          .firstOrNull;
      if (matchedMerchant != null) {
        merchantUuid = matchedMerchant.uuid;
        // Keep the merchant's default expense category synced to the user's
        // latest confirmed choice (so corrections stick on future alerts).
        if (!isIncome &&
            expenseOrIncomeAccountUuid != null &&
            matchedMerchant.defaultExpenseAccountUuid !=
                expenseOrIncomeAccountUuid) {
          await merchantRepo.upsert(
            matchedMerchant.copyWith(
              defaultExpenseAccountUuid: expenseOrIncomeAccountUuid,
              sync: matchedMerchant.sync.copyWith(updatedAt: nowEpochMs()),
            ),
          );
        }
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

      // Learn from the parsed merchant label (or confirmed merchant name),
      // NEVER from generic notification titles like "Maya" or "Transaction".
      final parsedForLearn = _parseStagedEvent(event);
      final candidatePatterns = <String>{
        if (parsedForLearn != null &&
            !NotificationParserV2.isGenericAliasPattern(
              parsedForLearn.normalizedMerchant,
            ))
          parsedForLearn.normalizedMerchant,
        if (!NotificationParserV2.isGenericAliasPattern(cleanMerchant))
          NotificationParserV2.normalizeMerchant(cleanMerchant),
      };
      for (final rawPattern in candidatePatterns) {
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
    if (isRefund) {
      if (paymentAccountUuid == null || expenseOrIncomeAccountUuid == null) {
        throw const InvalidPostingException(
          'Select both refund destination wallet/card and original expense category.',
        );
      }
      entryUuid = await ledgerRepo.postEntry(
        EntryDraft(
          date: dateIso,
          kind: EntryKind.refund,
          merchantUuid: merchantUuid,
          memo: effectiveMemo.isEmpty ? 'Refund' : effectiveMemo,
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
          memo: effectiveMemo.isEmpty ? 'Money Received' : effectiveMemo,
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
        memo: effectiveMemo.isEmpty ? 'Expense' : effectiveMemo,
        externalRef: 'notif:${event.uuid}',
      );
    }

    await stagedEventRepo.updateStatus(
      event.uuid,
      StagedEventStatus.confirmed,
      linkedEntryUuid: entryUuid,
    );
    await _syncCapturedPaymentIslandAfterReview();
    return entryUuid;
  }

  @override
  Future<void> ignoreStagedEvent(String uuid) async {
    // Strictly never writes to `merchant_aliases` on Ignore.
    await stagedEventRepo.updateStatus(uuid, StagedEventStatus.ignored);
    await _syncCapturedPaymentIslandAfterReview();
  }

  Future<void> _syncCapturedPaymentIslandAfterReview() async {
    final island = hyperIslandBridge;
    if (island == null || !island.isSupported) return;
    final remaining =
        await stagedEventRepo.watchAll(status: StagedEventStatus.pending).first;
    if (remaining.isEmpty) {
      await island.dismissCapturedPayment();
    }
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
