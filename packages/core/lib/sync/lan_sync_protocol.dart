// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

/// Current LAN sync wire protocol version.
const int kLanSyncProtocolVersion = 1;

/// Sync isolation environment identifiers (`release` vs `dev`).
///
/// Dev builds (`com.angyorg.butterfly.dev`) and Release builds
/// (`com.angyorg.butterfly`) use separate ports, PC directories, and explicit
/// handshake checks so test databases can never merge with real ledger data.
const String kLanSyncEnvRelease = 'release';
const String kLanSyncEnvDev = 'dev';

/// Default port for the PC LAN Sync Host's encrypted LAN API (`0.0.0.0`).
const int kLanSyncDefaultPort = 48765;

/// Default port for the PC LAN Sync Host's localhost-only Web UI API (`127.0.0.1`).
const int kLanSyncWebApiDefaultPort = 48764;

/// UDP discovery beacon & probe port on the local Wi-Fi network.
const int kLanSyncDiscoveryPort = 48766;

/// Isolated default ports for Dev (`--dev`) PC LAN Sync Host instances.
const int kLanSyncDevDefaultPort = 48775;
const int kLanSyncDevWebApiDefaultPort = 48774;
const int kLanSyncDevDiscoveryPort = 48776;

/// Returns default LAN, Web, and Discovery ports for [environment].
({int lanPort, int webPort, int discoveryPort}) lanSyncPortsForEnv(
  String environment,
) {
  if (environment == kLanSyncEnvDev) {
    return (
      lanPort: kLanSyncDevDefaultPort,
      webPort: kLanSyncDevWebApiDefaultPort,
      discoveryPort: kLanSyncDevDiscoveryPort,
    );
  }
  return (
    lanPort: kLanSyncDefaultPort,
    webPort: kLanSyncWebApiDefaultPort,
    discoveryPort: kLanSyncDiscoveryPort,
  );
}

/// Prefix identifying Butterfly LAN discovery datagrams.
const String kLanSyncBeaconPrefix = 'BFLY1:';

/// Active discovery probe sent by mobile clients on UDP broadcast.
const String kLanSyncDiscoverProbe = 'BFLY1:DISCOVER';

/// Allowed clock skew window for replay protection on encrypted sync envelopes.
const int kLanSyncReplayWindowMs = 90000;

/// Pairing PIN validity duration (2 minutes).
const int kLanSyncPairingTtlMs = 120000;

/// Maximum failed pairing verification attempts before locking out a session.
const int kLanSyncMaxPairingAttempts = 5;

/// All 23 synced entity tables in strict foreign-key insertion order.
///
/// Join tables (`posting_tags`, `receipt_item_assignees`) are carried inline on
/// `postings` (`_tag_uuids`) and `receipt_items` (`_assignee_person_uuids`) so
/// parent/child sync stays atomic without separate join tombstones.
///
/// Local-only tables (`staged_events`, `ai_providers`, `ai_models`,
/// `ai_pipeline_steps`, `daily_ledger_rollups`, `daily_rollup_meta`,
/// `daily_projection_snapshots`) and hardware-backed secrets are NEVER synced.
const List<String> kSyncedTablesInInsertOrder = [
  'currencies',
  'daily_budget_days',
  'account_groups',
  'providers',
  'provider_packages',
  'accounts',
  'account_qr_images',
  'credit_profiles',
  'credit_limit_history',
  'ledger_tags',
  'schedule_cadences',
  'people',
  'person_contacts',
  'person_channels',
  'merchants',
  'merchant_aliases',
  'entries',
  'postings',
  'reconciliations',
  'receipt_items',
  'attachments',
  'payslips',
  'payroll_profiles',
  'salary_history',
  'schedules',
  'schedule_occurrences',
  'occurrence_allocations',
];

/// Inline synthetic column key on synced `postings` rows for `posting_tags`.
const String kSyncPostingTagUuidsKey = '_tag_uuids';

/// Inline synthetic column key on synced `receipt_items` rows for
/// `receipt_item_assignees`.
const String kSyncReceiptAssigneeUuidsKey = '_assignee_person_uuids';

/// UDP broadcast beacon emitted by a PC LAN Sync Host on Wi-Fi.
class LanSyncBeacon {
  final int protocolVersion;
  final String environment;
  final String hostId;
  final String hostName;
  final String hostFingerprint;
  final String hostIp;
  final int port;
  final bool pairingActive;
  final int timestampMs;

