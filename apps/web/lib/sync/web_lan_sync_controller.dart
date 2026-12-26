// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:butterfly_core/core.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import '../repos/mock_repos.dart';
import 'web_row_codec.dart';

const int _kEnvWebApiPort = int.fromEnvironment(
  'LAN_SYNC_WEB_PORT',
  defaultValue: 0,
);

/// Bridges Flutter Web ([MockButterflyBackend]) to the PC LAN Sync Host
/// (`http://127.0.0.1:48764`, or `48774` in Dev) for live 2-way synced storage,
/// QR/PIN pairing, and seamless fallback to Demo Preview Mode when the PC host
/// is offline.
class WebLanSyncController implements LanSyncBridge, SyncDriver {
  final MockButterflyBackend backend;
  String _hostBaseUrl;

  final _lanStateCtrl = StreamController<LanSyncUiState>.broadcast();
  final _syncSnapCtrl = StreamController<SyncSnapshot>.broadcast();

  LanSyncUiState _state = LanSyncUiState(
    role: LanSyncRole.webHostView,
    status: LanSyncConnectionStatus.connecting,
    environment: _kEnvWebApiPort == kLanSyncDevWebApiDefaultPort
        ? kLanSyncEnvDev
        : kLanSyncEnvRelease,
    isDemoMode: true,
  );
  SyncSnapshot _snapshot = const SyncSnapshot(state: SyncState.idle);

  /// Last known synced rows keyed by `'table:uuid'` (including tombstones).
  final Map<String, LanSyncRow> _syncedBaseline = {};
  Map<String, Object?>? _lastSyncedPrefs;
  int _serverCursor = 0;

  web.WebSocket? _ws;
  String? _webSessionToken;
  Timer? _pushDebounce;
  Timer? _reconnectTimer;
  bool _syncInFlight = false;
  bool _pendingSync = false;
  bool _disposed = false;

  WebLanSyncController({
    required this.backend,
    String? hostBaseUrl,
  }) : _hostBaseUrl = (hostBaseUrl ?? _defaultHostBaseUrl())
            .trim()
            .replaceAll(RegExp(r'/+$'), '') {
    backend.addMutationListener(_onLocalMutation);
    unawaited(_connectAndBootstrap());
  }

  static String _defaultHostBaseUrl() {
    final base = Uri.base;
    if ((base.scheme == 'http' || base.scheme == 'https') &&
        base.host == '127.0.0.1' &&
        base.hasPort) {
      return '${base.scheme}://127.0.0.1:${base.port}';
    }
    if (_kEnvWebApiPort > 0) {
      return 'http://127.0.0.1:$_kEnvWebApiPort';
    }
    return 'http://127.0.0.1:$kLanSyncWebApiDefaultPort';
  }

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

