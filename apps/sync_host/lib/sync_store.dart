// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:path/path.dart' as p;

/// Paired mobile device credentials persisted on the PC LAN Sync Host.
class PairedDeviceRecord {
  final String deviceId;
  final String deviceName;
  final String syncKeyB64;
  final int pairedAtEpochMs;
  final int? lastSyncedAtEpochMs;

  const PairedDeviceRecord({
    required this.deviceId,
    required this.deviceName,
    required this.syncKeyB64,
    required this.pairedAtEpochMs,
    this.lastSyncedAtEpochMs,
  });

  List<int> get syncKeyBytes => base64Decode(syncKeyB64);

  LanSyncDevice toPublicDevice() => LanSyncDevice(
        deviceId: deviceId,
        deviceName: deviceName,
        pairedAtEpochMs: pairedAtEpochMs,
        lastSyncedAtEpochMs: lastSyncedAtEpochMs,
      );

  PairedDeviceRecord copyWith({
    String? deviceName,
    int? lastSyncedAtEpochMs,
  }) {
    return PairedDeviceRecord(
      deviceId: deviceId,
      deviceName: deviceName ?? this.deviceName,
      syncKeyB64: syncKeyB64,
      pairedAtEpochMs: pairedAtEpochMs,
      lastSyncedAtEpochMs: lastSyncedAtEpochMs ?? this.lastSyncedAtEpochMs,
    );
  }

  Map<String, Object?> toJson() => {
        'deviceId': deviceId,
        'deviceName': deviceName,
        'syncKeyB64': syncKeyB64,
        'pairedAtEpochMs': pairedAtEpochMs,
        'lastSyncedAtEpochMs': lastSyncedAtEpochMs,
      };

  factory PairedDeviceRecord.fromJson(Map<String, Object?> json) {
    return PairedDeviceRecord(
      deviceId: json['deviceId']?.toString() ?? '',
      deviceName: json['deviceName']?.toString() ?? 'Android Phone',
      syncKeyB64: json['syncKeyB64']?.toString() ?? '',
      pairedAtEpochMs: (json['pairedAtEpochMs'] as num?)?.toInt() ?? 0,
      lastSyncedAtEpochMs: (json['lastSyncedAtEpochMs'] as num?)?.toInt(),
    );
  }
}

/// Persistent local store for the PC LAN Sync Host:
/// - `host_identity.json`: host UUID, human-readable fingerprint, paired keys
/// - `ledger_state.json`: canonical 23-table synced rows + monotonic `serverSeq`
class SyncHostStore {
  static final Set<String> _allowedTables =
      Set<String>.unmodifiable(kSyncedTablesInInsertOrder);

  static const Set<String> _allowedPrefKeys = {
    'appDisplayName',
    'dailySpendLimitMinor',
    'activeCurrencyCode',
    'fxRates',
    'fxRatesUpdatedEpochMs',
  };

  final Directory dataDir;

  late String _hostId;
  late String _hostName;
  late String _identitySeedB64;
  late String _hostFingerprint;
  final Map<String, PairedDeviceRecord> _pairedDevices = {};

  int _serverSeq = 0;
  final Map<String, Map<String, LanSyncRow>> _tables = {
    for (final t in kSyncedTablesInInsertOrder) t: <String, LanSyncRow>{},
  };
  Map<String, Object?>? _preferences;
  int _preferencesUpdatedAt = 0;

  SyncHostStore(this.dataDir);

  String get hostId => _hostId;
  String get hostName => _hostName;
  String get hostFingerprint => _hostFingerprint;
  int get serverSeq => _serverSeq;

  int get totalRowCount =>
      _tables.values.fold<int>(0, (sum, map) => sum + map.length);

  List<LanSyncDevice> get pairedDevices {
    final list = _pairedDevices.values
        .map((d) => d.toPublicDevice())
        .toList(growable: false);
    list.sort((a, b) => b.pairedAtEpochMs.compareTo(a.pairedAtEpochMs));
    return list;
  }

  PairedDeviceRecord? getPairedDevice(String deviceId) =>
      _pairedDevices[deviceId];

  File get _identityFile => File(p.join(dataDir.path, 'host_identity.json'));
  File get _ledgerFile => File(p.join(dataDir.path, 'ledger_state.json'));

