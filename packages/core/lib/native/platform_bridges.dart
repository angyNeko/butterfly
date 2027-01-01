// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:typed_data';

import 'package:riverpod/riverpod.dart';

import '../cards/credit_payment_reconciler.dart';
import '../models/derived_models.dart';
import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../models/payslip_models.dart';

// ---------------------------------------------------------------------------
// Backup, Restore, Ledger CSV Export & Legacy v3 Importer Bridge
// ---------------------------------------------------------------------------

/// Per-wallet comparison between legacy JSON backup live balance and imported
/// Drift double-entry derived balance.
class AccountBalanceDiff {
  final String accountName;
  final String currencyCode;
  final bool isLiability;
  final int legacyExpectedMinor;
  final int driftDerivedMinor;

  const AccountBalanceDiff({
    required this.accountName,
    required this.currencyCode,
    required this.isLiability,
    required this.legacyExpectedMinor,
    required this.driftDerivedMinor,
  });

  int get diffMinor => driftDerivedMinor - legacyExpectedMinor;
  bool get matches => diffMinor == 0;
}

/// Summary & automated verification report produced after importing a legacy
/// Butterfly (Schema v1/v2/v3) JSON backup into Drift v4.
class V3ImportReport {
  final int schemaVersion;
  final DateTime? exportedAt;
  final int peopleImported;
  final int categoriesImported;
  final int accountsImported;
  final int receiptsImported;
  final int receiptItemsImported;
  final int settlementsImported;
  final int transactionsImported;
  final int installmentsImported;
  final int recurringImported;
  final int merchantAliasesImported;

  final int skippedIgnoredTxns;
  final int skippedPendingTxns;
  final int skippedDedupedTxns;
  final int skippedPreAnchorTxns;
  final int skippedBudgets;

  final int unbalancedEntryCount;
  final List<AccountBalanceDiff> balanceDiffs;
  final List<String> notes;

  const V3ImportReport({
    required this.schemaVersion,
    required this.exportedAt,
    required this.peopleImported,
    required this.categoriesImported,
    required this.accountsImported,
    required this.receiptsImported,
    required this.receiptItemsImported,
    required this.settlementsImported,
    required this.transactionsImported,
    required this.installmentsImported,
    required this.recurringImported,
    required this.merchantAliasesImported,
    required this.skippedIgnoredTxns,
    required this.skippedPendingTxns,
    required this.skippedDedupedTxns,
    required this.skippedPreAnchorTxns,
    required this.skippedBudgets,
    required this.unbalancedEntryCount,
    required this.balanceDiffs,
    this.notes = const [],
  });

  bool get allBalancesMatch => balanceDiffs.every((d) => d.matches);
  bool get isLedgerBalanced => unbalancedEntryCount == 0;
}

/// Metadata describing the single rolling pre-update automatic SQLite backup.
class AutoBackupInfo {
  final String fileName;
  final String locationLabel;
  final int sizeBytes;
  final int updatedAtEpochMs;
  final String? fromVersion;
  final String? targetVersion;
  final bool skippedAsUnchanged;

  const AutoBackupInfo({
    required this.fileName,
    required this.locationLabel,
    required this.sizeBytes,
    required this.updatedAtEpochMs,
    this.fromVersion,
    this.targetVersion,
    this.skippedAsUnchanged = false,
  });
}

/// Pure-Dart bridge for native SAF SQLite backups, CSV export, and v3 JSON import.
abstract class BackupBridge {
  /// Opens the platform document picker for a Butterfly v3 JSON backup, imports
  /// it atomically into Drift, and returns the verification report (or `null`
  /// if cancelled).
  Future<V3ImportReport?> pickAndImportV3Backup({
    bool importHistoricalPreAnchor = false,
  });

  /// Exports a clean app-private SQLite backup via Android SAF (excluding
  /// `gemini_api_key` and local-only `staged_events`). Returns saved filename
  /// or `null` if cancelled.
  Future<String?> exportV4Backup();

  /// Picks a `.sqlite` backup via Android SAF, validates schema & foreign keys,
  /// and atomically restores all synced tables without touching local secrets.
  /// Returns `true` if restored, `false` if cancelled.
  Future<bool> restoreV4Backup();

  /// Exports all posted double-entry ledger lines to an RFC-4180 CSV file via
  /// Android SAF. Returns saved filename or `null` if cancelled.
  Future<String?> exportLedgerCsv();

