// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:butterfly_core/core.dart';
import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'sync_store.dart';

class _PendingPairingChallenge {
  final String challengeId;
  final SecretKey pairingKey;
  final String clientNonceB64;
  final String serverNonceB64;
  final int expiresAtEpochMs;

  const _PendingPairingChallenge({
    required this.challengeId,
    required this.pairingKey,
    required this.clientNonceB64,
    required this.serverNonceB64,
    required this.expiresAtEpochMs,
  });
}

class _PayloadTooLargeException implements Exception {
  final int maxBytes;
  const _PayloadTooLargeException(this.maxBytes);
}

class _ActivePairingState {
  final LanSyncHostPairingSession session;
  int failedAttempts = 0;
  final Map<String, _PendingPairingChallenge> challenges = {};

  _ActivePairingState(this.session);
}

/// Dual-listener PC LAN Sync Host:
/// 1. Localhost-only Web UI API (`127.0.0.1:48764`) for Flutter Web in Chrome.
/// 2. Encrypted LAN Sync API (`0.0.0.0:48765`) for paired Android devices.
/// 3. UDP Discovery broadcaster & probe responder (`0.0.0.0:48766`) so Mobile
///    auto-discovers this PC on Wi-Fi.
class LanSyncHostServer {
  static const int defaultMaxControlBodyBytes = 64 * 1024;
  static const int defaultMaxSyncBodyBytes = 32 * 1024 * 1024;
  static const int maxPendingChallenges = 8;
  static const int maxPairRequestsPerWindow = 10;
  static const int pairRateWindowMs = 10000;

  final SyncHostStore store;
  final String environment;
  final int lanPort;
  final int webPort;
  final int discoveryPort;
  final bool enableDiscovery;
  final Directory? webRootDir;
  final int maxControlBodyBytes;
  final int maxSyncBodyBytes;
  final void Function(String line)? logger;

  HttpServer? _lanServer;
  HttpServer? _webServer;
  RawDatagramSocket? _udpSocket;
  Timer? _beaconTimer;
  Timer? _pairingExpiryTimer;

  final String _webSessionToken =
      base64Url.encode(LanSyncCrypto.randomBytes(24));
  final LanSyncNonceReplayGuard _replayGuard = LanSyncNonceReplayGuard();
  final Map<String, List<int>> _pairRateByIp = {};
  final Set<WebSocket> _webSockets = {};
  final Map<String, Set<WebSocket>> _mobileSockets = {};
  _ActivePairingState? _activePairing;
  List<String> _cachedLanIps = const [];

  LanSyncHostServer({
    required this.store,
    this.environment = kLanSyncEnvRelease,
    this.lanPort = kLanSyncDefaultPort,
    this.webPort = kLanSyncWebApiDefaultPort,
    this.discoveryPort = kLanSyncDiscoveryPort,
    this.enableDiscovery = true,
    this.webRootDir,
    this.maxControlBodyBytes = defaultMaxControlBodyBytes,
    this.maxSyncBodyBytes = defaultMaxSyncBodyBytes,
    this.logger,
  });

  int get boundLanPort => _lanServer?.port ?? lanPort;
  int get boundWebPort => _webServer?.port ?? webPort;
  List<String> get lanIps => _cachedLanIps;
  String get webSessionToken => _webSessionToken;

  LanSyncHostPairingSession? get activePairingSession {
    final active = _activePairing;
    if (active == null) return null;
    if (active.session.isExpired) {
      _activePairing = null;
      return null;
    }
    return active.session;
  }

  void _log(String msg) => logger?.call(msg);

  /// Starts both HTTP servers and (optionally) the UDP discovery broadcaster.
  Future<void> start() async {
    _cachedLanIps = await discoverLanIps();

    _webServer = await HttpServer.bind(InternetAddress.loopbackIPv4, webPort);
    _webServer!.listen(_handleWebRequest);

    _lanServer = await HttpServer.bind(InternetAddress.anyIPv4, lanPort);
    _lanServer!.listen(_handleLanRequest);

    if (enableDiscovery) {
      await _startDiscoveryBroadcaster();
    }

    if (webRootDir != null) {
      _log(
        'Web App + API listening on http://127.0.0.1:$boundWebPort '
        '(serving ${webRootDir!.path}, localhost-only)',
      );
    } else {
      _log(
        'Web UI API listening on http://127.0.0.1:$boundWebPort (localhost-only)',
      );
    }
    _log(
      'Encrypted LAN Sync API listening on 0.0.0.0:$boundLanPort '
      '(LAN IPs: ${_cachedLanIps.isEmpty ? "none detected" : _cachedLanIps.join(", ")})',
    );
    _log('Host ID: ${store.hostId} | Fingerprint: ${store.hostFingerprint}');
  }

  /// Gracefully shuts down servers, sockets, and timers.
  Future<void> stop() async {
    _beaconTimer?.cancel();
    _pairingExpiryTimer?.cancel();
    _udpSocket?.close();
    for (final ws in _webSockets.toList()) {
      await ws.close();
    }
    _webSockets.clear();
    for (final set in _mobileSockets.values) {
      for (final ws in set.toList()) {
        await ws.close();
      }
    }
    _mobileSockets.clear();
    await _lanServer?.close(force: true);
    await _webServer?.close(force: true);
    _lanServer = null;
    _webServer = null;
  }

