// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'compact_notifications_screen.dart';
import 'manage_editors.dart';

// ---------------------------------------------------------------------------
// 1. Accounts (Chart of Accounts grouped by AccountGroup)
// ---------------------------------------------------------------------------

class CompactAccountsManageScreen extends ConsumerWidget {
  const CompactAccountsManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupsAsync = ref.watch(accountGroupsProvider);
    final balancesAsync = ref.watch(accountBalancesProvider);
    final providers = ref.watch(providersListProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    final providerById = {for (final p in providers) p.uuid: p};
    final specByCode = {for (final c in currencies) c.code: c.toSpec()};

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Wallets & Categories',
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.add_rounded, size: 22),
                    tooltip: 'Add Wallet or Category',
                    onPressed: () => showAccountEditorSheet(context, ref),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  if (groupsAsync.isLoading || balancesAsync.isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else ...[
                    for (final group in groupsAsync.asData?.value ?? const <AccountGroup>[])
                      () {
                        final groupItems = (balancesAsync.asData?.value ?? const <AccountBalance>[])
                            .where((b) => b.account.accountGroupUuid == group.uuid)
                            .toList();
                        if (groupItems.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            HyperSectionLabel(
                              '${group.name.toUpperCase()} • ${group.nature.dbValue.toUpperCase()}',
                              padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
                            ),
                            HyperGlassCard(
                              child: Column(
                                children: [
                                  for (var i = 0; i < groupItems.length; i++) ...[
                                    if (i > 0) const Divider(height: 1),
                                    _AccountRowTile(
                                      balance: groupItems[i],
                                      providerName: groupItems[i].account.providerUuid == null
                                          ? null
                                          : providerById[groupItems[i].account.providerUuid]?.name,
                                      spec: specByCode[groupItems[i].account.currencyCode] ??
                                          CurrencySpec.php,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      }(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountRowTile extends ConsumerWidget {
  final AccountBalance balance;
  final String? providerName;
  final CurrencySpec spec;

  const _AccountRowTile({
    required this.balance,
    required this.providerName,
    required this.spec,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = balance.account;
    final color = colorFromHex(account.colorHex);
    final moneyText = Money(balance.balanceMinor, spec.code).format(spec);
    final isWalletOrLiability = account.nature == AccountNature.asset ||
        account.nature == AccountNature.liability;

    final subtitleParts = <String>[
      ?providerName,
      if (account.lastFourDigits != null) '•••• ${account.lastFourDigits}',
      if (account.isSystem) 'System (${account.code})',
      if (account.taxTag != TaxTag.none) account.taxTag.dbValue,
      if (account.isCreditCard && balance.availableCreditMinor != null)
        'Avail ${Money(balance.availableCreditMinor!, spec.code).format(spec)}',
    ];

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.16),
        foregroundColor: color,
        child: Icon(iconForKey(account.iconKey), size: 20),
      ),
      title: Text(
        account.name,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: subtitleParts.isEmpty
          ? null
          : Text(
              subtitleParts.join(' • '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            moneyText,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          PopupMenuButton<String>(
            onSelected: (action) async {
              if (action == 'edit') {
                await showAccountEditorSheet(context, ref, existing: account);
              } else if (action == 'opening') {
                await showOpeningBalanceSheet(context, ref, account);
              } else if (action == 'delete') {
                try {
                  await ref.read(accountRepositoryProvider).softDelete(account.uuid);
                } on LedgerException catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(e.message)));
                  }
                }
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              if (isWalletOrLiability && !account.isSystem)
                const PopupMenuItem(
                  value: 'opening',
                  child: Text('Post Opening Balance'),
                ),
              if (!account.isSystem)
                const PopupMenuItem(value: 'delete', child: Text('Archive')),
            ],
          ),
        ],
      ),
      onTap: () => showAccountEditorSheet(context, ref, existing: account),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Providers & Android Package Routing
// ---------------------------------------------------------------------------

class CompactProvidersManageScreen extends ConsumerWidget {
  const CompactProvidersManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(providersListProvider).asData?.value ?? const [];
    final packages =
        ref.watch(providerPackagesProvider(null)).asData?.value ?? const [];
    final capabilities = ref.watch(platformCapabilitiesProvider);

    final pkgsByProvider = <String, List<ProviderPackage>>{};
    for (final p in packages) {
      pkgsByProvider.putIfAbsent(p.providerUuid, () => []).add(p);
    }

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Providers',
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.add_rounded, size: 22),
                    tooltip: 'Add Provider',
                    onPressed: () => showProviderEditorSheet(context, ref),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.separated(
                itemCount: providers.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final provider = providers[i];
                  final color = colorFromHex(provider.colorHex);
                  final routes = pkgsByProvider[provider.uuid] ?? const [];

                  return HyperGlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.18),
                              foregroundColor: color,
                              child: Text(
                                provider.name.isEmpty
                                    ? '?'
                                    : provider.name[0].toUpperCase(),
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                provider.name,
                                style: Theme.of(ctx)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () => showProviderEditorSheet(
                                ctx,
                                ref,
                                existing: provider,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, size: 20),
                              onPressed: () => ref
                                  .read(providerRepositoryProvider)
                                  .softDelete(provider.uuid),
                            ),
                          ],
                        ),
                        if (capabilities.supportsNotificationCapture) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final pkg in routes)
                                InputChip(
                                  label: Text(
                                    '${pkg.androidPackage} (P${pkg.priority})',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  onDeleted: () => ref
                                      .read(providerRepositoryProvider)
                                      .softDeletePackage(pkg.uuid),
                                ),
                              ActionChip(
                                avatar: const Icon(Icons.add_rounded, size: 16),
                                label: const Text('Add Package'),
                                onPressed: () => showProviderPackageEditorSheet(
                                  ctx,
                                  ref,
                                  provider: provider,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Merchants & Learned Aliases
// ---------------------------------------------------------------------------

class CompactMerchantsManageScreen extends ConsumerWidget {
  const CompactMerchantsManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final aliases =
        ref.watch(merchantAliasesProvider(null)).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final accountNameById = {for (final a in accounts) a.uuid: a.name};

    final aliasesByMerchant = <String, List<MerchantAlias>>{};
    for (final a in aliases) {
      aliasesByMerchant.putIfAbsent(a.merchantUuid, () => []).add(a);
    }

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Merchants & Aliases',
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.add_rounded, size: 22),
                    tooltip: 'Add Merchant',
                    onPressed: () => showMerchantEditorSheet(context, ref),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: merchants.isEmpty
                  ? const SliverToBoxAdapter(
                      child: HyperGlassCard(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No merchants yet. Tap + to add stores, billers, or employers.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : SliverList.separated(
                      itemCount: merchants.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (ctx, i) {
                        final m = merchants[i];
                        final mAliases = aliasesByMerchant[m.uuid] ?? const [];
                        final defaultAcc = m.defaultExpenseAccountUuid == null
                            ? null
                            : accountNameById[m.defaultExpenseAccountUuid];
                        return HyperGlassCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16,
                                          ),
                                        ),
                                        if (defaultAcc != null)
                                          Text(
                                            'Default: $defaultAcc',
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 20),
                                    onPressed: () => showMerchantEditorSheet(
                                      ctx,
                                      ref,
                                      existing: m,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                    ),
                                    onPressed: () => ref
                                        .read(merchantRepositoryProvider)
                                        .softDelete(m.uuid),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final alias in mAliases)
                                    InputChip(
                                      label: Text(alias.rawPattern),
                                      onDeleted: () => ref
                                          .read(merchantRepositoryProvider)
                                          .softDeleteAlias(alias.uuid),
                                    ),
                                  ActionChip(
                                    avatar: const Icon(Icons.add_rounded, size: 16),
                                    label: const Text('Add Alias'),
                                    onPressed: () =>
                                        showMerchantAliasEditorSheet(
                                      ctx,
                                      ref,
                                      merchant: m,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. People (with Contacts & Payment Channels)
// ---------------------------------------------------------------------------

class CompactPeopleManageScreen extends ConsumerWidget {
  const CompactPeopleManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(peopleWithDetailsProvider).asData?.value ?? const [];
    final providers = ref.watch(providersListProvider).asData?.value ?? const [];
    final providerNameById = {for (final p in providers) p.uuid: p.name};

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'People Directory',
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 22),
                    tooltip: 'Add Person',
                    onPressed: () => showPersonEditorSheet(context, ref),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.separated(
                itemCount: people.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final detail = people[i];
                  final person = detail.person;
                  final color = colorFromHex(
                    person.avatarColor,
                    fallback: avatarColorForName(person.name),
                  );

                  return HyperGlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.18),
                              foregroundColor: color,
                              child: Text(
                                person.name.isEmpty
                                    ? '?'
                                    : person.name[0].toUpperCase(),
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      person.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (person.isSelf) ...[
                                    const SizedBox(width: 8),
                                    const Chip(
                                      label: Text('Self'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () => showPersonEditorSheet(
                                ctx,
                                ref,
                                existing: person,
                              ),
                            ),
                            if (!person.isSelf)
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 20,
                                ),
                                onPressed: () => ref
                                    .read(personRepositoryProvider)
                                    .softDelete(person.uuid),
                              ),
                          ],
                        ),
                        if (detail.contacts.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final c in detail.contacts)
                                InputChip(
                                  avatar: const Icon(Icons.phone_outlined, size: 15),
                                  label: Text(
                                    '${c.label}: ${c.phone ?? c.email ?? ''}',
                                  ),
                                  onDeleted: () => ref
                                      .read(personRepositoryProvider)
                                      .softDeleteContact(c.uuid),
                                ),
                            ],
                          ),
                        ],
                        if (detail.channels.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final ch in detail.channels)
                                InputChip(
                                  avatar: const Icon(
                                    Icons.account_balance_wallet_outlined,
                                    size: 15,
                                  ),
                                  label: Text(
                                    '${providerNameById[ch.providerUuid] ?? 'Channel'} • ${ch.accountNumber}'
                                    '${ch.senderAlias != null ? ' (${ch.senderAlias})' : ''}',
                                  ),
                                  onDeleted: () => ref
                                      .read(personRepositoryProvider)
                                      .softDeleteChannel(ch.uuid),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            ActionChip(
                              avatar: const Icon(Icons.add_call, size: 16),
                              label: const Text('Add Contact'),
                              onPressed: () => showPersonContactEditorSheet(
                                ctx,
                                ref,
                                person: person,
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.add_card_rounded, size: 16),
                              label: const Text('Add Channel'),
                              onPressed: () => showPersonChannelEditorSheet(
                                ctx,
                                ref,
                                person: person,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. Ledger Tags
// ---------------------------------------------------------------------------

class CompactTagsManageScreen extends ConsumerWidget {
  const CompactTagsManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Ledger Tags',
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.add_rounded, size: 22),
                    tooltip: 'Add Tag',
                    onPressed: () => showLedgerTagEditorSheet(context, ref),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverToBoxAdapter(
                child: HyperGlassCard(
                  child: Column(
                    children: [
                      for (var i = 0; i < tags.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        () {
                          final t = tags[i];
                          final c = colorFromHex(t.colorHex);
                          final flags = [
                            if (t.excludeFromDailyGauge) 'Excludes Daily Gauge',
                            if (t.isTaxDeductible) 'Tax Deductible',
                          ];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: c.withValues(alpha: 0.18),
                              foregroundColor: c,
                              child: const Icon(Icons.label_rounded, size: 18),
                            ),
                            title: Text(
                              t.name,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: flags.isEmpty
                                ? null
                                : Text(flags.join(' • ')),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () => ref
                                  .read(ledgerTagRepositoryProvider)
                                  .softDelete(t.uuid),
                            ),
                            onTap: () => showLedgerTagEditorSheet(
                              context,
                              ref,
                              existing: t,
                            ),
                          );
                        }(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 6. Currencies & Schedule Cadences
// ---------------------------------------------------------------------------

class CompactCurrenciesCadencesScreen extends ConsumerWidget {
  const CompactCurrenciesCadencesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'Currencies & Cadences'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const HyperSectionLabel('CURRENCIES'),
                      TextButton.icon(
                        onPressed: () => showCurrencyEditorSheet(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        for (var i = 0; i < currencies.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          () {
                            final c = currencies[i];
                            return ListTile(
                              leading: CircleAvatar(
                                child: Text(
                                  c.symbol,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              title: Text(
                                c.code,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                'Minor unit factor: ${c.minorUnitFactor}',
                              ),
                              trailing: c.isDefault
                                  ? const Chip(label: Text('Default'))
                                  : TextButton(
                                      onPressed: () async {
                                        await ref
                                            .read(currencyRepositoryProvider)
                                            .setDefault(c.code);
                                        await ref
                                            .read(
                                              appPreferencesRepositoryProvider,
                                            )
                                            .update(
                                              (p) => p.copyWith(
                                                activeCurrencyCode: c.code,
                                              ),
                                            );
                                      },
                                      child: const Text('Set Default'),
                                    ),
                            );
                          }(),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const HyperSectionLabel('SCHEDULE CADENCES'),
                      TextButton.icon(
                        onPressed: () => showCadenceEditorSheet(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        for (var i = 0; i < cadences.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          () {
                            final cad = cadences[i];
                            return ListTile(
                              leading: const Icon(Icons.event_repeat_rounded),
                              title: Text(
                                cad.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                'Every ${cad.intervalCount} ${cad.intervalUnit.dbValue}'
                                '${cad.dayOfMonthSpec != null ? ' • Days: ${cad.dayOfMonthSpec}' : ''}',
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () => ref
                                    .read(scheduleCadenceRepositoryProvider)
                                    .softDelete(cad.uuid),
                              ),
                              onTap: () => showCadenceEditorSheet(
                                context,
                                ref,
                                existing: cad,
                              ),
                            );
                          }(),
                        ],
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

// ---------------------------------------------------------------------------
// 7. Settings
// ---------------------------------------------------------------------------

class CompactSettingsScreen extends ConsumerWidget {
  const CompactSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final activeSpec = currencies
            .where((c) => c.code == prefs.activeCurrencyCode)
            .firstOrNull
            ?.toSpec() ??
        CurrencySpec.php;

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'Settings'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  const HyperSectionLabel('APPEARANCE'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Theme Mode',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        HyperSegmentedControl<AppThemePreference>(
                          selected: prefs.themeMode,
                          segments: const [
                            HyperSegment(
                              value: AppThemePreference.system,
                              label: 'System',
                              icon: Icons.brightness_auto_rounded,
                            ),
                            HyperSegment(
                              value: AppThemePreference.light,
                              label: 'Light',
                              icon: Icons.light_mode_rounded,
                            ),
                            HyperSegment(
                              value: AppThemePreference.dark,
                              label: 'Dark',
                              icon: Icons.dark_mode_rounded,
                            ),
                          ],
                          onChanged: (mode) => ref
                              .read(appPreferencesRepositoryProvider)
                              .update((p) => p.copyWith(themeMode: mode)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const HyperSectionLabel('LEDGER & GAUGE'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.speed_rounded),
                          title: const Text('Daily Spend Limit'),
                          subtitle: Text(
                            Money(prefs.dailySpendLimitMinor, activeSpec.code)
                                .format(activeSpec),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _editDailyLimit(
                            context,
                            ref,
                            prefs,
                            activeSpec,
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.currency_exchange_rounded),
                          title: const Text('Default Currency'),
                          trailing: DropdownButton<String>(
                            value: currencies.any(
                              (c) => c.code == prefs.activeCurrencyCode,
                            )
                                ? prefs.activeCurrencyCode
                                : null,
                            underline: const SizedBox.shrink(),
                            items: [
                              for (final c in currencies)
                                DropdownMenuItem(
                                  value: c.code,
                                  child: Text('${c.code} (${c.symbol})'),
                                ),
                            ],
                            onChanged: (code) async {
                              if (code == null) return;
                              await ref
                                  .read(currencyRepositoryProvider)
                                  .setDefault(code);
                              await ref
                                  .read(appPreferencesRepositoryProvider)
                                  .update(
                                    (p) => p.copyWith(activeCurrencyCode: code),
                                  );
                            },
                          ),
                        ),
                        if (capabilities.supportsNotificationCapture) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading:
                                const Icon(Icons.notifications_active_outlined),
                            title: const Text('Captured Alerts & Setup'),
                            subtitle: const Text(
                              'Auto-detect bank & e-wallet alerts',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const CompactNotificationsScreen(),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (capabilities.supportsLocalSqliteBackup) ...[
                    const SizedBox(height: 18),
                    const HyperSectionLabel('BACKUPS & IMPORT'),
                    HyperGlassCard(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(
                              Icons.file_upload_outlined,
                              color: Color(0xFF2563EB),
                            ),
                            title: const Text('Import from Old App (v3 JSON)'),
                            subtitle: const Text(
                              'Load your v1.0.3 backup & verify every wallet balance',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _runV3Import(context, ref, currencies),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(
                              Icons.backup_rounded,
                              color: Color(0xFF10B981),
                            ),
                            title: const Text('Save Backup File'),
                            subtitle: const Text(
                              'Export your data safely (excludes API keys)',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _runExportV4(context, ref),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(
                              Icons.restore_rounded,
                              color: Color(0xFFF97316),
                            ),
                            title: const Text('Restore from Backup'),
                            subtitle: const Text(
                              'Replace current data with a saved .sqlite backup',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _runRestoreV4(context, ref),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(
                              Icons.table_chart_outlined,
                              color: Color(0xFF6366F1),
                            ),
                            title: const Text('Export Spreadsheet (CSV)'),
                            subtitle: const Text(
                              'Download all transactions for Excel / Sheets',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _runExportCsv(context, ref),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (capabilities.supportsGeminiOcr ||
                      capabilities.supportsOtaUpdates) ...[
                    const SizedBox(height: 18),
                    const HyperSectionLabel('TOOLS & UPDATES'),
                    HyperGlassCard(
                      child: Column(
                        children: [
                          if (capabilities.supportsGeminiOcr)
                            ListTile(
                              leading: const Icon(
                                Icons.auto_awesome_rounded,
                                color: Color(0xFF8B5CF6),
                              ),
                              title: const Text('AI Engine & Receipt Scanner'),
                              subtitle: const Text(
                                'On-device AI Core first, then Gemini Cloud fallback',
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => _openAiEngineDialog(context, ref),
                            ),
                          if (capabilities.supportsGeminiOcr &&
                              capabilities.supportsOtaUpdates)
                            const Divider(height: 1),
                          if (capabilities.supportsOtaUpdates)
                            ListTile(
                              leading: const Icon(
                                Icons.system_update_rounded,
                                color: Color(0xFF0EA5E9),
                              ),
                              title: const Text('Check for App Updates'),
                              subtitle: const Text(
                                'Check GitHub Releases for a newer version',
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => _checkUpdates(context, ref),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _runV3Import(
    BuildContext context,
    WidgetRef ref,
    List<CurrencyRecord> currencies,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final report =
          await ref.read(backupBridgeProvider).pickAndImportV3Backup();
      if (report == null || !context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => _V3ImportReportDialog(
          report: report,
          currencies: currencies,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }

  Future<void> _runExportV4(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await ref.read(backupBridgeProvider).exportV4Backup();
      if (saved == null) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Backup saved: $saved')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Backup failed: $e')),
      );
    }
  }

  Future<void> _runRestoreV4(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Backup?'),
        content: const Text(
          'This replaces your current wallets, receipts, friends, and history with the backup file you pick. Your Gemini API key will stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Choose File'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await ref.read(backupBridgeProvider).restoreV4Backup();
      if (!ok) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Backup restored successfully!')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Restore failed: $e')),
      );
    }
  }

  Future<void> _runExportCsv(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await ref.read(backupBridgeProvider).exportLedgerCsv();
      if (saved == null) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Spreadsheet saved: $saved')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }

  Future<void> _openAiEngineDialog(BuildContext context, WidgetRef ref) async {
    final ocr = ref.read(ocrBridgeProvider);
    final initialStatus = await ocr.checkEngineStatus();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _AiEngineDialog(
        ocr: ocr,
        initialStatus: initialStatus,
      ),
    );
  }

  Future<void> _checkUpdates(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Checking for updates...')),
    );
    try {
      final bridge = ref.read(otaUpdateBridgeProvider);
      final info = await bridge.checkForUpdate();
      if (!context.mounted) return;
      if (!info.updateAvailable) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('You are up to date (v${info.currentVersion}).'),
          ),
        );
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Update Available: v${info.latestVersion}'),
          content: SingleChildScrollView(
            child: Text(
              (info.releaseNotes ?? '').isEmpty
                  ? 'A newer version is ready to download and install.'
                  : info.releaseNotes!,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                messenger.showSnackBar(
                  const SnackBar(content: Text('Downloading update...')),
                );
                await bridge.downloadAndInstall(info);
              },
              child: const Text('Download & Install'),
            ),
          ],
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not check updates: $e')),
      );
    }
  }

  Future<void> _editDailyLimit(
    BuildContext context,
    WidgetRef ref,
    AppPreferences prefs,
    CurrencySpec spec,
  ) async {
    final ctrl = TextEditingController(
      text: (prefs.dailySpendLimitMinor / spec.minorUnitFactor)
          .toStringAsFixed(spec.decimalDigits),
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Daily Spend Limit'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Daily Target (${spec.symbol})',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final parsed = Money.tryParse(ctrl.text, spec);
              if (parsed == null || parsed.minor <= 0) return;
              await ref.read(appPreferencesRepositoryProvider).update(
                    (p) => p.copyWith(dailySpendLimitMinor: parsed.minor),
                  );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _V3ImportReportDialog extends StatelessWidget {
  final V3ImportReport report;
  final List<CurrencyRecord> currencies;

  const _V3ImportReportDialog({
    required this.report,
    required this.currencies,
  });

  CurrencySpec _specFor(String code) {
    return currencies
            .where((c) => c.code.toUpperCase() == code.toUpperCase())
            .firstOrNull
            ?.toSpec() ??
        CurrencySpec.php;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allOk = report.isLedgerBalanced && report.allBalancesMatch;

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            allOk ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
            color: allOk ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
          ),
          const SizedBox(width: 8),
          const Expanded(child: Text('Import Complete')),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                allOk
                    ? 'All wallet balances match your old backup with zero errors!'
                    : 'Imported successfully. Review any balance differences below.',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: allOk
                      ? const Color(0xFF10B981)
                      : const Color(0xFFF59E0B),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Imported:\n'
                '• ${report.accountsImported} wallets & cards\n'
                '• ${report.peopleImported} friends\n'
                '• ${report.receiptsImported} split receipts (${report.receiptItemsImported} items)\n'
                '• ${report.settlementsImported} friend payments\n'
                '• ${report.transactionsImported} transactions\n'
                '• ${report.installmentsImported} installments & ${report.recurringImported} recurring bills',
                style: theme.textTheme.bodySmall,
              ),
              if (report.skippedDedupedTxns > 0 ||
                  report.skippedIgnoredTxns > 0 ||
                  report.skippedPreAnchorTxns > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'Cleaned up automatically:\n'
                  '• ${report.skippedDedupedTxns} duplicate receipt/payment link(s)\n'
                  '• ${report.skippedIgnoredTxns} ignored alert(s), ${report.skippedPendingTxns} pending\n'
                  '• ${report.skippedPreAnchorTxns} older pre-starting-balance entries',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (report.balanceDiffs.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Wallet Balance Check',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                for (final diff in report.balanceDiffs)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Icon(
                          diff.matches
                              ? Icons.check_circle_outline_rounded
                              : Icons.error_outline_rounded,
                          size: 16,
                          color: diff.matches
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            diff.accountName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        Text(
                          Money(
                            diff.driftDerivedMinor,
                            diff.currencyCode,
                          ).format(_specFor(diff.currencyCode)),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _AiEngineDialog extends StatefulWidget {
  final OcrBridge ocr;
  final AiEngineStatus initialStatus;

  const _AiEngineDialog({
    required this.ocr,
    required this.initialStatus,
  });

  @override
  State<_AiEngineDialog> createState() => _AiEngineDialogState();
}

class _AiEngineDialogState extends State<_AiEngineDialog> {
  late final TextEditingController _ctrl = TextEditingController();
  late AiEngineStatus _status = widget.initialStatus;
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _badgeText(AiCoreAvailability availability) => switch (availability) {
        AiCoreAvailability.available => 'Ready (On-Device)',
        AiCoreAvailability.downloadable => 'Download Available',
        AiCoreAvailability.downloading => 'Downloading...',
        AiCoreAvailability.unavailable => 'Unavailable',
        AiCoreAvailability.unsupported => 'Not Supported',
      };

  Color _badgeColor(AiCoreAvailability availability) => switch (availability) {
        AiCoreAvailability.available => const Color(0xFF10B981),
        AiCoreAvailability.downloadable => const Color(0xFF0EA5E9),
        AiCoreAvailability.downloading => const Color(0xFFF59E0B),
        _ => const Color(0xFF64748B),
      };

  Future<void> _refreshStatus() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.ocr.checkEngineStatus();
      if (!mounted) return;
      setState(() {
        _status = updated;
        _busy = false;
      });
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadAiCore() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.ocr.prepareAiCore();
      if (!mounted) return;
      setState(() {
        _status = updated;
        _busy = false;
      });
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badgeColor = _badgeColor(_status.aiCore);

    return AlertDialog(
      title: const Text('AI Engine & Receipt Scanner'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: badgeColor.withValues(alpha: 0.30),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.memory_rounded,
                        size: 18,
                        color: badgeColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'On-Device AI Core',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          _badgeText(_status.aiCore),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: badgeColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_status.aiCoreDetail != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _status.aiCoreDetail!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (_status.aiCore == AiCoreAvailability.downloadable)
                        FilledButton.tonalIcon(
                          onPressed: _busy ? null : _downloadAiCore,
                          icon: _busy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.download_rounded, size: 18),
                          label: Text(
                            _busy ? 'Downloading...' : 'Download AI Core',
                          ),
                        ),
                      TextButton.icon(
                        onPressed: _busy ? null : _refreshStatus,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Recheck'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'FALLBACK ORDER',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            const Text('1. On-Device AI Core (Gemini Nano) — First'),
            const Text('2. Gemini 3.5 Flash-Lite — Fast Cloud Fallback'),
            const Text('3. Gemini 4 Hydrogen — Last Cloud Fallback'),
            const SizedBox(height: 14),
            Text(
              _status.hasCloudApiKey
                  ? 'A Gemini API key is saved securely on this device for cloud fallback. Enter a new key below to replace it.'
                  : _status.isAiCoreReady
                      ? 'Optional: add a Gemini API key to enable Gemini 3.5 Flash-Lite and Gemini 4 Hydrogen fallback if on-device AI Core misses a complex receipt.'
                      : 'Paste your Gemini API key for cloud receipt scanning. It stays on this device and is never included in backups.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ctrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Gemini API Key (Cloud Fallback)',
                hintText: 'AIza...',
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (_status.hasCloudApiKey)
          TextButton(
            onPressed: () async {
              FocusScope.of(context).unfocus();
              await widget.ocr.clearApiKey();
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Remove Key'),
          ),
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.pop(context);
          },
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () async {
            final clean = _ctrl.text.trim();
            if (clean.isEmpty) return;
            FocusScope.of(context).unfocus();
            await widget.ocr.saveApiKey(clean);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save Key'),
        ),
      ],
    );
  }
}
