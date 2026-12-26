// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_sync_host/sync_host_server.dart';
import 'package:butterfly_sync_host/sync_store.dart';
import 'package:test/test.dart';

Future<({int status, Map<String, Object?> body})> _postJson(
  HttpClient client,
  String url,
  Map<String, Object?> payload, {
  String? webToken,
  Map<String, String>? extraHeaders,
}) async {
  final req = await client.postUrl(Uri.parse(url));
  req.headers.contentType = ContentType.json;
  if (webToken != null) {
    req.headers.set('X-Butterfly-Web-Token', webToken);
  }
  if (extraHeaders != null) {
    extraHeaders.forEach(req.headers.set);
  }
  req.write(jsonEncode(payload));
  final res = await req.close();
  final text = await utf8.decoder.bind(res).join();
  final body = text.trim().isEmpty
      ? <String, Object?>{}
      : (jsonDecode(text) as Map).cast<String, Object?>();
  return (status: res.statusCode, body: body);
}

void main() {
  group('LanSyncHostServer E2EE Pairing & 2-Way Sync', () {
    late Directory tempDir;
    late SyncHostStore store;
    late LanSyncHostServer server;
    late HttpClient client;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('butterfly_sync_test_');
      store = SyncHostStore(tempDir);
      await store.initialize(hostNameOverride: 'Test-PC');
      server = LanSyncHostServer(
        store: store,
        lanPort: 0,
        webPort: 0,
        enableDiscovery: false,
      );
      await server.start();
      client = HttpClient();
    });

    tearDown(() async {
      client.close(force: true);
      await server.stop();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Full X25519+PIN pairing, E2EE 2-way sync, replay rejection & revoke',
        () async {
      final lanBase = 'http://127.0.0.1:${server.boundLanPort}';
      final webBase = 'http://127.0.0.1:${server.boundWebPort}';

      // 1. Pairing fails when no pairing session is active.
      final noSessionRes = await _postJson(client, '$lanBase/api/lan/pair/init', {
        'clientEphemeralPubKeyB64': base64Encode(LanSyncCrypto.randomBytes(32)),
        'clientNonceB64': base64Encode(LanSyncCrypto.randomBytes(16)),
      });
      expect(noSessionRes.status, HttpStatus.forbidden);

      // 2. Web starts a pairing session -> receives 6-digit PIN + QR URI.
      final startRes = await _postJson(
        client,
        '$webBase/api/web/pair/start',
        const {},
        webToken: server.webSessionToken,
      );
      expect(startRes.status, HttpStatus.ok);
      final session = LanSyncHostPairingSession.fromJson(startRes.body);
      expect(session.pin.length, 6);
      final parsedQr = LanPairingQrPayload.tryParse(session.qrUri);
      expect(parsedQr, isNotNull);
      expect(parsedQr!.pin, session.pin);

      // 3. Mobile runs client-proof-first X25519 + PIN pairing handshake.
      final mobileKp = await LanSyncCrypto.generateX25519KeyPair();
      final mobilePub = await mobileKp.extractPublicKey();
      final clientNonce = base64Encode(LanSyncCrypto.randomBytes(16));

      final initRes = await _postJson(client, '$lanBase/api/lan/pair/init', {
        'clientEphemeralPubKeyB64': base64Encode(mobilePub.bytes),
        'clientNonceB64': clientNonce,
      });
      expect(initRes.status, HttpStatus.ok);
      // Security regression check: /pair/init MUST NOT expose serverProofB64!
      expect(initRes.body.containsKey('serverProofB64'), isFalse);

      final challengeId = initRes.body['challengeId'] as String;
      final serverPubBytes =
          base64Decode(initRes.body['serverEphemeralPubKeyB64'] as String);
      final serverNonce = initRes.body['serverNonceB64'] as String;

      final pairingKey = await LanSyncCrypto.derivePairingKey(
        localKeyPair: mobileKp,
        remotePublicKeyBytes: serverPubBytes,
        pin: session.pin,
        hostId: session.hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );

      final deviceId = newUuidV7();
      final clientProof = await LanSyncCrypto.computePairingProof(
        pairingKey: pairingKey,
        role: 'client-proof',
        hostId: session.hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );
      final encryptedDevice = await LanSyncCrypto.encryptEnvelope(
        keyBytes: await pairingKey.extractBytes(),
        deviceId: deviceId,
        direction: 'pair',
        payload: {'deviceId': deviceId, 'deviceName': 'Pixel Test'},
      );

      final completeRes =
          await _postJson(client, '$lanBase/api/lan/pair/complete', {
        'challengeId': challengeId,
        'clientProofB64': clientProof,
        'encryptedDevice': encryptedDevice,
      });
      expect(completeRes.status, HttpStatus.ok);

      final syncKeyBytes = await LanSyncCrypto.deriveDeviceSyncKeyBytes(
        pairingKey: pairingKey,
        deviceId: deviceId,
      );
      final pairConfirm = await LanSyncCrypto.decryptEnvelope(
        keyBytes: syncKeyBytes,
        envelope: completeRes.body,
        expectedDirection: 'pair_res',
      );
      expect(pairConfirm['ok'], isTrue);
      final expectedServerProof = await LanSyncCrypto.computePairingProof(
        pairingKey: pairingKey,
        role: 'server-proof',
        hostId: session.hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );
      expect(
        LanSyncCrypto.verifyProofConstantTime(
          pairConfirm['serverProofB64']?.toString() ?? '',
          expectedServerProof,
        ),
        isTrue,
      );
      expect(store.pairedDevices.length, 1);

      // 4. Mobile pushes a currency + account row (encrypted).
      final curUuid = newUuidV7();
      final pushReq = LanSyncDeltaRequest(
        sinceSeq: 0,
        deviceId: deviceId,
        clientTimeMs: DateTime.now().millisecondsSinceEpoch,
        rows: [
          LanSyncRow(
            table: 'currencies',
            uuid: curUuid,
            updatedAt: 1000,
            data: {
              'uuid': curUuid,
              'code': 'PHP',
              'symbol': '₱',
              'minor_unit_factor': 100,
              'is_default': 1,
              'active': 1,
            },
          ),
        ],
      );
      final pushEnv = await LanSyncCrypto.encryptEnvelope(
        keyBytes: syncKeyBytes,
        deviceId: deviceId,
        direction: 'req',
        payload: pushReq.toJson(),
      );
      final syncRes = await _postJson(client, '$lanBase/api/lan/sync', pushEnv);
      expect(syncRes.status, HttpStatus.ok);
      final decSync = LanSyncDeltaResponse.fromJson(
        await LanSyncCrypto.decryptEnvelope(
          keyBytes: syncKeyBytes,
          envelope: syncRes.body,
          expectedDirection: 'res',
        ),
      );
      expect(decSync.acceptedCount, 1);
      expect(decSync.serverSeq, 1);

      // 5. Replaying the exact same encrypted envelope is rejected (401).
      final replayRes =
          await _postJson(client, '$lanBase/api/lan/sync', pushEnv);
      expect(replayRes.status, HttpStatus.unauthorized);

      // 6. Web pulls Mobile's row and pushes a newer edit (updatedAt=2000).
      final webPull = await _postJson(
        client,
        '$webBase/api/web/sync',
        LanSyncDeltaRequest(
          sinceSeq: 0,
          deviceId: 'web-local',
          clientTimeMs: DateTime.now().millisecondsSinceEpoch,
          rows: const [],
        ).toJson(),
        webToken: server.webSessionToken,
      );
      expect(webPull.status, HttpStatus.ok);
      final webPullDelta = LanSyncDeltaResponse.fromJson(webPull.body);
      expect(webPullDelta.rows.length, 1);
      expect(webPullDelta.rows.first.data['code'], 'PHP');

      final webEdit = await _postJson(
        client,
        '$webBase/api/web/sync',
        LanSyncDeltaRequest(
          sinceSeq: webPullDelta.serverSeq,
          deviceId: 'web-local',
          clientTimeMs: DateTime.now().millisecondsSinceEpoch,
          rows: [
            LanSyncRow(
              table: 'currencies',
              uuid: curUuid,
              updatedAt: 2000,
              data: {
                'uuid': curUuid,
                'code': 'PHP',
                'symbol': 'PHP',
                'minor_unit_factor': 100,
                'is_default': 1,
                'active': 1,
              },
            ),
          ],
        ).toJson(),
        webToken: server.webSessionToken,
      );
      expect(webEdit.status, HttpStatus.ok);
      final webEditDelta = LanSyncDeltaResponse.fromJson(webEdit.body);
      expect(webEditDelta.acceptedCount, 1);
      expect(webEditDelta.serverSeq, 2);

      // 7. Mobile pulls Web's newer edit (2-way sync!).
      final mobilePullEnv = await LanSyncCrypto.encryptEnvelope(
        keyBytes: syncKeyBytes,
        deviceId: deviceId,
        direction: 'req',
        payload: LanSyncDeltaRequest(
          sinceSeq: 1,
          deviceId: deviceId,
          clientTimeMs: DateTime.now().millisecondsSinceEpoch,
          rows: const [],
        ).toJson(),
      );
      final mobilePullRes =
          await _postJson(client, '$lanBase/api/lan/sync', mobilePullEnv);
      expect(mobilePullRes.status, HttpStatus.ok);
      final mobilePullDelta = LanSyncDeltaResponse.fromJson(
        await LanSyncCrypto.decryptEnvelope(
          keyBytes: syncKeyBytes,
          envelope: mobilePullRes.body,
          expectedDirection: 'res',
        ),
      );
      expect(mobilePullDelta.rows.length, 1);
      expect(mobilePullDelta.rows.first.data['symbol'], 'PHP');

      // 8. Revoking device on Web immediately rejects future mobile syncs.
      final revokeRes = await _postJson(
        client,
        '$webBase/api/web/devices/revoke',
        {'deviceId': deviceId},
        webToken: server.webSessionToken,
      );
      expect(revokeRes.status, HttpStatus.ok);

      final afterRevokeEnv = await LanSyncCrypto.encryptEnvelope(
        keyBytes: syncKeyBytes,
        deviceId: deviceId,
        direction: 'req',
        payload: LanSyncDeltaRequest(
          sinceSeq: 2,
          deviceId: deviceId,
          clientTimeMs: DateTime.now().millisecondsSinceEpoch,
          rows: const [],
        ).toJson(),
      );
      final revokedRes =
          await _postJson(client, '$lanBase/api/lan/sync', afterRevokeEnv);
      expect(revokedRes.status, HttpStatus.unauthorized);
    });

    test('Environment mismatch rejects dev pairing and /api/web/reset clears host cache',
        () async {
      final lanBase = 'http://127.0.0.1:${server.boundLanPort}';
      final webBase = 'http://127.0.0.1:${server.boundWebPort}';

      // Start pairing session on Release host.
      final startRes = await _postJson(
        client,
        '$webBase/api/web/pair/start',
        const {},
        webToken: server.webSessionToken,
      );
      expect(startRes.status, HttpStatus.ok);
      expect(startRes.body['environment'], kLanSyncEnvRelease);

      // Dev client attempting /api/lan/pair/init against Release host gets 403.
      final mobileKp = await LanSyncCrypto.generateX25519KeyPair();
      final mobilePub = await mobileKp.extractPublicKey();
      final mismatchRes = await _postJson(client, '$lanBase/api/lan/pair/init', {
        'environment': kLanSyncEnvDev,
        'clientEphemeralPubKeyB64': base64Encode(mobilePub.bytes),
        'clientNonceB64': base64Encode(LanSyncCrypto.randomBytes(16)),
      });
      expect(mismatchRes.status, HttpStatus.forbidden);
      expect(
        mismatchRes.body['error']?.toString(),
        contains('Environment mismatch'),
      );

      // Push a row via Web sync, then clear host cache with /api/web/reset.
      final curUuid = newUuidV7();
      final webPush = await _postJson(
        client,
        '$webBase/api/web/sync',
        LanSyncDeltaRequest(
          sinceSeq: 0,
          deviceId: 'web-local',
          clientTimeMs: DateTime.now().millisecondsSinceEpoch,
          rows: [
            LanSyncRow(
              table: 'currencies',
              uuid: curUuid,
              updatedAt: 1000,
              data: {
                'uuid': curUuid,
                'code': 'USD',
                'symbol': '\$',
                'minor_unit_factor': 100,
                'is_default': 0,
                'active': 1,
              },
            ),
          ],
        ).toJson(),
        webToken: server.webSessionToken,
      );
      expect(webPush.status, HttpStatus.ok);
      expect(store.totalRowCount, 1);

      final resetRes = await _postJson(
        client,
        '$webBase/api/web/reset',
        const {},
        webToken: server.webSessionToken,
      );
      expect(resetRes.status, HttpStatus.ok);
      expect(resetRes.body['ok'], isTrue);
      expect(store.totalRowCount, 0);

      final statusReq = await client.getUrl(Uri.parse('$webBase/api/web/status'));
      final statusRes = await statusReq.close();
      final statusBody = (jsonDecode(await utf8.decoder.bind(statusRes).join())
              as Map)
          .cast<String, Object?>();
      expect(statusBody['rowCount'], 0);
      expect(statusBody['environment'], kLanSyncEnvRelease);
      expect(statusBody['webSessionToken'], server.webSessionToken);
    });

    test('Rejects CSRF, cross-origin Origin, missing token, wrong Content-Type & oversized body',
        () async {
      final webBase = 'http://127.0.0.1:${server.boundWebPort}';
      final lanBase = 'http://127.0.0.1:${server.boundLanPort}';

      // Missing X-Butterfly-Web-Token -> 403
      final noToken = await _postJson(
        client,
        '$webBase/api/web/reset',
        const {},
      );
      expect(noToken.status, HttpStatus.forbidden);

      // Evil Origin header -> 403 even with valid token
      final evilOrigin = await _postJson(
        client,
        '$webBase/api/web/reset',
        const {},
        webToken: server.webSessionToken,
        extraHeaders: {'Origin': 'https://attacker.example'},
      );
      expect(evilOrigin.status, HttpStatus.forbidden);

      // text/plain simple CORS bypass attempt -> 415 Unsupported Media Type
      final plainReq = await client.postUrl(Uri.parse('$webBase/api/web/reset'));
      plainReq.headers.contentType = ContentType.text;
      plainReq.headers.set('X-Butterfly-Web-Token', server.webSessionToken);
      plainReq.write('{}');
      final plainRes = await plainReq.close();
      await plainRes.drain<void>();
      expect(plainRes.statusCode, HttpStatus.unsupportedMediaType);

      // Cross-Site WebSocket Hijacking (/api/web/ws without token) -> 403
      await expectLater(
        () => WebSocket.connect('ws://127.0.0.1:${server.boundWebPort}/api/web/ws'),
        throwsA(anything),
      );
      // With valid token -> connects cleanly
      final validWs = await WebSocket.connect(
        'ws://127.0.0.1:${server.boundWebPort}/api/web/ws?token=${Uri.encodeQueryComponent(server.webSessionToken)}',
      );
      await validWs.close();

      // Oversized body on control endpoint (> 64 KB) -> 413
      final hugeBody = {'pad': 'A' * (80 * 1024)};
      final tooLarge = await _postJson(
        client,
        '$lanBase/api/lan/unpair',
        hugeBody,
      );
      expect(tooLarge.status, HttpStatus.requestEntityTooLarge);
    });
  });

  group('LanSyncHostServer Static Web UI Hosting', () {
    late Directory tempDir;
    late Directory webDir;
    late SyncHostStore store;
    late LanSyncHostServer server;
    late HttpClient client;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('butterfly_web_host_');
      webDir = Directory('${tempDir.path}/web');
      await webDir.create(recursive: true);
      await File('${webDir.path}/index.html')
          .writeAsString('<!doctype html><html><body>Red Cracker</body></html>');
      await File('${webDir.path}/app.js')
          .writeAsString('console.log("ok");');
      await File('${tempDir.path}/secret.txt')
          .writeAsString('do-not-leak');

      store = SyncHostStore(Directory('${tempDir.path}/data'));
      await store.initialize(hostNameOverride: 'WebHost-PC');
      server = LanSyncHostServer(
        store: store,
        lanPort: 0,
        webPort: 0,
        enableDiscovery: false,
        webRootDir: webDir,
      );
      await server.start();
      client = HttpClient();
    });

    tearDown(() async {
      client.close(force: true);
      await server.stop();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('serves index.html, JS assets, SPA routes, and blocks path traversal',
        () async {
      final base = 'http://127.0.0.1:${server.boundWebPort}';

      // Root -> index.html
      final rootReq = await client.getUrl(Uri.parse('$base/'));
      final rootRes = await rootReq.close();
      final rootBody = await utf8.decoder.bind(rootRes).join();
      expect(rootRes.statusCode, HttpStatus.ok);
      expect(rootRes.headers.contentType?.mimeType, 'text/html');
      expect(rootBody, contains('Red Cracker'));

      // JS asset
      final jsReq = await client.getUrl(Uri.parse('$base/app.js'));
      final jsRes = await jsReq.close();
      final jsBody = await utf8.decoder.bind(jsRes).join();
      expect(jsRes.statusCode, HttpStatus.ok);
      expect(jsRes.headers.contentType?.mimeType, 'application/javascript');
      expect(jsBody, contains('console.log'));

      // Extensionless SPA route -> index.html fallback
      final spaReq = await client.getUrl(Uri.parse('$base/reports/daily'));
      final spaRes = await spaReq.close();
      final spaBody = await utf8.decoder.bind(spaRes).join();
      expect(spaRes.statusCode, HttpStatus.ok);
      expect(spaBody, contains('Red Cracker'));

      // Missing file with extension -> 404
      final missingReq = await client.getUrl(Uri.parse('$base/nope.png'));
      final missingRes = await missingReq.close();
      await missingRes.drain<void>();
      expect(missingRes.statusCode, HttpStatus.notFound);

      // Path traversal attempts via raw socket cannot leak files outside webDir.
      final socket = await Socket.connect('127.0.0.1', server.boundWebPort);
      socket.write(
        'GET /%2e%2e/secret.txt HTTP/1.1\r\n'
        'Host: 127.0.0.1:${server.boundWebPort}\r\n'
        'Connection: close\r\n\r\n',
      );
      await socket.flush();
      final rawResp = await utf8.decoder.bind(socket).join();
      expect(
        rawResp,
        anyOf(startsWith('HTTP/1.1 403'), startsWith('HTTP/1.1 404')),
      );
      expect(rawResp, isNot(contains('do-not-leak')));

      final backslashSocket =
          await Socket.connect('127.0.0.1', server.boundWebPort);
      backslashSocket.write(
        'GET /%5c..%5csecret.txt HTTP/1.1\r\n'
        'Host: 127.0.0.1:${server.boundWebPort}\r\n'
        'Connection: close\r\n\r\n',
      );
      await backslashSocket.flush();
      final backslashResp = await utf8.decoder.bind(backslashSocket).join();
      expect(backslashResp, startsWith('HTTP/1.1 403'));
      expect(backslashResp, isNot(contains('do-not-leak')));
    });
  });
}
