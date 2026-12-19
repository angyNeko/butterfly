// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Dedicated settings screen for Xiaomi HyperOS HyperIsland & Android 16/17
/// Live Updates: system status, 1-tap toggle shortcut, feature switches,
/// Daily Spend island mode (Off / 15s Post-Spend Flash / Quiet Persistent Pill),
/// and a live Test HyperIsland trigger.
class CompactHyperIslandSettingsScreen extends ConsumerStatefulWidget {
  const CompactHyperIslandSettingsScreen({super.key});

  @override
  ConsumerState<CompactHyperIslandSettingsScreen> createState() =>
      _CompactHyperIslandSettingsScreenState();
}

class _CompactHyperIslandSettingsScreenState
    extends ConsumerState<CompactHyperIslandSettingsScreen>
    with WidgetsBindingObserver {
  HyperIslandStatus _status = const HyperIslandStatus();
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
    }
  }

  Future<void> _refresh() async {
    final bridge = ref.read(hyperIslandBridgeProvider);
    final next = await bridge.getStatus();
    if (!mounted) return;
    setState(() {
      _status = next;
      _loading = false;
    });
  }

  Future<void> _updateConfig({
    bool? enabled,
    bool? capturedPaymentEnabled,
    bool? progressTasksEnabled,
    HyperIslandDailySpendMode? dailySpendMode,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bridge = ref.read(hyperIslandBridgeProvider);
      final next = await bridge.updateConfig(
        enabled: enabled,
        capturedPaymentEnabled: capturedPaymentEnabled,
        progressTasksEnabled: progressTasksEnabled,
        dailySpendMode: dailySpendMode,
      );
      if (!mounted) return;
      setState(() => _status = next);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestNotifPermission() async {
    final bridge = ref.read(hyperIslandBridgeProvider);
    await bridge.requestNotificationPermission();
    await _refresh();
  }

  Future<void> _openSystemToggle() async {
    await ref.read(hyperIslandBridgeProvider).openSystemSettings();
  }

  Future<void> _sendTestPreview() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bridge = ref.read(hyperIslandBridgeProvider);
      if (!_status.hasPostNotificationPermission) {
        final granted = await bridge.requestNotificationPermission();
        await _refresh();
        if (!granted) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Enable notification permission first to preview HyperIsland.',
              ),
            ),
          );
          return;
        }
      }

      final result = await bridge.showTestPreview();
      if (!mounted) return;
      final msg = !result.posted
          ? (result.reason ?? 'Could not post test HyperIsland.')
          : (result.canPostPromotedNotifications ||
                  result.xiaomiFocusAllowed == true)
              ? 'Test HyperIsland sent! Check your status bar (auto-closes in 15s).'
              : 'Notification sent. Turn on "Xiaomi HyperIsland" in system settings for the live capsule.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final deviceSummary = _status.isHyperOsIslandDevice
        ? 'Xiaomi HyperOS ${_status.hyperOsVersion.isNotEmpty ? _status.hyperOsVersion : '3+'}'
            '${_status.focusProtocol > 0 ? ' · Protocol v${_status.focusProtocol}' : ''}'
        : _status.androidSdkInt >= 36
            ? 'Android ${_status.androidSdkInt} Live Updates'
            : 'Standard Android Notifications';

    final ready = _status.hasPostNotificationPermission &&
        _status.isLivePromotionActive;

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: const Color(0xFF38BDF8),
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'HyperIsland'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  const HyperSectionLabel('DEVICE & SYSTEM STATUS'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: _loading
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: (ready
                                              ? const Color(0xFF10B981)
                                              : const Color(0xFF38BDF8))
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      ready
                                          ? Icons.blur_on_rounded
                                          : Icons.notifications_active_outlined,
                                      color: ready
                                          ? const Color(0xFF10B981)
                                          : const Color(0xFF38BDF8),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ready
                                              ? 'HyperIsland Ready'
                                              : 'Setup Recommended',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          deviceSummary,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(color: muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              _StatusChipRow(
                                label: 'Notification Permission',
                                ok: _status.hasPostNotificationPermission,
                                okText: 'Granted',
                                offText: 'Required',
                              ),
                              const SizedBox(height: 8),
                              _StatusChipRow(
                                label: _status.isHyperOsIslandDevice
                                    ? 'System HyperIsland Toggle'
                                    : 'Live Updates Promotion',
                                ok: _status.isLivePromotionActive,
                                okText: 'Enabled',
                                offText: 'Turn on in Settings',
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (!_status.hasPostNotificationPermission)
                                    FilledButton.icon(
                                      onPressed: _requestNotifPermission,
                                      icon: const Icon(
                                        Icons.notifications_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Grant Permission'),
                                    ),
                                  FilledButton.tonalIcon(
                                    onPressed: _openSystemToggle,
                                    icon: const Icon(
                                      Icons.tune_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _status.isHyperOsIslandDevice
                                          ? 'Open Xiaomi HyperIsland Toggle'
                                          : 'Open Live Updates Settings',
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _busy ? null : _sendTestPreview,
                                    icon: const Icon(
                                      Icons.bolt_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Send Test Island'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('FEATURES'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        SwitchListTile.adaptive(
                          value: _status.enabled,
                          onChanged: _busy
                              ? null
                              : (v) => _updateConfig(enabled: v),
                          title: const Text(
                            'Enable HyperIsland & Live Updates',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Master switch for live status-bar capsules and progress pills.',
                          ),
                        ),
                        if (capabilities.supportsNotificationCapture) ...[
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          SwitchListTile.adaptive(
                            value: _status.enabled &&
                                _status.capturedPaymentEnabled,
                            onChanged: (!_status.enabled || _busy)
                                ? null
                                : (v) => _updateConfig(
                                      capturedPaymentEnabled: v,
                                    ),
                            title: const Text('Captured Payment Island'),
                            subtitle: const Text(
                              'Pop a temporary island with Review & Dismiss buttons when a bank or e-wallet payment is detected.',
                            ),
                          ),
                        ],
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        SwitchListTile.adaptive(
                          value:
                              _status.enabled && _status.progressTasksEnabled,
                          onChanged: (!_status.enabled || _busy)
                              ? null
                              : (v) => _updateConfig(progressTasksEnabled: v),
                          title: const Text('Active Task Progress'),
                          subtitle: const Text(
                            'Show live progress in the island during OTA APK downloads, LAN Sync transfers, and AI receipt/payslip OCR.',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('DAILY SPEND ISLAND'),
                  HyperGlassCard(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'How today\'s spending appears in HyperIsland',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _DailySpendModeTile(
                          title: 'Off',
                          subtitle: 'Never show daily spending in the island.',
                          selected: _status.dailySpendMode ==
                              HyperIslandDailySpendMode.off,
                          enabled: _status.enabled && !_busy,
                          onTap: () => _updateConfig(
                            dailySpendMode: HyperIslandDailySpendMode.off,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _DailySpendModeTile(
                          title: 'Post-Spend Flash (15s)',
                          subtitle:
                              'Briefly pops your updated spend & % right after you log or confirm an expense, then auto-closes.',
                          selected: _status.dailySpendMode ==
                              HyperIslandDailySpendMode.flash,
                          enabled: _status.enabled && !_busy,
                          onTap: () => _updateConfig(
                            dailySpendMode: HyperIslandDailySpendMode.flash,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _DailySpendModeTile(
                          title: 'Quiet Persistent Pill',
                          subtitle:
                              'Keeps a silent status pill updated in place (islandOrder = false so music, timers, and calls stay ahead). Tap Hide anytime to unpin for the day.',
                          selected: _status.dailySpendMode ==
                              HyperIslandDailySpendMode.persistent,
                          enabled: _status.enabled && !_busy,
                          onTap: () => _updateConfig(
                            dailySpendMode:
                                HyperIslandDailySpendMode.persistent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChipRow extends StatelessWidget {
  final String label;
  final bool ok;
  final String okText;
  final String offText;

  const _StatusChipRow({
    required this.label,
    required this.ok,
    required this.okText,
    required this.offText,
  });

  @override
  Widget build(BuildContext context) {
    final color = ok ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            ok ? okText : offText,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _DailySpendModeTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _DailySpendModeTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final borderColor = selected
        ? accent.withValues(alpha: 0.65)
        : theme.dividerColor.withValues(alpha: 0.25);

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
            color: selected
                ? accent.withValues(alpha: 0.08)
                : Colors.transparent,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: selected ? accent : theme.hintColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.textTheme.bodySmall?.color
                            ?.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