  /// Saves/exports an arbitrary binary file (such as a `.xlsx` workbook) via
  /// the platform's file save/export flow (Android SAF or browser download on
  /// Web). Returns the saved filename or `null` if cancelled.
  Future<String?> saveBinaryFile({
    required Uint8List bytes,
    required String suggestedName,
    required String mimeType,
  });

  /// Creates or updates the single rolling pre-update SQLite backup without
  /// creating duplicate files. Skips rewriting if an identical snapshot already
  /// exists on disk.
  Future<AutoBackupInfo?> createPreUpdateAutoBackup({
    String? currentVersion,
    String? targetVersion,
  });

  /// Returns metadata about the latest pre-update auto-backup if one currently
  /// exists on disk, or `null` otherwise.
  Future<AutoBackupInfo?> getLatestAutoBackupInfo();

  /// Atomically restores the latest pre-update auto-backup into the live
  /// database without touching local secrets. Returns `true` if restored.
  Future<bool> restoreLatestAutoBackup();
}

class UnsupportedBackupBridge implements BackupBridge {
  const UnsupportedBackupBridge();

  @override
  Future<V3ImportReport?> pickAndImportV3Backup({
    bool importHistoricalPreAnchor = false,
  }) =>
      Future.error(
        UnsupportedError('Backup import is only available on Android.'),
      );

  @override
  Future<String?> exportV4Backup() => Future.error(
        UnsupportedError('SQLite backup export is only available on Android.'),
      );

  @override
  Future<bool> restoreV4Backup() => Future.error(
        UnsupportedError('SQLite backup restore is only available on Android.'),
      );

  @override
  Future<String?> exportLedgerCsv() => Future.error(
        UnsupportedError('CSV export is only available on Android.'),
      );

  @override
  Future<String?> saveBinaryFile({
    required Uint8List bytes,
    required String suggestedName,
    required String mimeType,
  }) =>
      Future.error(
        UnsupportedError('File export is not supported on this platform.'),
      );

  @override
  Future<AutoBackupInfo?> createPreUpdateAutoBackup({
    String? currentVersion,
    String? targetVersion,
  }) async =>
      null;

  @override
  Future<AutoBackupInfo?> getLatestAutoBackupInfo() async => null;

  @override
  Future<bool> restoreLatestAutoBackup() => Future.error(
        UnsupportedError(
          'Auto-backup restore is only available on Android.',
        ),
      );
}

final backupBridgeProvider = Provider<BackupBridge>(
  (ref) => const UnsupportedBackupBridge(),
);

// ---------------------------------------------------------------------------
// Gemini OCR & Shared Receipt Image Bridge
// ---------------------------------------------------------------------------

class OcrReceiptLine {
  final String name;
  final int unitPriceMinor;
  final double qty;
  final List<String> components;

  const OcrReceiptLine({
    required this.name,
    required this.unitPriceMinor,
    this.qty = 1.0,
    this.components = const [],
  });
}

class OcrReceiptResult {
  final String? storeName;
  final String? dateIso;
  final String? currencyCode;
  final String? categoryHint;
  final String? receiptNumber;
  final int? totalDueMinor;
  final String? modelUsed;
  final String? attachmentRelativePath;
  final String? attachmentSha256;
  final String? attachmentMimeType;
  final List<OcrReceiptLine> items;

  const OcrReceiptResult({
    this.storeName,
    this.dateIso,
    this.currencyCode,
    this.categoryHint,
    this.receiptNumber,
    this.totalDueMinor,
    this.modelUsed,
    this.attachmentRelativePath,
    this.attachmentSha256,
    this.attachmentMimeType,
    required this.items,
  });

  /// Human-readable label for [modelUsed].
  String? get modelDisplayName => formatAiModelDisplayName(modelUsed);

  /// Sum of `(unitPriceMinor * qty)` across all parsed items.
  int get itemsTotalMinor => items.fold<int>(
        0,
        (sum, item) => sum + (item.unitPriceMinor * item.qty).round(),
      );

  /// Absolute difference between [itemsTotalMinor] and [totalDueMinor],
  /// or `null` when the model did not report a positive receipt total.
  int? get totalDiscrepancyMinor {
    final expected = totalDueMinor;
    if (expected == null || expected <= 0) return null;
    return (itemsTotalMinor - expected).abs();
  }