  Future<void> _connectAndBootstrap() async {
    if (_disposed) return;
    _emitState(
      _state.copyWith(
        status: LanSyncConnectionStatus.connecting,
        clearErrorMessage: true,
      ),
    );
    try {
      final statusData = await _fetchHostStatus();
      final rowCount = (statusData['rowCount'] as num?)?.toInt() ?? 0;
      final pairedDevices = _parseDevices(statusData['pairedDevices']);
      final activePairing = _parsePairing(statusData['activePairing']);
      final lanIps = ((statusData['lanIps'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false);

      // Automatically switch to Live Synced mode as soon as the host has real
      // synced data or paired devices; otherwise start in Demo Preview until
      // the first mobile sync arrives (user can toggle freely).
      final shouldUseLive = rowCount > 0 || pairedDevices.isNotEmpty;

      final hostEnv = statusData['environment']?.toString() == kLanSyncEnvDev
          ? kLanSyncEnvDev
          : kLanSyncEnvRelease;

      _emitState(
        _state.copyWith(
          role: LanSyncRole.webHostView,
          status: LanSyncConnectionStatus.connected,
          environment: hostEnv,
          hostReachable: true,
          isDemoMode: !shouldUseLive,
          hostId: statusData['hostId']?.toString(),
          hostName: statusData['hostName']?.toString(),
          hostFingerprint: statusData['hostFingerprint']?.toString(),
          hostLanIps: lanIps,
          hostLanPort:
              (statusData['lanPort'] as num?)?.toInt() ?? kLanSyncDefaultPort,
          hostAddress: lanIps.isNotEmpty
              ? '${lanIps.first}:${(statusData['lanPort'] as num?)?.toInt() ?? kLanSyncDefaultPort}'
              : '127.0.0.1:${(statusData['lanPort'] as num?)?.toInt() ?? kLanSyncDefaultPort}',
          pairedDevices: pairedDevices,
          activePairing: activePairing,
          clearActivePairing: activePairing == null,
          clearErrorMessage: true,
        ),
      );

      if (shouldUseLive) {
        await _pullFullFromHost();
      }
      _connectWebSocket();
    } catch (_) {
      // Host is not running right now -> stay cleanly in Demo Preview Mode and
      // keep polling quietly every 5 seconds so launching `Sync Host (PC)`
      // connects automatically without refreshing Chrome!
      _emitState(
        _state.copyWith(
          role: LanSyncRole.webHostView,
          status: LanSyncConnectionStatus.offline,
          hostReachable: false,
          isDemoMode: true,
          clearActivePairing: true,
          errorMessage:
              'PC Sync Host is not running on $_hostBaseUrl. Run "Sync Host (PC)" to enable live LAN sync.',
        ),
      );
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    if (_disposed) return;
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (!_state.hostReachable && !_disposed) {
        unawaited(_connectAndBootstrap());
      }
    });
  }

  void _connectWebSocket() {
    _ws?.close();
    final wsUrl = _hostBaseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');
    final token = _webSessionToken;
    final tokenQuery = (token != null && token.isNotEmpty)
        ? '?token=${Uri.encodeQueryComponent(token)}'
        : '';
    try {
      final socket = web.WebSocket('$wsUrl/api/web/ws$tokenQuery');
      _ws = socket;

      socket.onmessage = (web.MessageEvent event) {
        final raw = event.data?.dartify()?.toString() ?? '';
        if (raw.isEmpty) return;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is! Map) return;
          final type = decoded['type']?.toString();
          if (type == 'status_changed') {
            unawaited(_refreshStatusOnly());
          } else if (type == 'data_changed') {
            final source = decoded['source']?.toString();
            if (source != 'web') {
              // Mobile pushed new data! If we were in Demo Mode waiting for
              // first sync, switch seamlessly to Live Synced mode!
              if (_state.isDemoMode) {
                _emitState(_state.copyWith(isDemoMode: false));
                unawaited(_pullFullFromHost());
              } else {
                unawaited(pullChanges());
              }
            }
            unawaited(_refreshStatusOnly());
          }
        } catch (_) {}
      }.toJS;

      socket.onclose = (web.CloseEvent _) {
        if (_disposed) return;
        _emitState(
          _state.copyWith(
            status: LanSyncConnectionStatus.offline,
            hostReachable: false,
          ),
        );
        _scheduleReconnect();
      }.toJS;
    } catch (_) {
      _scheduleReconnect();
    }
  }

  Map<String, String> _webJsonHeaders() => {
        'Content-Type': 'application/json',
        if (_webSessionToken != null && _webSessionToken!.isNotEmpty)
          'X-Butterfly-Web-Token': _webSessionToken!,
      };

  Future<Map<String, Object?>> _fetchHostStatus() async {
    final res = await http
        .get(Uri.parse('$_hostBaseUrl/api/web/status'))
        .timeout(const Duration(seconds: 4));
    if (res.statusCode != 200) {
      throw Exception('Sync Host returned HTTP ${res.statusCode}');
    }
    final data = (jsonDecode(res.body) as Map).cast<String, Object?>();
    final token = data['webSessionToken']?.toString();
    if (token != null && token.isNotEmpty) {
      _webSessionToken = token;
    }
    return data;
  }

  Future<void> _refreshStatusOnly() async {
    try {
      final statusData = await _fetchHostStatus();
      final pairedDevices = _parseDevices(statusData['pairedDevices']);
      final activePairing = _parsePairing(statusData['activePairing']);
      final lanIps = ((statusData['lanIps'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false);
      final lanPort =
          (statusData['lanPort'] as num?)?.toInt() ?? kLanSyncDefaultPort;
      final hostEnv = statusData['environment']?.toString() == kLanSyncEnvDev
          ? kLanSyncEnvDev
          : kLanSyncEnvRelease;
      _emitState(
        _state.copyWith(
          hostReachable: true,
          environment: hostEnv,
          status: _state.status == LanSyncConnectionStatus.syncing
              ? LanSyncConnectionStatus.syncing
              : LanSyncConnectionStatus.connected,
          hostId: statusData['hostId']?.toString(),
          hostName: statusData['hostName']?.toString(),
          hostFingerprint: statusData['hostFingerprint']?.toString(),
          hostLanIps: lanIps,
          hostLanPort: lanPort,
          hostAddress: lanIps.isNotEmpty
              ? '${lanIps.first}:$lanPort'
              : '127.0.0.1:$lanPort',
          pairedDevices: pairedDevices,
          activePairing: activePairing,
          clearActivePairing: activePairing == null,
          clearErrorMessage: true,
        ),
      );
    } catch (_) {}
  }

  Future<void> _pullFullFromHost() async {
    _serverCursor = 0;
    _syncedBaseline.clear();
    backend.applyExternalBatch(() {
      backend.clearAll();
    });
    await _runSync(pushLocalDiffs: false);
  }

  void _onLocalMutation() {
    if (_state.isDemoMode || !_state.hostReachable) return;
    _pushDebounce?.cancel();
    _pushDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(pushPending());
    });
  }

  Future<void> _runSync({required bool pushLocalDiffs}) async {
    if (!_state.hostReachable || _state.isDemoMode) return;
    if (_syncInFlight) {
      _pendingSync = true;
      return;
    }
    _syncInFlight = true;
    _emitState(_state.copyWith(status: LanSyncConnectionStatus.syncing));

    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final outboundRows = <LanSyncRow>[];
      Map<String, Object?>? outboundPrefs;
      int? outboundPrefsTs;

      if (pushLocalDiffs) {
        final currentLive = WebRowCodec.exportAllLiveRows(backend);

        // 1. Detect newly added or modified rows.
        for (final entry in currentLive.entries) {
          final prev = _syncedBaseline[entry.key];
          if (prev == null ||
              prev.isDeleted ||
              WebRowCodec.canonicalContentHash(prev) !=
                  WebRowCodec.canonicalContentHash(entry.value)) {
            final stamped = entry.value.copyWith(
              updatedAt: nowMs,
              clearDeletedAt: true,
              data: {
                ...entry.value.data,
                'updated_at': nowMs,
                'deleted_at': null,
              },
            );
            outboundRows.add(stamped);
            _syncedBaseline[entry.key] = stamped;
          }
        }

        // 2. Detect locally removed rows -> emit soft-delete tombstones.
        for (final entry in _syncedBaseline.entries.toList()) {
          if (!entry.value.isDeleted && !currentLive.containsKey(entry.key)) {
            final tombstone = entry.value.copyWith(
              updatedAt: nowMs,
              deletedAt: nowMs,
              data: {
                ...entry.value.data,
                if (entry.value.table == 'account_qr_images')
                  'qr_image_base64': '',
                'updated_at': nowMs,
                'deleted_at': nowMs,
              },
            );
            outboundRows.add(tombstone);
            _syncedBaseline[entry.key] = tombstone;
          }
        }

        // 2b. Emit explicit tombstones for locally deleted QR images that may
        // not have existed in `_syncedBaseline` (e.g. migrated from legacy
        // inline `accounts.qr_image_base64` before removal).
        final qrTombstones = WebRowCodec.exportQrImageTombstones(backend);
        for (final entry in qrTombstones.entries) {
          final prev = _syncedBaseline[entry.key];
          if (prev == null ||
              !prev.isDeleted ||
              prev.updatedAt < entry.value.updatedAt) {
            final deletedAtMs = entry.value.deletedAt ??
                (entry.value.updatedAt > 0 ? entry.value.updatedAt : nowMs);
            final tombstone = entry.value.copyWith(
              updatedAt: deletedAtMs,
              deletedAt: deletedAtMs,
              data: {
                ...entry.value.data,
                'qr_image_base64': '',
                'updated_at': deletedAtMs,
                'deleted_at': deletedAtMs,
              },
            );
            outboundRows.add(tombstone);
            _syncedBaseline[entry.key] = tombstone;
          }
        }

        // 3. Detect preference edits.
        final currentPrefs = _prefsToMap(backend.preferences);
        if (_lastSyncedPrefs == null ||
            jsonEncode(_lastSyncedPrefs) != jsonEncode(currentPrefs)) {
          outboundPrefs = currentPrefs;
          outboundPrefsTs = nowMs;
          _lastSyncedPrefs = currentPrefs;
        }
      }

      final req = LanSyncDeltaRequest(
        sinceSeq: _serverCursor,
        deviceId: 'web-local',
        clientTimeMs: nowMs,
        rows: outboundRows,
        preferences: outboundPrefs,
        preferencesUpdatedAt: outboundPrefsTs,
      );

      final res = await http
          .post(
            Uri.parse('$_hostBaseUrl/api/web/sync'),
            headers: _webJsonHeaders(),
            body: jsonEncode(req.toJson()),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode != 200) {
        throw Exception('Sync failed (HTTP ${res.statusCode})');
      }

      final delta = LanSyncDeltaResponse.fromJson(
        (jsonDecode(res.body) as Map).cast<String, Object?>(),
      );

      if (delta.rows.isNotEmpty || delta.preferences != null) {
        backend.applyExternalBatch(() {
          WebRowCodec.applyRows(backend, delta.rows);
          for (final row in delta.rows) {
            _syncedBaseline['${row.table}:${row.uuid}'] = row;
          }
          if (delta.preferences != null) {
            _applyPrefs(delta.preferences!);
            _lastSyncedPrefs = _prefsToMap(backend.preferences);
          }
        });
      }

      _serverCursor = delta.serverSeq;
      _emitState(
        _state.copyWith(
          status: LanSyncConnectionStatus.connected,
          lastCursor: _serverCursor,
          lastSyncedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
          lastSyncSummary:
              'Pushed ${outboundRows.length}, pulled ${delta.rows.length}',
          clearErrorMessage: true,
        ),
      );
    } catch (e) {
      _emitState(
        _state.copyWith(
          status: LanSyncConnectionStatus.error,
          errorMessage: 'Web sync error: $e',
        ),
      );
    } finally {
      _syncInFlight = false;
      if (_pendingSync) {
        _pendingSync = false;
        unawaited(_runSync(pushLocalDiffs: true));
      }
    }
  }

  Map<String, Object?> _prefsToMap(AppPreferences prefs) => {
        'appDisplayName': prefs.appDisplayName,
        'dailySpendLimitMinor': prefs.dailySpendLimitMinor,
        'activeCurrencyCode': prefs.activeCurrencyCode,
        'fxRates': prefs.fxRates,
        if (prefs.fxRatesUpdatedEpochMs != null)
          'fxRatesUpdatedEpochMs': prefs.fxRatesUpdatedEpochMs,
      };

  void _applyPrefs(Map<String, Object?> map) {
    final fxRaw = map['fxRates'];
    final fxMap = <String, double>{};
    if (fxRaw is Map) {
      for (final e in fxRaw.entries) {
        final v = e.value;
        if (v is num) fxMap[e.key.toString()] = v.toDouble();
      }
    }
    backend.preferences = backend.preferences.copyWith(
      appDisplayName: map['appDisplayName']?.toString(),
      dailySpendLimitMinor: (map['dailySpendLimitMinor'] as num?)?.toInt(),
      activeCurrencyCode: map['activeCurrencyCode']?.toString(),
      fxRates: fxMap.isEmpty ? null : fxMap,
      fxRatesUpdatedEpochMs: (map['fxRatesUpdatedEpochMs'] as num?)?.toInt(),
    );
  }

  static List<LanSyncDevice> _parseDevices(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => LanSyncDevice.fromJson(m.cast<String, Object?>()))
        .toList(growable: false);
  }

  static LanSyncHostPairingSession? _parsePairing(Object? raw) {
    if (raw is! Map) return null;
    final session =
        LanSyncHostPairingSession.fromJson(raw.cast<String, Object?>());
    return session.isExpired ? null : session;
  }

  // --- SyncDriver ---

  @override
  Future<void> pushPending() => _runSync(pushLocalDiffs: true);

  @override
  Future<void> pullChanges() => _runSync(pushLocalDiffs: false);

  @override
  Future<void> resetCursor() async {
    _serverCursor = 0;
    await _pullFullFromHost();
  }

  // --- LanSyncBridge ---

  @override
  Future<void> reconnectHost({String? hostUrl}) async {
    if (hostUrl != null && hostUrl.trim().isNotEmpty) {
      _hostBaseUrl = hostUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    await _connectAndBootstrap();
  }

  @override
  Future<LanSyncHostPairingSession> startPairingSession() async {
    if (_webSessionToken == null) {
      await _fetchHostStatus();
    }
    final res = await http
        .post(
          Uri.parse('$_hostBaseUrl/api/web/pair/start'),
          headers: _webJsonHeaders(),
          body: '{}',
        )
        .timeout(const Duration(seconds: 5));
    if (res.statusCode != 200) {
      throw Exception('Failed to start pairing session (HTTP ${res.statusCode})');
    }
    final session = LanSyncHostPairingSession.fromJson(
      (jsonDecode(res.body) as Map).cast<String, Object?>(),
    );
    _emitState(_state.copyWith(activePairing: session));
    return session;
  }

  @override
  Future<void> cancelPairingSession() async {
    try {
      await http
          .post(
            Uri.parse('$_hostBaseUrl/api/web/pair/cancel'),
            headers: _webJsonHeaders(),
            body: '{}',
          )
          .timeout(const Duration(seconds: 5));
    } finally {
      _emitState(_state.copyWith(clearActivePairing: true));
    }
  }

  @override
  Future<void> revokeDevice(String deviceId) async {
    await http
        .post(
          Uri.parse('$_hostBaseUrl/api/web/devices/revoke'),
          headers: _webJsonHeaders(),
          body: jsonEncode({'deviceId': deviceId}),
        )
        .timeout(const Duration(seconds: 5));
    await _refreshStatusOnly();
  }

  @override
  Future<void> setDemoMode(bool demoMode) async {
    if (demoMode) {
      _emitState(_state.copyWith(isDemoMode: true));
      backend.loadDemoData();
    } else {
      if (!_state.hostReachable) {
        await _connectAndBootstrap();
        if (!_state.hostReachable) return;
      }
      _emitState(_state.copyWith(isDemoMode: false));
      await _pullFullFromHost();
    }
  }

  @override
  Future<void> resetHostData() async {
    if (_webSessionToken == null) {
      await _fetchHostStatus();
    }
    final res = await http
        .post(
          Uri.parse('$_hostBaseUrl/api/web/reset'),
          headers: _webJsonHeaders(),
          body: '{}',
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Failed to clear host cache (HTTP ${res.statusCode})');
    }
    final decoded = (jsonDecode(res.body) as Map).cast<String, Object?>();
    _serverCursor = (decoded['serverSeq'] as num?)?.toInt() ?? _serverCursor;

    if (!_state.isDemoMode) {
      backend.applyExternalBatch(() {
        backend.clearAll();
      });
    }
    _syncedBaseline.clear();
    _lastSyncedPrefs = null;
    await _refreshStatusOnly();
    _emitState(
      _state.copyWith(
        lastCursor: _serverCursor,
        lastSyncSummary: 'Cleared PC host cache',
        clearErrorMessage: true,
      ),
    );
  }

  @override
  Future<void> syncNow() => _runSync(pushLocalDiffs: true);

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
  }) async {}

  @override
  Future<void> pairFromQrUri(String qrUri) async {}

  @override
  Future<void> unpair() async {}

  @override
  Future<void> setAutoSyncEnabled(bool enabled) async {}

  void dispose() {
    _disposed = true;
    _pushDebounce?.cancel();
    _reconnectTimer?.cancel();
    _ws?.close();
    _lanStateCtrl.close();
    _syncSnapCtrl.close();
  }
}