  const LanSyncBeacon({
    this.protocolVersion = kLanSyncProtocolVersion,
    this.environment = kLanSyncEnvRelease,
    required this.hostId,
    required this.hostName,
    required this.hostFingerprint,
    required this.hostIp,
    required this.port,
    required this.pairingActive,
    required this.timestampMs,
  });

  String get address => '$hostIp:$port';

  Map<String, Object?> toJson() => {
        'v': protocolVersion,
        'env': environment,
        'hostId': hostId,
        'hostName': hostName,
        'fp': hostFingerprint,
        'ip': hostIp,
        'port': port,
        'pair': pairingActive,
        'ts': timestampMs,
      };

  String toDatagramString() => '$kLanSyncBeaconPrefix${jsonEncode(toJson())}';

  static LanSyncBeacon? tryParseDatagram(
    String raw, {
    String? fallbackSenderIp,
  }) {
    if (!raw.startsWith(kLanSyncBeaconPrefix)) return null;
    final payload = raw.substring(kLanSyncBeaconPrefix.length).trim();
    if (payload == 'DISCOVER' || !payload.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, Object?>();
      final hostId = map['hostId']?.toString() ?? '';
      final hostName = map['hostName']?.toString() ?? 'Butterfly PC';
      final fp = map['fp']?.toString() ?? '';
      final ipRaw = map['ip']?.toString() ?? '';
      final ip = ipRaw.isNotEmpty ? ipRaw : (fallbackSenderIp ?? '');
      final port = (map['port'] as num?)?.toInt() ?? kLanSyncDefaultPort;
      final env = map['env']?.toString() == kLanSyncEnvDev
          ? kLanSyncEnvDev
          : kLanSyncEnvRelease;
      if (hostId.isEmpty || fp.isEmpty || ip.isEmpty) return null;
      return LanSyncBeacon(
        protocolVersion:
            (map['v'] as num?)?.toInt() ?? kLanSyncProtocolVersion,
        environment: env,
        hostId: hostId,
        hostName: hostName,
        hostFingerprint: fp,
        hostIp: ip,
        port: port,
        pairingActive: map['pair'] == true,
        timestampMs: (map['ts'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {
      return null;
    }
  }

  LanSyncBeacon copyWith({
    String? hostIp,
    bool? pairingActive,
    int? timestampMs,
  }) {
    return LanSyncBeacon(
      protocolVersion: protocolVersion,
      environment: environment,
      hostId: hostId,
      hostName: hostName,
      hostFingerprint: hostFingerprint,
      hostIp: hostIp ?? this.hostIp,
      port: port,
      pairingActive: pairingActive ?? this.pairingActive,
      timestampMs: timestampMs ?? this.timestampMs,
    );
  }
}

/// Compact QR pairing payload encoded as a `butterfly-sync://pair?...` URI.
class LanPairingQrPayload {
  final int protocolVersion;
  final String environment;
  final String hostIp;
  final int port;
  final String hostId;
  final String hostFingerprint;
  final String hostName;
  final String pin;

  const LanPairingQrPayload({
    this.protocolVersion = kLanSyncProtocolVersion,
    this.environment = kLanSyncEnvRelease,
    required this.hostIp,
    required this.port,
    required this.hostId,
    required this.hostFingerprint,
    required this.hostName,
    required this.pin,
  });

  String toUriString() {
    return Uri(
      scheme: 'butterfly-sync',
      host: 'pair',
      queryParameters: {
        'v': '$protocolVersion',
        'env': environment,
        'ip': hostIp,
        'port': '$port',
        'hid': hostId,
        'fp': hostFingerprint,
        'hname': hostName,
        'pin': pin,
      },
    ).toString();
  }

  static LanPairingQrPayload? tryParse(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme != 'butterfly-sync' ||
        uri.host != 'pair') {
      return null;
    }
    final q = uri.queryParameters;
    final ip = q['ip']?.trim() ?? '';
    final port = int.tryParse(q['port'] ?? '') ?? kLanSyncDefaultPort;
    final hid = q['hid']?.trim() ?? '';
    final fp = q['fp']?.trim() ?? '';
    final pin = q['pin']?.trim() ?? '';
    final hname = q['hname']?.trim() ?? 'Butterfly PC';
    final env = q['env']?.trim() == kLanSyncEnvDev
        ? kLanSyncEnvDev
        : kLanSyncEnvRelease;
    if (ip.isEmpty || hid.isEmpty || fp.isEmpty || pin.length != 6) {
      return null;
    }
    return LanPairingQrPayload(
      protocolVersion: int.tryParse(q['v'] ?? '') ?? kLanSyncProtocolVersion,
      environment: env,
      hostIp: ip,
      port: port,
      hostId: hid,
      hostFingerprint: fp,
      hostName: hname,
      pin: pin,
    );
  }
}

/// Paired device metadata shown in Web Settings & managed on the PC Host.
class LanSyncDevice {
  final String deviceId;
  final String deviceName;
  final int pairedAtEpochMs;
  final int? lastSyncedAtEpochMs;

  const LanSyncDevice({
    required this.deviceId,
    required this.deviceName,
    required this.pairedAtEpochMs,
    this.lastSyncedAtEpochMs,
  });

  Map<String, Object?> toJson() => {
        'deviceId': deviceId,
        'deviceName': deviceName,
        'pairedAtEpochMs': pairedAtEpochMs,
        'lastSyncedAtEpochMs': lastSyncedAtEpochMs,
      };

  factory LanSyncDevice.fromJson(Map<String, Object?> json) {
    return LanSyncDevice(
      deviceId: json['deviceId']?.toString() ?? '',
      deviceName: json['deviceName']?.toString() ?? 'Android Phone',
      pairedAtEpochMs: (json['pairedAtEpochMs'] as num?)?.toInt() ?? 0,
      lastSyncedAtEpochMs: (json['lastSyncedAtEpochMs'] as num?)?.toInt(),
    );
  }
}

/// Active one-time pairing session shown in Web Settings (QR + 6-digit PIN).
class LanSyncHostPairingSession {
  final String pin;
  final int expiresAtEpochMs;
  final String qrUri;
  final String hostId;
  final String hostName;
  final String hostFingerprint;
  final String environment;
  final List<String> lanIps;
  final int port;

  const LanSyncHostPairingSession({
    required this.pin,
    required this.expiresAtEpochMs,
    required this.qrUri,
    required this.hostId,
    required this.hostName,
    required this.hostFingerprint,
    this.environment = kLanSyncEnvRelease,
    required this.lanIps,
    required this.port,
  });

  bool get isExpired =>
      DateTime.now().millisecondsSinceEpoch >= expiresAtEpochMs;

  Map<String, Object?> toJson() => {
        'pin': pin,
        'expiresAtEpochMs': expiresAtEpochMs,
        'qrUri': qrUri,
        'hostId': hostId,
        'hostName': hostName,
        'hostFingerprint': hostFingerprint,
        'environment': environment,
        'lanIps': lanIps,
        'port': port,
      };

  factory LanSyncHostPairingSession.fromJson(Map<String, Object?> json) {
    return LanSyncHostPairingSession(
      pin: json['pin']?.toString() ?? '',
      expiresAtEpochMs: (json['expiresAtEpochMs'] as num?)?.toInt() ?? 0,
      qrUri: json['qrUri']?.toString() ?? '',
      hostId: json['hostId']?.toString() ?? '',
      hostName: json['hostName']?.toString() ?? 'Butterfly PC',
      hostFingerprint: json['hostFingerprint']?.toString() ?? '',
      environment: json['environment']?.toString() == kLanSyncEnvDev
          ? kLanSyncEnvDev
          : kLanSyncEnvRelease,
      lanIps: ((json['lanIps'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      port: (json['port'] as num?)?.toInt() ?? kLanSyncDefaultPort,
    );
  }
}

/// Canonical row envelope exchanged over 2-way LAN sync.
///
/// `data` uses SQLite snake_case column names (matching Drift table columns) so
/// Mobile SQLite, PC Sync Host, and Web share a single lossless schema.
class LanSyncRow {
  final String table;
  final String uuid;
  final int updatedAt;
  final int? deletedAt;
  final int syncSeq;
  final Map<String, Object?> data;

  const LanSyncRow({
    required this.table,
    required this.uuid,
    required this.updatedAt,
    this.deletedAt,
    this.syncSeq = 0,
    required this.data,
  });

  bool get isDeleted => deletedAt != null;

  LanSyncRow copyWith({
    int? updatedAt,
    int? deletedAt,
    bool clearDeletedAt = false,
    int? syncSeq,
    Map<String, Object?>? data,
  }) {
    return LanSyncRow(
      table: table,
      uuid: uuid,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      syncSeq: syncSeq ?? this.syncSeq,
      data: data ?? this.data,
    );
  }

  Map<String, Object?> toJson() => {
        'table': table,
        'uuid': uuid,
        'updatedAt': updatedAt,
        'deletedAt': deletedAt,
        'syncSeq': syncSeq,
        'data': data,
      };

  factory LanSyncRow.fromJson(Map<String, Object?> json) {
    final rawData = json['data'];
    final dataMap = rawData is Map
        ? rawData.map((k, v) => MapEntry(k.toString(), v))
        : <String, Object?>{};
    return LanSyncRow(
      table: json['table']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? '',
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      deletedAt: (json['deletedAt'] as num?)?.toInt(),
      syncSeq: (json['syncSeq'] as num?)?.toInt() ?? 0,
      data: dataMap,
    );
  }
}

/// Encrypted delta push/pull payload sent by Mobile (or localhost Web) to Host.
class LanSyncDeltaRequest {
  final int sinceSeq;
  final String deviceId;
  final int clientTimeMs;
  final List<LanSyncRow> rows;
  final Map<String, Object?>? preferences;
  final int? preferencesUpdatedAt;

  const LanSyncDeltaRequest({
    required this.sinceSeq,
    required this.deviceId,
    required this.clientTimeMs,
    required this.rows,
    this.preferences,
    this.preferencesUpdatedAt,
  });

  Map<String, Object?> toJson() => {
        'sinceSeq': sinceSeq,
        'deviceId': deviceId,
        'clientTimeMs': clientTimeMs,
        'rows': rows.map((r) => r.toJson()).toList(growable: false),
        if (preferences != null) 'preferences': preferences,
        if (preferencesUpdatedAt != null)
          'preferencesUpdatedAt': preferencesUpdatedAt,
      };

  factory LanSyncDeltaRequest.fromJson(Map<String, Object?> json) {
    final rawRows = (json['rows'] as List?) ?? const [];
    final rawPrefs = json['preferences'];
    return LanSyncDeltaRequest(
      sinceSeq: (json['sinceSeq'] as num?)?.toInt() ?? 0,
      deviceId: json['deviceId']?.toString() ?? '',
      clientTimeMs: (json['clientTimeMs'] as num?)?.toInt() ?? 0,
      rows: rawRows
          .whereType<Map>()
          .map((e) => LanSyncRow.fromJson(e.cast<String, Object?>()))
          .toList(growable: false),
      preferences: rawPrefs is Map
          ? rawPrefs.map((k, v) => MapEntry(k.toString(), v))
          : null,
      preferencesUpdatedAt: (json['preferencesUpdatedAt'] as num?)?.toInt(),
    );
  }
}

/// Encrypted delta response returned by Host after atomic LWW merge.
class LanSyncDeltaResponse {
  final int serverSeq;
  final int serverTimeMs;
  final int acceptedCount;
  final int conflictResolvedCount;
  final List<LanSyncRow> rows;
  final Map<String, Object?>? preferences;
  final int? preferencesUpdatedAt;

  const LanSyncDeltaResponse({
    required this.serverSeq,
    required this.serverTimeMs,
    required this.acceptedCount,
    required this.conflictResolvedCount,
    required this.rows,
    this.preferences,
    this.preferencesUpdatedAt,
  });

  Map<String, Object?> toJson() => {
        'serverSeq': serverSeq,
        'serverTimeMs': serverTimeMs,
        'acceptedCount': acceptedCount,
        'conflictResolvedCount': conflictResolvedCount,
        'rows': rows.map((r) => r.toJson()).toList(growable: false),
        if (preferences != null) 'preferences': preferences,
        if (preferencesUpdatedAt != null)
          'preferencesUpdatedAt': preferencesUpdatedAt,
      };

  factory LanSyncDeltaResponse.fromJson(Map<String, Object?> json) {
    final rawRows = (json['rows'] as List?) ?? const [];
    final rawPrefs = json['preferences'];
    return LanSyncDeltaResponse(
      serverSeq: (json['serverSeq'] as num?)?.toInt() ?? 0,
      serverTimeMs: (json['serverTimeMs'] as num?)?.toInt() ?? 0,
      acceptedCount: (json['acceptedCount'] as num?)?.toInt() ?? 0,
      conflictResolvedCount:
          (json['conflictResolvedCount'] as num?)?.toInt() ?? 0,
      rows: rawRows
          .whereType<Map>()
          .map((e) => LanSyncRow.fromJson(e.cast<String, Object?>()))
          .toList(growable: false),
      preferences: rawPrefs is Map
          ? rawPrefs.map((k, v) => MapEntry(k.toString(), v))
          : null,
      preferencesUpdatedAt: (json['preferencesUpdatedAt'] as num?)?.toInt(),
    );
  }
}

enum LanSyncRole {
  disabled,
  mobileClient,
  webHostView,
}

enum LanSyncConnectionStatus {
  unpaired,
  offline,
  connecting,
  connected,
  syncing,
  error,
}

/// Complete reactive UI snapshot for Compact (Mobile) & Wide (Web) LAN Sync UIs.
class LanSyncUiState {
  final LanSyncRole role;
  final LanSyncConnectionStatus status;
  final String environment;
  final bool hostReachable;
  final bool isDemoMode;
  final bool isDiscovering;
  final bool autoSyncEnabled;
  final String? hostId;
  final String? hostName;
  final String? hostAddress;
  final String? hostFingerprint;
  final List<String> hostLanIps;
  final int hostLanPort;
  final String? deviceId;
  final List<LanSyncDevice> pairedDevices;
  final List<LanSyncBeacon> discoveredHosts;
  final LanSyncHostPairingSession? activePairing;
  final int lastCursor;
  final int? lastSyncedAtEpochMs;
  final String? lastSyncSummary;
  final String? errorMessage;

  const LanSyncUiState({
    this.role = LanSyncRole.disabled,
    this.status = LanSyncConnectionStatus.unpaired,
    this.environment = kLanSyncEnvRelease,
    this.hostReachable = false,
    this.isDemoMode = false,
    this.isDiscovering = false,
    this.autoSyncEnabled = true,
    this.hostId,
    this.hostName,
    this.hostAddress,
    this.hostFingerprint,
    this.hostLanIps = const [],
    this.hostLanPort = kLanSyncDefaultPort,
    this.deviceId,
    this.pairedDevices = const [],
    this.discoveredHosts = const [],
    this.activePairing,
    this.lastCursor = 0,
    this.lastSyncedAtEpochMs,
    this.lastSyncSummary,
    this.errorMessage,
  });

  bool get isPaired =>
      role == LanSyncRole.mobileClient
          ? (hostId != null && hostId!.isNotEmpty && deviceId != null)
          : pairedDevices.isNotEmpty;

  LanSyncUiState copyWith({
    LanSyncRole? role,
    LanSyncConnectionStatus? status,
    String? environment,
    bool? hostReachable,
    bool? isDemoMode,
    bool? isDiscovering,
    bool? autoSyncEnabled,
    String? hostId,
    bool clearHostId = false,
    String? hostName,
    bool clearHostName = false,
    String? hostAddress,
    bool clearHostAddress = false,
    String? hostFingerprint,
    bool clearHostFingerprint = false,
    List<String>? hostLanIps,
    int? hostLanPort,
    String? deviceId,
    bool clearDeviceId = false,
    List<LanSyncDevice>? pairedDevices,
    List<LanSyncBeacon>? discoveredHosts,
    LanSyncHostPairingSession? activePairing,
    bool clearActivePairing = false,
    int? lastCursor,
    int? lastSyncedAtEpochMs,
    bool clearLastSyncedAt = false,
    String? lastSyncSummary,
    bool clearLastSyncSummary = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return LanSyncUiState(
      role: role ?? this.role,
      status: status ?? this.status,
      environment: environment ?? this.environment,
      hostReachable: hostReachable ?? this.hostReachable,
      isDemoMode: isDemoMode ?? this.isDemoMode,
      isDiscovering: isDiscovering ?? this.isDiscovering,
      autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
      hostId: clearHostId ? null : (hostId ?? this.hostId),
      hostName: clearHostName ? null : (hostName ?? this.hostName),
      hostAddress: clearHostAddress ? null : (hostAddress ?? this.hostAddress),
      hostFingerprint: clearHostFingerprint
          ? null
          : (hostFingerprint ?? this.hostFingerprint),
      hostLanIps: hostLanIps ?? this.hostLanIps,
      hostLanPort: hostLanPort ?? this.hostLanPort,
      deviceId: clearDeviceId ? null : (deviceId ?? this.deviceId),
      pairedDevices: pairedDevices ?? this.pairedDevices,
      discoveredHosts: discoveredHosts ?? this.discoveredHosts,
      activePairing:
          clearActivePairing ? null : (activePairing ?? this.activePairing),
      lastCursor: lastCursor ?? this.lastCursor,
      lastSyncedAtEpochMs: clearLastSyncedAt
          ? null
          : (lastSyncedAtEpochMs ?? this.lastSyncedAtEpochMs),
      lastSyncSummary: clearLastSyncSummary
          ? null
          : (lastSyncSummary ?? this.lastSyncSummary),
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
