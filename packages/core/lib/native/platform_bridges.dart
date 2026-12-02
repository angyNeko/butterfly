// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/ledger_models.dart';

// ---------------------------------------------------------------------------
// Backup, Restore, Ledger CSV Export & Legacy v3 Importer Bridge
// ---------------------------------------------------------------------------

/// Per-wallet comparison between legacy v1.0.3 live balance and imported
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

/// Summary & automated verification report produced after importing a Butterfly
/// v1.0.3 (Schema v1/v2/v3) JSON backup into Drift v4.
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
    this.modelUsed,
    this.attachmentRelativePath,
    this.attachmentSha256,
    this.attachmentMimeType,
    required this.items,
  });
}

abstract class OcrBridge {
  Future<bool> hasApiKey();
  Future<void> saveApiKey(String apiKey);
  Future<void> clearApiKey();

  /// Launches camera or gallery picker, stores the image safely under
  /// app-private `attachments/<sha256>.<ext>`, and runs Gemini OCR.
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
  Future<OcrReceiptResult?> scanReceipt({
    required bool fromCamera,
    void Function(String status)? onProgress,
  }) =>
      Future.error(UnsupportedError('Receipt scanner is only available on mobile.'));

  @override
  Future<OcrReceiptResult?> parseReceiptImagePath(
    String imagePath, {
    void Function(String status)? onProgress,
  }) =>
      Future.error(UnsupportedError('Receipt scanner is only available on mobile.'));
}

final ocrBridgeProvider = Provider<OcrBridge>(
  (ref) => const UnsupportedOcrBridge(),
);

// ---------------------------------------------------------------------------
// Android Notification Capture & Staged Events Bridge (`auto` flavor only)
// ---------------------------------------------------------------------------

class NotificationBridgeStatus {
  final bool hasNotificationAccess;
  final bool isIgnoringBatteryOptimizations;
  final bool hasPostNotificationPermission;
  final bool isKeepAliveEnabled;
  final bool isKeepAliveRunning;

  const NotificationBridgeStatus({
    this.hasNotificationAccess = false,
    this.isIgnoringBatteryOptimizations = true,
    this.hasPostNotificationPermission = true,
    this.isKeepAliveEnabled = false,
    this.isKeepAliveRunning = false,
  });
}

/// Candidate existing entry (usually a split receipt) that matches a staged
/// notification by amount & date for one-tap link without double-counting.
class StagedEventReceiptMatch {
  final String entryUuid;
  final String title;
  final String date;
  final int amountMinor;
  final String currencyCode;

  const StagedEventReceiptMatch({
    required this.entryUuid,
    required this.title,
    required this.date,
    required this.amountMinor,
    required this.currencyCode,
  });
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

  /// Finds matching posted receipts/entries by amount & date window for
  /// one-tap reconciliation linking.
  Future<List<StagedEventReceiptMatch>> findReceiptMatches(StagedEvent event);

  /// Confirms a staged notification: either links it to an existing receipt
  /// (`linkToExistingEntryUuid`) with zero duplicate postings, OR posts a new
  /// balanced entry and learns the merchant alias strictly on Confirm.
  Future<String> confirmStagedEvent({
    required StagedEvent event,
    String? expenseOrIncomeAccountUuid,
    String? paymentAccountUuid,
    String? transferToAccountUuid,
    String? merchantName,
    bool isIncome = false,
    bool isTransfer = false,
    String? linkToExistingEntryUuid,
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
  Future<String> confirmStagedEvent({
    required StagedEvent event,
    String? expenseOrIncomeAccountUuid,
    String? paymentAccountUuid,
    String? transferToAccountUuid,
    String? merchantName,
    bool isIncome = false,
    bool isTransfer = false,
    String? linkToExistingEntryUuid,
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
  final bool updateAvailable;

  const OtaCheckSummary({
    required this.currentVersion,
    this.latestVersion,
    this.releaseNotes,
    this.downloadUrl,
    this.apkName,
    this.apkSizeBytes,
    this.updateAvailable = false,
  });
}

abstract class OtaUpdateBridge {
  Future<OtaCheckSummary> checkForUpdate();
  Future<bool> downloadAndInstall(
    OtaCheckSummary summary, {
    void Function(double progress)? onProgress,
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
  }) async =>
      false;
}

final otaUpdateBridgeProvider = Provider<OtaUpdateBridge>(
  (ref) => const UnsupportedOtaUpdateBridge(),
);