  /// Returns `true` when [totalDueMinor] is known (> 0) and matches
  /// [itemsTotalMinor] within [toleranceMinor] (default ±0.50).
  bool matchesReportedTotal({int toleranceMinor = 50}) {
    final diff = totalDiscrepancyMinor;
    return diff != null && diff <= toleranceMinor;
  }
}

/// Maps internal AI model identifiers to user-friendly display labels.
String? formatAiModelDisplayName(String? modelId) {
  if (modelId == null || modelId.trim().isEmpty) return null;
  return switch (modelId.trim()) {
    'aicore-gemini-nano' => 'On-Device AI Core (Gemini Nano)',
    'aicore:stable:full' => 'On-Device AI Core (Stable · Full)',
    'aicore:stable:fast' => 'On-Device AI Core (Stable · Fast)',
    'aicore:preview:full' => 'On-Device AI Core (Preview · Full)',
    'aicore:preview:fast' => 'On-Device AI Core (Preview · Fast)',
    'gemini-3.5-flash-lite' => 'Gemini 3.5 Flash-Lite',
    'gemini-4-hydrogen' => 'Gemini 4 Hydrogen',
    final other => other,
  };
}

/// Availability state of on-device Android AI Core (Gemini Nano).
enum AiCoreAvailability {
  available,
  downloadable,
  downloading,
  unavailable,
  unsupported,
}

/// Snapshot of Butterfly's AI engine readiness across on-device & cloud models.
class AiEngineStatus {
  final AiCoreAvailability aiCore;
  final bool hasCloudApiKey;
  final String? aiCoreDetail;
  final List<String> activeChainLabels;

  const AiEngineStatus({
    required this.aiCore,
    required this.hasCloudApiKey,
    this.aiCoreDetail,
    this.activeChainLabels = const [],
  });

  bool get isAiCoreReady => aiCore == AiCoreAvailability.available;
  bool get canScan => isAiCoreReady || hasCloudApiKey;
}

abstract class OcrBridge {
  Future<bool> hasApiKey();
  Future<void> saveApiKey(String apiKey);
  Future<void> clearApiKey();

  /// Per-provider API key storage (backed by secure storage, never SQLite).
  Future<bool> hasProviderApiKey(String providerUuid);
  Future<void> saveProviderApiKey(String providerUuid, String apiKey);
  Future<void> clearProviderApiKey(String providerUuid);

  /// Refreshes the local AI model catalog from AICore and cloud providers.
  /// When [force] is `false`, cloud providers synced within 24h are skipped.
  Future<void> syncCatalog({bool force = false, String? providerUuid});

  /// Downloads a specific AICore model profile (e.g. `aicore:preview:fast`).
  Future<void> downloadAiCoreModel(String modelId);

  /// Checks both on-device AI Core readiness and cloud Gemini API key presence.
  Future<AiEngineStatus> checkEngineStatus();

  /// Triggers an on-device AI Core model download if downloadable and returns
  /// the updated engine status.
  Future<AiEngineStatus> prepareAiCore();

  /// Runs general text generation through the configured AI pipeline.
  Future<String?> generateText(
    String prompt, {
    String? systemInstruction,
  });

  /// Launches camera or gallery picker, stores the image safely under
  /// app-private `attachments/<sha256>.<ext>`, and runs the configured AI OCR.
  /// Returns `null` if user cancelled image selection.
  Future<OcrReceiptResult?> scanReceipt({
    required bool fromCamera,
    void Function(String status)? onProgress,
  });

  /// Stores and parses an already-available local image file (e.g. Android Share).
  Future<OcrReceiptResult?> parseReceiptImagePath(
    String imagePath, {
    void Function(String status)? onProgress,
  });

  /// Launches camera or gallery picker to capture a payslip photo/screenshot
  /// and extracts structured earnings, deductions, allowances, net pay, and
  /// employer YTD totals through the configured AI OCR pipeline.
  /// Returns `null` if user cancelled image selection.
  Future<OcrPayslipResult?> scanPayslip({
    required bool fromCamera,
    void Function(String status)? onProgress,
  });

  /// Stores and parses an already-available local payslip image file.
  Future<OcrPayslipResult?> parsePayslipImagePath(
    String imagePath, {
    void Function(String status)? onProgress,
  });
}

