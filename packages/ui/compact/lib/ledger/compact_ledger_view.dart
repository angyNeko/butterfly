// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../receipts/compact_receipts_view.dart';
import '../schedules/compact_schedules_view.dart';
import '../shared/ui_helpers.dart';
import 'entry_composer_sheet.dart';
import 'entry_detail_sheet.dart';

enum _LedgerSubTab { accounts, activity, dues }

/// Compact Ledger Hub (Tab 1):
/// - **Accounts:** Net Worth, Assets & Liabilities grouped cards, Credit Card
///   Available Limit bars, and per-account Ledger drill-down sheet.
/// - **Activity:** Searchable & filterable Journal Feed (by account, kind, tag,
///   include-void) opening full Debit/Credit Entry Detail + Void & Repost.
/// - **Dues:** Unified Schedules & Monthly Dues with one-tap "Post / Pay Due".
class CompactLedgerView extends ConsumerStatefulWidget {
  const CompactLedgerView({super.key});

  @override
  ConsumerState<CompactLedgerView> createState() => _CompactLedgerViewState();
}

class _CompactLedgerViewState extends ConsumerState<CompactLedgerView> {
  _LedgerSubTab _subTab = _LedgerSubTab.accounts;
  final TextEditingController _searchCtrl = TextEditingController();
  String? _filterAccountUuid;
  String? _filterTagUuid;
  EntryKind? _filterKind;
  bool _includeVoid = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperAmbientCanvas(
      child: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Wallets',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ),
                      HyperGlassIconButton(
                        icon: const Icon(Icons.add_rounded, size: 22),
                        tooltip: 'Add Transaction',
                        onPressed: () => showEntryComposerSheet(context, ref),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  HyperSegmentedControl<_LedgerSubTab>(
                    selected: _subTab,
                    onChanged: (v) => setState(() => _subTab = v),
                    segments: const [
                      HyperSegment(
                        value: _LedgerSubTab.accounts,
                        label: 'Wallets',
                      ),
                      HyperSegment(
                        value: _LedgerSubTab.activity,
                        label: 'History',
                      ),
                      HyperSegment(
                        value: _LedgerSubTab.dues,
                        label: 'Bills',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: switch (_subTab) {
              _LedgerSubTab.accounts => const _AccountsBalancesBody(),
              _LedgerSubTab.activity => _ActivityFeedBody(
                  searchCtrl: _searchCtrl,
                  accountUuid: _filterAccountUuid,
                  tagUuid: _filterTagUuid,
                  kind: _filterKind,
                  includeVoid: _includeVoid,
                  onSearchChanged: (_) => setState(() {}),
                  onAccountChanged: (v) =>
                      setState(() => _filterAccountUuid = v),
                  onTagChanged: (v) => setState(() => _filterTagUuid = v),
                  onKindChanged: (v) => setState(() => _filterKind = v),
                  onIncludeVoidChanged: (v) =>
                      setState(() => _includeVoid = v),
                ),
              _LedgerSubTab.dues => const CompactSchedulesBody(),
            },
          ),
        ],
      ),
    );
  }
}

