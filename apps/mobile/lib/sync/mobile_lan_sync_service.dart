// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../db/app_db.dart';
import 'drift_sync_serializer.dart';

class _StoredPairingCreds {
  final String hostId;
  final String hostName;
  final String hostFingerprint;
  final String hostIp;
  final int port;
  final String deviceId;
  final String syncKeyB64;
  final int lastCursor;
  final int lastPushedUpdatedAtMs;
  final int? lastSyncedAtEpochMs;
  final bool autoSyncEnabled;

  const _StoredPairingCreds({
    required this.hostId,
    required this.hostName,
    required this.hostFingerprint,
    required this.hostIp,
    required this.port,
    required this.deviceId,
    required this.syncKeyB64,
    this.lastCursor = 0,
    this.lastPushedUpdatedAtMs = 0,
    this.lastSyncedAtEpochMs,
    this.autoSyncEnabled = true,
  });

  List<int> get syncKeyBytes => base64Decode(syncKeyB64);

  _StoredPairingCreds copyWith({
    String? hostName,
    String? hostIp,
    int? port,
    int? lastCursor,
    int? lastPushedUpdatedAtMs,
    int? lastSyncedAtEpochMs,
    bool? autoSyncEnabled,
  }) {
    return _StoredPairingCreds(
      hostId: hostId,
      hostName: hostName ?? this.hostName,
      hostFingerprint: hostFingerprint,
      hostIp: hostIp ?? this.hostIp,
      port: port ?? this.port,
      deviceId: deviceId,
      syncKeyB64: syncKeyB64,
      lastCursor: lastCursor ?? this.lastCursor,
      lastPushedUpdatedAtMs:
          lastPushedUpdatedAtMs ?? this.lastPushedUpdatedAtMs,
      lastSyncedAtEpochMs: lastSyncedAtEpochMs ?? this.lastSyncedAtEpochMs,
      autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
    );
  }

  Map<String, Object?> toJson() => {
        'hostId': hostId,
        'hostName': hostName,
        'hostFingerprint': hostFingerprint,
        'hostIp': hostIp,
        'port': port,
        'deviceId': deviceId,
        'syncKeyB64': syncKeyB64,
        'lastCursor': lastCursor,
        'lastPushedUpdatedAtMs': lastPushedUpdatedAtMs,
        'lastSyncedAtEpochMs': lastSyncedAtEpochMs,
        'autoSyncEnabled': autoSyncEnabled,
      };

  static _StoredPairingCreds? fromJson(Map<String, Object?> json) {
    final hostId = json['hostId']?.toString() ?? '';
    final hostIp = json['hostIp']?.toString() ?? '';
    final deviceId = json['deviceId']?.toString() ?? '';
    final syncKeyB64 = json['syncKeyB64']?.toString() ?? '';
    if (hostId.isEmpty ||
        hostIp.isEmpty ||
        deviceId.isEmpty ||
        syncKeyB64.isEmpty) {
      return null;
    }
    return _StoredPairingCreds(
      hostId: hostId,
      hostName: json['hostName']?.toString() ?? 'Butterfly PC',
      hostFingerprint: json['hostFingerprint']?.toString() ?? '',
      hostIp: hostIp,
      port: (json['port'] as num?)?.toInt() ?? kLanSyncDefaultPort,
      deviceId: deviceId,
      syncKeyB64: syncKeyB64,
      lastCursor: (json['lastCursor'] as num?)?.toInt() ?? 0,
      lastPushedUpdatedAtMs:
          (json['lastPushedUpdatedAtMs'] as num?)?.toInt() ?? 0,
      lastSyncedAtEpochMs: (json['lastSyncedAtEpochMs'] as num?)?.toInt(),
      autoSyncEnabled: json['autoSyncEnabled'] != false,
    );
  }
}

/// Android implementation of [LanSyncBridge] and [SyncDriver]:
/// - Auto-discovers PC hosts broadcasting over Wi-Fi UDP (`48766`)
/// - Pairs via QR code (`GmsBarcodeScanning`) or 6-digit PIN (X25519 + HKDF)
/// - Stores device keys in hardware-backed [FlutterSecureStorage]
/// - Performs 2-way AES-256-GCM encrypted delta sync with [AppDatabase]
class MobileLanSyncService implements LanSyncBridge, SyncDriver {
  static const MethodChannel _channel = MethodChannel(
    'com.angyorg.butterfly/lan_sync',
  );
  static const String _legacyStorageKey = 'butterfly_lan_sync_creds_v1';

  final AppDatabase db;
  final AppPreferencesRepository preferencesRepo;
  final FlutterSecureStorage secureStorage;
  final Future<void> Function()? onRemotePackagesUpdated;
  final HyperIslandBridgeContract? hyperIslandBridge;
  late final DriftSyncSerializer _serializer = DriftSyncSerializer(db);

