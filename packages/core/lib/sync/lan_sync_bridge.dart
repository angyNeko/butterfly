// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'lan_sync_protocol.dart';

/// Pure-Dart UI/Host bridge for Butterfly's 2-way encrypted Local Wi-Fi / LAN
/// Sync across Mobile (Android Drift) and Web (PC Sync Host).
abstract class LanSyncBridge {
  /// Live stream of LAN sync state, discovered hosts, paired devices, and
  /// active pairing session.
  Stream<LanSyncUiState> watchLanSyncState();

  /// Latest synchronous snapshot of LAN sync state.
  LanSyncUiState get currentState;

  // --- Mobile discovery & pairing ---

  Future<void> startDiscovery();
  Future<void> stopDiscovery();

  /// Opens the native QR scanner on Android and returns the raw scanned string
  /// (or `null` if cancelled / unsupported).
  Future<String?> scanPairingQr();

  /// Pairs with a discovered or manually entered PC host using the 6-digit PIN.
  Future<void> pairWithHost({
    required String hostIp,
    required int port,
    required String pin,
    String? expectedHostId,
    String? expectedFingerprint,
    String? hostName,
  });

  /// Parses a scanned `butterfly-sync://pair?...` QR URI and pairs immediately.
  Future<void> pairFromQrUri(String qrUri);

  /// Triggers an immediate 2-way encrypted delta sync.
  Future<void> syncNow();

  /// Unpairs this mobile device from its PC host and clears stored keys.
  Future<void> unpair();

  /// Enables/disables automatic background sync on Wi-Fi while app is open.
  Future<void> setAutoSyncEnabled(bool enabled);

  // --- Web / PC host management ---

  /// Reconnects Web to the localhost PC Sync Host (optionally overriding URL).
  Future<void> reconnectHost({String? hostUrl});

  /// Starts a short-lived 6-digit PIN + QR pairing session on the PC Sync Host.
  Future<LanSyncHostPairingSession> startPairingSession();

  /// Cancels any active pairing session on the PC Sync Host.
  Future<void> cancelPairingSession();

  /// Revokes a paired mobile device on the PC Sync Host.
  Future<void> revokeDevice(String deviceId);

  /// Switches Web between Live Synced Ledger mode and Demo Sample Data mode.
  Future<void> setDemoMode(bool demoMode);

  /// Clears synced ledger rows stored on the PC Sync Host (without deleting
  /// paired phone keys or the phone's own SQLite DB).
  Future<void> resetHostData();
}

/// Default no-op bridge when LAN Sync is not injected.
class UnsupportedLanSyncBridge implements LanSyncBridge {
  const UnsupportedLanSyncBridge();

  static const _disabled = LanSyncUiState(
    role: LanSyncRole.disabled,
    status: LanSyncConnectionStatus.unpaired,
  );

  @override
  LanSyncUiState get currentState => _disabled;

  @override
  Stream<LanSyncUiState> watchLanSyncState() =>
      Stream<LanSyncUiState>.value(_disabled);

  @override
  Future<void> startDiscovery() async {}

  @override
  Future<void> stopDiscovery() async {}

  @override
  Future<String?> scanPairingQr() async => null;

  @override
  Future<void> pairWithHost({
    required String hostIp,
    required int port,
    required String pin,
    String? expectedHostId,
    String? expectedFingerprint,
    String? hostName,
  }) =>
      Future.error(UnsupportedError('LAN Sync is unavailable on this platform.'));

  @override
  Future<void> pairFromQrUri(String qrUri) =>
      Future.error(UnsupportedError('LAN Sync is unavailable on this platform.'));

  @override
  Future<void> syncNow() async {}

  @override
  Future<void> unpair() async {}

  @override
  Future<void> setAutoSyncEnabled(bool enabled) async {}

  @override
  Future<void> reconnectHost({String? hostUrl}) async {}

  @override
  Future<LanSyncHostPairingSession> startPairingSession() =>
      Future.error(UnsupportedError('LAN Sync host is unavailable here.'));

  @override
  Future<void> cancelPairingSession() async {}

  @override
  Future<void> revokeDevice(String deviceId) async {}

  @override
  Future<void> setDemoMode(bool demoMode) async {}

  @override
  Future<void> resetHostData() async {}
}
