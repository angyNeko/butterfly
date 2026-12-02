// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../manage/manage_editors.dart';
import '../shared/ui_helpers.dart';

/// Compact People AR/AP Tab (Tab 3):
/// - Headline "Owes Me" (AR) / "I Owe" (AP) summary cards.
/// - Per-person derived balances, Person Detail sheet with open unreconciled
///   postings (`openReceivablesProvider`), and Record Settlement sheet.
class CompactPeopleView extends ConsumerWidget {
  const CompactPeopleView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Owes Me',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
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
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'I Owe',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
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
                else
                  HyperGlassCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        for (var i = 0; i < balances.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _PersonBalanceRow(
                            bal: balances[i],
                            spec: resolveCurrencySpec(
                              currencies,
                              balances[i].currencyCode,
                            ),
                            onTap: () => showPersonArApDetailSheet(
                              context,
                              ref,
                              balances[i],
                            ),
                            onSettle: () => showSettlementSheet(
                              context,
                              ref,
                              personBalance: balances[i],
                            ),
                          ),
                        ],
                      ],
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

class _PersonBalanceRow extends StatelessWidget {
  final PersonBalance bal;
  final CurrencySpec spec;
  final VoidCallback onTap;
  final VoidCallback onSettle;

  const _PersonBalanceRow({
    required this.bal,
    required this.spec,
    required this.onTap,
    required this.onSettle,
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
          ? FilledButton.tonal(
              onPressed: onSettle,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Settle'),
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
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final provById = {for (final p in providers) p.uuid: p};

    if (bal == null) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('Person not found.')),
      );
    }
    final spec = resolveCurrencySpec(currencies, bal.currencyCode);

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
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => showSettlementSheet(
                  context,
                  ref,
                  personBalance: bal,
                ),
                icon: const Icon(Icons.handshake_rounded, size: 18),
                label: const Text('Pay / Collect'),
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
                      trailing: FilledButton.tonal(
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

  @override
  void dispose() {
    _amountCtrl.dispose();
    _roundingCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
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
      final defaultMinor = widget.targetPosting?.remainingMinor ??
          widget.personBalance.netMinor.abs();
      if (defaultMinor > 0) {
        _amountCtrl.text = editableMajor(defaultMinor, spec);
      }
      _accountUuid = liquid.firstOrNull?.uuid;
      _memoCtrl.text = _receivingFromFriend
          ? 'Payment from ${widget.personBalance.person.name}'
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
              'Record Payment · ${widget.personBalance.person.name}',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            HyperSegmentedControl<bool>(
              selected: _receivingFromFriend,
              onChanged: (v) => setState(() => _receivingFromFriend = v),
              segments: const [
                HyperSegment(value: true, label: 'Received From'),
                HyperSegment(value: false, label: 'Paid To'),
              ],
            ),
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
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Forgive Small Difference (optional)',
                prefixText: '${spec.symbol} ',
                hintText: '0.00 (e.g. skip leftover centavos)',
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
                              memo: _memoCtrl.text.trim().isEmpty
                                  ? null
                                  : _memoCtrl.text.trim(),
                            );
                        if (context.mounted) Navigator.pop(context);
                      } catch (e) {
                        setState(() {
                          _error = e.toString();
                          _saving = false;
                        });
                      }
                    },
              icon: const Icon(Icons.check_rounded),
              label: const Text('Save Payment'),
            ),
          ],
        ),
      ),
    );
  }
}