class UnsupportedOcrBridge implements OcrBridge {
  const UnsupportedOcrBridge();

  @override
  Future<bool> hasApiKey() async => false;

  @override
  Future<void> saveApiKey(String apiKey) async {}

  @override
  Future<void> clearApiKey() async {}

  @override
  Future<bool> hasProviderApiKey(String providerUuid) async => false;

  @override
  Future<void> saveProviderApiKey(String providerUuid, String apiKey) async {}

  @override
  Future<void> clearProviderApiKey(String providerUuid) async {}

  @override
  Future<void> syncCatalog({bool force = false, String? providerUuid}) async {}

  @override
  Future<void> downloadAiCoreModel(String modelId) async {}

  @override
  Future<AiEngineStatus> checkEngineStatus() async => const AiEngineStatus(
        aiCore: AiCoreAvailability.unsupported,
        hasCloudApiKey: false,
        aiCoreDetail: 'On-device AI Core is only available on Android.',
      );

  @override
  Future<AiEngineStatus> prepareAiCore() => checkEngineStatus();

  @override
  Future<String?> generateText(
    String prompt, {
    String? systemInstruction,
  }) =>
      Future.error(
        UnsupportedError('AI text generation is only available on mobile.'),
      );

  @override
  Future<OcrReceiptResult?> scanReceipt({
    required bool fromCamera,
    void Function(String status)? onProgress,
  }) =>
      Future.error(
        UnsupportedError('Receipt scanner is only available on mobile.'),
      );

  @override
  Future<OcrReceiptResult?> parseReceiptImagePath(
    String imagePath, {
    void Function(String status)? onProgress,
  }) =>
      Future.error(
        UnsupportedError('Receipt scanner is only available on mobile.'),
      );

  @override
  Future<OcrPayslipResult?> scanPayslip({
    required bool fromCamera,
    void Function(String status)? onProgress,
  }) =>
      Future.error(
        UnsupportedError('Payslip scanner is only available on mobile.'),
      );

  @override
  Future<OcrPayslipResult?> parsePayslipImagePath(
    String imagePath, {
    void Function(String status)? onProgress,
  }) =>
      Future.error(
        UnsupportedError('Payslip scanner is only available on mobile.'),
      );
}

final ocrBridgeProvider = Provider<OcrBridge>(
  (ref) => const UnsupportedOcrBridge(),
);

// ---------------------------------------------------------------------------
// Android Notification Capture & Staged Events Bridge (`auto` flavor only)
// ---------------------------------------------------------------------------

class NotificationBridgeStatus {
  final bool hasNotificationAccess;
  final bool isListenerConnected;
  final bool isIgnoringBatteryOptimizations;
  final bool hasPostNotificationPermission;
  final bool isKeepAliveEnabled;
  final bool isKeepAliveRunning;

  const NotificationBridgeStatus({
    this.hasNotificationAccess = false,
    this.isListenerConnected = false,
    this.isIgnoringBatteryOptimizations = true,
    this.hasPostNotificationPermission = true,
    this.isKeepAliveEnabled = false,
    this.isKeepAliveRunning = false,
  });
}

/// Action mode offered when reviewing a captured bank/e-wallet notification.
enum StagedEventActionKind {
  expense,
  income,
  refund,
  collection,
  transfer,
  cardPayment,
}

/// Candidate existing entry (split receipt, collection payment, expense,
/// income, or transfer) that matches a staged notification by amount & date
/// for one-tap linking without double-counting.
class StagedEventReceiptMatch {
  final String entryUuid;
  final String title;
  final String date;
  final int amountMinor;
  final String currencyCode;
  final EntryKind kind;

  /// `alertAmountMinor - entryAmountMinor` (0 if exact match; non-zero when
  /// the e-wallet transfer was rounded vs. the split/payment entry).
  final int differenceMinor;
  final String? personUuid;
  final String? personName;
  final String? accountUuid;

  const StagedEventReceiptMatch({
    required this.entryUuid,
    required this.title,
    required this.date,
    required this.amountMinor,
    required this.currencyCode,
    this.kind = EntryKind.receipt,
    this.differenceMinor = 0,
    this.personUuid,
    this.personName,
    this.accountUuid,
  });
}