  /// Starts a fresh 2-minute 6-digit PIN + QR pairing session.
  Future<LanSyncHostPairingSession> startPairingSession() async {
    _cachedLanIps = await discoverLanIps();
    final primaryIp =
        _cachedLanIps.isNotEmpty ? _cachedLanIps.first : '127.0.0.1';
    final pin = LanSyncCrypto.generateSixDigitPin();
    final expiresAt =
        DateTime.now().millisecondsSinceEpoch + kLanSyncPairingTtlMs;
    final qr = LanPairingQrPayload(
      environment: environment,
      hostIp: primaryIp,
      port: boundLanPort,
      hostId: store.hostId,
      hostFingerprint: store.hostFingerprint,
      hostName: store.hostName,
      pin: pin,
    );
    final session = LanSyncHostPairingSession(
      pin: pin,
      expiresAtEpochMs: expiresAt,
      qrUri: qr.toUriString(),
      hostId: store.hostId,
      hostName: store.hostName,
      hostFingerprint: store.hostFingerprint,
      environment: environment,
      lanIps: _cachedLanIps,
      port: boundLanPort,
    );
    _activePairing = _ActivePairingState(session);
    _pairingExpiryTimer?.cancel();
    _pairingExpiryTimer = Timer(
      const Duration(milliseconds: kLanSyncPairingTtlMs),
      () {
        if (_activePairing?.session.pin == pin) {
          _activePairing = null;
          _broadcastWebEvent({'type': 'status_changed'});
          _broadcastBeaconNow();
        }
      },
    );
    _broadcastWebEvent({'type': 'status_changed'});
    _broadcastBeaconNow();
    _log(
      'Pairing session started (PIN expires in ${kLanSyncPairingTtlMs ~/ 1000}s, '
      'LAN IP: $primaryIp:$boundLanPort)',
    );
    return session;
  }

  void cancelPairingSession() {
    _activePairing = null;
    _pairingExpiryTimer?.cancel();
    _broadcastWebEvent({'type': 'status_changed'});
    _broadcastBeaconNow();
  }

  // =========================================================================
  // 1. Localhost-Only Web UI API (127.0.0.1:48764)
  // =========================================================================

  Future<void> _handleWebRequest(HttpRequest req) async {
    try {
      final remote = req.connectionInfo?.remoteAddress;
      if (remote == null || !remote.isLoopback) {
        req.response.statusCode = HttpStatus.forbidden;
        await req.response.close();
        return;
      }

      // Guard against DNS rebinding against 127.0.0.1.
      if (!_hasLoopbackHostHeader(req)) {
        await _sendJson(req, HttpStatus.forbidden, {
          'error': 'Forbidden Host header.',
        });
        return;
      }

      final path = req.uri.path;
      if (path.startsWith('/api/')) {
        final origin = req.headers.value('origin');
        if (origin != null && !_isLoopbackOrigin(origin)) {
          await _sendJson(req, HttpStatus.forbidden, {
            'error': 'Cross-origin localhost request rejected.',
          });
          return;
        }
        final secFetchSite =
            req.headers.value('sec-fetch-site')?.toLowerCase().trim();
        if (secFetchSite == 'cross-site') {
          await _sendJson(req, HttpStatus.forbidden, {
            'error': 'Cross-site fetch rejected.',
          });
          return;
        }
      }

      _applyLocalhostCors(req);
      if (req.method == 'OPTIONS') {
        req.response.statusCode = HttpStatus.noContent;
        await req.response.close();
        return;
      }

      if (path == '/api/web/ws' && WebSocketTransformer.isUpgradeRequest(req)) {
        final wsToken = req.uri.queryParameters['token'] ??
            req.headers.value('x-butterfly-web-token') ??
            '';
        if (!LanSyncCrypto.verifyProofConstantTime(
          wsToken,
          _webSessionToken,
        )) {
          await _sendJson(req, HttpStatus.forbidden, {
            'error': 'Missing or invalid Web session token.',
          });
          return;
        }
        final ws = await WebSocketTransformer.upgrade(req);
        _webSockets.add(ws);
        ws.listen(
          (_) {},
          onDone: () => _webSockets.remove(ws),
          onError: (_) => _webSockets.remove(ws),
        );
        return;
      }

      if (req.method == 'GET' && path == '/api/web/status') {
        _cachedLanIps = await discoverLanIps();
        await _sendJson(req, HttpStatus.ok, {
          'hostId': store.hostId,
          'hostName': store.hostName,
          'hostFingerprint': store.hostFingerprint,
          'environment': environment,
          'lanIps': _cachedLanIps,
          'lanPort': boundLanPort,
          'serverSeq': store.serverSeq,
          'rowCount': store.totalRowCount,
          'webSessionToken': _webSessionToken,
          'pairedDevices': store.pairedDevices
              .map((d) => d.toJson())
              .toList(growable: false),
          'activePairing': activePairingSession?.toJson(),
        });
        return;
      }

      if (req.method == 'POST' && path.startsWith('/api/web/')) {
        if (!_hasJsonContentType(req)) {
          await _sendJson(req, HttpStatus.unsupportedMediaType, {
            'error': 'Content-Type must be application/json.',
          });
          return;
        }
        final token = req.headers.value('x-butterfly-web-token') ?? '';
        if (!LanSyncCrypto.verifyProofConstantTime(token, _webSessionToken)) {
          await _sendJson(req, HttpStatus.forbidden, {
            'error': 'Missing or invalid X-Butterfly-Web-Token.',
          });
          return;
        }
      }

      if (req.method == 'POST' && path == '/api/web/pair/start') {
        await _readJsonBody(req, maxBytes: maxControlBodyBytes);
        final session = await startPairingSession();
        await _sendJson(req, HttpStatus.ok, session.toJson());
        return;
      }

      if (req.method == 'POST' && path == '/api/web/pair/cancel') {
        await _readJsonBody(req, maxBytes: maxControlBodyBytes);
        cancelPairingSession();
        await _sendJson(req, HttpStatus.ok, {'ok': true});
        return;
      }

      if (req.method == 'POST' && path == '/api/web/devices/revoke') {
        final body = await _readJsonBody(req, maxBytes: maxControlBodyBytes);
        final deviceId = body['deviceId']?.toString() ?? '';
        if (deviceId.isEmpty) {
          await _sendJson(req, HttpStatus.badRequest, {
            'error': 'Missing deviceId',
          });
          return;
        }
        final removed = await store.revokeDevice(deviceId);
        await _closeMobileSockets(deviceId);
        _broadcastWebEvent({'type': 'status_changed'});
        await _sendJson(req, HttpStatus.ok, {'ok': removed});
        return;
      }

      if (req.method == 'POST' && path == '/api/web/reset') {
        await _readJsonBody(req, maxBytes: maxControlBodyBytes);
        await store.clearAllLedgerData();
        _log('Web cleared host ledger cache -> serverSeq=${store.serverSeq}');
        _broadcastWebEvent({'type': 'status_changed'});
        await _sendJson(req, HttpStatus.ok, {
          'ok': true,
          'serverSeq': store.serverSeq,
        });
        return;
      }

      if (req.method == 'POST' && path == '/api/web/sync') {
        final body = await _readJsonBody(req, maxBytes: maxSyncBodyBytes);
        final deltaReq = LanSyncDeltaRequest.fromJson(body);
        final res = await store.mergeDelta(deltaReq);
        if (res.acceptedCount > 0) {
          _log(
            'Web pushed ${res.acceptedCount} change(s) -> serverSeq=${res.serverSeq}',
          );
          _broadcastMobileEvent({
            'type': 'data_changed',
            'serverSeq': res.serverSeq,
          });
          _broadcastWebEvent({
            'type': 'data_changed',
            'serverSeq': res.serverSeq,
            'source': 'web',
          });
        }
        await _sendJson(req, HttpStatus.ok, res.toJson());
        return;
      }

      if ((req.method == 'GET' || req.method == 'HEAD') &&
          !path.startsWith('/api/') &&
          webRootDir != null) {
        await _serveStaticWebAsset(req, webRootDir!);
        return;
      }

      await _sendJson(req, HttpStatus.notFound, {'error': 'Not found'});
    } on _PayloadTooLargeException catch (e) {
      await _sendJson(req, HttpStatus.requestEntityTooLarge, {
        'error': 'Request body exceeds maximum size (${e.maxBytes} bytes).',
      });
    } on FormatException catch (e) {
      await _sendJson(req, HttpStatus.badRequest, {
        'error': e.message,
      });
    } catch (e) {
      await _sendJson(req, HttpStatus.internalServerError, {
        'error': e.toString(),
      });
    }
  }