  final _lanStateCtrl = StreamController<LanSyncUiState>.broadcast();
  final _syncSnapCtrl = StreamController<SyncSnapshot>.broadcast();
  final Map<String, LanSyncBeacon> _discovered = {};

  String _environment = kDebugMode ? kLanSyncEnvDev : kLanSyncEnvRelease;
  LanSyncUiState _state = LanSyncUiState(
    role: LanSyncRole.mobileClient,
    status: LanSyncConnectionStatus.unpaired,
    environment: kDebugMode ? kLanSyncEnvDev : kLanSyncEnvRelease,
  );
  SyncSnapshot _snapshot = const SyncSnapshot(state: SyncState.disabled);

  _StoredPairingCreds? _creds;
  RawDatagramSocket? _udpSocket;
  Timer? _probeTimer;
  Timer? _pruneTimer;
  Timer? _autoSyncDebounce;
  Timer? _wsReconnectTimer;
  WebSocket? _ws;
  StreamSubscription<Set<dynamic>>? _dbUpdatesSub;
  StreamSubscription<AppPreferences>? _prefsUpdatesSub;
  String? _lastSyncedPrefsJson;
  int? _pendingPrefsUpdatedAtMs;
  late final Future<void> _bootstrapFuture;

  bool _syncInFlight = false;
  bool _pendingSync = false;
  bool _applyingRemote = false;
  bool _disposed = false;

  MobileLanSyncService({
    required this.db,
    required this.preferencesRepo,
    FlutterSecureStorage? secureStorage,
    this.onRemotePackagesUpdated,
    this.hyperIslandBridge,
  }) : secureStorage = secureStorage ?? const FlutterSecureStorage() {
    _bootstrapFuture = _bootstrap();
    unawaited(_bootstrapFuture);
  }

  String get _storageKey => '${_legacyStorageKey}_$_environment';

  @override
  LanSyncUiState get currentState => _state;

  @override
  Stream<LanSyncUiState> watchLanSyncState() async* {
    yield _state;
    yield* _lanStateCtrl.stream;
  }

  @override
  Stream<SyncSnapshot> watchStatus() async* {
    yield _snapshot;
    yield* _syncSnapCtrl.stream;
  }

  void _emitState(LanSyncUiState next) {
    _state = next;
    if (!_lanStateCtrl.isClosed) _lanStateCtrl.add(next);

    final mapped = switch (next.status) {
      LanSyncConnectionStatus.syncing => SyncState.syncing,
      LanSyncConnectionStatus.error => SyncState.error,
      LanSyncConnectionStatus.connected => SyncState.idle,
      _ => SyncState.disabled,
    };
    _snapshot = SyncSnapshot(
      state: mapped,
      lastCursor: next.lastCursor,
      lastSyncedAtEpochMs: next.lastSyncedAtEpochMs,
      errorMessage: next.errorMessage,
    );
    if (!_syncSnapCtrl.isClosed) _syncSnapCtrl.add(_snapshot);
  }

  Future<String> _resolveEnvironment() async {
    if (Platform.isAndroid) {
      try {
        final env = await _channel.invokeMethod<String>('getSyncEnvironment');
        if (env == kLanSyncEnvDev || env == kLanSyncEnvRelease) {
          return env!;
        }
      } catch (_) {}
    }
    return kDebugMode ? kLanSyncEnvDev : kLanSyncEnvRelease;
  }

  Future<void> _bootstrap() async {
    _environment = await _resolveEnvironment();
    _emitState(_state.copyWith(environment: _environment));

    try {
      var raw = await secureStorage.read(key: _storageKey);
      if ((raw == null || raw.trim().isEmpty) &&
          _environment == kLanSyncEnvRelease) {
        final legacyRaw = await secureStorage.read(key: _legacyStorageKey);
        if (legacyRaw != null && legacyRaw.trim().isNotEmpty) {
          raw = legacyRaw;
          await secureStorage.write(key: _storageKey, value: legacyRaw);
          await secureStorage.delete(key: _legacyStorageKey);
        }
      }
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = (jsonDecode(raw) as Map).cast<String, Object?>();
        _creds = _StoredPairingCreds.fromJson(decoded);
      }
    } catch (_) {
      _creds = null;
    }

    _dbUpdatesSub = db.tableUpdates().listen((_) {
      if (_applyingRemote || _disposed) return;
      final creds = _creds;
      if (creds == null || !creds.autoSyncEnabled) return;
      _autoSyncDebounce?.cancel();
      _autoSyncDebounce = Timer(const Duration(milliseconds: 1500), () {
        unawaited(syncNow());
      });
    });

