// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

/// Plain-English Notification Capture Setup & Pending Alerts Inbox (`auto` flavor).
class CompactNotificationsScreen extends ConsumerStatefulWidget {
  const CompactNotificationsScreen({super.key});

  @override
  ConsumerState<CompactNotificationsScreen> createState() =>
      _CompactNotificationsScreenState();
}

class _CompactNotificationsScreenState
    extends ConsumerState<CompactNotificationsScreen>
    with WidgetsBindingObserver {
  NotificationBridgeStatus _status = const NotificationBridgeStatus();
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    final bridge = ref.read(notificationCaptureBridgeProvider);
    final next = await bridge.getStatus();
    if (mounted) {
      setState(() => _status = next);
    }
  }

  Future<void> _scanStatusBar() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final bridge = ref.read(notificationCaptureBridgeProvider);
      final found = await bridge.scanStatusBarNow();
      await _refreshStatus();
      if (!mounted) return;
      final msg = found > 0
          ? 'Found $found new notification(s)'
          : 'No new notifications found in status bar';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pending = ref
            .watch(stagedEventsProvider(StagedEventStatus.pending))
            .asData
            ?.value ??
        const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final bridge = ref.read(notificationCaptureBridgeProvider);

    return Scaffold(
      body: HyperAmbientCanvas(
        child: RefreshIndicator(
          onRefresh: _scanStatusBar,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              HyperSliverAppBar(
                title: 'Captured Alerts',
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: HyperGlassIconButton(
                      icon: _scanning
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.radar_rounded, size: 22),
                      tooltip: 'Scan Status Bar',
                      onPressed: _scanStatusBar,
                    ),
                  ),
                ],
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                sliver: SliverList.list(
                  children: [
                    const HyperSectionLabel('AUTO-CAPTURE SETUP'),
                    HyperGlassCard(
                      child: Column(
                        children: [
                          ListTile(
                            leading: Icon(
                              _status.hasNotificationAccess
                                  ? Icons.verified_user_rounded
                                  : Icons.notifications_off_outlined,
                              color: _status.hasNotificationAccess
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFF97316),
                            ),
                            title: const Text('Notification Access'),
                            subtitle: Text(
                              _status.hasNotificationAccess
                                  ? 'Allowed — listening for bank & e-wallet alerts'
                                  : 'Tap to allow reading payment alerts',
                            ),
                            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                            onTap: () => bridge.openNotificationAccessSettings(),
                          ),
                          const Divider(height: 1),
                          SwitchListTile.adaptive(
                            secondary: const Icon(Icons.bolt_rounded),
                            title: const Text('Always-On Background Capture'),
                            subtitle: Text(
                              _status.isKeepAliveRunning
                                  ? 'Active in background'
                                  : 'Keeps alert listener awake on HyperOS / MIUI',
                            ),
                            value: _status.isKeepAliveEnabled,
                            onChanged: (enabled) async {
                              if (enabled && !_status.hasPostNotificationPermission) {
                                await bridge.requestPostNotificationPermission();
                              }
                              await bridge.setKeepAliveEnabled(enabled);
                              await _refreshStatus();
                            },
                          ),
                          if (!_status.isIgnoringBatteryOptimizations) ...[
                            const Divider(height: 1),
                            ListTile(
                              leading: const Icon(
                                Icons.battery_saver_rounded,
                                color: Color(0xFFF59E0B),
                              ),
                              title: const Text('Allow Unrestricted Battery'),
                              subtitle: const Text(
                                'Prevents Android from pausing alert capture',
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () =>
                                  bridge.requestIgnoreBatteryOptimizations(),
                            ),
                          ],
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: FilledButton.tonalIcon(
                                    onPressed: _scanning ? null : _scanStatusBar,
                                    icon: const Icon(Icons.radar_rounded, size: 18),
                                    label: const Text('Scan Status Bar'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    if (!_status.hasPostNotificationPermission) {
                                      await bridge
                                          .requestPostNotificationPermission();
                                    }
                                    final ok = await bridge.postTestNotification();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          ok
                                              ? 'Test alert sent! Pull down to scan if needed.'
                                              : 'Allow notification permission first.',
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.science_outlined, size: 18),
                                  label: const Text('Test'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    HyperSectionLabel('PENDING REVIEW (${pending.length})'),
                    if (pending.isEmpty)
                      HyperGlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(
                              Icons.mark_email_read_rounded,
                              size: 36,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'No Pending Alerts',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Pull down or tap Scan Status Bar to check for bank & e-wallet alerts.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final ev in pending) ...[
                        _PendingAlertCard(
                          event: ev,
                          currencies: currencies,
                          onConfirm: () =>
                              showStagedEventConfirmSheet(context, ref, ev),
                          onIgnore: () async {
                            await bridge.ignoreStagedEvent(ev.uuid);
                          },
                        ),
                        const SizedBox(height: 10),
                      ],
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

/// Reusable bottom sheet for confirming a captured bank/e-wallet alert,
/// optionally linking it to an existing Split Receipt without creating a
/// duplicate posting.
Future<void> showStagedEventConfirmSheet(
  BuildContext context,
  WidgetRef ref,
  StagedEvent event,
) async {
    final accounts = ref.read(accountsProvider).asData?.value ?? const [];
    final bridge = ref.read(notificationCaptureBridgeProvider);
    final receiptMatches = await bridge.findReceiptMatches(event);
    if (!context.mounted) return;

    final wallets = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    final expenses = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.expense,
        )
        .toList();
    final incomes = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.income,
        )
        .toList();

    var isIncome = false;
    String? selectedWallet = wallets.firstOrNull?.uuid;
    String? selectedCategory = expenses.firstOrNull?.uuid;
    final merchantCtrl = TextEditingController(text: event.rawTitle);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final cats = isIncome ? incomes : expenses;
          if (!cats.any((c) => c.uuid == selectedCategory)) {
            selectedCategory = cats.firstOrNull?.uuid;
          }
          return Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              8,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HyperSheetHandle(),
                  const Text(
                    'Review Captured Alert',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    event.rawBody,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  if (receiptMatches.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Matches an existing Split Receipt',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF10B981),
                            ),
                          ),
                          const SizedBox(height: 6),
                          for (final m in receiptMatches)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(m.title),
                              subtitle: Text(m.date),
                              trailing: FilledButton(
                                onPressed: () async {
                                  await bridge.confirmStagedEvent(
                                    event: event,
                                    linkToExistingEntryUuid: m.entryUuid,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                                child: const Text('Link'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  HyperSegmentedControl<bool>(
                    selected: isIncome,
                    segments: const [
                      HyperSegment(value: false, label: 'Expense'),
                      HyperSegment(value: true, label: 'Money In'),
                    ],
                    onChanged: (v) => setSheetState(() => isIncome = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: merchantCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Store or Description',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedWallet,
                    decoration: const InputDecoration(labelText: 'Wallet / Card'),
                    items: [
                      for (final w in wallets)
                        DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                    ],
                    onChanged: (v) => setSheetState(() => selectedWallet = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    decoration: InputDecoration(
                      labelText: isIncome ? 'Income Type' : 'Category',
                    ),
                    items: [
                      for (final c in cats)
                        DropdownMenuItem(value: c.uuid, child: Text(c.name)),
                    ],
                    onChanged: (v) => setSheetState(() => selectedCategory = v),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () async {
                      await bridge.confirmStagedEvent(
                        event: event,
                        expenseOrIncomeAccountUuid: selectedCategory,
                        paymentAccountUuid: selectedWallet,
                        merchantName: merchantCtrl.text.trim(),
                        isIncome: isIncome,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Save to History'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  merchantCtrl.dispose();
}

class _PendingAlertCard extends StatelessWidget {
  final StagedEvent event;
  final List<CurrencyRecord> currencies;
  final VoidCallback onConfirm;
  final VoidCallback onIgnore;

  const _PendingAlertCard({
    required this.event,
    required this.currencies,
    required this.onConfirm,
    required this.onIgnore,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ccy = event.parsedCurrency ?? 'PHP';
    final spec = resolveCurrencySpec(currencies, ccy);
    final amountText = event.parsedAmountMinor != null
        ? Money(event.parsedAmountMinor!, spec.code).format(spec)
        : '—';

    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  event.rawTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                amountText,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            event.rawBody,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onIgnore,
                child: const Text('Ignore'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: onConfirm,
                child: const Text('Review & Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