  Future<void> _serveStaticWebAsset(HttpRequest req, Directory root) async {
    final rootPath = p.canonicalize(root.path);
    String decodedPath;
    try {
      decodedPath = Uri.decodeComponent(req.uri.path);
    } catch (_) {
      req.response.statusCode = HttpStatus.badRequest;
      await req.response.close();
      return;
    }

    if (decodedPath.contains('\u0000') || decodedPath.contains('\\')) {
      req.response.statusCode = HttpStatus.forbidden;
      await req.response.close();
      return;
    }

    var relative = decodedPath.startsWith('/')
        ? decodedPath.substring(1)
        : decodedPath;
    if (relative.isEmpty || relative.endsWith('/')) {
      relative = '${relative}index.html';
    }

    final segments = relative.split('/');
    if (segments.any((s) => s == '..')) {
      req.response.statusCode = HttpStatus.forbidden;
      await req.response.close();
      return;
    }

    final candidatePath = p.canonicalize(p.joinAll([rootPath, ...segments]));
    if (!p.equals(candidatePath, rootPath) &&
        !p.isWithin(rootPath, candidatePath)) {
      req.response.statusCode = HttpStatus.forbidden;
      await req.response.close();
      return;
    }

    var file = File(candidatePath);
    if (!await file.exists()) {
      // SPA client-side route fallback to index.html for extensionless routes.
      if (!p.basename(relative).contains('.')) {
        file = File(p.join(rootPath, 'index.html'));
      }
      if (!await file.exists()) {
        req.response.statusCode = HttpStatus.notFound;
        req.response.write('Not found');
        await req.response.close();
        return;
      }
    }

    final ext = p.extension(file.path).toLowerCase();
    req.response.headers.contentType = _contentTypeForExtension(ext);
    final fileName = p.basename(file.path).toLowerCase();
    if (fileName == 'index.html' ||
        fileName == 'flutter_bootstrap.js' ||
        fileName == 'flutter_service_worker.js' ||
        fileName == 'manifest.json' ||
        fileName == 'version.json') {
      req.response.headers.set('Cache-Control', 'no-cache');
    } else {
      req.response.headers.set('Cache-Control', 'public, max-age=3600');
    }

    req.response.statusCode = HttpStatus.ok;
    if (req.method == 'HEAD') {
      req.response.headers.contentLength = await file.length();
      await req.response.close();
      return;
    }

    await req.response.addStream(file.openRead());
    await req.response.close();
  }

