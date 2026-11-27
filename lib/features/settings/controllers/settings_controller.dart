import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;

import '../../../core/config/app_storage.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/services/data_transfer_service.dart';
import '../../../core/services/ota_update_service.dart';
import '../../../core/theme/theme_controller.dart';
import '../models/settings_state.dart';

class SettingsController extends Notifier<SettingsState> {
  static const _apiKeySetting = 'gemini_api_key';
  static const _currencySetting = 'default_currency';

  @override
  SettingsState build() {
    loadSettings();
    return const SettingsState();
  }

  Future<void> loadSettings() async {
    final db = ref.read(dbProvider);
    final savedKey = await db.getSetting(_apiKeySetting);
    final savedCurrency = await db.getSetting(_currencySetting);

    String? dataLocation;
    try {
      dataLocation = await AppStorage.displayLocation();
    } catch (_) {}

    PackageInfo? info;
    try {
      info = await PackageInfo.fromPlatform();
    } catch (_) {}

    if (!ref.mounted) return;
    state = state.copyWith(
      apiKey: savedKey,
      currency: (savedCurrency != null && savedCurrency.isNotEmpty)
          ? savedCurrency
          : state.currency,
      dataLocation: dataLocation,
      appVersion: info?.version,
      buildNumber: info?.buildNumber,
    );
  }

  Future<void> saveApiKey(String newKey) async {
    final clean = newKey.trim();
    await ref.read(dbProvider).saveSetting(_apiKeySetting, clean);
    state = state.copyWith(apiKey: clean);
  }

  Future<void> saveCurrency(String newCurrency) async {
    final clean = newCurrency.trim();
    if (clean.isEmpty) return;
    await ref.read(dbProvider).saveSetting(_currencySetting, clean);
    state = state.copyWith(currency: clean);
  }

  Future<UpdateCheckResult> checkForUpdates() async {
    state = state.copyWith(checkingUpdates: true);
    try {
      return await OtaUpdateService.checkForUpdate();
    } finally {
      state = state.copyWith(checkingUpdates: false);
    }
  }

  /// Writes a timestamped JSON backup into `Documents/<app>/backups/`.
  Future<File> exportBackup() async {
    state = state.copyWith(busyDataTransfer: true);
    try {
      final db = ref.read(dbProvider);
      final jsonText = await DataTransferService.exportBackupJson(db);
      final dir = await AppStorage.getBackupsDir();
      final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final file = File(p.join(dir.path, 'butterfly_backup_$stamp.json'));
      await file.writeAsString(jsonText);
      return file;
    } finally {
      state = state.copyWith(busyDataTransfer: false);
    }
  }

  /// Lists available JSON backup files in `Documents/<app>/backups/`.
  Future<List<BackupFileEntry>> listAvailableBackups() async {
    final files = await AppStorage.listBackupFiles();
    final entries = <BackupFileEntry>[];
    for (final file in files) {
      final stat = await file.stat();
      BackupSummary? summary;
      try {
        final content = await file.readAsString();
        summary = DataTransferService.inspectBackupJson(content);
      } catch (_) {
        summary = null;
      }
      entries.add(
        BackupFileEntry(
          file: file,
          fileName: p.basename(file.path),
          sizeBytes: stat.size,
          modifiedAt: stat.modified,
          summary: summary,
        ),
      );
    }
    return entries;
  }

  /// Atomically restores database contents from [backupFile] and refreshes all
  /// views, settings, and theme state.
  Future<BackupSummary> restoreBackup(File backupFile) async {
    state = state.copyWith(busyDataTransfer: true);
    try {
      final db = ref.read(dbProvider);
      final jsonText = await backupFile.readAsString();
      final summary =
          await DataTransferService.restoreFromBackupJson(db, jsonText);
      await loadSettings();
      await ref.read(themeControllerProvider.notifier).loadTheme();
      ref.read(dataRevisionProvider.notifier).bump();
      return summary;
    } finally {
      state = state.copyWith(busyDataTransfer: false);
    }
  }

  /// Writes a timestamped RFC-4180 CSV spreadsheet into `Documents/<app>/exports/`.
  Future<File> exportCsv() async {
    state = state.copyWith(busyDataTransfer: true);
    try {
      final db = ref.read(dbProvider);
      final csvText = await DataTransferService.buildItemsCsv(
        db,
        defaultCurrency: state.currency,
      );
      final dir = await AppStorage.getExportsDir();
      final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final file = File(p.join(dir.path, 'butterfly_export_$stamp.csv'));
      await file.writeAsString(csvText);
      return file;
    } finally {
      state = state.copyWith(busyDataTransfer: false);
    }
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, SettingsState>(SettingsController.new);

/// Convenience selector for the active default currency symbol.
final currencyProvider = Provider<String>(
  (ref) => ref.watch(settingsControllerProvider.select((s) => s.currency)),
);