  /// Initializes the store from disk (creating a fresh persistent host identity
  /// on first run).
  Future<void> initialize({String? hostNameOverride}) async {
    if (!await dataDir.exists()) {
      await dataDir.create(recursive: true);
    }

    if (await _identityFile.exists()) {
      final raw = await _identityFile.readAsString();
      final decoded = (jsonDecode(raw) as Map).cast<String, Object?>();
      _hostId = decoded['hostId']?.toString() ?? newUuidV7();
      _hostName = hostNameOverride ??
          decoded['hostName']?.toString() ??
          _defaultHostName();
      _identitySeedB64 = decoded['identitySeedB64']?.toString() ??
          base64Encode(LanSyncCrypto.randomBytes(32));
      _hostFingerprint = decoded['hostFingerprint']?.toString() ??
          await LanSyncCrypto.computeHostFingerprint(
            base64Decode(_identitySeedB64),
          );
      final rawDevices = (decoded['pairedDevices'] as List?) ?? const [];
      for (final d in rawDevices.whereType<Map>()) {
        final rec = PairedDeviceRecord.fromJson(d.cast<String, Object?>());
        if (rec.deviceId.isNotEmpty && rec.syncKeyB64.isNotEmpty) {
          _pairedDevices[rec.deviceId] = rec;
        }
      }
      if (hostNameOverride != null && hostNameOverride != decoded['hostName']) {
        await _saveIdentity();
      }
    } else {
      _hostId = newUuidV7();
      _hostName = hostNameOverride ?? _defaultHostName();
      final seed = LanSyncCrypto.randomBytes(32);
      _identitySeedB64 = base64Encode(seed);
      _hostFingerprint = await LanSyncCrypto.computeHostFingerprint(seed);
      await _saveIdentity();
    }

    if (await _ledgerFile.exists()) {
      final raw = await _ledgerFile.readAsString();
      final decoded = (jsonDecode(raw) as Map).cast<String, Object?>();
      _serverSeq = (decoded['serverSeq'] as num?)?.toInt() ?? 0;
      final rawTables = decoded['tables'];
      if (rawTables is Map) {
        for (final table in kSyncedTablesInInsertOrder) {
          final tableRows = rawTables[table];
          if (tableRows is Map) {
            final target = _tables[table]!;
            for (final entry in tableRows.entries) {
              if (entry.value is Map) {
                final row = LanSyncRow.fromJson(
                  (entry.value as Map).cast<String, Object?>(),
                );
                if (row.uuid.isNotEmpty) {
                  target[row.uuid] = row;
                }
              }
            }
          }
        }
      }
      final rawPrefs = decoded['preferences'];
      if (rawPrefs is Map) {
        _preferences = rawPrefs.map((k, v) => MapEntry(k.toString(), v));
      }
      _preferencesUpdatedAt =
          (decoded['preferencesUpdatedAt'] as num?)?.toInt() ?? 0;
    }
  }

  static String _defaultHostName() {
    final host = Platform.localHostname.trim();
    return host.isNotEmpty ? host : 'Butterfly PC';
  }

  Future<void> addPairedDevice(PairedDeviceRecord device) async {
    _pairedDevices[device.deviceId] = device;
    await _saveIdentity();
  }

  Future<void> touchDeviceSynced(String deviceId, int syncedAtEpochMs) async {
    final existing = _pairedDevices[deviceId];
    if (existing == null) return;
    _pairedDevices[deviceId] = existing.copyWith(
      lastSyncedAtEpochMs: syncedAtEpochMs,
    );
    await _saveIdentity();
  }

  Future<bool> revokeDevice(String deviceId) async {
    final removed = _pairedDevices.remove(deviceId);
    if (removed == null) return false;
    await _saveIdentity();
    return true;
  }

  /// Clears all synced ledger rows and preferences on the PC Sync Host while
  /// keeping paired device identities intact and bumping `serverSeq`.
  Future<void> clearAllLedgerData() async {
    for (final map in _tables.values) {
      map.clear();
    }
    _preferences = null;
    _preferencesUpdatedAt = 0;
    _serverSeq++;
    await _saveLedger();
  }