/// Pre-computed smart suggestions for reviewing a captured notification.
class StagedEventReviewSuggestion {
  final StagedEventActionKind suggestedAction;
  final bool collectionIsReceiving;
  final String? suggestedWalletUuid;
  final String? suggestedToWalletUuid;
  final String? suggestedCategoryUuid;
  final String? suggestedMerchantName;
  final String? suggestedPersonUuid;
  final String? suggestedPersonName;

  /// Signed person balance (`> 0` = owes you, `< 0` = you owe them).
  final int? suggestedPersonBalanceMinor;
  final List<StagedEventReceiptMatch> existingEntryMatches;

  /// Open `Bills & Dues` items matching the suggested liability account when
  /// reviewing a `cardPayment` alert.
  final List<CreditDueSettlementCandidate> candidateScheduleDues;

  /// Default pre-selected due (`null` = "Balance payment only", e.g. for
  /// revolving credit card statement payments without a matching installment).
  final CreditDueSettlementCandidate? defaultSelectedScheduleDue;

  const StagedEventReviewSuggestion({
    this.suggestedAction = StagedEventActionKind.expense,
    this.collectionIsReceiving = true,
    this.suggestedWalletUuid,
    this.suggestedToWalletUuid,
    this.suggestedCategoryUuid,
    this.suggestedMerchantName,
    this.suggestedPersonUuid,
    this.suggestedPersonName,
    this.suggestedPersonBalanceMinor,
    this.existingEntryMatches = const [],
    this.candidateScheduleDues = const [],
    this.defaultSelectedScheduleDue,
  });
}

/// Candidate pending e-wallet alert or recently confirmed `notif:*` ledger
/// entry that overlaps with a Collection payment being recorded in People,
/// preventing accidental double-logging (even with small rounding diffs).
class CollectionAlertConflict {
  final StagedEvent? pendingEvent;
  final EntryWithDetails? confirmedAlertEntry;
  final String? confirmedStagedEventUuid;
  final int alertAmountMinor;
  final String currencyCode;
  final String? suggestedAccountUuid;
  final String title;
  final String subtitle;
  final String date;

  const CollectionAlertConflict({
    this.pendingEvent,
    this.confirmedAlertEntry,
    this.confirmedStagedEventUuid,
    required this.alertAmountMinor,
    required this.currencyCode,
    this.suggestedAccountUuid,
    required this.title,
    required this.subtitle,
    required this.date,
  });

  bool get isPending => pendingEvent != null;
  bool get isAlreadyConfirmed => confirmedAlertEntry != null;
}

abstract class NotificationCaptureBridgeContract {
  Future<NotificationBridgeStatus> getStatus();
  Future<void> openNotificationAccessSettings();
  Future<void> requestIgnoreBatteryOptimizations();
  Future<void> openAutostartSettings();
  Future<bool> requestPostNotificationPermission();
  Future<bool> setKeepAliveEnabled(bool enabled);

  /// Syncs active `provider_packages` from Drift down to Android native prefs.
  Future<void> syncMonitoredPackagesFromDb();

  /// Scans active status-bar notifications + drains background inbox into
  /// `staged_events`. Returns number of newly captured items.
  Future<int> scanStatusBarNow();

  /// Debug-only helper: posts a real status-bar test notification.
  Future<bool> postTestNotification();

  /// Finds matching posted receipts/payments/entries by amount & date window
  /// for one-tap reconciliation linking without duplicate postings.
  Future<List<StagedEventReceiptMatch>> findReceiptMatches(StagedEvent event);

  /// Computes smart defaults (matched wallet, action mode, collection person,
  /// category, and potential duplicate entries) before opening the review sheet.
  Future<StagedEventReviewSuggestion> prepareStagedEventReview(
    StagedEvent event,
  );

  /// Finds pending e-wallet alerts or recently confirmed `notif:*` entries that
  /// may correspond to a Collection settlement being logged from People.
  Future<List<CollectionAlertConflict>> findCollectionAlertConflicts({
    required String personUuid,
    required int expectedAmountMinor,
    required bool isReceiving,
    required String currencyCode,
  });

  /// Resolves a [CollectionAlertConflict] cleanly: either consumes a pending
  /// staged event alongside posting the Collection payment, or atomically
  /// voids-and-replaces a previously confirmed duplicate alert entry.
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
  });

  /// Confirms a staged notification: either links it to an existing entry
  /// (`linkToExistingEntryUuid`) with zero duplicate postings (optionally
  /// syncing a rounded payment amount via [syncMatchedEntryAmount]), OR posts
  /// a new balanced Expense / Money In / Refund / Collection / Transfer / Card
  /// Payment.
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
  });

  /// Marks a staged notification as ignored (never writes to `merchant_aliases`).
  Future<void> ignoreStagedEvent(String uuid);
}

