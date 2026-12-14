// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../manage/manage_editors.dart';
import '../shared/ui_helpers.dart';
import 'collection_receipt_share_sheet.dart';

enum _PeopleFilter { all, open, owesMe, iOwe, settled }

/// Compact People AR/AP Tab (Tab 3):
/// - Tappable "Owes Me" (AR) / "I Owe" (AP) summary cards + quick filter chips.
/// - Per-person derived balances, Person Detail sheet with open unreconciled
///   postings (`openReceivablesProvider`), and Record Settlement sheet.
class CompactPeopleView extends ConsumerStatefulWidget {
  const CompactPeopleView({super.key});

  @override
  ConsumerState<CompactPeopleView> createState() => _CompactPeopleViewState();
}

class _CompactPeopleViewState extends ConsumerState<CompactPeopleView> {
  _PeopleFilter _filter = _PeopleFilter.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances = ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);

    final totalOwesMe =
        balances.fold<int>(0, (s, b) => s + (b.receivableMinor > 0 ? b.receivableMinor : 0));
    final totalIOwe =
        balances.fold<int>(0, (s, b) => s + (b.payableMinor > 0 ? b.payableMinor : 0));

    return HyperAmbientCanvas(
      child: CustomScrollView(
        slivers: [
          HyperSliverAppBar(
            title: 'People',
            automaticallyImplyLeading: false,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                  tooltip: 'Add Person',
                  onPressed: () => showPersonEditorSheet(context, ref),
                ),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              16,
              8,
              16,
              HyperTokens.floatingNavClearance,
            ),
            sliver: SliverList.list(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: HyperGlassCard(
                        tintColor: const Color(0xFF10B981),
                        elevated: _filter == _PeopleFilter.owesMe,
                        padding: const EdgeInsets.all(14),
                        onTap: () => setState(() {
                          _filter = _filter == _PeopleFilter.owesMe
                              ? _PeopleFilter.all
                              : _PeopleFilter.owesMe;
                        }),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Owes Me',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (_filter == _PeopleFilter.owesMe)
                                  const Icon(
                                    Icons.filter_alt_rounded,
                                    size: 14,
                                    color: Color(0xFF10B981),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                formatMinor(totalOwesMe, spec),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: const Color(0xFF10B981),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: HyperGlassCard(
                        tintColor: const Color(0xFFEF4444),
                        elevated: _filter == _PeopleFilter.iOwe,
                        padding: const EdgeInsets.all(14),
                        onTap: () => setState(() {
                          _filter = _filter == _PeopleFilter.iOwe
                              ? _PeopleFilter.all
                              : _PeopleFilter.iOwe;
                        }),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'I Owe',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (_filter == _PeopleFilter.iOwe)
                                  const Icon(
                                    Icons.filter_alt_rounded,
                                    size: 14,
                                    color: Color(0xFFEF4444),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                formatMinor(totalIOwe, spec),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: const Color(0xFFEF4444),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const HyperSectionLabel('FRIENDS & BALANCES'),
                if (balances.isEmpty)
                  HyperGlassCard(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No friends added yet. Add people to split bills and track who paid you back.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final entry in const [
                        (_PeopleFilter.all, 'All'),
                        (_PeopleFilter.open, 'Open'),
                        (_PeopleFilter.owesMe, 'Owes Me'),
                        (_PeopleFilter.iOwe, 'I Owe'),
                        (_PeopleFilter.settled, 'Settled'),
                      ])
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: _filter == entry.$1,
                          visualDensity: VisualDensity.compact,
                          onSelected: (sel) {
                            if (sel) setState(() => _filter = entry.$1);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  () {
                    final visible = balances
                        .where((b) => switch (_filter) {
                              _PeopleFilter.all => true,
                              _PeopleFilter.open => b.netMinor != 0,
                              _PeopleFilter.owesMe => b.receivableMinor > 0,
                              _PeopleFilter.iOwe => b.payableMinor > 0,
                              _PeopleFilter.settled => b.netMinor == 0,
                            })
                        .toList();
                    if (visible.isEmpty) {
                      return HyperGlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Text(
                              'No people match this filter.',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.tonal(
                              onPressed: () =>
                                  setState(() => _filter = _PeopleFilter.all),
                              child: const Text('Show all'),
                            ),
                          ],
                        ),
                      );
                    }
                    return HyperGlassCard(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          for (var i = 0; i < visible.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _PersonBalanceRow(
                              bal: visible[i],
                              spec: resolveCurrencySpec(
                                currencies,
                                visible[i].currencyCode,
                              ),
                              onTap: () => showPersonArApDetailSheet(
                                context,
                                ref,
                                visible[i],
                              ),
                              onSettle: () => showSettlementSheet(
                                context,
                                ref,
                                personBalance: visible[i],
                              ),
                              onShareReceipt: visible[i].netMinor > 0
                                  ? () => showCollectionReceiptShareSheet(
                                        context,
                                        ref,
                                        personBalance: visible[i],
                                      )
                                  : null,
                            ),
                          ],
                        ],
                      ),
                    );
                  }(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonBalanceRow extends StatelessWidget {
  final PersonBalance bal;
  final CurrencySpec spec;
  final VoidCallback onTap;
  final VoidCallback onSettle;
  final VoidCallback? onShareReceipt;

  const _PersonBalanceRow({
    required this.bal,
    required this.spec,
    required this.onTap,
    required this.onSettle,
    this.onShareReceipt,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = bal.person;
    final avatarColor = colorFromHex(
      p.avatarColor,
      fallback: avatarColorForName(p.name),
    );
    final net = bal.netMinor;
    final statusText = net > 0
        ? 'Owes me ${formatMinor(net, spec)}'
        : net < 0
            ? 'I owe ${formatMinor(-net, spec)}'
            : 'All settled';
    final statusColor = net > 0
        ? const Color(0xFF10B981)
        : net < 0
            ? const Color(0xFFEF4444)
            : theme.colorScheme.onSurfaceVariant;

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: avatarColor.withValues(alpha: 0.20),
        foregroundColor: avatarColor,
        child: Text(
          p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      title: Text(
        p.name,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        statusText,
        style: TextStyle(
          color: statusColor,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      trailing: net != 0
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onShareReceipt != null)
                  IconButton(
                    tooltip: 'Share Collection Receipt',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                    onPressed: onShareReceipt,
                  ),
                FilledButton.tonal(
                  onPressed: onSettle,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Settle'),
                ),
              ],
            )
          : const Icon(Icons.chevron_right_rounded),
    );
  }
}

/// Shows a person's open unreconciled AR/AP items, payment channels, and
/// one-tap settlement actions.
Future<void> showPersonArApDetailSheet(
  BuildContext context,
  WidgetRef ref,
  PersonBalance initialBalance,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PersonArApDetailSheet(personUuid: initialBalance.person.uuid),
  );
}

class _PersonArApDetailSheet extends ConsumerWidget {
  final String personUuid;
  const _PersonArApDetailSheet({required this.personUuid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final allBalances =
        ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final bal =
        allBalances.where((b) => b.person.uuid == personUuid).firstOrNull;
    final openItems =
        ref.watch(openReceivablesProvider(personUuid)).asData?.value ?? const [];
    final peopleDetails =
        ref.watch(peopleWithDetailsProvider).asData?.value ?? const [];
    final details = peopleDetails
        .where((d) => d.person.uuid == personUuid)
        .firstOrNull;
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final provById = {for (final p in providers) p.uuid: p};
    final accountById = {for (final a in accounts) a.uuid: a};

    if (bal == null) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('Person not found.')),
      );
    }
    final spec = resolveCurrencySpec(currencies, bal.currencyCode);
    final defaultWallet = bal.person.defaultCollectionAccountUuid == null
        ? null
        : accountById[bal.person.defaultCollectionAccountUuid!];
    final canShareReceipt =
        bal.netMinor > 0 || openItems.any((o) => o.isReceivable);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.95,
      builder: (ctx, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
        children: [
          const HyperSheetHandle(),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bal.person.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      bal.netMinor > 0
                          ? 'Owes Me ${formatMinor(bal.netMinor, spec)}'
                          : bal.netMinor < 0
                              ? 'I Owe ${formatMinor(-bal.netMinor, spec)}'
                              : 'Settled',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: bal.netMinor >= 0
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                      ),
                    ),
                    if (defaultWallet != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            defaultWallet.hasQrImage
                                ? Icons.qr_code_2_rounded
                                : Icons.account_balance_wallet_outlined,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Usually sends to ${defaultWallet.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit Person & Default Wallet',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: () => showPersonEditorSheet(
                  context,
                  ref,
                  existing: bal.person,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (canShareReceipt) ...[
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => showCollectionReceiptShareSheet(
                      context,
                      ref,
                      personBalance: bal,
                    ),
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    label: const Text('Share Receipt'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showSettlementSheet(
                    context,
                    ref,
                    personBalance: bal,
                  ),
                  icon: const Icon(Icons.handshake_rounded, size: 18),
                  label: const Text('Pay / Collect'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const HyperSectionLabel('UNPAID SPLITS'),
          if (openItems.isEmpty)
            const HyperGlassCard(
              padding: EdgeInsets.all(16),
              child: Text('All splits with this person are paid!'),
            )
          else
            HyperGlassCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < openItems.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      title: Text(
                        openItems[i].memo ??
                            openItems[i].merchantName ??
                            (openItems[i].isReceivable
                                ? 'Split Owed to Me'
                                : 'Split I Owe'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${openItems[i].entryDate} · Total ${formatMinor(openItems[i].originalMinor, spec)} · Paid ${formatMinor(openItems[i].reconciledMinor, spec)}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (openItems[i].isReceivable)
                            IconButton(
                              tooltip: 'Share this split',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.share_rounded, size: 18),
                              onPressed: () => showCollectionReceiptShareSheet(
                                context,
                                ref,
                                personBalance: bal,
                                targetPosting: openItems[i],
                              ),
                            ),
                          FilledButton.tonal(
                            onPressed: () => showSettlementSheet(
                              context,
                              ref,
                              personBalance: bal,
                              targetPosting: openItems[i],
                            ),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            child: Text(
                              formatMinor(openItems[i].remainingMinor, spec),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (details != null && details.channels.isNotEmpty) ...[
            const SizedBox(height: 16),
            const HyperSectionLabel('PAYMENT CHANNELS'),
            HyperGlassCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (final ch in details.channels)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.account_balance_rounded, size: 18),
                      title: Text(
                        provById[ch.providerUuid]?.name ?? 'Channel',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          ch.accountNumber,
                          if (ch.accountName != null) ch.accountName!,
                          if (ch.senderAlias != null) 'Alias: ${ch.senderAlias}',
                        ].join(' · '),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Record Settlement bottom sheet supporting partial payment, full payment,
/// optional rounding/write-off line (`SYS_ROUNDING`), and automatic FIFO or
/// targeted reconciliation!
Future<void> showSettlementSheet(
  BuildContext context,
  WidgetRef ref, {
  required PersonBalance personBalance,
  OpenReceivablePosting? targetPosting,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SettlementSheet(
      personBalance: personBalance,
      targetPosting: targetPosting,
    ),
  );
}

class _SettlementSheet extends ConsumerStatefulWidget {
  final PersonBalance personBalance;
  final OpenReceivablePosting? targetPosting;

  const _SettlementSheet({
    required this.personBalance,
    this.targetPosting,
  });

  @override
  ConsumerState<_SettlementSheet> createState() => _SettlementSheetState();
}

class _SettlementSheetState extends ConsumerState<_SettlementSheet> {
  late bool _receivingFromFriend =
      widget.targetPosting?.isReceivable ?? (widget.personBalance.netMinor >= 0);
  late String _date = todayIsoDate();
  late final TextEditingController _amountCtrl = TextEditingController();
  late final TextEditingController _roundingCtrl = TextEditingController();
  late final TextEditingController _memoCtrl = TextEditingController();
  String? _accountUuid;
  bool _init = false;
  bool _saving = false;
  String? _error;

  List<CollectionAlertConflict> _alertConflicts = const [];
  CollectionAlertConflict? _selectedConflict;

  @override
  void initState() {
    super.initState();
    _loadAlertConflicts();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _roundingCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  int get _expectedOpenMinor =>
      widget.targetPosting?.remainingMinor ??
      widget.personBalance.netMinor.abs();

  Future<void> _loadAlertConflicts() async {
    final expected = _expectedOpenMinor;
    if (expected <= 0) return;
    final bridge = ref.read(notificationCaptureBridgeProvider);
    final found = await bridge.findCollectionAlertConflicts(
      personUuid: widget.personBalance.person.uuid,
      expectedAmountMinor: expected,
      isReceiving: _receivingFromFriend,
      currencyCode: widget.personBalance.currencyCode,
    );
    if (!mounted) return;
    setState(() {
      _alertConflicts = found;
      _selectedConflict = null;
    });
    // Auto-select a close match (within ±₱5.00) so a rounded e-wallet alert is
    // linked or converted automatically instead of logging a 2nd transaction.
    if (found.isNotEmpty) {
      final top = found.first;
      if ((top.alertAmountMinor - expected).abs() <= 500) {
        final currencies = ref.read(currenciesProvider).asData?.value ?? const [];
        final spec = resolveCurrencySpec(
          currencies,
          widget.personBalance.currencyCode,
        );
        _applyConflict(top, spec);
      }
    }
  }

  void _applyConflict(CollectionAlertConflict conflict, CurrencySpec spec) {
    final expected = _expectedOpenMinor;
    final diff = expected > 0 ? (expected - conflict.alertAmountMinor) : 0;
    setState(() {
      _selectedConflict = conflict;
      _date = conflict.date;
      _amountCtrl.text = editableMajor(conflict.alertAmountMinor, spec);
      if (diff != 0 && diff.abs() <= 500 && (conflict.alertAmountMinor + diff) > 0) {
        _roundingCtrl.text = editableMajor(diff, spec);
      } else {
        _roundingCtrl.clear();
      }
      if (conflict.suggestedAccountUuid != null) {
        _accountUuid = conflict.suggestedAccountUuid;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(currencies, widget.personBalance.currencyCode);
    final liquid = accounts
        .where(
          (a) =>
              !a.isSystem &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();

    if (!_init && accounts.isNotEmpty) {
      _init = true;
      final defaultMinor = _expectedOpenMinor;
      if (defaultMinor > 0 && _amountCtrl.text.isEmpty) {
        _amountCtrl.text = editableMajor(defaultMinor, spec);
      }
      final preferredWalletUuid =
          widget.personBalance.person.defaultCollectionAccountUuid;
      if (_accountUuid == null &&
          _receivingFromFriend &&
          preferredWalletUuid != null &&
          liquid.any((a) => a.uuid == preferredWalletUuid)) {
        _accountUuid = preferredWalletUuid;
      }
      _accountUuid ??= liquid.firstOrNull?.uuid;
      _memoCtrl.text = _receivingFromFriend
          ? 'Collection from ${widget.personBalance.person.name}'
          : 'Payment to ${widget.personBalance.person.name}';
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        4,
        18,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              'Record Collection · ${widget.personBalance.person.name}',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            HyperSegmentedControl<bool>(
              selected: _receivingFromFriend,
              onChanged: (v) {
                setState(() => _receivingFromFriend = v);
                _loadAlertConflicts();
              },
              segments: const [
                HyperSegment(value: true, label: 'Received From'),
                HyperSegment(value: false, label: 'Paid To'),
              ],
            ),
            if (_alertConflicts.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.40),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.notifications_active_rounded,
                          size: 16,
                          color: Color(0xFFD97706),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _alertConflicts.first.isAlreadyConfirmed
                                ? 'Matching e-wallet alert already confirmed'
                                : 'Matching pending e-wallet alert found',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final c in _alertConflicts.take(2))
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _selectedConflict == c,
                        onChanged: (checked) {
                          if (checked == true) {
                            _applyConflict(c, spec);
                          } else {
                            setState(() => _selectedConflict = null);
                          }
                        },
                        title: Text(
                          '${formatMinor(c.alertAmountMinor, spec)} · ${c.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          c.isAlreadyConfirmed
                              ? 'Replace that confirmed alert (${c.date}) instead of logging twice'
                              : 'Link & mark pending alert (${c.date}) confirmed on save',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Cash / Transfer Amount (${spec.code})',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await pickIsoDate(context, _date);
                    if (picked != null) setState(() => _date = picked);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 15),
                  label: Text(_date),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: liquid.any((a) => a.uuid == _accountUuid)
                  ? _accountUuid
                  : null,
              decoration: InputDecoration(
                labelText: _receivingFromFriend
                    ? 'Put Money Into'
                    : 'Paid Using',
              ),
              items: [
                for (final a in liquid)
                  DropdownMenuItem(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _accountUuid = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _roundingCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: InputDecoration(
                labelText: 'Rounding Adjustment (optional)',
                prefixText: '${spec.symbol} ',
                hintText: 'e.g. 0.60 if paid less, -0.60 if rounded up',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _memoCtrl,
              decoration: const InputDecoration(labelText: 'Note'),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      final minor = parseMinorInput(_amountCtrl.text, spec);
                      final roundMinor =
                          parseMinorInput(_roundingCtrl.text, spec) ?? 0;
                      if (minor == null ||
                          minor <= 0 ||
                          _accountUuid == null) {
                        setState(
                          () => _error = 'Enter a valid amount and account.',
                        );
                        return;
                      }
                      setState(() {
                        _saving = true;
                        _error = null;
                      });
                      try {
                        final memo = _memoCtrl.text.trim().isEmpty
                            ? null
                            : _memoCtrl.text.trim();
                        if (_selectedConflict != null) {
                          await ref
                              .read(notificationCaptureBridgeProvider)
                              .settleCollectionFromConflict(
                                conflict: _selectedConflict!,
                                date: _date,
                                personUuid: widget.personBalance.person.uuid,
                                accountUuid: _accountUuid!,
                                amountMinor: minor,
                                currencyCode: spec.code,
                                isReceiving: _receivingFromFriend,
                                roundingWriteOffMinor: roundMinor,
                                targetPostingUuid:
                                    widget.targetPosting?.postingUuid,
                                memo: memo,
                              );
                        } else {
                          await ref
                              .read(ledgerRepositoryProvider)
                              .postFriendPayment(
                                date: _date,
                                personUuid: widget.personBalance.person.uuid,
                                accountUuid: _accountUuid!,
                                amountMinor: minor,
                                currencyCode: spec.code,
                                isReceivingFromFriend: _receivingFromFriend,
                                roundingWriteOffMinor: roundMinor,
                                targetPostingUuid:
                                    widget.targetPosting?.postingUuid,
                                memo: memo,
                              );
                        }
                        if (context.mounted) Navigator.pop(context);
                      } catch (e) {
                        setState(() {
                          _error = e.toString();
                          _saving = false;
                        });
                      }
                    },
              icon: const Icon(Icons.check_rounded),
              label: Text(
                _selectedConflict == null
                    ? 'Save Payment'
                    : (_selectedConflict!.isAlreadyConfirmed
                        ? 'Convert Alert & Save'
                        : 'Link Alert & Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
