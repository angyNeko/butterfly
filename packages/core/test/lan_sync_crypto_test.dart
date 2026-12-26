// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

void main() {
  group('LanSyncCrypto & Protocol', () {
    test('X25519 + PIN pairing derives identical device sync keys', () async {
      final clientKp = await LanSyncCrypto.generateX25519KeyPair();
      final serverKp = await LanSyncCrypto.generateX25519KeyPair();
      final clientPub = await clientKp.extractPublicKey();
      final serverPub = await serverKp.extractPublicKey();

      final pin = LanSyncCrypto.generateSixDigitPin();
      expect(pin.length, 6);
      final hostId = newUuidV7();
      final clientNonce = base64Encode(LanSyncCrypto.randomBytes(16));
      final serverNonce = base64Encode(LanSyncCrypto.randomBytes(16));

      final serverKey = await LanSyncCrypto.derivePairingKey(
        localKeyPair: serverKp,
        remotePublicKeyBytes: clientPub.bytes,
        pin: pin,
        hostId: hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );
      final clientKey = await LanSyncCrypto.derivePairingKey(
        localKeyPair: clientKp,
        remotePublicKeyBytes: serverPub.bytes,
        pin: pin,
        hostId: hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );

      final serverProof = await LanSyncCrypto.computePairingProof(
        pairingKey: serverKey,
        role: 'server-proof',
        hostId: hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );
      final expectedServerProof = await LanSyncCrypto.computePairingProof(
        pairingKey: clientKey,
        role: 'server-proof',
        hostId: hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );
      expect(
        LanSyncCrypto.verifyProofConstantTime(serverProof, expectedServerProof),
        isTrue,
      );

      // Wrong PIN fails mutual proof immediately.
      final wrongPin = pin == '000000' ? '111111' : '000000';
      final badClientKey = await LanSyncCrypto.derivePairingKey(
        localKeyPair: clientKp,
        remotePublicKeyBytes: serverPub.bytes,
        pin: wrongPin,
        hostId: hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );
      final badProof = await LanSyncCrypto.computePairingProof(
        pairingKey: badClientKey,
        role: 'server-proof',
        hostId: hostId,
        clientNonceB64: clientNonce,
        serverNonceB64: serverNonce,
      );
      expect(
        LanSyncCrypto.verifyProofConstantTime(serverProof, badProof),
        isFalse,
      );

      // Derived per-device sync keys match identically.
      final deviceId = newUuidV7();
      final k1 = await LanSyncCrypto.deriveDeviceSyncKeyBytes(
        pairingKey: serverKey,
        deviceId: deviceId,
      );
      final k2 = await LanSyncCrypto.deriveDeviceSyncKeyBytes(
        pairingKey: clientKey,
        deviceId: deviceId,
      );
      expect(k1, equals(k2));
      expect(k1.length, 32);
    });

    test('AES-256-GCM envelope round-trip, tamper detection & replay guard',
        () async {
      final key = LanSyncCrypto.randomBytes(32);
      final guard = LanSyncNonceReplayGuard();
      final now = DateTime.now().millisecondsSinceEpoch;

      final envelope = await LanSyncCrypto.encryptEnvelope(
        keyBytes: key,
        deviceId: 'dev-1',
        direction: 'req',
        payload: {'sinceSeq': 12, 'hello': 'butterfly'},
        timestampMs: now,
      );

      final clear = await LanSyncCrypto.decryptEnvelope(
        keyBytes: key,
        envelope: envelope,
        expectedDirection: 'req',
        nowEpochMs: now + 500,
        nonceGuard: guard.accept,
      );
      expect(clear['sinceSeq'], 12);
      expect(clear['hello'], 'butterfly');

      // Replaying the exact same envelope must fail.
      await expectLater(
        () => LanSyncCrypto.decryptEnvelope(
          keyBytes: key,
          envelope: envelope,
          expectedDirection: 'req',
          nowEpochMs: now + 600,
          nonceGuard: guard.accept,
        ),
        throwsFormatException,
      );

      // Tampering with ciphertext or AAD timestamp must fail MAC verification.
      final tampered = Map<String, Object?>.from(envelope)..['ts'] = now + 1;
      await expectLater(
        () => LanSyncCrypto.decryptEnvelope(
          keyBytes: key,
          envelope: tampered,
          expectedDirection: 'req',
          nowEpochMs: now + 1,
        ),
        throwsA(anything),
      );

      // Unauthenticated/forged envelope with a valid nonce MUST NOT poison
      // the replay guard before AES-GCM MAC verification succeeds.
      final freshEnvelope = await LanSyncCrypto.encryptEnvelope(
        keyBytes: key,
        deviceId: 'dev-1',
        direction: 'req',
        payload: {'sinceSeq': 13},
        timestampMs: now,
      );
      final forgedSameNonce = Map<String, Object?>.from(freshEnvelope)
        ..['mac'] = base64Encode(List<int>.filled(16, 0));
      await expectLater(
        () => LanSyncCrypto.decryptEnvelope(
          keyBytes: key,
          envelope: forgedSameNonce,
          expectedDirection: 'req',
          nowEpochMs: now + 100,
          nonceGuard: guard.accept,
        ),
        throwsA(anything),
      );
      // Authentic envelope with that nonce still succeeds because the forged
      // packet did not record the nonce.
      final afterForged = await LanSyncCrypto.decryptEnvelope(
        keyBytes: key,
        envelope: freshEnvelope,
        expectedDirection: 'req',
        nowEpochMs: now + 200,
        nonceGuard: guard.accept,
      );
      expect(afterForged['sinceSeq'], 13);

      // Replay guard enforces maxEntries bound via FIFO eviction.
      final boundedGuard = LanSyncNonceReplayGuard(maxEntries: 3);
      expect(boundedGuard.accept('d:n1', now), isTrue);
      expect(boundedGuard.accept('d:n2', now), isTrue);
      expect(boundedGuard.accept('d:n3', now), isTrue);
      expect(boundedGuard.accept('d:n4', now), isTrue);
      expect(boundedGuard.length, 3);
      expect(boundedGuard.accept('d:n4', now), isFalse);

      // Stale timestamp outside replay window must fail.
      await expectLater(
        () => LanSyncCrypto.decryptEnvelope(
          keyBytes: key,
          envelope: envelope,
          expectedDirection: 'req',
          nowEpochMs: now + kLanSyncReplayWindowMs + 5000,
        ),
        throwsFormatException,
      );
    });

    test('Beacon datagram and QR URI round-trip cleanly', () {
      final beacon = LanSyncBeacon(
        hostId: 'host-123',
        hostName: 'JAMES-PC',
        hostFingerprint: 'AB12-CD34-EF56-7890',
        hostIp: '192.168.1.42',
        port: kLanSyncDefaultPort,
        pairingActive: true,
        timestampMs: 1700000000000,
      );
      final parsedBeacon =
          LanSyncBeacon.tryParseDatagram(beacon.toDatagramString());
      expect(parsedBeacon, isNotNull);
      expect(parsedBeacon!.hostId, 'host-123');
      expect(parsedBeacon.hostIp, '192.168.1.42');
      expect(parsedBeacon.pairingActive, isTrue);

      final qr = LanPairingQrPayload(
        hostIp: '192.168.1.42',
        port: 48765,
        hostId: 'host-123',
        hostFingerprint: 'AB12-CD34-EF56-7890',
        hostName: 'JAMES-PC',
        pin: '482910',
      );
      final parsedQr = LanPairingQrPayload.tryParse(qr.toUriString());
      expect(parsedQr, isNotNull);
      expect(parsedQr!.pin, '482910');
      expect(parsedQr.hostFingerprint, 'AB12-CD34-EF56-7890');
      expect(parsedQr.hostName, 'JAMES-PC');
    });
  });
}
