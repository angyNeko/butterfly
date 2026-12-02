// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';
import 'wide_entry_dialogs.dart';

/// Wide two-column Ledger workspace:
/// - Left: Net Worth summary + Assets & Liabilities cards (click to drill down).
/// - Right: Searchable, filterable Activity Feed + Debit/Credit detail dialog.
class WideLedgerView extends ConsumerStatefulWidget {
  const WideLedgerView({super.key});

  @override
  ConsumerState<WideLedgerView> createState() => _WideLedgerViewState();
}

class _WideLedgerViewState extends ConsumerState<WideLedgerView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String? _selectedAccountUuid;
  String? _selectedTagUuid;
  EntryKind? _selectedKind;
  bool _includeVoid = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);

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

    final feed = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(
                  accountUuid: _selectedAccountUuid,
                  tagUuid: _selectedTagUuid,
                  kind: _selectedKind,
                  searchQuery: _searchCtrl.text.trim().isEmpty
                      ? null
                      : _searchCtrl.text,
                  includeVoid: _includeVoid,
                ),
              ),
            )
            .asData
            ?.value ??
        const [];

    final selectedAcc = _selectedAccountUuid == null
        ? null
        : balances
            .where((b) => b.account.uuid == _selectedAccountUuid)
            .firstOrNull;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Wallets & History',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => showWideEntryDialog(
                      context,
                      ref,
                      initialMode: WideEntryMode.expense,
                      preselectedAccountUuid: _selectedAccountUuid,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Expense'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => showWideEntryDialog(
                      context,
                      ref,
                      initialMode: WideEntryMode.payslip,
                    ),
                    icon: const Icon(Icons.payments_rounded, size: 18),
                    label: const Text('Payslip'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showWideEntryDialog(
                      context,
                      ref,
                      initialMode: WideEntryMode.transfer,
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Transfer'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showWideEntryDialog(
                      context,
                      ref,
                      initialMode: WideEntryMode.opening,
                      preselectedAccountUuid: _selectedAccountUuid,
                    ),
                    icon: const Icon(Icons.flag_rounded, size: 18),
                    label: const Text('Starting Bal.'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left column: Account Balances
                SizedBox(
                  width: 340,
                  child: ListView(
                    children: [
                      HyperGlassCard(
                        tintColor: theme.colorScheme.primary,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Total Balance (${spec.code})',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              wideFormatMinor(netWorth, spec),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                Text(
                                  'Cash ${wideFormatMinor(totalAssets, spec)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFF10B981),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Debt ${wideFormatMinor(totalDebt, spec)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFFEF4444),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Expanded(
                            child: HyperSectionLabel('CASH & WALLETS'),
                          ),
                          if (_selectedAccountUuid != null)
                            TextButton(
                              onPressed: () =>
                                  setState(() => _selectedAccountUuid = null),
                              child: const Text('All'),
                            ),
                        ],
                      ),
                      HyperGlassCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            for (var i = 0; i < assets.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              _WideAccountRow(
                                bal: assets[i],
                                spec: wideResolveCurrency(
                                  currencies,
                                  assets[i].account.currencyCode,
                                ),
                                selected: _selectedAccountUuid ==
                                    assets[i].account.uuid,
                                onTap: () => setState(() {
                                  _selectedAccountUuid =
                                      _selectedAccountUuid ==
                                              assets[i].account.uuid
                                          ? null
                                          : assets[i].account.uuid;
                                }),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const HyperSectionLabel('CREDIT CARDS & DEBT'),
                      HyperGlassCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            for (var i = 0; i < liabilities.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              _WideAccountRow(
                                bal: liabilities[i],
                                spec: wideResolveCurrency(
                                  currencies,
                                  liabilities[i].account.currencyCode,
                                ),
                                selected: _selectedAccountUuid ==
                                    liabilities[i].account.uuid,
                                onTap: () => setState(() {
                                  _selectedAccountUuid =
                                      _selectedAccountUuid ==
                                              liabilities[i].account.uuid
                                          ? null
                                          : liabilities[i].account.uuid;
                                }),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),

                // Right column: Searchable Activity Feed
                Expanded(
                  child: HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _searchCtrl,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  hintText: selectedAcc == null
                                      ? 'Search activity feed...'
                                      : 'Search in ${selectedAcc.account.name}...',
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 170,
                              child: DropdownButtonFormField<String?>(
                                isExpanded: true,
                                initialValue: _selectedTagUuid,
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
                                      child: Text(t.name),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _selectedTagUuid = v),
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilterChip(
                              label: const Text('Show Cancelled'),
                              selected: _includeVoid,
                              onSelected: (v) =>
                                  setState(() => _includeVoid = v),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: const Text('All Types'),
                              selected: _selectedKind == null,
                              onSelected: (_) =>
                                  setState(() => _selectedKind = null),
                            ),
                            for (final k in [
                              EntryKind.expense,
                              EntryKind.receipt,
                              EntryKind.income,
                              EntryKind.transfer,
                              EntryKind.payment,
                              EntryKind.refund,
                            ])
                              ChoiceChip(
                                label: Text(wideEntryLabel(k)),
                                selected: _selectedKind == k,
                                onSelected: (sel) => setState(
                                  () => _selectedKind = sel ? k : null,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        Expanded(
                          child: feed.isEmpty
                              ? Center(
                                  child: Text(
                                    'No transactions match your filters.',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: feed.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(height: 1),
                                  itemBuilder: (context, idx) {
                                    final item = feed[idx];
                                    final e = item.entry;
                                    final ccy = item.postings.firstOrNull
                                            ?.currencyCode ??
                                        'PHP';
                                    final eSpec =
                                        wideResolveCurrency(currencies, ccy);
                                    final isVoid =
                                        e.status == EntryStatus.voided;
                                    return ListTile(
                                      onTap: () => showWideEntryDetailDialog(
                                        context,
                                        ref,
                                        e.uuid,
                                      ),
                                      leading: CircleAvatar(
                                        backgroundColor: wideEntryColor(e.kind)
                                            .withValues(alpha: 0.16),
                                        foregroundColor: wideEntryColor(e.kind),
                                        child:
                                            Icon(wideEntryIcon(e.kind), size: 18),
                                      ),
                                      title: Text(
                                        e.memo ??
                                            item.merchantName ??
                                            wideEntryLabel(e.kind),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          decoration: isVoid
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      subtitle: Text(
                                        [
                                          e.date,
                                          wideEntryLabel(e.kind),
                                          if (item.merchantName != null)
                                            item.merchantName!,
                                          '${item.postings.length} lines',
                                          if (isVoid) 'VOID',
                                        ].join(' · '),
                                      ),
                                      trailing: Text(
                                        wideFormatMinor(
                                          item.totalDebitMinor,
                                          eSpec,
                                        ),
                                        style:
                                            theme.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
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

class _WideAccountRow extends StatelessWidget {
  final AccountBalance bal;
  final CurrencySpec spec;
  final bool selected;
  final VoidCallback onTap;

  const _WideAccountRow({
    required this.bal,
    required this.spec,
    required this.selected,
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
      child: Container(
        color: selected
            ? theme.colorScheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: color.withValues(alpha: 0.16),
                  foregroundColor: color,
                  child: Icon(iconForKey(acc.iconKey), size: 16),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        acc.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (avail != null)
                        Text(
                          'Avail ${wideFormatMinor(avail, spec)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  wideFormatMinor(bal.balanceMinor, spec),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (limit != null && limit > 0) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (bal.balanceMinor / limit).clamp(0.0, 1.0),
                  minHeight: 4,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
