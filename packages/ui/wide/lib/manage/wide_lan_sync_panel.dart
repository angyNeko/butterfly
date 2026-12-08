// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr/qr.dart';

/// Pure-Flutter high-contrast QR matrix renderer with a guaranteed white quiet
/// zone so mobile cameras scan reliably on light, dark, and OLED themes.
class QrMatrixView extends StatelessWidget {
  final String data;
  final double size;

  const QrMatrixView({
    super.key,
    required this.data,
    this.size = 200,
  });

  @override
  Widget build(BuildContext context) {
    final qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _QrMatrixPainter(qrImage),
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  final QrImage qrImage;

  const _QrMatrixPainter(this.qrImage);

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;
    final moduleSize = size.width / count;
    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;

    for (var y = 0; y < count; y++) {
      for (var x = 0; x < count; x++) {
        if (qrImage.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTWH(
              x * moduleSize,
              y * moduleSize,
              moduleSize + 0.35,
              moduleSize + 0.35,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) =>
      oldDelegate.qrImage != qrImage;
}

/// Wide-screen (Web / Tablet) LAN Sync management & QR/PIN pairing panel.
class WideLanSyncPanel extends ConsumerStatefulWidget {
  const WideLanSyncPanel({super.key});

  @override
  ConsumerState<WideLanSyncPanel> createState() => _WideLanSyncPanelState();
}

class _WideLanSyncPanelState extends ConsumerState<WideLanSyncPanel> {
  Timer? _countdownTicker;
  bool _startingPair = false;

  @override
  void initState() {
    super.initState();
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final state = ref.read(lanSyncStateProvider).asData?.value;
      if (state?.activePairing != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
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

  String _formatPin(String pin) {
    if (pin.length != 6) return pin;
    return '${pin.substring(0, 3)} ${pin.substring(3)}';
  }

  Future<void> _startPairing() async {
    setState(() => _startingPair = true);
    try {
      await ref.read(lanSyncBridgeProvider).startPairingSession();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not start pairing: $e')),
      );
    } finally {
      if (mounted) setState(() => _startingPair = false);
    }
  }

  Future<void> _confirmResetHostCache(LanSyncBridge bridge) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear PC Host Cache?'),
        content: const Text(
          'This clears all ledger rows cached on the PC Sync Host so you can pull a clean copy from your paired phone.\n\n'
          'Your phone\'s database and paired device keys are NOT deleted.',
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
            child: const Text('Clear Cache'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await bridge.resetHostData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'PC Host cache cleared. On your phone, open LAN Sync and tap "Full" to re-push everything.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not clear host cache: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bridge = ref.read(lanSyncBridgeProvider);
    final state =
        ref.watch(lanSyncStateProvider).asData?.value ?? bridge.currentState;

    // On mobile tablets running WideShell, show mobile client sync summary.
    if (state.role == LanSyncRole.mobileClient) {
      return _MobileTabletLanSyncCard(state: state);
    }

    final activePairing =
        (state.activePairing != null && !state.activePairing!.isExpired)
            ? state.activePairing
            : null;
    final remainingSec = activePairing == null
        ? 0
        : ((activePairing.expiresAtEpochMs -
                    DateTime.now().millisecondsSinceEpoch) /
                1000)
            .ceil()
            .clamp(0, 999);

    final isDev = state.environment == kLanSyncEnvDev;
    final offlineCmd = isDev
        ? 'dart run apps/sync_host/bin/sync_host.dart --dev'
        : 'dart run apps/sync_host/bin/sync_host.dart';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. PC Sync Host Connection Status
        HyperGlassCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: (state.hostReachable
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B))
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      state.hostReachable
                          ? Icons.wifi_tethering_rounded
                          : Icons.wifi_off_rounded,
                      color: state.hostReachable
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              state.hostReachable
                                  ? 'PC LAN Sync Host Active'
                                  : 'PC LAN Sync Host Offline',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            _StatusChip(
                              label: isDev ? 'DEV' : 'RELEASE',
                              color: isDev
                                  ? const Color(0xFFF59E0B)
                                  : const Color(0xFF0EA5E9),
                            ),
                            _StatusChip(
                              label: state.hostReachable
                                  ? (state.isDemoMode ? 'DEMO DATA' : '2-WAY LIVE')
                                  : 'OFFLINE',
                              color: state.hostReachable
                                  ? (state.isDemoMode
                                      ? const Color(0xFF6366F1)
                                      : const Color(0xFF10B981))
                                  : const Color(0xFFF59E0B),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          state.hostReachable
                              ? '${state.hostName ?? "Butterfly PC"} • Broadcasting on Wi-Fi (${state.hostAddress ?? "LAN"})'
                              : isDev
                                  ? 'Start the "Sync Host (PC)" (--dev) run config in Android Studio to broadcast Dev sync on Wi-Fi.'
                                  : 'Start the PC Sync Host (red-cracker-web.exe) to broadcast over Wi-Fi and persist synced data.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (state.hostReachable)
                    FilledButton.tonalIcon(
                      onPressed: state.status == LanSyncConnectionStatus.syncing
                          ? null
                          : () => bridge.syncNow(),
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: Text(
                        state.status == LanSyncConnectionStatus.syncing
                            ? 'Syncing...'
                            : 'Sync Now',
                      ),
                    )
                  else
                    FilledButton.icon(
                      onPressed: () => bridge.reconnectHost(),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Reconnect'),
                    ),
                ],
              ),
              if (state.hostReachable) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    _InfoPill(
                      icon: Icons.verified_user_outlined,
                      label: 'Fingerprint',
                      value: state.hostFingerprint ?? '—',
                    ),
                    _InfoPill(
                      icon: Icons.router_outlined,
                      label: 'LAN IP',
                      value: state.hostLanIps.isEmpty
                          ? 'None detected'
                          : '${state.hostLanIps.first}:${state.hostLanPort}',
                    ),
                    _InfoPill(
                      icon: Icons.history_rounded,
                      label: 'Last Sync',
                      value: _formatEpoch(state.lastSyncedAtEpochMs),
                    ),
                    _InfoPill(
                      icon: Icons.lock_outline_rounded,
                      label: 'Security',
                      value: 'X25519 + AES-256-GCM',
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Use Demo Preview Data',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    state.isDemoMode
                        ? 'Showing sample Philippine demo data (not synced to your phone)'
                        : 'Live 2-way synced ledger — edits here automatically sync to paired phones',
                  ),
                  value: state.isDemoMode,
                  onChanged: (v) => bridge.setDemoMode(v),
                ),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reset PC Host Cache',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Clears cached synced rows on this PC only (keeps paired devices and phone DB intact).',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: () => _confirmResetHostCache(bridge),
                      icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                      label: const Text('Clear Host Cache'),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.terminal_rounded, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SelectableText(
                          offlineCmd,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy command',
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: offlineCmd));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Command copied')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
              if (state.errorMessage != null && state.hostReachable) ...[
                const SizedBox(height: 10),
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

        if (state.hostReachable) ...[
          const SizedBox(height: 16),

          // 2. Pair New Mobile Device (QR Code + 6-Digit PIN)
          HyperGlassCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pair Mobile Phone',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Scan the QR code from Butterfly Mobile (Settings → LAN Sync) or select this PC from Wi-Fi discovery and enter the 6-digit PIN.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (activePairing == null)
                      FilledButton.icon(
                        onPressed: _startingPair ? null : _startPairing,
                        icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                        label: Text(
                          _startingPair
                              ? 'Generating...'
                              : 'Pair New Device',
                        ),
                      )
                    else
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: _startingPair ? null : _startPairing,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('New Code'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => bridge.cancelPairingSession(),
                            child: const Text('Cancel'),
                          ),
                        ],
                      ),
                  ],
                ),
                if (activePairing != null) ...[
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 24,
                    runSpacing: 16,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      QrMatrixView(data: activePairing.qrUri, size: 210),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ONE-TIME 6-DIGIT PIN',
                              style: theme.textTheme.labelSmall?.copyWith(
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            SelectableText(
                              _formatPin(activePairing.pin),
                              style: theme.textTheme.displaySmall?.copyWith(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w900,
                                letterSpacing: 4,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  Icons.timer_outlined,
                                  size: 16,
                                  color: remainingSec <= 20
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Expires in ${remainingSec}s • Single-use',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: remainingSec <= 20
                                        ? theme.colorScheme.error
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Verify fingerprint on your phone:\n${activePairing.hostFingerprint}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontFamily: 'monospace',
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (activePairing.lanIps.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Manual address: ${activePairing.lanIps.first}:${activePairing.port}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. Paired Mobile Devices
          HyperGlassCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paired Mobile Devices (${state.pairedDevices.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                if (state.pairedDevices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No phone paired yet. Click "Pair New Device" above and scan the QR code from Butterfly Mobile.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < state.pairedDevices.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: theme.colorScheme.primaryContainer,
                        foregroundColor: theme.colorScheme.onPrimaryContainer,
                        child: const Icon(Icons.smartphone_rounded, size: 20),
                      ),
                      title: Text(
                        state.pairedDevices[i].deviceName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Paired ${_formatEpoch(state.pairedDevices[i].pairedAtEpochMs)} • '
                        'Last sync: ${_formatEpoch(state.pairedDevices[i].lastSyncedAtEpochMs)}',
                      ),
                      trailing: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.colorScheme.error,
                        ),
                        onPressed: () =>
                            bridge.revokeDevice(state.pairedDevices[i].deviceId),
                        icon: const Icon(Icons.link_off_rounded, size: 16),
                        label: const Text('Revoke'),
                      ),
                    ),
                  ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MobileTabletLanSyncCard extends ConsumerWidget {
  final LanSyncUiState state;

  const _MobileTabletLanSyncCard({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bridge = ref.read(lanSyncBridgeProvider);
    final theme = Theme.of(context);
    return HyperGlassCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'LAN Sync with PC Web',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            state.isPaired
                ? 'Paired to ${state.hostName ?? state.hostAddress} (${state.hostFingerprint ?? ""})'
                : 'Scan the QR code displayed on Butterfly Web (Settings → LAN Sync) to pair securely over Wi-Fi.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!state.isPaired)
                FilledButton.icon(
                  onPressed: () async {
                    final uri = await bridge.scanPairingQr();
                    if (uri != null) {
                      await bridge.pairFromQrUri(uri);
                    }
                  },
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Scan Pairing QR'),
                )
              else ...[
                FilledButton.icon(
                  onPressed: () => bridge.syncNow(),
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('Sync Now'),
                ),
                OutlinedButton.icon(
                  onPressed: () => bridge.unpair(),
                  icon: const Icon(Icons.link_off_rounded, size: 18),
                  label: const Text('Unpair'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFamily: label == 'Fingerprint' ? 'monospace' : null,
            ),
          ),
        ],
      ),
    );
  }
}
