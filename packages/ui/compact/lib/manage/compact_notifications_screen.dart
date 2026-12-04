// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../receipts/compact_receipts_view.dart';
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
                              !_status.hasNotificationAccess
                                  ? Icons.notifications_off_outlined
                                  : _status.isListenerConnected
                                      ? Icons.verified_user_rounded
                                      : Icons.sync_problem_rounded,
                              color: !_status.hasNotificationAccess
                                  ? const Color(0xFFF97316)
                                  : _status.isListenerConnected
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFF59E0B),
                            ),
                            title: const Text('Notification Access'),
                            subtitle: Text(
                              !_status.hasNotificationAccess
                                  ? 'Tap to allow reading payment alerts'
                                  : _status.isListenerConnected
                                      ? 'Connected — listening for bank, e-wallet & SMS alerts'
                                      : 'Allowed (reconnecting…) — tap Scan or enable Always-On Capture',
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

/// Reusable bottom sheet for confirming a captured bank/e-wallet alert.
///
/// Supports:
/// - **Expense** / **Money In** (with auto-matched wallet & category)
/// - **Collection** (AR/AP settlement with auto-suggested person & rounding
///   adjustment so future reimbursements & friend payments stay 1-to-1)
/// - **Transfer** (strictly wallet-to-wallet `AccountNature.asset` movements;
///   credit card payments are excluded from transfers)
/// - **One-tap Link / Link & Sync** to existing posted receipts, collection
///   payments, expenses, or transfers to prevent duplicate logging.
Future<void> showStagedEventConfirmSheet(
  BuildContext context,
  WidgetRef ref,
  StagedEvent event,
) async {
  final bridge = ref.read(notificationCaptureBridgeProvider);
  final suggestion = await bridge.prepareStagedEventReview(event);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _StagedEventConfirmSheet(
      event: event,
      suggestion: suggestion,
    ),
  );
}

class _StagedEventConfirmSheet extends ConsumerStatefulWidget {
  final StagedEvent event;
  final StagedEventReviewSuggestion suggestion;

  const _StagedEventConfirmSheet({
    required this.event,
    required this.suggestion,
  });

  @override
  ConsumerState<_StagedEventConfirmSheet> createState() =>
      _StagedEventConfirmSheetState();
}