  static ContentType _contentTypeForExtension(String ext) {
    return switch (ext) {
      '.html' || '.htm' => ContentType.html,
      '.js' || '.mjs' => ContentType('application', 'javascript', charset: 'utf-8'),
      '.css' => ContentType('text', 'css', charset: 'utf-8'),
      '.json' => ContentType.json,
      '.wasm' => ContentType('application', 'wasm'),
      '.svg' => ContentType('image', 'svg+xml'),
      '.png' => ContentType('image', 'png'),
      '.jpg' || '.jpeg' => ContentType('image', 'jpeg'),
      '.gif' => ContentType('image', 'gif'),
      '.webp' => ContentType('image', 'webp'),
      '.ico' => ContentType('image', 'x-icon'),
      '.ttf' => ContentType('font', 'ttf'),
      '.otf' => ContentType('font', 'otf'),
      '.woff' => ContentType('font', 'woff'),
      '.woff2' => ContentType('font', 'woff2'),
      '.txt' => ContentType.text,
      _ => ContentType.binary,
    };
  }

  void _applyLocalhostCors(HttpRequest req) {
    final origin = req.headers.value('origin');
    if (origin != null && _isLoopbackOrigin(origin)) {
      req.response.headers.set('Access-Control-Allow-Origin', origin);
      req.response.headers.set('Vary', 'Origin');
    }
    req.response.headers.set(
      'Access-Control-Allow-Methods',
      'GET, POST, OPTIONS',
    );
    req.response.headers.set(
      'Access-Control-Allow-Headers',
      'Content-Type, Authorization, X-Butterfly-Web-Token',
    );
  }

  static bool _isLoopbackOrigin(String origin) {
    final uri = Uri.tryParse(origin);
    if (uri == null) return false;
    return (uri.scheme == 'http' || uri.scheme == 'https') &&
        (uri.host == 'localhost' ||
            uri.host == '127.0.0.1' ||
            uri.host == '[::1]' ||
            uri.host == '::1');
  }

  static bool _hasLoopbackHostHeader(HttpRequest req) {
    final rawHost = req.headers.host ?? req.headers.value('host') ?? '';
    if (rawHost.isEmpty) return true;
    final hostOnly = rawHost.startsWith('[')
        ? rawHost.split(']').first.substring(1)
        : rawHost.split(':').first;
    final normalized = hostOnly.trim().toLowerCase();
    return normalized == '127.0.0.1' ||
        normalized == 'localhost' ||
        normalized == '::1';
  }

  static bool _hasJsonContentType(HttpRequest req) {
    final ct = req.headers.contentType;
    return ct != null && ct.mimeType.toLowerCase() == 'application/json';
  }