class UnsupportedNotificationCaptureBridge
    implements NotificationCaptureBridgeContract {
  const UnsupportedNotificationCaptureBridge();

  @override
  Future<NotificationBridgeStatus> getStatus() async =>
      const NotificationBridgeStatus();

  @override
  Future<void> openNotificationAccessSettings() async {}

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}

  @override
  Future<void> openAutostartSettings() async {}

  @override
  Future<bool> requestPostNotificationPermission() async => false;

  @override
  Future<bool> setKeepAliveEnabled(bool enabled) async => false;

  @override
  Future<void> syncMonitoredPackagesFromDb() async {}

  @override
  Future<int> scanStatusBarNow() async => 0;

  @override
  Future<bool> postTestNotification() async => false;

  @override
  Future<List<StagedEventReceiptMatch>> findReceiptMatches(
    StagedEvent event,
  ) async =>
      const [];

  @override
  Future<StagedEventReviewSuggestion> prepareStagedEventReview(
    StagedEvent event,
  ) async =>
      const StagedEventReviewSuggestion();

  @override
  Future<List<CollectionAlertConflict>> findCollectionAlertConflicts({
    required String personUuid,
    required int expectedAmountMinor,
    required bool isReceiving,
    required String currencyCode,
  }) async =>
      const [];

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
  }) =>
      Future.error(
        UnsupportedError('Notification capture is only available in Auto flavor.'),
      );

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
  }) =>
      Future.error(
        UnsupportedError('Notification capture is only available in Auto flavor.'),
      );

  @override
  Future<void> ignoreStagedEvent(String uuid) async {}
}

final notificationCaptureBridgeProvider =
    Provider<NotificationCaptureBridgeContract>(
  (ref) => const UnsupportedNotificationCaptureBridge(),
);

// ---------------------------------------------------------------------------
// GitHub Releases OTA Update Bridge
// ---------------------------------------------------------------------------

class OtaCheckSummary {
  final String currentVersion;
  final String? latestVersion;
  final String? releaseNotes;
  final String? downloadUrl;
  final String? apkName;
  final int? apkSizeBytes;
  final String? sha256Hex;
  final String? checksumsUrl;
  final bool updateAvailable;

  const OtaCheckSummary({
    required this.currentVersion,
    this.latestVersion,
    this.releaseNotes,
    this.downloadUrl,
    this.apkName,
    this.apkSizeBytes,
    this.sha256Hex,
    this.checksumsUrl,
    this.updateAvailable = false,
  });
}

abstract class OtaUpdateBridge {
  Future<OtaCheckSummary> checkForUpdate();
  Future<bool> downloadAndInstall(
    OtaCheckSummary summary, {
    void Function(double progress)? onProgress,
    void Function(String status)? onStatus,
  });
}

class UnsupportedOtaUpdateBridge implements OtaUpdateBridge {
  const UnsupportedOtaUpdateBridge();

  @override
  Future<OtaCheckSummary> checkForUpdate() async => const OtaCheckSummary(
        currentVersion: 'web',
        updateAvailable: false,
      );

  @override
  Future<bool> downloadAndInstall(
    OtaCheckSummary summary, {
    void Function(double progress)? onProgress,
    void Function(String status)? onStatus,
  }) async =>
      false;
}

final otaUpdateBridgeProvider = Provider<OtaUpdateBridge>(
  (ref) => const UnsupportedOtaUpdateBridge(),
);

// ---------------------------------------------------------------------------
// Foreign Exchange (FX) Rate Lookup Bridge
// ---------------------------------------------------------------------------

class FxRatesFetchResult {
  final bool success;
  final String baseCurrency;

  /// Map of `'FOREIGN->BASE'` pairs (e.g. `'USD->PHP': 58.52`).
  final Map<String, double> rates;
  final int fetchedAtEpochMs;
  final String? source;
  final String? error;

  const FxRatesFetchResult({
    required this.success,
    required this.baseCurrency,
    this.rates = const {},
    this.fetchedAtEpochMs = 0,
    this.source,
    this.error,
  });
}