    final initialPrefs = await preferencesRepo.load();
    _lastSyncedPrefsJson = jsonEncode(_syncedPrefsMap(initialPrefs));
    _prefsUpdatesSub = preferencesRepo.watch().listen((nextPrefs) {
      if (_applyingRemote || _disposed) return;
      final encoded = jsonEncode(_syncedPrefsMap(nextPrefs));
      if (encoded == _lastSyncedPrefsJson) return;
      _pendingPrefsUpdatedAtMs = DateTime.now().millisecondsSinceEpoch;
      final creds = _creds;
      if (creds == null || !creds.autoSyncEnabled) return;
      _autoSyncDebounce?.cancel();
      _autoSyncDebounce = Timer(const Duration(milliseconds: 1500), () {
        unawaited(syncNow());
      });
    });

    final creds = _creds;
    if (creds != null) {
      _emitState(
        _state.copyWith(
          role: LanSyncRole.mobileClient,
          status: LanSyncConnectionStatus.connected,
          environment: _environment,
          autoSyncEnabled: creds.autoSyncEnabled,
          hostId: creds.hostId,
          hostName: creds.hostName,
          hostAddress: '${creds.hostIp}:${creds.port}',
          hostFingerprint: creds.hostFingerprint,
          deviceId: creds.deviceId,
          lastCursor: creds.lastCursor,
          lastSyncedAtEpochMs: creds.lastSyncedAtEpochMs,
          clearErrorMessage: true,
        ),
      );
      if (creds.autoSyncEnabled) {
        unawaited(_connectMobileWebSocket());
        unawaited(syncNow());
      }
    }
  }

  Future<void> _saveCreds(_StoredPairingCreds creds) async {
    _creds = creds;
    await secureStorage.write(
      key: _storageKey,
      value: jsonEncode(creds.toJson()),
    );
  }

  Future<String> _resolveDeviceName() async {
    if (!Platform.isAndroid) return Platform.localHostname;
    try {
      final name = await _channel.invokeMethod<String>('getDeviceName');
      if (name != null && name.trim().isNotEmpty) return name.trim();
    } catch (_) {}
    return 'Android Phone';
  }

  // =========================================================================
  // 1. Wi-Fi UDP Auto-Discovery (Broadcast listener + active probe)
  // =========================================================================

  @override
  Future<void> startDiscovery() async {
    await _bootstrapFuture;
    if (_udpSocket != null) return;
    final discoveryPort = lanSyncPortsForEnv(_environment).discoveryPort;
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<bool>('acquireMulticastLock');
      } catch (_) {}
    }

    try {
      RawDatagramSocket sock;
      try {
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          discoveryPort,
          reuseAddress: true,
        );
      } catch (_) {
        // Fallback to ephemeral port; active probes still receive direct replies.
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          0,
          reuseAddress: true,
        );
      }
      sock.broadcastEnabled = true;
      _udpSocket = sock;

      sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = sock.receive();
        if (dg == null) return;
        final raw = utf8.decode(dg.data, allowMalformed: true).trim();
        final beacon = LanSyncBeacon.tryParseDatagram(
          raw,
          fallbackSenderIp: dg.address.address,
        );
        if (beacon == null || beacon.environment != _environment) return;

        // If this beacon is from our paired PC with an updated DHCP IP and
        // matching fingerprint, seamlessly update the saved IP!
        final creds = _creds;
        if (creds != null &&
            creds.hostId == beacon.hostId &&
            creds.hostFingerprint == beacon.hostFingerprint &&
            (creds.hostIp != beacon.hostIp || creds.port != beacon.port)) {
          final updated = creds.copyWith(
            hostIp: beacon.hostIp,
            port: beacon.port,
            hostName: beacon.hostName,
          );
          unawaited(_saveCreds(updated));
          _emitState(
            _state.copyWith(
              hostName: updated.hostName,
              hostAddress: '${updated.hostIp}:${updated.port}',
            ),
          );
        }

        _discovered[beacon.hostId] = beacon.copyWith(
          timestampMs: DateTime.now().millisecondsSinceEpoch,
        );
        _emitDiscoveredHosts();
      });

      _emitState(_state.copyWith(isDiscovering: true));
      unawaited(_sendDiscoveryProbes());
      _probeTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(_sendDiscoveryProbes()),
      );
      _pruneTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        final cutoff = DateTime.now().millisecondsSinceEpoch - 12000;
        final before = _discovered.length;
        _discovered.removeWhere((_, b) => b.timestampMs < cutoff);
        if (_discovered.length != before) {
          _emitDiscoveredHosts();
        }
      });
    } catch (e) {
      _emitState(
        _state.copyWith(
          isDiscovering: false,
          errorMessage: 'Wi-Fi discovery unavailable ($e). Use QR or manual IP.',
        ),
      );
    }
  }

  @override
  Future<void> stopDiscovery() async {
    _probeTimer?.cancel();
    _probeTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _udpSocket?.close();
    _udpSocket = null;
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<bool>('releaseMulticastLock');
      } catch (_) {}
    }
    _emitState(_state.copyWith(isDiscovering: false));
  }

  Future<void> _sendDiscoveryProbes() async {
    final sock = _udpSocket;
    if (sock == null) return;
    final discoveryPort = lanSyncPortsForEnv(_environment).discoveryPort;
    final probeBytes = utf8.encode(kLanSyncDiscoverProbe);
    try {
      sock.send(
        probeBytes,
        InternetAddress('255.255.255.255'),
        discoveryPort,
      );
    } catch (_) {}

    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final parts = addr.address.split('.');
          if (parts.length == 4) {
            final bcast = '${parts[0]}.${parts[1]}.${parts[2]}.255';
            try {
              sock.send(
                probeBytes,
                InternetAddress(bcast),
                discoveryPort,
              );
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }

  void _emitDiscoveredHosts() {
    final list = _discovered.values.toList(growable: false)
      ..sort((a, b) {
        if (a.pairingActive != b.pairingActive) {
          return a.pairingActive ? -1 : 1;
        }
        return a.hostName.compareTo(b.hostName);
      });
    _emitState(_state.copyWith(discoveredHosts: list));
  }

  // =========================================================================
  // 2. QR Scanning & X25519 + PIN Pairing Handshake
  // =========================================================================

  @override
  Future<String?> scanPairingQr() async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('scanQrCode');
  }

  @override
  Future<void> pairFromQrUri(String qrUri) async {
    await _bootstrapFuture;
    final parsed = LanPairingQrPayload.tryParse(qrUri);
    if (parsed == null) {
      throw const FormatException(
        'Invalid Butterfly LAN Sync QR code. Open Settings → LAN Sync on Web and click "Pair New Device".',
      );
    }
    if (parsed.environment != _environment) {
      final expectedLabel =
          _environment == kLanSyncEnvDev ? 'Dev (--dev)' : 'Release';
      final qrLabel =
          parsed.environment == kLanSyncEnvDev ? 'Dev (--dev)' : 'Release';
      throw FormatException(
        'Environment mismatch: QR code is for $qrLabel, but this app is $expectedLabel. Start Web Sync Host in $expectedLabel mode instead.',
      );
    }
    await pairWithHost(
      hostIp: parsed.hostIp,
      port: parsed.port,
      pin: parsed.pin,
      expectedHostId: parsed.hostId,
      expectedFingerprint: parsed.hostFingerprint,
      hostName: parsed.hostName,
    );
  }

  @override
  Future<void> pairWithHost({
    required String hostIp,
    required int port,
    required String pin,
    String? expectedHostId,
    String? expectedFingerprint,
    String? hostName,
  }) async {
    await _bootstrapFuture;
    final cleanIp = hostIp.trim();
    final cleanPin = pin.replaceAll(RegExp(r'\s+'), '');
    if (cleanIp.isEmpty) {
      throw const FormatException('PC IP address cannot be empty.');
    }
    if (cleanPin.length != 6 || int.tryParse(cleanPin) == null) {
      throw const FormatException('Pairing PIN must be 6 digits.');
    }

    _emitState(
      _state.copyWith(
        status: LanSyncConnectionStatus.connecting,
        environment: _environment,
        clearErrorMessage: true,
      ),
    );

    final httpClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final baseUrl = 'http://$cleanIp:$port';
      final clientKp = await LanSyncCrypto.generateX25519KeyPair();
      final clientPub = await clientKp.extractPublicKey();
      final clientNonceB64 = base64Encode(LanSyncCrypto.randomBytes(16));

      // Step 1: Init ephemeral X25519 handshake.
      final initRes = await _postJson(
        httpClient,
        '$baseUrl/api/lan/pair/init',
        {
          'environment': _environment,
          'clientEphemeralPubKeyB64': base64Encode(clientPub.bytes),
          'clientNonceB64': clientNonceB64,
        },
      );
      if (initRes.status != HttpStatus.ok) {
        final err = initRes.body['error']?.toString() ??
            'Host rejected pairing init (HTTP ${initRes.status})';
        throw Exception(err);
      }

      final remoteEnv = initRes.body['environment']?.toString();
      if (remoteEnv != null &&
          remoteEnv.isNotEmpty &&
          remoteEnv != _environment) {
        throw Exception(
          'Environment mismatch: PC Sync Host is running in $remoteEnv mode, but this app is $_environment.',
        );
      }

      final challengeId = initRes.body['challengeId']?.toString() ?? '';
      final remoteHostId = initRes.body['hostId']?.toString() ?? '';
      final remoteHostName =
          initRes.body['hostName']?.toString() ?? hostName ?? 'Butterfly PC';
      final remoteFp = initRes.body['hostFingerprint']?.toString() ?? '';
      final serverPubB64 =
          initRes.body['serverEphemeralPubKeyB64']?.toString() ?? '';
      final serverNonceB64 = initRes.body['serverNonceB64']?.toString() ?? '';

      if (challengeId.isEmpty ||
          remoteHostId.isEmpty ||
          serverPubB64.isEmpty ||
          serverNonceB64.isEmpty) {
        throw const FormatException('Malformed pairing challenge from host.');
      }

      if (expectedHostId != null &&
          expectedHostId.isNotEmpty &&
          remoteHostId != expectedHostId) {
        throw Exception('Security mismatch: host ID does not match QR/beacon.');
      }
      if (expectedFingerprint != null &&
          expectedFingerprint.isNotEmpty &&
          remoteFp != expectedFingerprint) {
        throw Exception(
          'Security mismatch: host fingerprint ($remoteFp) does not match expected ($expectedFingerprint).',
        );
      }

      final pairingKey = await LanSyncCrypto.derivePairingKey(
        localKeyPair: clientKp,
        remotePublicKeyBytes: base64Decode(serverPubB64),
        pin: cleanPin,
        hostId: remoteHostId,
        clientNonceB64: clientNonceB64,
        serverNonceB64: serverNonceB64,
      );

      // Step 2: Client proves PIN possession FIRST (preventing offline PIN
      // brute-force oracles on /pair/init) and sends encrypted device metadata.
      final deviceId = newUuidV7();
      final deviceName = await _resolveDeviceName();
      final clientProofB64 = await LanSyncCrypto.computePairingProof(
        pairingKey: pairingKey,
        role: 'client-proof',
        hostId: remoteHostId,
        clientNonceB64: clientNonceB64,
        serverNonceB64: serverNonceB64,
      );
      final encryptedDevice = await LanSyncCrypto.encryptEnvelope(
        keyBytes: await pairingKey.extractBytes(),
        deviceId: deviceId,
        direction: 'pair',
        payload: {
          'deviceId': deviceId,
          'deviceName': deviceName,
          'environment': _environment,
        },
      );

      final completeRes = await _postJson(
        httpClient,
        '$baseUrl/api/lan/pair/complete',
        {
          'challengeId': challengeId,
          'clientProofB64': clientProofB64,
          'encryptedDevice': encryptedDevice,
        },
      );
      if (completeRes.status != HttpStatus.ok) {
        final err = completeRes.body['error']?.toString() ??
            'Host rejected pairing completion (HTTP ${completeRes.status})';
        throw Exception(err);
      }

      final syncKeyBytes = await LanSyncCrypto.deriveDeviceSyncKeyBytes(
        pairingKey: pairingKey,
        deviceId: deviceId,
      );
      final confirm = await LanSyncCrypto.decryptEnvelope(
        keyBytes: syncKeyBytes,
        envelope: completeRes.body,
        expectedDirection: 'pair_res',
      );
      final serverProofB64 = confirm['serverProofB64']?.toString() ?? '';
      final expectedServerProof = await LanSyncCrypto.computePairingProof(
        pairingKey: pairingKey,
        role: 'server-proof',
        hostId: remoteHostId,
        clientNonceB64: clientNonceB64,
        serverNonceB64: serverNonceB64,
      );
      if (confirm['ok'] != true ||
          !LanSyncCrypto.verifyProofConstantTime(
            serverProofB64,
            expectedServerProof,
          )) {
        throw Exception('Host failed mutual pairing verification.');
      }

      final creds = _StoredPairingCreds(
        hostId: remoteHostId,
        hostName: remoteHostName,
        hostFingerprint: remoteFp,
        hostIp: cleanIp,
        port: port,
        deviceId: deviceId,
        syncKeyB64: base64Encode(syncKeyBytes),
        lastCursor: 0,
        lastPushedUpdatedAtMs: 0,
        autoSyncEnabled: true,
      );
      await _saveCreds(creds);

      _emitState(
        _state.copyWith(
          status: LanSyncConnectionStatus.connected,
          hostId: creds.hostId,
          hostName: creds.hostName,
          hostAddress: '${creds.hostIp}:${creds.port}',
          hostFingerprint: creds.hostFingerprint,
          deviceId: creds.deviceId,
          autoSyncEnabled: true,
          lastCursor: 0,
          clearErrorMessage: true,
        ),
      );

      unawaited(_connectMobileWebSocket());
      await syncNow();
    } catch (e) {
      _emitState(
        _state.copyWith(
          status: _creds == null
              ? LanSyncConnectionStatus.unpaired
              : LanSyncConnectionStatus.error,
          errorMessage: e.toString().replaceFirst('Exception: ', ''),
        ),
      );
      rethrow;
    } finally {
      httpClient.close(force: true);
    }
  }

  // =========================================================================
  // 3. 2-Way Encrypted Delta Sync + Authenticated Push WebSocket
  // =========================================================================

  @override
  Future<void> syncNow() async {
    await _bootstrapFuture;
    final creds = _creds;
    if (creds == null) return;
    if (_syncInFlight) {
      _pendingSync = true;
      return;
    }
    _syncInFlight = true;
    _emitState(
      _state.copyWith(
        status: LanSyncConnectionStatus.syncing,
        clearErrorMessage: true,
      ),
    );

    final httpClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    final island = hyperIslandBridge;
    var showedIsland = false;
    Future<void> pushSyncIsland({
      required String title,
      required String subtitle,
      int? progressPercent,
      bool isCompleted = false,
      bool isError = false,
    }) async {
      if (island == null || !island.isSupported) return;
      showedIsland = true;
      await island.showTaskProgress(
        taskKey: 'lan_sync',
        title: title,
        subtitle: subtitle,
        progressPercent: progressPercent,
        isCompleted: isCompleted,
        isError: isError,
        openAction: 'open_lan_sync',
      );
    }

    try {
      final syncStartMs = DateTime.now().millisecondsSinceEpoch;
      final sinceUpdated = creds.lastPushedUpdatedAtMs <= 0
          ? 0
          : (creds.lastPushedUpdatedAtMs - 1000).clamp(0, syncStartMs);
      final dirtyRows = await _serializer.collectDirtyRows(
        sinceUpdatedAtMs: sinceUpdated,
      );
      if (dirtyRows.isNotEmpty || creds.lastCursor == 0) {
        await pushSyncIsland(
          title: 'LAN Sync',
          subtitle: 'Syncing with ${creds.hostName}…',
          progressPercent: 30,
        );
      }
      final prefs = await preferencesRepo.load();
      final prefsMap = _syncedPrefsMap(prefs);
      final prefsJson = jsonEncode(prefsMap);
      final hasLocalPrefChange =
          _pendingPrefsUpdatedAtMs != null || prefsJson != _lastSyncedPrefsJson;
      final outboundPrefsTs = creds.lastCursor == 0
          ? syncStartMs
          : (hasLocalPrefChange
              ? (_pendingPrefsUpdatedAtMs ?? syncStartMs)
              : null);

      final deltaReq = LanSyncDeltaRequest(
        sinceSeq: creds.lastCursor,
        deviceId: creds.deviceId,
        clientTimeMs: syncStartMs,
        rows: dirtyRows,
        preferences: outboundPrefsTs != null ? prefsMap : null,
        preferencesUpdatedAt: outboundPrefsTs,
      );

      final envelope = await LanSyncCrypto.encryptEnvelope(
        keyBytes: creds.syncKeyBytes,
        deviceId: creds.deviceId,
        direction: 'req',
        payload: deltaReq.toJson(),
      );

      final res = await _postJson(
        httpClient,
        'http://${creds.hostIp}:${creds.port}/api/lan/sync',
        envelope,
      );

      if (res.status == HttpStatus.unauthorized) {
        final msg = res.body['error']?.toString() ??
            'Device was revoked on PC. Please pair again.';
        _emitState(
          _state.copyWith(
            status: LanSyncConnectionStatus.error,
            errorMessage: msg,
          ),
        );
        if (showedIsland) {
          await pushSyncIsland(
            title: 'LAN Sync Revoked',
            subtitle: msg,
            isError: true,
          );
        }
        return;
      }
      if (res.status != HttpStatus.ok) {
        throw Exception(
          res.body['error']?.toString() ??
              'Sync failed (HTTP ${res.status})',
        );
      }

      final clear = await LanSyncCrypto.decryptEnvelope(
        keyBytes: creds.syncKeyBytes,
        envelope: res.body,
        expectedDirection: 'res',
      );
      final deltaRes = LanSyncDeltaResponse.fromJson(clear);

      if (deltaRes.rows.isNotEmpty) {
        await pushSyncIsland(
          title: 'LAN Sync',
          subtitle: 'Applying ${deltaRes.rows.length} remote change(s)…',
          progressPercent: 75,
        );
      }

      _applyingRemote = true;
      int appliedRemote = 0;
      try {
        appliedRemote = await _serializer.applyRemoteDelta(
          remoteRows: deltaRes.rows,
          pushedRows: dirtyRows,
          serverSeq: deltaRes.serverSeq,
        );
        if (outboundPrefsTs != null) {
          _lastSyncedPrefsJson = prefsJson;
          _pendingPrefsUpdatedAtMs = null;
        }
        if (deltaRes.preferences != null) {
          final remoteTs = deltaRes.preferencesUpdatedAt ?? 0;
          if (outboundPrefsTs == null || remoteTs >= outboundPrefsTs) {
            await _applySyncedPreferences(prefs, deltaRes.preferences!);
            final refreshed = await preferencesRepo.load();
            _lastSyncedPrefsJson = jsonEncode(_syncedPrefsMap(refreshed));
          }
        }
      } finally {
        _applyingRemote = false;
      }

      if (appliedRemote > 0 &&
          deltaRes.rows.any((r) => r.table == 'provider_packages')) {
        try {
          await onRemotePackagesUpdated?.call();
        } catch (_) {}
      }

      final completedMs = DateTime.now().millisecondsSinceEpoch;
      final updatedCreds = creds.copyWith(
        lastCursor: deltaRes.serverSeq,
        lastPushedUpdatedAtMs: syncStartMs,
        lastSyncedAtEpochMs: completedMs,
      );
      await _saveCreds(updatedCreds);

      _emitState(
        _state.copyWith(
          status: LanSyncConnectionStatus.connected,
          lastCursor: updatedCreds.lastCursor,
          lastSyncedAtEpochMs: completedMs,
          lastSyncSummary:
              'Pushed ${dirtyRows.length}, applied $appliedRemote remote',
          clearErrorMessage: true,
        ),
      );

      if (dirtyRows.isNotEmpty || appliedRemote > 0) {
        await pushSyncIsland(
          title: 'LAN Sync Complete',
          subtitle: 'Pushed ${dirtyRows.length} · Pulled $appliedRemote',
          progressPercent: 100,
          isCompleted: true,
        );
      } else if (showedIsland) {
        await island?.dismissTaskProgress();
      }
    } catch (e) {
      _emitState(
        _state.copyWith(
          status: LanSyncConnectionStatus.offline,
          errorMessage:
              'Could not reach ${creds.hostName} (${creds.hostIp}:${creds.port}). Make sure both devices are on the same Wi-Fi.',
        ),
      );
      if (showedIsland) {
        await pushSyncIsland(
          title: 'LAN Sync Offline',
          subtitle: 'Could not reach ${creds.hostName}',
          isError: true,
        );
      }
    } finally {
      httpClient.close(force: true);
      _syncInFlight = false;
      if (_pendingSync) {
        _pendingSync = false;
        unawaited(syncNow());
      }
    }
  }

  Map<String, Object?> _syncedPrefsMap(AppPreferences prefs) => {
        'appDisplayName': prefs.appDisplayName,
        'dailySpendLimitMinor': prefs.dailySpendLimitMinor,
        'activeCurrencyCode': prefs.activeCurrencyCode,
        'fxRates': prefs.fxRates,
        if (prefs.fxRatesUpdatedEpochMs != null)
          'fxRatesUpdatedEpochMs': prefs.fxRatesUpdatedEpochMs,
      };

  Future<void> _applySyncedPreferences(
    AppPreferences current,
    Map<String, Object?> remote,
  ) async {
    final fxRaw = remote['fxRates'];
    Map<String, double>? fxMap;
    if (fxRaw is Map) {
      fxMap = {
        for (final e in fxRaw.entries)
          if (e.value is num) e.key.toString(): (e.value as num).toDouble(),
      };
    }
    final next = current.copyWith(
      appDisplayName: remote['appDisplayName']?.toString(),
      dailySpendLimitMinor: (remote['dailySpendLimitMinor'] as num?)?.toInt(),
      activeCurrencyCode: remote['activeCurrencyCode']?.toString(),
      fxRates: fxMap,
      fxRatesUpdatedEpochMs:
          (remote['fxRatesUpdatedEpochMs'] as num?)?.toInt(),
    );
    if (next != current) {
      await preferencesRepo.update((_) => next);
    }
  }

  Future<void> _connectMobileWebSocket() async {
    final creds = _creds;
    if (creds == null || !creds.autoSyncEnabled || _disposed) return;
    _wsReconnectTimer?.cancel();
    try {
      await _ws?.close();
      final ws = await WebSocket.connect(
        'ws://${creds.hostIp}:${creds.port}/api/lan/ws',
      ).timeout(const Duration(seconds: 6));
      _ws = ws;

      final authEnv = await LanSyncCrypto.encryptEnvelope(
        keyBytes: creds.syncKeyBytes,
        deviceId: creds.deviceId,
        direction: 'ws_auth',
        payload: {'deviceId': creds.deviceId},
      );
      ws.add(jsonEncode(authEnv));

      ws.listen(
        (message) {
          try {
            final decoded = jsonDecode(message.toString());
            if (decoded is! Map) return;
            final type = decoded['type']?.toString();
            if (type == 'data_changed') {
              unawaited(syncNow());
            } else if (type == 'ready') {
              final seq = (decoded['serverSeq'] as num?)?.toInt() ?? 0;
              if (seq > (_creds?.lastCursor ?? 0)) {
                unawaited(syncNow());
              }
            }
          } catch (_) {}
        },
        onDone: _scheduleWsReconnect,
        onError: (_) => _scheduleWsReconnect(),
      );
    } catch (_) {
      _scheduleWsReconnect();
    }
  }

  void _scheduleWsReconnect() {
    _wsReconnectTimer?.cancel();
    if (_disposed || _creds == null || !_creds!.autoSyncEnabled) return;
    _wsReconnectTimer = Timer(const Duration(seconds: 10), () {
      unawaited(_connectMobileWebSocket());
    });
  }

  @override
  Future<void> unpair() async {
    final creds = _creds;
    _wsReconnectTimer?.cancel();
    await _ws?.close();
    _ws = null;

    if (creds != null) {
      final httpClient = HttpClient()
        ..connectionTimeout = const Duration(seconds: 3);
      try {
        final env = await LanSyncCrypto.encryptEnvelope(
          keyBytes: creds.syncKeyBytes,
          deviceId: creds.deviceId,
          direction: 'unpair',
          payload: {'deviceId': creds.deviceId},
        );
        await _postJson(
          httpClient,
          'http://${creds.hostIp}:${creds.port}/api/lan/unpair',
          env,
        );
      } catch (_) {
        // Best-effort if host is offline; still clear local credentials.
      } finally {
        httpClient.close(force: true);
      }
    }

    _creds = null;
    await secureStorage.delete(key: _storageKey);
    _emitState(
      _state.copyWith(
        status: LanSyncConnectionStatus.unpaired,
        clearHostId: true,
        clearHostName: true,
        clearHostAddress: true,
        clearHostFingerprint: true,
        clearDeviceId: true,
        lastCursor: 0,
        clearLastSyncedAt: true,
        clearLastSyncSummary: true,
        clearErrorMessage: true,
      ),
    );
  }

  @override
  Future<void> setAutoSyncEnabled(bool enabled) async {
    final creds = _creds;
    if (creds == null) {
      _emitState(_state.copyWith(autoSyncEnabled: enabled));
      return;
    }
    final updated = creds.copyWith(autoSyncEnabled: enabled);
    await _saveCreds(updated);
    _emitState(_state.copyWith(autoSyncEnabled: enabled));
    if (enabled) {
      unawaited(_connectMobileWebSocket());
      unawaited(syncNow());
    } else {
      _wsReconnectTimer?.cancel();
      await _ws?.close();
      _ws = null;
    }
  }

  // --- SyncDriver ---

  @override
  Future<void> pushPending() => syncNow();

  @override
  Future<void> pullChanges() => syncNow();

  @override
  Future<void> resetCursor() async {
    final creds = _creds;
    if (creds == null) return;
    await _saveCreds(
      creds.copyWith(lastCursor: 0, lastPushedUpdatedAtMs: 0),
    );
    await syncNow();
  }

  // --- Web-only methods (no-op on Mobile) ---

  @override
  Future<void> reconnectHost({String? hostUrl}) async {}

  @override
  Future<LanSyncHostPairingSession> startPairingSession() =>
      Future.error(UnsupportedError('Pairing host runs on PC Web.'));

  @override
  Future<void> cancelPairingSession() async {}

  @override
  Future<void> revokeDevice(String deviceId) async {}

  @override
  Future<void> setDemoMode(bool demoMode) async {}

  @override
  Future<void> resetHostData() async {}

  Future<({int status, Map<String, Object?> body})> _postJson(
    HttpClient client,
    String url,
    Map<String, Object?> payload,
  ) async {
    final req = await client.postUrl(Uri.parse(url));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(payload));
    final res = await req.close().timeout(const Duration(seconds: 15));
    final text = await utf8.decoder.bind(res).join();
    final body = text.trim().isEmpty
        ? <String, Object?>{}
        : (jsonDecode(text) as Map).cast<String, Object?>();
    return (status: res.statusCode, body: body);
  }

  Future<void> dispose() async {
    _disposed = true;
    await stopDiscovery();
    _autoSyncDebounce?.cancel();
    _wsReconnectTimer?.cancel();
    await _dbUpdatesSub?.cancel();
    await _prefsUpdatesSub?.cancel();
    await _ws?.close();
    await _lanStateCtrl.close();
    await _syncSnapCtrl.close();
  }
}