  bool _allowPairingRequestFromIp(String ip) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final cutoff = now - pairRateWindowMs;
    _pairRateByIp.removeWhere((_, timestamps) {
      timestamps.removeWhere((ts) => ts < cutoff);
      return timestamps.isEmpty;
    });
    final list = _pairRateByIp.putIfAbsent(ip, () => <int>[]);
    if (list.length >= maxPairRequestsPerWindow) {
      return false;
    }
    list.add(now);
    return true;
  }

  // =========================================================================
  // 2. Encrypted LAN Sync API (0.0.0.0:48765)
  // =========================================================================

  Future<void> _handleLanRequest(HttpRequest req) async {
    try {
      final path = req.uri.path;

      if (path == '/api/lan/ws' && WebSocketTransformer.isUpgradeRequest(req)) {
        await _handleMobileWebSocket(req);
        return;
      }

      if (req.method == 'GET' && path == '/api/lan/ping') {
        await _sendJson(req, HttpStatus.ok, {
          'v': kLanSyncProtocolVersion,
          'environment': environment,
          'hostId': store.hostId,
          'hostName': store.hostName,
          'hostFingerprint': store.hostFingerprint,
          'pairingActive': activePairingSession != null,
        });
        return;
      }

      if (req.method == 'POST' && path.startsWith('/api/lan/')) {
        if (!_hasJsonContentType(req)) {
          await _sendJson(req, HttpStatus.unsupportedMediaType, {
            'error': 'Content-Type must be application/json.',
          });
          return;
        }
      }

      if (req.method == 'POST' && path == '/api/lan/pair/init') {
        await _handlePairInit(req);
        return;
      }

      if (req.method == 'POST' && path == '/api/lan/pair/complete') {
        await _handlePairComplete(req);
        return;
      }

      if (req.method == 'POST' && path == '/api/lan/sync') {
        await _handleEncryptedSync(req);
        return;
      }

      if (req.method == 'POST' && path == '/api/lan/unpair') {
        await _handleEncryptedUnpair(req);
        return;
      }

      await _sendJson(req, HttpStatus.notFound, {'error': 'Not found'});
    } on _PayloadTooLargeException catch (e) {
      await _sendJson(req, HttpStatus.requestEntityTooLarge, {
        'error': 'Request body exceeds maximum size (${e.maxBytes} bytes).',
      });
    } on FormatException catch (e) {
      await _sendJson(req, HttpStatus.badRequest, {
        'error': e.message,
      });
    } catch (e) {
      await _sendJson(req, HttpStatus.internalServerError, {
        'error': e.toString(),
      });
    }
  }

  Future<void> _handlePairInit(HttpRequest req) async {
    final remoteIp = req.connectionInfo?.remoteAddress.address ?? 'unknown';
    if (!_allowPairingRequestFromIp(remoteIp)) {
      await _sendJson(req, HttpStatus.tooManyRequests, {
        'error': 'Too many pairing requests. Please wait a few seconds.',
      });
      return;
    }

    final active = _activePairing;
    if (active == null || active.session.isExpired) {
      _activePairing = null;
      await _sendJson(req, HttpStatus.forbidden, {
        'error': 'No active pairing session on PC. Click "Pair New Device" on Web first.',
      });
      return;
    }
    if (active.failedAttempts >= kLanSyncMaxPairingAttempts) {
      _activePairing = null;
      _broadcastWebEvent({'type': 'status_changed'});
      await _sendJson(req, HttpStatus.tooManyRequests, {
        'error': 'Pairing locked after too many failed attempts. Start a new pairing session on Web.',
      });
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    active.challenges.removeWhere((_, c) => nowMs >= c.expiresAtEpochMs);
    if (active.challenges.length >= maxPendingChallenges) {
      await _sendJson(req, HttpStatus.tooManyRequests, {
        'error': 'Too many pending pairing challenges. Try again shortly.',
      });
      return;
    }

    final body = await _readJsonBody(req, maxBytes: maxControlBodyBytes);
    final clientEnv = body['environment']?.toString();
    if (clientEnv != null &&
        clientEnv.isNotEmpty &&
        clientEnv != environment) {
      await _sendJson(req, HttpStatus.forbidden, {
        'error':
            'Environment mismatch: a $clientEnv app cannot pair with a $environment Web Sync Host.',
      });
      return;
    }

    final clientPubB64 = body['clientEphemeralPubKeyB64']?.toString() ?? '';
    final clientNonceB64 = body['clientNonceB64']?.toString() ?? '';
    if (clientPubB64.isEmpty || clientNonceB64.isEmpty) {
      await _sendJson(req, HttpStatus.badRequest, {
        'error': 'Missing client ephemeral key or nonce.',
      });
      return;
    }

    final clientPubBytes = base64Decode(clientPubB64);
    if (clientPubBytes.length != 32) {
      await _sendJson(req, HttpStatus.badRequest, {
        'error': 'Invalid X25519 public key length.',
      });
      return;
    }

    final serverKp = await LanSyncCrypto.generateX25519KeyPair();
    final serverPub = await serverKp.extractPublicKey();
    final serverNonceB64 = base64Encode(LanSyncCrypto.randomBytes(16));
    final challengeId = newUuidV7();

    final pairingKey = await LanSyncCrypto.derivePairingKey(
      localKeyPair: serverKp,
      remotePublicKeyBytes: clientPubBytes,
      pin: active.session.pin,
      hostId: store.hostId,
      clientNonceB64: clientNonceB64,
      serverNonceB64: serverNonceB64,
    );

    active.challenges[challengeId] = _PendingPairingChallenge(
      challengeId: challengeId,
      pairingKey: pairingKey,
      clientNonceB64: clientNonceB64,
      serverNonceB64: serverNonceB64,
      expiresAtEpochMs: active.session.expiresAtEpochMs,
    );

    // SECURITY: Never emit serverProofB64 in /pair/init! Returning a PIN-bound
    // MAC before the client authenticates would allow an offline 10^6 PIN
    // brute-force oracle on Wi-Fi. Server proof is returned only in
    // /pair/complete after verifying clientProofB64.
    await _sendJson(req, HttpStatus.ok, {
      'v': kLanSyncProtocolVersion,
      'environment': environment,
      'challengeId': challengeId,
      'hostId': store.hostId,
      'hostName': store.hostName,
      'hostFingerprint': store.hostFingerprint,
      'serverEphemeralPubKeyB64': base64Encode(serverPub.bytes),
      'serverNonceB64': serverNonceB64,
    });
  }

  Future<void> _handlePairComplete(HttpRequest req) async {
    final remoteIp = req.connectionInfo?.remoteAddress.address ?? 'unknown';
    if (!_allowPairingRequestFromIp(remoteIp)) {
      await _sendJson(req, HttpStatus.tooManyRequests, {
        'error': 'Too many pairing requests. Please wait a few seconds.',
      });
      return;
    }

    final active = _activePairing;
    if (active == null || active.session.isExpired) {
      _activePairing = null;
      await _sendJson(req, HttpStatus.forbidden, {
        'error': 'Pairing session expired. Start a new session on Web.',
      });
      return;
    }
    if (active.failedAttempts >= kLanSyncMaxPairingAttempts) {
      _activePairing = null;
      _broadcastWebEvent({'type': 'status_changed'});
      await _sendJson(req, HttpStatus.tooManyRequests, {
        'error': 'Pairing locked after too many failed attempts. Start a new pairing session on Web.',
      });
      return;
    }

    final body = await _readJsonBody(req, maxBytes: maxControlBodyBytes);
    final challengeId = body['challengeId']?.toString() ?? '';
    final clientProof = body['clientProofB64']?.toString() ?? '';
    final encryptedDevice = body['encryptedDevice'];

    final challenge = active.challenges.remove(challengeId);
    if (challenge == null ||
        DateTime.now().millisecondsSinceEpoch >= challenge.expiresAtEpochMs) {
      await _sendJson(req, HttpStatus.unauthorized, {
        'error': 'Invalid or expired pairing challenge.',
      });
      return;
    }

    final expectedClientProof = await LanSyncCrypto.computePairingProof(
      pairingKey: challenge.pairingKey,
      role: 'client-proof',
      hostId: store.hostId,
      clientNonceB64: challenge.clientNonceB64,
      serverNonceB64: challenge.serverNonceB64,
    );

    if (!LanSyncCrypto.verifyProofConstantTime(
      expectedClientProof,
      clientProof,
    )) {
      active.failedAttempts++;
      if (active.failedAttempts >= kLanSyncMaxPairingAttempts) {
        _activePairing = null;
        _broadcastWebEvent({'type': 'status_changed'});
      }
      await _sendJson(req, HttpStatus.unauthorized, {
        'error': 'Incorrect pairing PIN or proof mismatch.',
      });
      return;
    }

    if (encryptedDevice is! Map) {
      await _sendJson(req, HttpStatus.badRequest, {
        'error': 'Missing encrypted device metadata.',
      });
      return;
    }

    final pairingKeyBytes = await challenge.pairingKey.extractBytes();
    Map<String, Object?> clearDevice;
    try {
      clearDevice = await LanSyncCrypto.decryptEnvelope(
        keyBytes: pairingKeyBytes,
        envelope: encryptedDevice.cast<String, Object?>(),
        expectedDirection: 'pair',
        nonceGuard: _replayGuard.accept,
      );
    } catch (_) {
      active.failedAttempts++;
      if (active.failedAttempts >= kLanSyncMaxPairingAttempts) {
        _activePairing = null;
        _broadcastWebEvent({'type': 'status_changed'});
      }
      await _sendJson(req, HttpStatus.unauthorized, {
        'error': 'Invalid encrypted device pairing envelope.',
      });
      return;
    }

    final clientEnv = clearDevice['environment']?.toString();
    if (clientEnv != null &&
        clientEnv.isNotEmpty &&
        clientEnv != environment) {
      await _sendJson(req, HttpStatus.forbidden, {
        'error':
            'Environment mismatch: a $clientEnv app cannot pair with a $environment Web Sync Host.',
      });
      return;
    }

    final deviceId = clearDevice['deviceId']?.toString() ?? newUuidV7();
    final deviceName = clearDevice['deviceName']?.toString().trim();
    final safeName = (deviceName == null || deviceName.isEmpty)
        ? 'Android Phone'
        : deviceName;

    final syncKeyBytes = await LanSyncCrypto.deriveDeviceSyncKeyBytes(
      pairingKey: challenge.pairingKey,
      deviceId: deviceId,
    );
    final serverProof = await LanSyncCrypto.computePairingProof(
      pairingKey: challenge.pairingKey,
      role: 'server-proof',
      hostId: store.hostId,
      clientNonceB64: challenge.clientNonceB64,
      serverNonceB64: challenge.serverNonceB64,
    );

    await store.addPairedDevice(
      PairedDeviceRecord(
        deviceId: deviceId,
        deviceName: safeName,
        syncKeyB64: base64Encode(syncKeyBytes),
        pairedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    // One-time pairing PIN is consumed immediately on success.
    _activePairing = null;
    _pairingExpiryTimer?.cancel();
    _broadcastWebEvent({'type': 'status_changed'});
    _broadcastBeaconNow();
    _log('Paired new mobile device "$safeName" ($deviceId)');

    final responseEnvelope = await LanSyncCrypto.encryptEnvelope(
      keyBytes: syncKeyBytes,
      deviceId: deviceId,
      direction: 'pair_res',
      payload: {
        'ok': true,
        'hostId': store.hostId,
        'hostName': store.hostName,
        'hostFingerprint': store.hostFingerprint,
        'serverSeq': store.serverSeq,
        'serverProofB64': serverProof,
      },
    );
    await _sendJson(req, HttpStatus.ok, responseEnvelope);
  }

  Future<void> _handleEncryptedSync(HttpRequest req) async {
    final envelope = await _readJsonBody(req, maxBytes: maxSyncBodyBytes);
    final deviceId = envelope['deviceId']?.toString() ?? '';
    final device = store.getPairedDevice(deviceId);
    if (device == null) {
      await _sendJson(req, HttpStatus.unauthorized, {
        'error': 'Device is not paired or was revoked on PC.',
      });
      return;
    }

    Map<String, Object?> clear;
    try {
      clear = await LanSyncCrypto.decryptEnvelope(
        keyBytes: device.syncKeyBytes,
        envelope: envelope,
        expectedDirection: 'req',
        nonceGuard: _replayGuard.accept,
      );
    } catch (e) {
      await _sendJson(req, HttpStatus.unauthorized, {
        'error': 'Encrypted sync authentication failed: $e',
      });
      return;
    }

    final deltaReq = LanSyncDeltaRequest.fromJson(clear);
    final deltaRes = await store.mergeDelta(deltaReq);
    final now = DateTime.now().millisecondsSinceEpoch;
    await store.touchDeviceSynced(deviceId, now);

    if (deltaRes.acceptedCount > 0) {
      _log(
        'Mobile "${device.deviceName}" synced ${deltaRes.acceptedCount} '
        'change(s) -> serverSeq=${deltaRes.serverSeq} '
        '(returning ${deltaRes.rows.length} row(s))',
      );
      _broadcastWebEvent({
        'type': 'data_changed',
        'serverSeq': deltaRes.serverSeq,
        'source': deviceId,
      });
      _broadcastMobileEvent(
        {
          'type': 'data_changed',
          'serverSeq': deltaRes.serverSeq,
        },
        excludeDeviceId: deviceId,
      );
    } else {
      _broadcastWebEvent({'type': 'status_changed'});
    }

    final responseEnvelope = await LanSyncCrypto.encryptEnvelope(
      keyBytes: device.syncKeyBytes,
      deviceId: deviceId,
      direction: 'res',
      payload: deltaRes.toJson(),
    );
    await _sendJson(req, HttpStatus.ok, responseEnvelope);
  }

  Future<void> _handleEncryptedUnpair(HttpRequest req) async {
    final envelope = await _readJsonBody(req, maxBytes: maxControlBodyBytes);
    final deviceId = envelope['deviceId']?.toString() ?? '';
    final device = store.getPairedDevice(deviceId);
    if (device == null) {
      await _sendJson(req, HttpStatus.ok, {'ok': true});
      return;
    }
    try {
      await LanSyncCrypto.decryptEnvelope(
        keyBytes: device.syncKeyBytes,
        envelope: envelope,
        expectedDirection: 'unpair',
        nonceGuard: _replayGuard.accept,
      );
    } catch (_) {
      await _sendJson(req, HttpStatus.unauthorized, {'error': 'Unauthorized'});
      return;
    }
    await store.revokeDevice(deviceId);
    await _closeMobileSockets(deviceId);
    _broadcastWebEvent({'type': 'status_changed'});
    _log('Mobile device "${device.deviceName}" ($deviceId) unpaired.');
    await _sendJson(req, HttpStatus.ok, {'ok': true});
  }

  Future<void> _handleMobileWebSocket(HttpRequest req) async {
    final ws = await WebSocketTransformer.upgrade(req);
    String? authenticatedDeviceId;
    final authTimer = Timer(const Duration(seconds: 5), () {
      if (authenticatedDeviceId == null) {
        ws.close(WebSocketStatus.policyViolation, 'Auth timeout');
      }
    });

    ws.listen(
      (message) async {
        if (authenticatedDeviceId != null) return;
        final rawMsg = message.toString();
        if (rawMsg.length > 16 * 1024) {
          authTimer.cancel();
          await ws.close(WebSocketStatus.messageTooBig, 'Payload too large');
          return;
        }
        try {
          final decoded = jsonDecode(rawMsg);
          if (decoded is! Map) {
            await ws.close(WebSocketStatus.policyViolation, 'Invalid auth');
            return;
          }
          final env = decoded.cast<String, Object?>();
          final deviceId = env['deviceId']?.toString() ?? '';
          final device = store.getPairedDevice(deviceId);
          if (device == null) {
            await ws.close(WebSocketStatus.policyViolation, 'Unpaired device');
            return;
          }
          await LanSyncCrypto.decryptEnvelope(
            keyBytes: device.syncKeyBytes,
            envelope: env,
            expectedDirection: 'ws_auth',
            nonceGuard: _replayGuard.accept,
          );
          authTimer.cancel();
          authenticatedDeviceId = deviceId;
          _mobileSockets.putIfAbsent(deviceId, () => <WebSocket>{}).add(ws);
          ws.add(
            jsonEncode({
              'type': 'ready',
              'serverSeq': store.serverSeq,
            }),
          );
        } catch (_) {
          authTimer.cancel();
          await ws.close(WebSocketStatus.policyViolation, 'Auth failed');
        }
      },
      onDone: () {
        authTimer.cancel();
        if (authenticatedDeviceId != null) {
          _mobileSockets[authenticatedDeviceId]?.remove(ws);
        }
      },
      onError: (_) {
        authTimer.cancel();
        if (authenticatedDeviceId != null) {
          _mobileSockets[authenticatedDeviceId]?.remove(ws);
        }
      },
    );
  }

  Future<void> _closeMobileSockets(String deviceId) async {
    final sockets = _mobileSockets.remove(deviceId);
    if (sockets == null) return;
    for (final ws in sockets.toList()) {
      try {
        await ws.close(WebSocketStatus.policyViolation, 'Device revoked');
      } catch (_) {}
    }
  }

  void _broadcastWebEvent(Map<String, Object?> event) {
    final encoded = jsonEncode(event);
    for (final ws in _webSockets.toList()) {
      try {
        ws.add(encoded);
      } catch (_) {
        _webSockets.remove(ws);
      }
    }
  }

  void _broadcastMobileEvent(
    Map<String, Object?> event, {
    String? excludeDeviceId,
  }) {
    final encoded = jsonEncode(event);
    for (final entry in _mobileSockets.entries) {
      if (entry.key == excludeDeviceId) continue;
      for (final ws in entry.value.toList()) {
        try {
          ws.add(encoded);
        } catch (_) {
          entry.value.remove(ws);
        }
      }
    }
  }

  // =========================================================================
  // 3. UDP LAN Discovery Broadcaster & Probe Responder (Port 48766)
  // =========================================================================

  Future<void> _startDiscoveryBroadcaster() async {
    try {
      final sock = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      sock.broadcastEnabled = true;
      _udpSocket = sock;

      sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = sock.receive();
        if (dg == null) return;
        final msg = utf8.decode(dg.data, allowMalformed: true).trim();
        if (msg == kLanSyncDiscoverProbe) {
          final beacon = _buildBeaconForTarget(dg.address.address);
          if (beacon != null) {
            final bytes = utf8.encode(beacon.toDatagramString());
            try {
              sock.send(bytes, dg.address, dg.port);
            } catch (_) {}
          }
        }
      });

      _broadcastBeaconNow();
      _beaconTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _broadcastBeaconNow(),
      );
      _log('UDP LAN discovery broadcasting on port $discoveryPort');
    } catch (e) {
      _log('Warning: UDP discovery socket failed ($e); QR & manual IP still work.');
    }
  }

  LanSyncBeacon? _buildBeaconForTarget(String? requesterIp) {
    if (_cachedLanIps.isEmpty) return null;
    var chosenIp = _cachedLanIps.first;
    if (requesterIp != null) {
      final reqPrefix = _subnetPrefix24(requesterIp);
      final sameSubnet = _cachedLanIps
          .where((ip) => _subnetPrefix24(ip) == reqPrefix)
          .firstOrNull;
      if (sameSubnet != null) chosenIp = sameSubnet;
    }
    return LanSyncBeacon(
      environment: environment,
      hostId: store.hostId,
      hostName: store.hostName,
      hostFingerprint: store.hostFingerprint,
      hostIp: chosenIp,
      port: boundLanPort,
      pairingActive: activePairingSession != null,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  void _broadcastBeaconNow() {
    final sock = _udpSocket;
    if (sock == null || _cachedLanIps.isEmpty) return;

    final primaryBeacon = _buildBeaconForTarget(null);
    if (primaryBeacon != null) {
      final bytes = utf8.encode(primaryBeacon.toDatagramString());
      try {
        sock.send(bytes, InternetAddress('255.255.255.255'), discoveryPort);
      } catch (_) {}
    }

    // Also emit directed /24 subnet broadcasts per active LAN interface so
    // routers/Windows multi-NIC hosts deliver beacons cleanly on Wi-Fi.
    for (final ip in _cachedLanIps) {
      final bcast = _directedBroadcast24(ip);
      if (bcast == null) continue;
      final beacon = LanSyncBeacon(
        hostId: store.hostId,
        hostName: store.hostName,
        hostFingerprint: store.hostFingerprint,
        hostIp: ip,
        port: boundLanPort,
        pairingActive: activePairingSession != null,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      );
      try {
        sock.send(
          utf8.encode(beacon.toDatagramString()),
          InternetAddress(bcast),
          discoveryPort,
        );
      } catch (_) {}
    }
  }

  static String? _subnetPrefix24(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}';
  }

  static String? _directedBroadcast24(String ip) {
    final prefix = _subnetPrefix24(ip);
    if (prefix == null) return null;
    return '$prefix.255';
  }

  /// Enumerates active IPv4 LAN addresses, ranking real Wi-Fi/Ethernet RFC1918
  /// adapters ahead of virtual adapters (WSL, Hyper-V, VirtualBox, Docker).
  static Future<List<String>> discoverLanIps() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
      includeLoopback: false,
    );
    final ranked = <({String ip, int score})>[];
    for (final iface in interfaces) {
      final nameLower = iface.name.toLowerCase();
      final isVirtual = nameLower.contains('vethernet') ||
          nameLower.contains('wsl') ||
          nameLower.contains('hyper-v') ||
          nameLower.contains('virtual') ||
          nameLower.contains('vmware') ||
          nameLower.contains('docker') ||
          nameLower.contains('loopback') ||
          nameLower.contains('tailscale');
      final isWifi = nameLower.contains('wi-fi') ||
          nameLower.contains('wifi') ||
          nameLower.contains('wlan');
      for (final addr in iface.addresses) {
        final ip = addr.address;
        if (addr.isLoopback || ip.startsWith('169.254.')) continue;
        var score = 0;
        if (ip.startsWith('192.168.')) score += 30;
        if (ip.startsWith('10.')) score += 20;
        if (_is172Private(ip)) score += 10;
        if (isWifi) score += 25;
        if (isVirtual) score -= 50;
        ranked.add((ip: ip, score: score));
      }
    }
    ranked.sort((a, b) => b.score.compareTo(a.score));
    final seen = <String>{};
    return [
      for (final item in ranked)
        if (seen.add(item.ip)) item.ip,
    ];
  }

  static bool _is172Private(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4 || parts[0] != '172') return false;
    final second = int.tryParse(parts[1]) ?? -1;
    return second >= 16 && second <= 31;
  }

  Future<Map<String, Object?>> _readJsonBody(
    HttpRequest req, {
    int maxBytes = defaultMaxControlBodyBytes,
  }) async {
    final hardCutBytes = maxBytes + (1024 * 1024);
    if (req.contentLength > maxBytes) {
      req.response.persistentConnection = false;
      if (req.contentLength <= hardCutBytes) {
        await req.drain<void>();
      }
      throw _PayloadTooLargeException(maxBytes);
    }
    final builder = BytesBuilder(copy: false);
    var totalBytes = 0;
    var exceeded = false;
    await for (final chunk in req) {
      totalBytes += chunk.length;
      if (totalBytes > maxBytes) {
        exceeded = true;
        builder.clear();
        if (totalBytes > hardCutBytes) {
          req.response.persistentConnection = false;
          break;
        }
        continue;
      }
      builder.add(chunk);
    }
    if (exceeded) {
      throw _PayloadTooLargeException(maxBytes);
    }
    final bytes = builder.takeBytes();
    if (bytes.isEmpty) return const {};
    final raw = utf8.decode(bytes);
    if (raw.trim().isEmpty) return const {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('Expected JSON object body.');
    }
    return decoded.cast<String, Object?>();
  }

  Future<void> _sendJson(
    HttpRequest req,
    int statusCode,
    Map<String, Object?> body,
  ) async {
    req.response.statusCode = statusCode;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(body));
    await req.response.close();
  }
}