  /// Atomically merges an incoming 2-way delta using Last-Write-Wins
  /// (`updatedAt`) + soft-delete tombstones (`deletedAt`), persists to disk if
  /// anything changed, and returns all rows with `syncSeq > request.sinceSeq`.
  Future<LanSyncDeltaResponse> mergeDelta(LanSyncDeltaRequest request) async {
    var accepted = 0;
    var conflicts = 0;
    var dirty = false;

    for (final incoming in request.rows) {
      if (!_allowedTables.contains(incoming.table) || incoming.uuid.isEmpty) {
        continue;
      }
      final bucket = _tables[incoming.table]!;
      final existing = bucket[incoming.uuid];

      if (existing == null) {
        _serverSeq++;
        bucket[incoming.uuid] = incoming.copyWith(syncSeq: _serverSeq);
        accepted++;
        dirty = true;
        continue;
      }

      if (incoming.updatedAt > existing.updatedAt) {
        _serverSeq++;
        bucket[incoming.uuid] = incoming.copyWith(syncSeq: _serverSeq);
        accepted++;
        dirty = true;
      } else if (incoming.updatedAt == existing.updatedAt) {
        if (_sameRowPayload(existing, incoming)) {
          // Idempotent re-push: no change, do not advance cursor.
          continue;
        }
        // Deterministic tie-breaker: prefer soft-delete tombstone or
        // lexicographically greater canonical JSON so both sides converge.
        final incomingWins =
            (incoming.deletedAt != null && existing.deletedAt == null) ||
                jsonEncode(incoming.data).compareTo(jsonEncode(existing.data)) >
                    0;
        if (incomingWins) {
          _serverSeq++;
          bucket[incoming.uuid] = incoming.copyWith(syncSeq: _serverSeq);
          accepted++;
          dirty = true;
        } else {
          conflicts++;
        }
      } else {
        conflicts++;
      }
    }

    // Merge safe non-secret preferences via LWW.
    final incomingPrefs = request.preferences;
    final incomingPrefsTs = request.preferencesUpdatedAt ?? 0;
    if (incomingPrefs != null && incomingPrefsTs > _preferencesUpdatedAt) {
      final sanitized = <String, Object?>{};
      for (final entry in incomingPrefs.entries) {
        if (_allowedPrefKeys.contains(entry.key)) {
          sanitized[entry.key] = entry.value;
        }
      }
      if (sanitized.isNotEmpty) {
        _preferences = sanitized;
        _preferencesUpdatedAt = incomingPrefsTs;
        _serverSeq++;
        accepted++;
        dirty = true;
      }
    }

    if (dirty) {
      await _saveLedger();
    }

    // Collect outbound delta strictly in foreign-key insert order.
    final outbound = <LanSyncRow>[];
    for (final table in kSyncedTablesInInsertOrder) {
      final bucket = _tables[table]!;
      final matching = bucket.values
          .where((r) => r.syncSeq > request.sinceSeq)
          .toList(growable: false)
        ..sort((a, b) => a.syncSeq.compareTo(b.syncSeq));
      outbound.addAll(matching);
    }

    return LanSyncDeltaResponse(
      serverSeq: _serverSeq,
      serverTimeMs: DateTime.now().millisecondsSinceEpoch,
      acceptedCount: accepted,
      conflictResolvedCount: conflicts,
      rows: outbound,
      preferences: _preferences,
      preferencesUpdatedAt:
          _preferencesUpdatedAt > 0 ? _preferencesUpdatedAt : null,
    );
  }

  static bool _sameRowPayload(LanSyncRow a, LanSyncRow b) {
    if (a.deletedAt != b.deletedAt) return false;
    return _canonicalJson(a.data) == _canonicalJson(b.data);
  }

  static String _canonicalJson(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      final ordered = <String, Object?>{
        for (final k in keys) k: _normalizeForCanonical(value[k]),
      };
      return jsonEncode(ordered);
    }
    return jsonEncode(_normalizeForCanonical(value));
  }

  static Object? _normalizeForCanonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return <String, Object?>{
        for (final k in keys) k: _normalizeForCanonical(value[k]),
      };
    }
    if (value is List) {
      return value.map(_normalizeForCanonical).toList(growable: false);
    }
    return value;
  }

  Future<void> _saveIdentity() async {
    final payload = const JsonEncoder.withIndent('  ').convert({
      'hostId': _hostId,
      'hostName': _hostName,
      'identitySeedB64': _identitySeedB64,
      'hostFingerprint': _hostFingerprint,
      'pairedDevices':
          _pairedDevices.values.map((d) => d.toJson()).toList(growable: false),
    });
    await _atomicWrite(_identityFile, payload);
  }

  Future<void> _saveLedger() async {
    final tablesJson = <String, Object?>{
      for (final table in kSyncedTablesInInsertOrder)
        table: {
          for (final entry in _tables[table]!.entries)
            entry.key: entry.value.toJson(),
        },
    };
    final payload = jsonEncode({
      'serverSeq': _serverSeq,
      'preferences': _preferences,
      'preferencesUpdatedAt': _preferencesUpdatedAt,
      'tables': tablesJson,
    });
    await _atomicWrite(_ledgerFile, payload);
  }

  Future<void> _atomicWrite(File target, String content) async {
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(content, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    await tmp.rename(target.path);
  }
}
