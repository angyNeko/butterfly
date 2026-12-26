// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'lan_sync_protocol.dart';

/// Pure-Dart end-to-end cryptography for Butterfly LAN Sync.
///
/// Security guarantees:
/// 1. Pairing uses ephemeral **X25519** Diffie-Hellman + **HKDF-SHA256** bound
///    to the short-lived 6-digit PIN + nonces + `hostId`. Mutual **HMAC-SHA256**
///    proofs verify both sides know the PIN without ever sending the PIN over
///    the network.
/// 2. Every sync request & response is authenticated and encrypted with
///    **AES-256-GCM**, fresh CSPRNG 96-bit nonces, and associated data binding
///    `deviceId`, direction, timestamp, and nonce to prevent eavesdropping,
///    tampering, and replay attacks on shared Wi-Fi.
class LanSyncCrypto {
  static final X25519 _x25519 = X25519();
  static final AesGcm _aesGcm = AesGcm.with256bits();
  static final Sha256 _sha256 = Sha256();
  static final Hmac _hmacSha256 = Hmac.sha256();
  static final Hkdf _hkdfSha256 = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final Random _secureRandom = Random.secure();

  const LanSyncCrypto._();

  /// Generates [length] cryptographically secure random bytes.
  static Uint8List randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _secureRandom.nextInt(256);
    }
    return out;
  }

  /// Generates a 6-digit numeric pairing PIN (`000000`–`999999`).
  static String generateSixDigitPin() {
    final n = _secureRandom.nextInt(1000000);
    return n.toString().padLeft(6, '0');
  }

  /// Generates a fresh ephemeral X25519 key pair for a single pairing handshake.
  static Future<SimpleKeyPair> generateX25519KeyPair() =>
      _x25519.newKeyPair();

  /// Computes a human-readable 64-bit host fingerprint (`AB12-CD34-EF56-7890`)
  /// from an arbitrary host identity seed or public key.
  static Future<String> computeHostFingerprint(List<int> identityBytes) async {
    final digest = await _sha256.hash(identityBytes);
    final hex = digest.bytes
        .take(8)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join();
    return '${hex.substring(0, 4)}-${hex.substring(4, 8)}-'
        '${hex.substring(8, 12)}-${hex.substring(12, 16)}';
  }

  /// Derives the ephemeral 32-byte pairing key from X25519 ECDH + PIN + nonces.
  static Future<SecretKey> derivePairingKey({
    required SimpleKeyPair localKeyPair,
    required List<int> remotePublicKeyBytes,
    required String pin,
    required String hostId,
    required String clientNonceB64,
    required String serverNonceB64,
  }) async {
    final remotePub = SimplePublicKey(
      remotePublicKeyBytes,
      type: KeyPairType.x25519,
    );
    final shared = await _x25519.sharedSecretKey(
      keyPair: localKeyPair,
      remotePublicKey: remotePub,
    );
    final saltInput = utf8.encode(
      '${pin.trim()}:$hostId:$clientNonceB64:$serverNonceB64',
    );
    final saltHash = await _sha256.hash(saltInput);
    return _hkdfSha256.deriveKey(
      secretKey: shared,
      nonce: saltHash.bytes,
      info: utf8.encode('butterfly-lan-pair-v1'),
    );
  }

  /// Computes a mutual proof-of-possession HMAC-SHA256 tag bound to the pairing
  /// session (`role` is `'server-proof'` or `'client-proof'`).
  static Future<String> computePairingProof({
    required SecretKey pairingKey,
    required String role,
    required String hostId,
    required String clientNonceB64,
    required String serverNonceB64,
  }) async {
    final mac = await _hmacSha256.calculateMac(
      utf8.encode('$role:$hostId:$clientNonceB64:$serverNonceB64'),
      secretKey: pairingKey,
    );
    return base64Encode(mac.bytes);
  }

  /// Constant-time verification of two base64-encoded HMAC proofs.
  static bool verifyProofConstantTime(String a, String b) {
    final ba = utf8.encode(a);
    final bb = utf8.encode(b);
    if (ba.length != bb.length) return false;
    var diff = 0;
    for (var i = 0; i < ba.length; i++) {
      diff |= ba[i] ^ bb[i];
    }
    return diff == 0;
  }

  /// Derives the long-lived 256-bit per-device sync key from [pairingKey] and
  /// the newly assigned [deviceId].
  static Future<List<int>> deriveDeviceSyncKeyBytes({
    required SecretKey pairingKey,
    required String deviceId,
  }) async {
    final derived = await _hkdfSha256.deriveKey(
      secretKey: pairingKey,
      nonce: utf8.encode(deviceId),
      info: utf8.encode('butterfly-lan-sync-key-v1'),
    );
    return derived.extractBytes();
  }

  /// Encrypts a JSON-serializable map using AES-256-GCM with AAD binding
  /// protocol version, [deviceId], [direction] (`'req'`/`'res'`/`'pair'`),
  /// timestamp, and nonce.
  static Future<Map<String, Object?>> encryptEnvelope({
    required List<int> keyBytes,
    required String deviceId,
    required String direction,
    required Map<String, Object?> payload,
    int? timestampMs,
  }) async {
    final ts = timestampMs ?? DateTime.now().millisecondsSinceEpoch;
    final nonce = randomBytes(12);
    final nonceB64 = base64Encode(nonce);
    final aad = utf8.encode(
      'v$kLanSyncProtocolVersion|$deviceId|$direction|$ts|$nonceB64',
    );
    final plaintext = utf8.encode(jsonEncode(payload));
    final secretBox = await _aesGcm.encrypt(
      plaintext,
      secretKey: SecretKey(keyBytes),
      nonce: nonce,
      aad: aad,
    );
    return {
      'v': kLanSyncProtocolVersion,
      'deviceId': deviceId,
      'dir': direction,
      'ts': ts,
      'nonce': nonceB64,
      'ct': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    };
  }

  /// Decrypts and authenticates an AES-256-GCM envelope.
  ///
  /// Validates [expectedDirection], replay timestamp window
  /// ([kLanSyncReplayWindowMs]), optional [nonceGuard] replay cache, and
  /// AES-256-GCM MAC over the AAD + ciphertext.
  static Future<Map<String, Object?>> decryptEnvelope({
    required List<int> keyBytes,
    required Map<String, Object?> envelope,
    required String expectedDirection,
    int? nowEpochMs,
    bool Function(String nonceKey, int tsMs)? nonceGuard,
  }) async {
    final v = (envelope['v'] as num?)?.toInt();
    if (v != kLanSyncProtocolVersion) {
      throw const FormatException('Unsupported LAN sync envelope version.');
    }
    final deviceId = envelope['deviceId']?.toString() ?? '';
    final direction = envelope['dir']?.toString() ?? '';
    final ts = (envelope['ts'] as num?)?.toInt();
    final nonceB64 = envelope['nonce']?.toString() ?? '';
    final ctB64 = envelope['ct']?.toString() ?? '';
    final macB64 = envelope['mac']?.toString() ?? '';

    if (deviceId.isEmpty ||
        direction != expectedDirection ||
        ts == null ||
        nonceB64.isEmpty ||
        ctB64.isEmpty ||
        macB64.isEmpty) {
      throw const FormatException('Malformed encrypted sync envelope.');
    }

    final now = nowEpochMs ?? DateTime.now().millisecondsSinceEpoch;
    if ((now - ts).abs() > kLanSyncReplayWindowMs) {
      throw const FormatException(
        'Sync request timestamp outside allowed replay window. Check device clock.',
      );
    }

    final nonce = base64Decode(nonceB64);
    final ct = base64Decode(ctB64);
    final mac = Mac(base64Decode(macB64));
    final aad = utf8.encode(
      'v$kLanSyncProtocolVersion|$deviceId|$direction|$ts|$nonceB64',
    );

    final clearBytes = await _aesGcm.decrypt(
      SecretBox(ct, nonce: nonce, mac: mac),
      secretKey: SecretKey(keyBytes),
      aad: aad,
    );

    // Record nonce only AFTER AES-256-GCM MAC authentication succeeds so
    // unauthenticated attackers cannot poison or exhaust the replay cache.
    final nonceKey = '$deviceId:$nonceB64';
    if (nonceGuard != null && !nonceGuard(nonceKey, ts)) {
      throw const FormatException('Replayed sync request nonce rejected.');
    }

    final decoded = jsonDecode(utf8.decode(clearBytes));
    if (decoded is! Map) {
      throw const FormatException('Decrypted sync payload is not a JSON map.');
    }
    return decoded.cast<String, Object?>();
  }
}

/// Sliding-window nonce replay guard for encrypted LAN sync envelopes.
class LanSyncNonceReplayGuard {
  static const int defaultMaxEntries = 10000;

  final int maxEntries;
  final Map<String, int> _seen = {};

  LanSyncNonceReplayGuard({this.maxEntries = defaultMaxEntries})
      : assert(maxEntries > 0);

  int get length => _seen.length;

  /// Returns `true` if [nonceKey] is fresh and records it; returns `false` if
  /// it was already seen within the replay window.
  bool accept(String nonceKey, int timestampMs) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final refNow = timestampMs > now ? timestampMs : now;
    final cutoff = refNow - (kLanSyncReplayWindowMs * 2);
    _seen.removeWhere((_, ts) => ts < cutoff);
    if (_seen.containsKey(nonceKey)) return false;
    while (_seen.length >= maxEntries) {
      _seen.remove(_seen.keys.first);
    }
    _seen[nonceKey] = timestampMs;
    return true;
  }
}