abstract class FxRateBridgeContract {
  /// Fetches live FX rates converted into [baseCurrency] (e.g. `'PHP'`) and
  /// caches them in local preferences so offline conversions stay up to date.
  Future<FxRatesFetchResult> fetchLatestRates({required String baseCurrency});
}

class UnsupportedFxRateBridge implements FxRateBridgeContract {
  const UnsupportedFxRateBridge();

  @override
  Future<FxRatesFetchResult> fetchLatestRates({
    required String baseCurrency,
  }) async =>
      FxRatesFetchResult(
        success: false,
        baseCurrency: baseCurrency.toUpperCase(),
        error: 'Live FX rate lookup is unavailable on this platform.',
      );
}

final fxRateBridgeProvider = Provider<FxRateBridgeContract>(
  (ref) => const UnsupportedFxRateBridge(),
);

// ---------------------------------------------------------------------------
// Wallet QR Picker & Collection Receipt PNG Share Bridge
// ---------------------------------------------------------------------------

/// Image picked by the user for a wallet's receiving QR code.
class PickedQrImage {
  final String base64Data;
  final String mimeType;
  final int byteLength;

  /// Optional decoded raw QR string (e.g. EMVCo / QR Ph payload) extracted
  /// on-device from the image, if present.
  final String? decodedPayload;

  const PickedQrImage({
    required this.base64Data,
    required this.mimeType,
    required this.byteLength,
    this.decodedPayload,
  });
}

/// Pure-Dart bridge for picking wallet QR images and sharing rendered
/// collection receipt PNGs across Android (native share sheet) and Web
/// (HTML file input + browser download).
abstract class MediaShareBridge {
  /// Opens the platform image picker (gallery or camera on mobile, file picker
  /// on web) and returns a compressed base64 image payload, or `null` if
  /// cancelled.
  Future<PickedQrImage?> pickQrImage({bool fromCamera = false});

  /// Attempts to decode a QR code payload (such as an EMVCo / QR Ph string)
  /// directly from raw PNG/JPEG image bytes on-device. Returns `null` if no
  /// QR code is found or if decoding is unavailable on this platform.
  Future<String?> decodeQrFromImageBytes(Uint8List imageBytes);

  /// Optional platform-native re-encoding/downscaling for cropped QR images
  /// (e.g. converting a large cropped RGBA PNG to a compact JPEG). Returns the
  /// smaller encoded bytes, or `null` to keep the original PNG bytes.
  Future<Uint8List?> compressQrImageBytes(
    Uint8List imageBytes, {
    int maxDimension = 440,
    int quality = 85,
  }) async =>
      null;

  /// Shares or downloads a rendered PNG receipt image (e.g. via Android's
  /// `ACTION_SEND` chooser or browser download on Web).
  Future<void> sharePngImage({
    required Uint8List pngBytes,
    required String fileName,
    String? text,
    String? subject,
  });
}

class UnsupportedMediaShareBridge implements MediaShareBridge {
  const UnsupportedMediaShareBridge();

  @override
  Future<PickedQrImage?> pickQrImage({bool fromCamera = false}) =>
      Future.error(
        UnsupportedError('QR image upload is unavailable on this platform.'),
      );

  @override
  Future<String?> decodeQrFromImageBytes(Uint8List imageBytes) async => null;

  @override
  Future<Uint8List?> compressQrImageBytes(
    Uint8List imageBytes, {
    int maxDimension = 440,
    int quality = 85,
  }) async =>
      null;

  @override
  Future<void> sharePngImage({
    required Uint8List pngBytes,
    required String fileName,
    String? text,
    String? subject,
  }) =>
      Future.error(
        UnsupportedError('Receipt sharing is unavailable on this platform.'),
      );
}

final mediaShareBridgeProvider = Provider<MediaShareBridge>(
  (ref) => const UnsupportedMediaShareBridge(),
);

// ---------------------------------------------------------------------------
// Xiaomi HyperIsland & Android 16/17 Live Updates Bridge
// ---------------------------------------------------------------------------

enum HyperIslandDailySpendMode {
  off('off'),
  flash('flash'),
  persistent('persistent');

  final String wireValue;
  const HyperIslandDailySpendMode(this.wireValue);

