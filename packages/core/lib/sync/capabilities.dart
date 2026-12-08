// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Runtime feature capabilities injected by each host app (`mobile` vs `web`,
/// `standard` vs `auto` Android flavor) so shared UI packages cleanly hide
/// unavailable platform features without importing platform plugins.
class PlatformCapabilities {
  final bool supportsNotificationCapture;
  final bool supportsHomeWidgets;
  final bool supportsGeminiOcr;
  final bool supportsOtaUpdates;
  final bool supportsLocalSqliteBackup;
  final bool supportsLanSync;

  const PlatformCapabilities({
    required this.supportsNotificationCapture,
    required this.supportsHomeWidgets,
    required this.supportsGeminiOcr,
    required this.supportsOtaUpdates,
    required this.supportsLocalSqliteBackup,
    this.supportsLanSync = true,
  });

  /// Flutter Web host — zero Android/SQLite plugins, connects to PC LAN Sync Host.
  static const PlatformCapabilities web = PlatformCapabilities(
    supportsNotificationCapture: false,
    supportsHomeWidgets: false,
    supportsGeminiOcr: false,
    supportsOtaUpdates: false,
    supportsLocalSqliteBackup: false,
    supportsLanSync: true,
  );

  /// Mobile `standard` flavor — no notification listener service declared.
  static const PlatformCapabilities mobileStandard = PlatformCapabilities(
    supportsNotificationCapture: false,
    supportsHomeWidgets: true,
    supportsGeminiOcr: true,
    supportsOtaUpdates: true,
    supportsLocalSqliteBackup: true,
    supportsLanSync: true,
  );

  /// Mobile `auto` flavor — full Android notification capture + widgets + OCR.
  static const PlatformCapabilities mobileAuto = PlatformCapabilities(
    supportsNotificationCapture: true,
    supportsHomeWidgets: true,
    supportsGeminiOcr: true,
    supportsOtaUpdates: true,
    supportsLocalSqliteBackup: true,
    supportsLanSync: true,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlatformCapabilities &&
          supportsNotificationCapture == other.supportsNotificationCapture &&
          supportsHomeWidgets == other.supportsHomeWidgets &&
          supportsGeminiOcr == other.supportsGeminiOcr &&
          supportsOtaUpdates == other.supportsOtaUpdates &&
          supportsLocalSqliteBackup == other.supportsLocalSqliteBackup &&
          supportsLanSync == other.supportsLanSync;

  @override
  int get hashCode => Object.hash(
        supportsNotificationCapture,
        supportsHomeWidgets,
        supportsGeminiOcr,
        supportsOtaUpdates,
        supportsLocalSqliteBackup,
        supportsLanSync,
      );
}