class _StagedEventConfirmSheetState
    extends ConsumerState<_StagedEventConfirmSheet> {
  late StagedEventActionKind _mode = widget.suggestion.suggestedAction;
  late bool _collectionIsReceiving = widget.suggestion.collectionIsReceiving;
  late final TextEditingController _merchantCtrl = TextEditingController(
    text: (widget.suggestion.suggestedMerchantName?.trim().isNotEmpty ?? false)
        ? widget.suggestion.suggestedMerchantName!.trim()
        : widget.event.rawTitle,
  );

  String? _selectedWallet;
  String? _selectedToWallet;
  String? _selectedCategory;
  String? _selectedPersonUuid;
  bool _closeFullBalanceWithRounding = true;
  bool _initialized = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _merchantCtrl.dispose();
    super.dispose();
  }

  static String _matchKindLabel(EntryKind kind) => switch (kind) {
        EntryKind.receipt => 'Split Receipt',
        EntryKind.payment => 'Collection Payment',
        EntryKind.transfer => 'Wallet Transfer',
        EntryKind.income => 'Money In',
        EntryKind.expense => 'Expense',
        _ => 'Entry',
      };

  static String _modeLabel(StagedEventActionKind mode) => switch (mode) {
        StagedEventActionKind.expense => 'Expense',
        StagedEventActionKind.income => 'Money In',
        StagedEventActionKind.collection => 'Collection',
        StagedEventActionKind.transfer => 'Transfer',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final peopleBalances =
        ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final bridge = ref.read(notificationCaptureBridgeProvider);

    final ccy = (widget.event.parsedCurrency ?? 'PHP').toUpperCase();
    final spec = resolveCurrencySpec(currencies, ccy);
    final alertAmount = widget.event.parsedAmountMinor ?? 0;

    final allWallets = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    // Transfers are strictly wallet-to-wallet (assets only — never credit cards).
    final assetWallets = allWallets
        .where((a) => a.nature == AccountNature.asset)
        .toList();
    final expenses = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.expense &&
              a.taxTag == TaxTag.none &&
              a.code != SystemAccountCodes.roundingVariance,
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
    final activePeople =
        people.where((p) => !p.isSelf && !p.archived).toList();
    final balByPerson = {
      for (final b in peopleBalances) b.person.uuid: b.netMinor,
    };

    if (!_initialized && accounts.isNotEmpty) {
      _initialized = true;
      _selectedWallet =
          allWallets.any((w) => w.uuid == widget.suggestion.suggestedWalletUuid)
              ? widget.suggestion.suggestedWalletUuid
              : allWallets.firstOrNull?.uuid;
      _selectedToWallet = assetWallets
              .any((w) => w.uuid == widget.suggestion.suggestedToWalletUuid)
          ? widget.suggestion.suggestedToWalletUuid
          : assetWallets
              .where((w) => w.uuid != _selectedWallet)
              .firstOrNull
              ?.uuid;
      _selectedCategory = expenses.any(
              (c) => c.uuid == widget.suggestion.suggestedCategoryUuid)
          ? widget.suggestion.suggestedCategoryUuid
          : (_mode == StagedEventActionKind.income
              ? incomes.firstOrNull?.uuid
              : expenses.firstOrNull?.uuid);
      _selectedPersonUuid = activePeople
              .any((p) => p.uuid == widget.suggestion.suggestedPersonUuid)
          ? widget.suggestion.suggestedPersonUuid
          : activePeople.firstOrNull?.uuid;
    }

    // Keep mode-specific selections valid as the user switches modes.
    final activeCats =
        _mode == StagedEventActionKind.income ? incomes : expenses;
    if (!activeCats.any((c) => c.uuid == _selectedCategory)) {
      _selectedCategory = activeCats.firstOrNull?.uuid;
    }
    final activeWallets =
        _mode == StagedEventActionKind.transfer ? assetWallets : allWallets;
    if (!activeWallets.any((w) => w.uuid == _selectedWallet)) {
      _selectedWallet = activeWallets.firstOrNull?.uuid;
    }
    if (_mode == StagedEventActionKind.transfer &&
        (_selectedToWallet == null ||
            _selectedToWallet == _selectedWallet ||
            !assetWallets.any((w) => w.uuid == _selectedToWallet))) {
      _selectedToWallet = assetWallets
          .where((w) => w.uuid != _selectedWallet)
          .firstOrNull
          ?.uuid;
    }

    // Compute automatic rounding adjustment for Collection mode when the alert
    // is within ±₱5.00 of the selected person's open balance in the same direction.
    final selectedPersonBal =
        _selectedPersonUuid != null ? (balByPerson[_selectedPersonUuid!] ?? 0) : 0;
    final personOpenInDirection = _collectionIsReceiving
        ? (selectedPersonBal > 0 ? selectedPersonBal : 0)
        : (selectedPersonBal < 0 ? -selectedPersonBal : 0);
    final autoRoundingDiff = personOpenInDirection > 0 && alertAmount > 0
        ? (personOpenInDirection - alertAmount)
        : 0;
    final canAutoRound = autoRoundingDiff != 0 &&
        autoRoundingDiff.abs() <= 500 &&
        (alertAmount + autoRoundingDiff) > 0;

    final matches = widget.suggestion.existingEntryMatches;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        8,
        18,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Review Captured Alert',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                if (alertAmount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      formatMinor(alertAmount, spec),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.event.rawBody,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),

            // 1. Existing Entry / Duplicate Matches (Receipts, Collections, Expenses, Transfers)
            if (matches.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.link_rounded,
                          size: 16,
                          color: Color(0xFF10B981),
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Already logged? Link instead of duplicating',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF10B981),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final m in matches.take(3)) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_matchKindLabel(m.kind)} · ${m.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    m.differenceMinor == 0
                                        ? '${m.date} · ${formatMinor(m.amountMinor, spec)} (exact)'
                                        : '${m.date} · ${formatMinor(m.amountMinor, spec)} (diff ${formatMinor(m.differenceMinor.abs(), spec)})',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (m.kind == EntryKind.payment &&
                                m.differenceMinor != 0)
                              FilledButton.tonal(
                                onPressed: _saving
                                    ? null
                                    : () => _linkExisting(
                                          bridge,
                                          m,
                                          syncAmount: true,
                                        ),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: const Text('Link & Sync'),
                              )
                            else
                              FilledButton(
                                onPressed: _saving
                                    ? null
                                    : () => _linkExisting(
                                          bridge,
                                          m,
                                          syncAmount: false,
                                        ),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: const Text('Link'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving
                    ? null
                    : () => _pickExistingEntryToLink(
                          bridge: bridge,
                          currencies: currencies,
                          fallbackSpec: spec,
                        ),
                icon: const Icon(Icons.link_rounded, size: 17),
                label: const Text('Link to existing receipt or transaction…'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],

            // 2. Mode selector: Expense | Money In | Collection | Transfer
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final m in StagedEventActionKind.values) ...[
                    ChoiceChip(
                      label: Text(_modeLabel(m)),
                      selected: _mode == m,
                      onSelected: (_) => setState(() {
                        _mode = m;
                        _error = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),

            // 3. Mode-specific fields
            const SizedBox(height: 12),
            if (_mode == StagedEventActionKind.collection) ...[
              HyperSegmentedControl<bool>(
                selected: _collectionIsReceiving,
                segments: const [
                  HyperSegment(value: true, label: 'Collect (In)'),
                  HyperSegment(value: false, label: 'Pay Back (Out)'),
                ],
                onChanged: (v) => setState(() => _collectionIsReceiving = v),
              ),
              const SizedBox(height: 10),
              if (activePeople.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No people added yet. Add someone in the People tab first.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: activePeople
                          .any((p) => p.uuid == _selectedPersonUuid)
                      ? _selectedPersonUuid
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Collection From / To',
                  ),
                  items: [
                    for (final p in activePeople)
                      DropdownMenuItem(
                        value: p.uuid,
                        child: Text(
                          () {
                            final b = balByPerson[p.uuid] ?? 0;
                            if (b > 0) {
                              return '${p.name} (owes ${formatMinor(b, spec)})';
                            }
                            if (b < 0) {
                              return '${p.name} (you owe ${formatMinor(-b, spec)})';
                            }
                            return p.name;
                          }(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selectedPersonUuid = v),
                ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue:
                    allWallets.any((w) => w.uuid == _selectedWallet)
                        ? _selectedWallet
                        : null,
                decoration: InputDecoration(
                  labelText:
                      _collectionIsReceiving ? 'Deposit Into Wallet' : 'Paid From Wallet',
                ),
                items: [
                  for (final w in allWallets)
                    DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                ],
                onChanged: (v) => setState(() => _selectedWallet = v),
              ),
              if (canAutoRound) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer
                        .withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SwitchListTile.adaptive(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _closeFullBalanceWithRounding,
                    onChanged: (v) =>
                        setState(() => _closeFullBalanceWithRounding = v),
                    title: Text(
                      'Close full ${formatMinor(personOpenInDirection, spec)} balance',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      autoRoundingDiff > 0
                          ? 'Absorbs ${formatMinor(autoRoundingDiff, spec)} rounding difference'
                          : 'Absorbs ${formatMinor(-autoRoundingDiff, spec)} rounded-up overpayment',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _merchantCtrl,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ] else if (_mode == StagedEventActionKind.transfer) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Wallet-to-wallet transfers only (excludes credit cards).',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (assetWallets.length < 2)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Add at least 2 asset wallets (Cash, E-Wallet, or Bank) to record a wallet transfer.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  initialValue:
                      assetWallets.any((w) => w.uuid == _selectedWallet)
                          ? _selectedWallet
                          : null,
                  decoration: const InputDecoration(labelText: 'From Wallet'),
                  items: [
                    for (final w in assetWallets)
                      DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                  ],
                  onChanged: (v) => setState(() {
                    _selectedWallet = v;
                    if (_selectedToWallet == v) {
                      _selectedToWallet = assetWallets
                          .where((w) => w.uuid != v)
                          .firstOrNull
                          ?.uuid;
                    }
                  }),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue:
                      assetWallets.any((w) => w.uuid == _selectedToWallet) &&
                              _selectedToWallet != _selectedWallet
                          ? _selectedToWallet
                          : null,
                  decoration: const InputDecoration(labelText: 'To Wallet'),
                  items: [
                    for (final w in assetWallets)
                      if (w.uuid != _selectedWallet)
                        DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                  ],
                  onChanged: (v) => setState(() => _selectedToWallet = v),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _merchantCtrl,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ] else ...[
              TextField(
                controller: _merchantCtrl,
                decoration: const InputDecoration(
                  labelText: 'Store or Description',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue:
                    allWallets.any((w) => w.uuid == _selectedWallet)
                        ? _selectedWallet
                        : null,
                decoration: const InputDecoration(labelText: 'Wallet / Card'),
                items: [
                  for (final w in allWallets)
                    DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                ],
                onChanged: (v) => setState(() => _selectedWallet = v),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue:
                    activeCats.any((c) => c.uuid == _selectedCategory)
                        ? _selectedCategory
                        : null,
                decoration: InputDecoration(
                  labelText: _mode == StagedEventActionKind.income
                      ? 'Income Type'
                      : 'Category',
                ),
                items: [
                  for (final c in activeCats)
                    DropdownMenuItem(value: c.uuid, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _selectedCategory = v),
              ),
            ],

            const SizedBox(height: 16),
            if (_mode == StagedEventActionKind.expense) ...[
              FilledButton.tonalIcon(
                onPressed: _saving
                    ? null
                    : () {
                        final nav = Navigator.of(context);
                        nav.pop();
                        nav.push(
                          MaterialPageRoute<void>(
                            builder: (_) => CompactReceiptDetailScreen(
                              linkStagedEventUuid: widget.event.uuid,
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.call_split_rounded, size: 18),
                label: const Text('Split This Bill'),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () => _submit(
                        bridge,
                        roundingWriteOffMinor:
                            canAutoRound && _closeFullBalanceWithRounding
                                ? autoRoundingDiff
                                : 0,
                      ),
              icon: const Icon(Icons.check_rounded),
              label: Text(
                switch (_mode) {
                  StagedEventActionKind.collection => 'Save Collection',
                  StagedEventActionKind.transfer => 'Save Transfer',
                  StagedEventActionKind.income => 'Save Money In',
                  StagedEventActionKind.expense => 'Save to History',
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickExistingEntryToLink({
    required NotificationCaptureBridgeContract bridge,
    required List<CurrencyRecord> currencies,
    required CurrencySpec fallbackSpec,
  }) async {
    final ledger = ref.read(ledgerRepositoryProvider);
    final now = DateTime.now();
    final feed = (await ledger
            .watchActivityFeed(
              ActivityFilter(
                startDate: formatIsoDate(now.subtract(const Duration(days: 30))),
                endDate: formatIsoDate(now.add(const Duration(days: 2))),
              ),
            )
            .first)
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null,
        )
        .toList();

    final alertAmount = widget.event.parsedAmountMinor ?? 0;
    // Prioritize Split Receipts first, then closest amount match.
    feed.sort((a, b) {
      final aRec = a.entry.kind == EntryKind.receipt ? 0 : 1;
      final bRec = b.entry.kind == EntryKind.receipt ? 0 : 1;
      if (aRec != bRec) return aRec.compareTo(bRec);
      if (alertAmount > 0) {
        final aDiff = (a.totalDebitMinor - alertAmount).abs();
        final bDiff = (b.totalDebitMinor - alertAmount).abs();
        final byAmt = aDiff.compareTo(bDiff);
        if (byAmt != 0) return byAmt;
      }
      return b.entry.date.compareTo(a.entry.date);
    });

    if (!mounted) return;
    final picked = await showModalBottomSheet<EntryWithDetails>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.92,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
          children: [
            const HyperSheetHandle(),
            Text(
              'Link Alert to Existing Transaction',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Attach this notification to an existing split receipt or transaction without creating a duplicate.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            if (feed.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  'No recent posted transactions found in the last 30 days.',
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
              )
            else
              for (final e in feed.take(40)) ...[
                Builder(
                  builder: (_) {
                    final eCcy =
                        e.postings.firstOrNull?.currencyCode ?? fallbackSpec.code;
                    final eSpec = resolveCurrencySpec(currencies, eCcy);
                    final kindColor = entryKindColor(e.entry.kind);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: HyperGlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        onTap: () => Navigator.pop(ctx, e),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: kindColor.withValues(alpha: 0.16),
                              foregroundColor: kindColor,
                              child: Icon(entryKindIcon(e.entry.kind), size: 16),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    e.entry.memo ??
                                        e.merchantName ??
                                        _matchKindLabel(e.entry.kind),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${_matchKindLabel(e.entry.kind)} · ${formatHumanDate(e.entry.date)}',
                                    style: Theme.of(ctx)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: Theme.of(ctx)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatMinor(e.totalDebitMinor, eSpec),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await bridge.confirmStagedEvent(
        event: widget.event,
        linkToExistingEntryUuid: picked.entry.uuid,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
  }

  Future<void> _linkExisting(
    NotificationCaptureBridgeContract bridge,
    StagedEventReceiptMatch match, {
    required bool syncAmount,
  }) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await bridge.confirmStagedEvent(
        event: widget.event,
        linkToExistingEntryUuid: match.entryUuid,
        syncMatchedEntryAmount: syncAmount,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
  }

  Future<void> _submit(
    NotificationCaptureBridgeContract bridge, {
    required int roundingWriteOffMinor,
  }) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await bridge.confirmStagedEvent(
        event: widget.event,
        expenseOrIncomeAccountUuid: _selectedCategory,
        paymentAccountUuid: _selectedWallet,
        transferToAccountUuid: _selectedToWallet,
        merchantName: _merchantCtrl.text.trim(),
        isIncome: _mode == StagedEventActionKind.income,
        isTransfer: _mode == StagedEventActionKind.transfer,
        isCollection: _mode == StagedEventActionKind.collection,
        collectionIsReceiving: _collectionIsReceiving,
        collectionPersonUuid: _selectedPersonUuid,
        collectionRoundingWriteOffMinor: roundingWriteOffMinor,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
  }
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
