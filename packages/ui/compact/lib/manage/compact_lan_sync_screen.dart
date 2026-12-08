// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mobile LAN Sync settings page:
/// - Scan QR code displayed on Butterfly Web (1-tap verified pairing)
/// - Auto-discover PC Sync Hosts broadcasting on Wi-Fi + 6-digit PIN entry
/// - Manual IP:port fallback
/// - Live 2-way encrypted sync status, manual sync trigger, and unpair
class CompactLanSyncSettingsScreen extends ConsumerStatefulWidget {
  const CompactLanSyncSettingsScreen({super.key});

  @override
  ConsumerState<CompactLanSyncSettingsScreen> createState() =>
      _CompactLanSyncSettingsScreenState();
}

class _CompactLanSyncSettingsScreenState
    extends ConsumerState<CompactLanSyncSettingsScreen> {
  bool _pairingBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(lanSyncBridgeProvider).startDiscovery());
    });
  }

  @override
  void dispose() {
    unawaited(ref.read(lanSyncBridgeProvider).stopDiscovery());
    super.dispose();
  }

  String _formatEpoch(int? epochMs) {
    if (epochMs == null || epochMs <= 0) return 'Never';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-'
        '${dt.day.toString().padLeft(2, '0')} $h:$m:$s';
  }

  Future<void> _scanQrAndPair() async {
    final messenger = ScaffoldMessenger.of(context);
    final bridge = ref.read(lanSyncBridgeProvider);
    setState(() => _pairingBusy = true);
    try {
      final raw = await bridge.scanPairingQr();
      if (raw == null || raw.trim().isEmpty) return;
      await bridge.pairFromQrUri(raw);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Paired & synced securely over Wi-Fi!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', '').replaceFirst(
                  'FormatException: ',
                  '',
                ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _pairingBusy = false);
    }
  }

  Future<void> _showPinPairSheet({
    String? initialIp,
    int initialPort = kLanSyncDefaultPort,
    String? expectedHostId,
    String? expectedFingerprint,
    String? hostName,
  }) async {
    final ipCtrl = TextEditingController(text: initialIp ?? '');
    final portCtrl = TextEditingController(text: '$initialPort');
    final pinCtrl = TextEditingController();
    final isDiscovered = initialIp != null && initialIp.isNotEmpty;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isDiscovered
                    ? 'Pair with ${hostName ?? "Butterfly PC"}'
                    : 'Manual PC Pairing',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              if (expectedFingerprint != null &&
                  expectedFingerprint.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.verified_user_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Fingerprint: $expectedFingerprint\n($initialIp:$initialPort)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (!isDiscovered) ...[
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: ipCtrl,
                        decoration: const InputDecoration(
                          labelText: 'PC LAN IP',
                          hintText: '192.168.1.42',
                        ),
                        keyboardType: TextInputType.url,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: portCtrl,
                        decoration: const InputDecoration(labelText: 'Port'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: pinCtrl,
                autofocus: true,
                maxLength: 6,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: '6-Digit Pairing PIN from Web',
                  hintText: '123456',
                  counterText: '',
                ),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 6,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(sheetCtx).pop(true),
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Verify PIN & Pair'),
              ),
            ],
          ),
        );
      },
    );

    if (confirmed != true || !mounted) {
      ipCtrl.dispose();
      portCtrl.dispose();
      pinCtrl.dispose();
      return;
    }

    final ip = ipCtrl.text.trim();
    final port = int.tryParse(portCtrl.text.trim()) ?? kLanSyncDefaultPort;
    final pin = pinCtrl.text.trim();
    ipCtrl.dispose();
    portCtrl.dispose();
    pinCtrl.dispose();

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _pairingBusy = true);
    try {
      await ref.read(lanSyncBridgeProvider).pairWithHost(
            hostIp: ip,
            port: port,
            pin: pin,
            expectedHostId: expectedHostId,
            expectedFingerprint: expectedFingerprint,
            hostName: hostName,
          );
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Paired & synced securely over Wi-Fi!')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', '').replaceFirst(
                  'FormatException: ',
                  '',
                ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _pairingBusy = false);
    }
  }

  Future<void> _confirmUnpair() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unpair from PC?'),
        content: const Text(
          'This removes the encrypted sync key from your phone and stops syncing with Butterfly Web. Your local phone ledger will stay intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Unpair'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(lanSyncBridgeProvider).unpair();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bridge = ref.read(lanSyncBridgeProvider);
    final state =
        ref.watch(lanSyncStateProvider).asData?.value ?? bridge.currentState;
    final isSyncing = state.status == LanSyncConnectionStatus.syncing;
    final isDev = state.environment == kLanSyncEnvDev;
    final defaultPort = lanSyncPortsForEnv(state.environment).lanPort;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('LAN Sync (Web)'),
            if (isDev) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'DEV',
                  style: TextStyle(
                    color: Color(0xFFF59E0B),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Rescan Wi-Fi',
            icon: const Icon(Icons.radar_rounded),
            onPressed: () async {
              await bridge.stopDiscovery();
              await bridge.startDiscovery();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (state.isPaired) ...[
            // Paired Status Card
            HyperGlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: const Color(0xFF10B981)
                            .withValues(alpha: 0.14),
                        foregroundColor: const Color(0xFF10B981),
                        child: Icon(
                          isSyncing
                              ? Icons.sync_rounded
                              : Icons.wifi_tethering_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              state.hostName ?? 'Butterfly PC',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${state.hostAddress ?? ""} • Encrypted (AES-256-GCM)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Host Fingerprint: ${state.hostFingerprint ?? "—"}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Last Sync: ${_formatEpoch(state.lastSyncedAtEpochMs)}'
                    '${state.lastSyncSummary != null ? " (${state.lastSyncSummary})" : ""}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      state.errorMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: isSyncing ? null : () => bridge.syncNow(),
                          icon: isSyncing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.sync_rounded, size: 18),
                          label: Text(isSyncing ? 'Syncing...' : 'Sync Now'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: isSyncing
                            ? null
                            : () => ref.read(syncDriverProvider).resetCursor(),
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('Full'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Auto-Sync on Wi-Fi',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Automatically push & pull changes whenever both devices are on the same Wi-Fi',
                    ),
                    value: state.autoSyncEnabled,
                    onChanged: (v) => bridge.setAutoSyncEnabled(v),
                  ),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: _confirmUnpair,
                      icon: const Icon(Icons.link_off_rounded, size: 18),
                      label: const Text('Unpair from PC'),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            // Unpaired: QR Scan Hero Card
            HyperGlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: theme.colorScheme.primaryContainer,
                        foregroundColor: theme.colorScheme.onPrimaryContainer,
                        child: const Icon(Icons.qr_code_scanner_rounded),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Connect to Butterfly Web',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'End-to-end encrypted 2-way sync over your local Wi-Fi — no cloud required.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _pairingBusy ? null : _scanQrAndPair,
                    icon: _pairingBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.qr_code_scanner_rounded),
                    label: Text(
                      _pairingBusy
                          ? 'Pairing...'
                          : 'Scan Pairing QR on Web',
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _pairingBusy
                        ? null
                        : () => _showPinPairSheet(initialPort: defaultPort),
                    icon: const Icon(Icons.dialpad_rounded, size: 18),
                    label: const Text('Enter IP & 6-Digit PIN Manually'),
                  ),
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      state.errorMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(
                  child: HyperSectionLabel('DISCOVERED PCS ON WI-FI'),
                ),
                if (state.isDiscovering)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            HyperGlassCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: state.discoveredHosts.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        isDev
                            ? 'Listening for Dev PC Sync Host broadcasts on Wi-Fi (UDP $kLanSyncDevDiscoveryPort)...\n\n'
                                'On your PC, run "Sync Host (PC)" (--dev) and open Butterfly Web → Manage → Settings → LAN Sync.'
                            : 'Listening for Butterfly PC Sync Host broadcasts on Wi-Fi...\n\n'
                                'On your PC, start Red Cracker Web and open Manage → Settings → LAN Sync.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < state.discoveredHosts.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  (state.discoveredHosts[i].pairingActive
                                          ? const Color(0xFF10B981)
                                          : theme.colorScheme.primary)
                                      .withValues(alpha: 0.14),
                              foregroundColor:
                                  state.discoveredHosts[i].pairingActive
                                      ? const Color(0xFF10B981)
                                      : theme.colorScheme.primary,
                              child: const Icon(Icons.computer_rounded),
                            ),
                            title: Text(
                              state.discoveredHosts[i].hostName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${state.discoveredHosts[i].address} • ${state.discoveredHosts[i].hostFingerprint}'
                              '${state.discoveredHosts[i].pairingActive ? "\nReady to pair — tap to enter PIN" : "\nClick Pair New Device on Web first"}',
                            ),
                            isThreeLine: true,
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: _pairingBusy
                                ? null
                                : () {
                                    final host = state.discoveredHosts[i];
                                    _showPinPairSheet(
                                      initialIp: host.hostIp,
                                      initialPort: host.port,
                                      expectedHostId: host.hostId,
                                      expectedFingerprint: host.hostFingerprint,
                                      hostName: host.hostName,
                                    );
                                  },
                          ),
                        ],
                      ],
                    ),
            ),
          ],

          const SizedBox(height: 20),
          HyperGlassCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Security: Pairing uses X25519 key agreement bound to the 6-digit PIN (never sent in plaintext). All synced data is encrypted with AES-256-GCM + replay protection. AI API keys and raw Android notifications are never synced.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