  static HyperIslandDailySpendMode fromWire(String? raw) {
    return switch (raw) {
      'off' => HyperIslandDailySpendMode.off,
      'persistent' => HyperIslandDailySpendMode.persistent,
      _ => HyperIslandDailySpendMode.flash,
    };
  }
}

class HyperIslandStatus {
  final bool enabled;
  final bool capturedPaymentEnabled;
  final bool progressTasksEnabled;
  final HyperIslandDailySpendMode dailySpendMode;
  final bool hasPostNotificationPermission;
  final bool canPostPromotedNotifications;
  final bool isHyperOsIslandDevice;
  final String hyperOsVersion;
  final int focusProtocol;
  final bool? xiaomiFocusAllowed;
  final int androidSdkInt;

  const HyperIslandStatus({
    this.enabled = false,
    this.capturedPaymentEnabled = true,
    this.progressTasksEnabled = true,
    this.dailySpendMode = HyperIslandDailySpendMode.flash,
    this.hasPostNotificationPermission = false,
    this.canPostPromotedNotifications = false,
    this.isHyperOsIslandDevice = false,
    this.hyperOsVersion = '',
    this.focusProtocol = 0,
    this.xiaomiFocusAllowed,
    this.androidSdkInt = 0,
  });

  bool get isLivePromotionActive =>
      canPostPromotedNotifications || xiaomiFocusAllowed == true;
}

class HyperIslandTestResult {
  final bool posted;
  final bool canPostPromotedNotifications;
  final bool? xiaomiFocusAllowed;
  final String? reason;

  const HyperIslandTestResult({
    required this.posted,
    this.canPostPromotedNotifications = false,
    this.xiaomiFocusAllowed,
    this.reason,
  });
}

abstract class HyperIslandBridgeContract {
  bool get isSupported;

  Future<HyperIslandStatus> getStatus();

  Future<HyperIslandStatus> updateConfig({
    bool? enabled,
    bool? capturedPaymentEnabled,
    bool? progressTasksEnabled,
    HyperIslandDailySpendMode? dailySpendMode,
  });

  Future<void> openSystemSettings();

  Future<bool> requestNotificationPermission();

  Future<bool> showCapturedPayment({
    required String title,
    required String subtitle,
    required String chipText,
    int pendingCount = 1,
    bool isInflow = false,
    bool onlyAlertOnce = true,
  });

  Future<void> dismissCapturedPayment();

  Future<bool> showTaskProgress({
    required String taskKey,
    required String title,
    required String subtitle,
    int? progressPercent,
    bool isCompleted = false,
    bool isError = false,
    String openAction = 'open_home',
  });

  Future<void> dismissTaskProgress();

  Future<HyperIslandTestResult> showTestPreview();

  Future<void> cancelAll();
}

class UnsupportedHyperIslandBridge implements HyperIslandBridgeContract {
  const UnsupportedHyperIslandBridge();

  @override
  bool get isSupported => false;

  @override
  Future<HyperIslandStatus> getStatus() async => const HyperIslandStatus();

  @override
  Future<HyperIslandStatus> updateConfig({
    bool? enabled,
    bool? capturedPaymentEnabled,
    bool? progressTasksEnabled,
    HyperIslandDailySpendMode? dailySpendMode,
  }) async =>
      const HyperIslandStatus();

  @override
  Future<void> openSystemSettings() async {}

  @override
  Future<bool> requestNotificationPermission() async => false;

  @override
  Future<bool> showCapturedPayment({
    required String title,
    required String subtitle,
    required String chipText,
    int pendingCount = 1,
    bool isInflow = false,
    bool onlyAlertOnce = true,
  }) async =>
      false;

  @override
  Future<void> dismissCapturedPayment() async {}

  @override
  Future<bool> showTaskProgress({
    required String taskKey,
    required String title,
    required String subtitle,
    int? progressPercent,
    bool isCompleted = false,
    bool isError = false,
    String openAction = 'open_home',
  }) async =>
      false;

  @override
  Future<void> dismissTaskProgress() async {}

  @override
  Future<HyperIslandTestResult> showTestPreview() async =>
      const HyperIslandTestResult(
        posted: false,
        reason: 'HyperIsland is only available on Android.',
      );

  @override
  Future<void> cancelAll() async {}
}

final hyperIslandBridgeProvider = Provider<HyperIslandBridgeContract>(
  (ref) => const UnsupportedHyperIslandBridge(),
);

