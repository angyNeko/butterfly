// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../manage/wide_editors.dart';
import '../shared/wide_helpers.dart';
import 'wide_collection_receipt_dialog.dart';

/// Wide Master-Detail People AR/AP workspace with derived Owes Me / I Owe
/// totals, open unreconciled receipt items, payment channels, and centered
/// Record Settlement dialog.
class WidePeopleView extends ConsumerStatefulWidget {
  const WidePeopleView({super.key});

  @override
  ConsumerState<WidePeopleView> createState() => _WidePeopleViewState();
}

class _WidePeopleViewState extends ConsumerState<WidePeopleView> {
  String? _selectedPersonUuid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances = ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final peopleDetails =
        ref.watch(peopleWithDetailsProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final provById = {for (final p in providers) p.uuid: p};
    final accountById = {for (final a in accounts) a.uuid: a};

    if (_selectedPersonUuid == null && balances.isNotEmpty) {
      _selectedPersonUuid = balances.first.person.uuid;
    }
    final activeBal = _selectedPersonUuid == null
        ? null
        : balances
            .where((b) => b.person.uuid == _selectedPersonUuid)
            .firstOrNull;
    final activeDetails = _selectedPersonUuid == null
        ? null
        : peopleDetails
            .where((d) => d.person.uuid == _selectedPersonUuid)
            .firstOrNull;
    final openItems = _selectedPersonUuid == null
        ? const <OpenReceivablePosting>[]
        : (ref
                .watch(openReceivablesProvider(_selectedPersonUuid!))
                .asData
                ?.value ??
            const []);

    final totalOwesMe = balances.fold<int>(
      0,
      (s, b) => s + (b.receivableMinor > 0 ? b.receivableMinor : 0),
    );
    final totalIOwe = balances.fold<int>(
      0,
      (s, b) => s + (b.payableMinor > 0 ? b.payableMinor : 0),
    );

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Friends & Splits',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: () => showWidePersonDialog(context, ref),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('Add Person'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: HyperGlassCard(
                  tintColor: const Color(0xFF10B981),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Owes Me',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        wideFormatMinor(totalOwesMe, spec),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF10B981),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: HyperGlassCard(
                  tintColor: const Color(0xFFEF4444),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total I Owe',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        wideFormatMinor(totalIOwe, spec),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFFEF4444),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 320,
                  child: HyperGlassCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: balances.isEmpty
                        ? const Center(child: Text('No people added yet.'))
                        : ListView.separated(
                            itemCount: balances.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, idx) {
                              final b = balances[idx];
                              final bSpec =
                                  wideResolveCurrency(currencies, b.currencyCode);
                              final color = colorFromHex(
                                b.person.avatarColor,
                                fallback: avatarColorForName(b.person.name),
                              );
                              final net = b.netMinor;
                              return ListTile(
                                selected:
                                    _selectedPersonUuid == b.person.uuid,
                                onTap: () => setState(
                                  () => _selectedPersonUuid = b.person.uuid,
                                ),
                                leading: CircleAvatar(
                                  backgroundColor:
                                      color.withValues(alpha: 0.2),
                                  foregroundColor: color,
                                  child: Text(
                                    b.person.name.isEmpty
                                        ? '?'
                                        : b.person.name[0].toUpperCase(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  b.person.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  net > 0
                                      ? 'Owes me ${wideFormatMinor(net, bSpec)}'
                                      : net < 0
                                          ? 'I owe ${wideFormatMinor(-net, bSpec)}'
                                          : 'Settled',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: net > 0
                                        ? const Color(0xFF10B981)
                                        : net < 0
                                            ? const Color(0xFFEF4444)
                                            : theme
                                                .colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: activeBal == null
                      ? const HyperGlassCard(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: Text('Select a person to view unpaid splits.'),
                          ),
                        )
                      : HyperGlassCard(
                          padding: const EdgeInsets.all(20),
                          child: ListView(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          activeBal.person.name,
                                          style: theme.textTheme.headlineSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          activeBal.netMinor > 0
                                              ? 'Owes Me ${wideFormatMinor(activeBal.netMinor, spec)}'
                                              : activeBal.netMinor < 0
                                                  ? 'I Owe ${wideFormatMinor(-activeBal.netMinor, spec)}'
                                                  : 'All settled',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: activeBal.netMinor >= 0
                                                ? const Color(0xFF10B981)
                                                : const Color(0xFFEF4444),
                                          ),
                                        ),
                                        if (activeBal.person
                                                .defaultCollectionAccountUuid !=
                                            null &&
                                            accountById[activeBal.person
                                                    .defaultCollectionAccountUuid!] !=
                                                null)
                                          Text(
                                            'Usually sends to ${accountById[activeBal.person.defaultCollectionAccountUuid!]!.name}',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Edit Person & Default Wallet',
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () => showWidePersonDialog(
                                      context,
                                      ref,
                                      existing: activeBal.person,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  if (activeBal.netMinor > 0 ||
                                      openItems.any((o) => o.isReceivable)) ...[
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          showWideCollectionReceiptDialog(
                                        context,
                                        ref,
                                        personBalance: activeBal,
                                      ),
                                      icon: const Icon(
                                        Icons.receipt_long_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Share Receipt'),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  FilledButton.icon(
                                    onPressed: () => showWideSettlementDialog(
                                      context,
                                      ref,
                                      personBalance: activeBal,
                                    ),
                                    icon: const Icon(
                                      Icons.handshake_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Record Payment'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              const HyperSectionLabel('UNPAID SPLITS'),
                              if (openItems.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    'All splits with ${activeBal.person.name} are paid!',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                )
                              else
                                for (final item in openItems)
                                  Card(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    child: ListTile(
                                      title: Text(
                                        item.memo ??
                                            item.merchantName ??
                                            (item.isReceivable
                                                ? 'Split Owed to Me'
                                                : 'Split I Owe'),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${item.entryDate} · Total ${wideFormatMinor(item.originalMinor, spec)} · Paid ${wideFormatMinor(item.reconciledMinor, spec)}',
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (item.isReceivable)
                                            IconButton(
                                              tooltip: 'Share this split',
                                              icon: const Icon(
                                                Icons.share_rounded,
                                                size: 18,
                                              ),
                                              onPressed: () =>
                                                  showWideCollectionReceiptDialog(
                                                context,
                                                ref,
                                                personBalance: activeBal,
                                                targetPosting: item,
                                              ),
                                            ),
                                          FilledButton.tonal(
                                            onPressed: () =>
                                                showWideSettlementDialog(
                                              context,
                                              ref,
                                              personBalance: activeBal,
                                              targetPosting: item,
                                            ),
                                            child: Text(
                                              'Pay ${wideFormatMinor(item.remainingMinor, spec)}',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              if (activeDetails != null &&
                                  activeDetails.channels.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                const HyperSectionLabel('PAYMENT CHANNELS'),
                                for (final ch in activeDetails.channels)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.account_balance_rounded,
                                    ),
                                    title: Text(
                                      provById[ch.providerUuid]?.name ??
                                          'Channel',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Text(
                                      [
                                        ch.accountNumber,
                                        if (ch.accountName != null)
                                          ch.accountName!,
                                        if (ch.senderAlias != null)
                                          'Alias: ${ch.senderAlias}',
                                      ].join(' · '),
                                    ),
                                  ),
                              ],
                            ],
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

/// Centered modal for partial/full friend settlement with optional rounding
/// write-off (`SYS_ROUNDING`) and FIFO/targeted reconciliation.
Future<void> showWideSettlementDialog(
  BuildContext context,
  WidgetRef ref, {
  required PersonBalance personBalance,
  OpenReceivablePosting? targetPosting,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HyperTokens.sheetRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: _WideSettlementBody(
          personBalance: personBalance,
          targetPosting: targetPosting,
        ),
      ),
    ),
  );
}

class _WideSettlementBody extends ConsumerStatefulWidget {
  final PersonBalance personBalance;
  final OpenReceivablePosting? targetPosting;

  const _WideSettlementBody({
    required this.personBalance,
    this.targetPosting,
  });

  @override
  ConsumerState<_WideSettlementBody> createState() =>
      _WideSettlementBodyState();
}

class _WideSettlementBodyState extends ConsumerState<_WideSettlementBody> {
  late bool _receiving =
      widget.targetPosting?.isReceivable ?? (widget.personBalance.netMinor >= 0);
  late String _date = todayIsoDate();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _roundingCtrl = TextEditingController();
  final TextEditingController _memoCtrl = TextEditingController();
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
      isReceiving: _receiving,
      currencyCode: widget.personBalance.currencyCode,
    );
    if (!mounted) return;
    setState(() {
      _alertConflicts = found;
      _selectedConflict = null;
    });
    if (found.isNotEmpty) {
      final top = found.first;
      if ((top.alertAmountMinor - expected).abs() <= 500) {
        final currencies = ref.read(currenciesProvider).asData?.value ?? const [];
        final spec = wideResolveCurrency(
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
      _amountCtrl.text = wideEditableMajor(conflict.alertAmountMinor, spec);
      if (diff != 0 && diff.abs() <= 500 && (conflict.alertAmountMinor + diff) > 0) {
        _roundingCtrl.text = wideEditableMajor(diff, spec);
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
    final spec =
        wideResolveCurrency(currencies, widget.personBalance.currencyCode);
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
        _amountCtrl.text = wideEditableMajor(defaultMinor, spec);
      }
      final preferredWalletUuid =
          widget.personBalance.person.defaultCollectionAccountUuid;
      if (_accountUuid == null &&
          _receiving &&
          preferredWalletUuid != null &&
          liquid.any((a) => a.uuid == preferredWalletUuid)) {
        _accountUuid = preferredWalletUuid;
      }
      _accountUuid ??= liquid.firstOrNull?.uuid;
      _memoCtrl.text = _receiving
          ? 'Collection from ${widget.personBalance.person.name}'
          : 'Payment to ${widget.personBalance.person.name}';
    }

    return Padding(
      padding: const EdgeInsets.all(22),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Settle Collection · ${widget.personBalance.person.name}',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            HyperSegmentedControl<bool>(
              selected: _receiving,
              onChanged: (v) {
                setState(() => _receiving = v);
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
                    Text(
                      _alertConflicts.first.isAlreadyConfirmed
                          ? 'Matching e-wallet alert already confirmed'
                          : 'Matching pending e-wallet alert found',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: Color(0xFFD97706),
                      ),
                    ),
                    const SizedBox(height: 4),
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
                          '${wideFormatMinor(c.alertAmountMinor, spec)} · ${c.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          c.isAlreadyConfirmed
                              ? 'Replace confirmed alert (${c.date}) instead of logging twice'
                              : 'Link & mark pending alert (${c.date}) confirmed on save',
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
                    decoration: InputDecoration(
                      labelText: 'Amount (${spec.code})',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await widePickDate(context, _date);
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
                labelText:
                    _receiving ? 'Deposit Into Account' : 'Paid From Account',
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
              decoration: InputDecoration(
                labelText: 'Rounding Adjustment (optional)',
                prefixText: '${spec.symbol} ',
                hintText: '0.60 if paid less, -0.60 if rounded up',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _memoCtrl,
              decoration: const InputDecoration(labelText: 'Memo'),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _saving
                      ? null
                      : () async {
                          final minor = wideParseMinor(_amountCtrl.text, spec);
                          final roundMinor =
                              wideParseMinor(_roundingCtrl.text, spec) ?? 0;
                          if (minor == null ||
                              minor <= 0 ||
                              _accountUuid == null) {
                            setState(
                              () => _error = 'Enter a valid amount & account.',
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
                                    personUuid:
                                        widget.personBalance.person.uuid,
                                    accountUuid: _accountUuid!,
                                    amountMinor: minor,
                                    currencyCode: spec.code,
                                    isReceiving: _receiving,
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
                                    personUuid:
                                        widget.personBalance.person.uuid,
                                    accountUuid: _accountUuid!,
                                    amountMinor: minor,
                                    currencyCode: spec.code,
                                    isReceivingFromFriend: _receiving,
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
                        ? 'Post & Reconcile'
                        : (_selectedConflict!.isAlreadyConfirmed
                            ? 'Convert Alert & Reconcile'
                            : 'Link Alert & Reconcile'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