class _AccountsBalancesBody extends ConsumerWidget {
  const _AccountsBalancesBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);

    final assets = balances
        .where((b) => !b.account.isSystem && b.account.nature == AccountNature.asset)
        .toList();
    final liabilities = balances
        .where(
          (b) => !b.account.isSystem && b.account.nature == AccountNature.liability,
        )
        .toList();

    final totalAssets = assets
        .where((b) => b.account.currencyCode == spec.code)
        .fold<int>(0, (s, b) => s + b.balanceMinor);
    final totalDebt = liabilities
        .where((b) => b.account.currencyCode == spec.code)
        .fold<int>(0, (s, b) => s + b.balanceMinor);
    final netWorth = totalAssets - totalDebt;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        16,
        4,
        16,
        HyperTokens.floatingNavClearance,
      ),
      children: [
        HyperGlassCard(
          tintColor: theme.colorScheme.primary,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total Balance (${spec.code})',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatMinor(netWorth, spec),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.6,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _KpiMini(
                      label: 'Cash & Banks',
                      value: formatMinor(totalAssets, spec),
                      color: const Color(0xFF10B981),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _KpiMini(
                      label: 'Cards & Debt',
                      value: formatMinor(totalDebt, spec),
                      color: const Color(0xFFEF4444),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const HyperSectionLabel('CASH, BANKS & E-WALLETS'),
        if (assets.isEmpty)
          const HyperGlassCard(
            padding: EdgeInsets.all(16),
            child: Text(
              'No wallets yet. Add one in Manage → Wallets & Categories.',
            ),
          )
        else
          HyperGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < assets.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _AccountBalanceTile(
                    bal: assets[i],
                    spec: resolveCurrencySpec(
                      currencies,
                      assets[i].account.currencyCode,
                    ),
                    onTap: () => showAccountLedgerSheet(
                      context,
                      ref,
                      assets[i],
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 18),
        const HyperSectionLabel('CREDIT CARDS & DEBT'),
        if (liabilities.isEmpty)
          const HyperGlassCard(
            padding: EdgeInsets.all(16),
            child: Text('No credit cards or debt accounts yet.'),
          )
        else
          HyperGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < liabilities.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _AccountBalanceTile(
                    bal: liabilities[i],
                    spec: resolveCurrencySpec(
                      currencies,
                      liabilities[i].account.currencyCode,
                    ),
                    onTap: () => showAccountLedgerSheet(
                      context,
                      ref,
                      liabilities[i],
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _AccountBalanceTile extends StatelessWidget {
  final AccountBalance bal;
  final CurrencySpec spec;
  final VoidCallback onTap;

  const _AccountBalanceTile({
    required this.bal,
    required this.spec,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = bal.account;
    final color =
        colorFromHex(acc.colorHex, fallback: theme.colorScheme.primary);
    final avail = bal.availableCreditMinor;
    final limit = acc.creditLimitMinor;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.16),
                  foregroundColor: color,
                  child: Icon(iconForKey(acc.iconKey), size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        acc.name,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        [
                          acc.currencyCode,
                          if (acc.lastFourDigits != null &&
                              acc.lastFourDigits!.isNotEmpty)
                            '•••• ${acc.lastFourDigits}',
                          if (avail != null)
                            'Avail ${formatMinor(avail, spec)}',
                        ].join(' · '),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatMinor(bal.balanceMinor, spec),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: acc.nature == AccountNature.liability &&
                            bal.balanceMinor > 0
                        ? const Color(0xFFEF4444)
                        : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (limit != null && limit > 0) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (bal.balanceMinor / limit).clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  color: (bal.balanceMinor / limit) >= 0.8
                      ? const Color(0xFFEF4444)
                      : color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Per-Account Ledger drill-down bottom sheet showing balance, CC limit,
/// and all journal entries touching this account.
Future<void> showAccountLedgerSheet(
  BuildContext context,
  WidgetRef ref,
  AccountBalance initialBalance,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AccountLedgerSheet(accountUuid: initialBalance.account.uuid),
  );
}

class _AccountLedgerSheet extends ConsumerWidget {
  final String accountUuid;
  const _AccountLedgerSheet({required this.accountUuid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final bal =
        balances.where((b) => b.account.uuid == accountUuid).firstOrNull;
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final feed = ref
            .watch(activityFeedProvider(ActivityFilter(accountUuid: accountUuid)))
            .asData
            ?.value ??
        const [];

    if (bal == null) {
      return const SizedBox(
        height: 220,
        child: Center(child: Text('Account not found.')),
      );
    }

    final acc = bal.account;
    final spec = resolveCurrencySpec(currencies, acc.currencyCode);
    final avail = bal.availableCreditMinor;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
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
                      acc.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      avail != null
                          ? 'Balance ${formatMinor(bal.balanceMinor, spec)} · Avail ${formatMinor(avail, spec)}'
                          : 'Balance ${formatMinor(bal.balanceMinor, spec)}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => showEntryComposerSheet(
                  context,
                  ref,
                  initialMode: ManualEntryMode.opening,
                  preselectedAccountUuid: acc.uuid,
                ),
                icon: const Icon(Icons.flag_rounded, size: 16),
                label: const Text('Starting Bal.'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const HyperSectionLabel('RECENT TRANSACTIONS'),
          if (feed.isEmpty)
            const HyperGlassCard(
              padding: EdgeInsets.all(16),
              child: Text('No transactions in this wallet yet.'),
            )
          else
            HyperGlassCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < feed.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _ActivityTile(
                      details: feed[i],
                      currencies: currencies,
                      focusAccountUuid: acc.uuid,
                      focusAccountNature: acc.nature,
                      onTap: () => showEntryDetailSheet(
                        context,
                        ref,
                        feed[i].entry.uuid,
                        onEditReceipt: feed[i].entry.kind == EntryKind.receipt
                            ? () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => CompactReceiptDetailScreen(
                                      existingEntryUuid: feed[i].entry.uuid,
                                    ),
                                  ),
                                )
                            : null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ActivityFeedBody extends ConsumerWidget {
  final TextEditingController searchCtrl;
  final String? accountUuid;
  final String? tagUuid;
  final EntryKind? kind;
  final bool includeVoid;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onAccountChanged;
  final ValueChanged<String?> onTagChanged;
  final ValueChanged<EntryKind?> onKindChanged;
  final ValueChanged<bool> onIncludeVoidChanged;

  const _ActivityFeedBody({
    required this.searchCtrl,
    required this.accountUuid,
    required this.tagUuid,
    required this.kind,
    required this.includeVoid,
    required this.onSearchChanged,
    required this.onAccountChanged,
    required this.onTagChanged,
    required this.onKindChanged,
    required this.onIncludeVoidChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    final filter = ActivityFilter(
      accountUuid: accountUuid,
      tagUuid: tagUuid,
      kind: kind,
      searchQuery: searchCtrl.text.trim().isEmpty ? null : searchCtrl.text,
      includeVoid: includeVoid,
    );
    final feed = ref.watch(activityFeedProvider(filter)).asData?.value ?? const [];

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        16,
        4,
        16,
        HyperTokens.floatingNavClearance,
      ),
      children: [
        TextField(
          controller: searchCtrl,
          onChanged: onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Search memo, merchant, reference...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: searchCtrl.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear_rounded),
                    onPressed: () {
                      searchCtrl.clear();
                      onSearchChanged('');
                    },
                  ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                label: const Text('Show Cancelled'),
                selected: includeVoid,
                onSelected: onIncludeVoidChanged,
              ),
              const SizedBox(width: 8),
              for (final k in [
                EntryKind.expense,
                EntryKind.receipt,
                EntryKind.income,
                EntryKind.transfer,
                EntryKind.payment,
                EntryKind.refund,
              ]) ...[
                ChoiceChip(
                  label: Text(entryKindLabel(k)),
                  selected: kind == k,
                  onSelected: (sel) => onKindChanged(sel ? k : null),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        if (accounts.isNotEmpty || tags.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: accountUuid,
                  decoration: const InputDecoration(
                    labelText: 'Account',
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All accounts'),
                    ),
                    for (final a in accounts.where((x) => !x.isSystem))
                      DropdownMenuItem<String?>(
                        value: a.uuid,
                        child: Text(a.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: onAccountChanged,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: tagUuid,
                  decoration: const InputDecoration(
                    labelText: 'Tag',
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All tags'),
                    ),
                    for (final t in tags)
                      DropdownMenuItem<String?>(
                        value: t.uuid,
                        child: Text(t.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: onTagChanged,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        if (feed.isEmpty)
          HyperGlassCard(
            padding: const EdgeInsets.all(20),
            child: Text(
              'No transactions match your filters.',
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
                for (var i = 0; i < feed.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _ActivityTile(
                    details: feed[i],
                    currencies: currencies,
                    onTap: () => showEntryDetailSheet(
                      context,
                      ref,
                      feed[i].entry.uuid,
                      onEditReceipt: feed[i].entry.kind == EntryKind.receipt
                          ? () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CompactReceiptDetailScreen(
                                    existingEntryUuid: feed[i].entry.uuid,
                                  ),
                                ),
                              )
                          : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ActivityTile extends StatelessWidget {
  final EntryWithDetails details;
  final List<CurrencyRecord> currencies;
  final String? focusAccountUuid;
  final AccountNature? focusAccountNature;
  final VoidCallback onTap;

  const _ActivityTile({
    required this.details,
    required this.currencies,
    required this.onTap,
    this.focusAccountUuid,
    this.focusAccountNature,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = details.entry;
    final color = entryKindColor(entry.kind);
    final isVoid = entry.status == EntryStatus.voided;
    final ccy = details.postings.firstOrNull?.currencyCode ?? 'PHP';
    final spec = resolveCurrencySpec(currencies, ccy);

    int displayMinor = details.totalDebitMinor;
    bool showSign = false;
    if (focusAccountUuid != null && focusAccountNature != null) {
      var delta = 0;
      for (final p in details.postings) {
        if (p.accountUuid != focusAccountUuid) continue;
        delta += focusAccountNature!.isDebitNormal
            ? (p.debitMinor - p.creditMinor)
            : (p.creditMinor - p.debitMinor);
      }
      displayMinor = delta;
      showSign = true;
    }

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: isVoid ? 0.08 : 0.16),
        foregroundColor: isVoid ? theme.colorScheme.outline : color,
        child: Icon(entryKindIcon(entry.kind), size: 20),
      ),
      title: Text(
        entry.memo ?? details.merchantName ?? entryKindLabel(entry.kind),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          decoration: isVoid ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text(
        [
          formatHumanDate(entry.date),
          entryKindLabel(entry.kind),
          if (details.merchantName != null) details.merchantName!,
          if (isVoid) 'VOID',
          if (entry.reversedEntryUuid != null) 'REVERSAL',
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        formatMinor(displayMinor, spec, showSign: showSign),
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: isVoid
              ? theme.colorScheme.outline
              : (showSign
                  ? (displayMinor >= 0
                      ? const Color(0xFF10B981)
                      : const Color(0xFFEF4444))
                  : null),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _KpiMini extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _KpiMini({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
