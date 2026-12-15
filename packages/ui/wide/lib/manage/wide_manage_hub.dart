// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'wide_editors.dart';
import 'wide_lan_sync_panel.dart';
import 'wide_wallet_qr_pane.dart';

enum _ManageCategory {
  wallets,
  categories,
  walletQrs,
  providers,
  merchants,
  people,
  tags,
  currenciesCadences,
  settings,
}

/// Multi-column Master-Detail Masterdata Hub for Tablet & Web (`>= 840dp`).
class WideManageHub extends ConsumerStatefulWidget {
  const WideManageHub({super.key});

  @override
  ConsumerState<WideManageHub> createState() => _WideManageHubState();
}

class _WideManageHubState extends ConsumerState<WideManageHub> {
  _ManageCategory _selected = _ManageCategory.wallets;

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final walletsCount = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .length;
    final categoriesCount = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.expense ||
                  a.nature == AccountNature.income),
        )
        .length;
    final walletQrCount = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.asset &&
              a.hasQrImage,
        )
        .length;
    final providersCount =
        ref.watch(providersListProvider).asData?.value.length ?? 0;
    final merchantsCount =
        ref.watch(merchantsProvider).asData?.value.length ?? 0;
    final peopleCount = ref.watch(peopleProvider).asData?.value.length ?? 0;
    final tagsCount = ref.watch(ledgerTagsProvider).asData?.value.length ?? 0;
    final currenciesCount =
        ref.watch(currenciesProvider).asData?.value.length ?? 0;

    final navItems = <({
      _ManageCategory cat,
      IconData icon,
      String title,
      String? badge,
    })>[
      (
        cat: _ManageCategory.wallets,
        icon: Icons.account_balance_wallet_rounded,
        title: 'Wallets & Cards',
        badge: '$walletsCount',
      ),
      (
        cat: _ManageCategory.categories,
        icon: Icons.category_rounded,
        title: 'Categories',
        badge: '$categoriesCount',
      ),
      (
        cat: _ManageCategory.walletQrs,
        icon: Icons.qr_code_2_rounded,
        title: 'Wallet QR Codes',
        badge: '$walletQrCount',
      ),
      (
        cat: _ManageCategory.providers,
        icon: Icons.account_balance_rounded,
        title: 'Banks & E-Wallets',
        badge: '$providersCount',
      ),
      (
        cat: _ManageCategory.merchants,
        icon: Icons.storefront_rounded,
        title: 'Stores & Billers',
        badge: '$merchantsCount',
      ),
      (
        cat: _ManageCategory.people,
        icon: Icons.people_alt_rounded,
        title: 'Friends & Contacts',
        badge: '$peopleCount',
      ),
      (
        cat: _ManageCategory.tags,
        icon: Icons.label_rounded,
        title: 'Tags',
        badge: '$tagsCount',
      ),
      (
        cat: _ManageCategory.currenciesCadences,
        icon: Icons.currency_exchange_rounded,
        title: 'Currencies & Cycles',
        badge: '$currenciesCount',
      ),
      (
        cat: _ManageCategory.settings,
        icon: Icons.tune_rounded,
        title: 'Settings',
        badge: null,
      ),
    ];

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Master Category Column
          SizedBox(
            width: 270,
            child: HyperGlassCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
                    child: Text(
                      'Manage',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final item in navItems)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: ListTile(
                              selected: _selected == item.cat,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              selectedTileColor: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.14),
                              leading: Icon(item.icon, size: 20),
                              title: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: _selected == item.cat
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              trailing: item.badge == null
                                  ? null
                                  : Text(
                                      item.badge!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium,
                                    ),
                              onTap: () => setState(() => _selected = item.cat),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 20),
          // Right Detail Workspace
          Expanded(
            child: switch (_selected) {
              _ManageCategory.wallets =>
                const _WideAccountsPane(isCategories: false),
              _ManageCategory.categories =>
                const _WideAccountsPane(isCategories: true),
              _ManageCategory.walletQrs => const WideWalletQrPane(),
              _ManageCategory.providers => const _WideProvidersPane(),
              _ManageCategory.merchants => const _WideMerchantsPane(),
              _ManageCategory.people => const _WidePeoplePane(),
              _ManageCategory.tags => const _WideTagsPane(),
              _ManageCategory.currenciesCadences =>
                const _WideCurrenciesCadencesPane(),
              _ManageCategory.settings => const _WideSettingsPane(),
            },
          ),
        ],
      ),
    );
  }
}

class _PaneHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? action;

  const _PaneHeader({
    required this.title,
    required this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _WideAccountsPane extends ConsumerWidget {
  final bool isCategories;

  const _WideAccountsPane({required this.isCategories});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final providers = ref.watch(providersListProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final providerById = {for (final p in providers) p.uuid: p};
    final specByCode = {for (final c in currencies) c.code: c.toSpec()};
    final allowedNatures = isCategories
        ? const {AccountNature.expense, AccountNature.income}
        : const {AccountNature.asset, AccountNature.liability};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PaneHeader(
          title: isCategories ? 'Categories' : 'Wallets & Cards',
          subtitle: isCategories
              ? 'Spending and income categories used to tag your transactions'
              : 'Cash, banks, e-wallets, and credit cards',
          action: FilledButton.icon(
            onPressed: () => showWideAccountDialog(
              context,
              ref,
              allowedNatures: allowedNatures,
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(isCategories ? 'New Category' : 'New Wallet / Card'),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final g in groups.where((x) => allowedNatures.contains(x.nature)))
                () {
                  final items = balances
                      .where(
                        (b) =>
                            !b.account.isSystem &&
                            b.account.accountGroupUuid == g.uuid,
                      )
                      .toList();
                  if (items.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HyperSectionLabel(g.name.toUpperCase()),
                        HyperGlassCard(
                          child: Column(
                            children: [
                              for (var i = 0; i < items.length; i++) ...[
                                if (i > 0) const Divider(height: 1),
                                () {
                                  final b = items[i];
                                  final acc = b.account;
                                  final spec = specByCode[acc.currencyCode] ??
                                      CurrencySpec.php;
                                  final providerName = acc.providerUuid == null
                                      ? null
                                      : providerById[acc.providerUuid]?.name;
                                  final meta = [
                                    ?providerName,
                                    if (acc.lastFourDigits != null)
                                      '•••• ${acc.lastFourDigits}',
                                    if (acc.isSystem) 'System (${acc.code})',
                                    if (acc.taxTag != TaxTag.none)
                                      acc.taxTag.dbValue,
                                    if (b.availableCreditMinor != null)
                                      'Avail ${Money(b.availableCreditMinor!, spec.code).format(spec)}',
                                  ];
                                  return ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor:
                                          colorFromHex(acc.colorHex)
                                              .withValues(alpha: 0.16),
                                      foregroundColor:
                                          colorFromHex(acc.colorHex),
                                      child: Icon(
                                        iconForKey(acc.iconKey),
                                        size: 18,
                                      ),
                                    ),
                                    title: Text(
                                      acc.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: meta.isEmpty
                                        ? null
                                        : Text(meta.join(' • ')),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (!isCategories) ...[
                                          Text(
                                            Money(b.balanceMinor, spec.code)
                                                .format(spec),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        if (!acc.isSystem &&
                                            (acc.nature ==
                                                    AccountNature.asset ||
                                                acc.nature ==
                                                    AccountNature.liability)) ...[
                                          TextButton(
                                            onPressed: () =>
                                                showWideReconcileBalanceDialog(
                                              context,
                                              ref,
                                              b,
                                            ),
                                            child: const Text('Reconcile'),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                showWideOpeningBalanceDialog(
                                              context,
                                              ref,
                                              acc,
                                            ),
                                            child: const Text('Opening Bal'),
                                          ),
                                        ],
                                        IconButton(
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                          ),
                                          onPressed: () =>
                                              showWideAccountDialog(
                                            context,
                                            ref,
                                            existing: acc,
                                          ),
                                        ),
                                        if (!acc.isSystem)
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 18,
                                            ),
                                            onPressed: () => ref
                                                .read(accountRepositoryProvider)
                                                .softDelete(acc.uuid),
                                          ),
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
                }(),
            ],
          ),
        ),
      ],
    );
  }
}

class _WideProvidersPane extends ConsumerWidget {
  const _WideProvidersPane();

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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PaneHeader(
          title: 'Providers & Package Routing',
          subtitle: capabilities.supportsNotificationCapture
              ? 'Financial institutions and Android notification package priorities'
              : 'Financial institutions (Android notification routing is mobile-only)',
          action: FilledButton.icon(
            onPressed: () => showWideProviderDialog(context, ref),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add Provider'),
          ),
        ),
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 380,
              mainAxisExtent: 150,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
            ),
            itemCount: providers.length,
            itemBuilder: (ctx, i) {
              final p = providers[i];
              final color = colorFromHex(p.colorHex);
              final routes = pkgsByProvider[p.uuid] ?? const [];
              return HyperGlassCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.18),
                          foregroundColor: color,
                          child: Text(
                            p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () =>
                              showWideProviderDialog(ctx, ref, existing: p),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          onPressed: () => ref
                              .read(providerRepositoryProvider)
                              .softDelete(p.uuid),
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (capabilities.supportsNotificationCapture)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final r in routes)
                            InputChip(
                              label: Text(
                                '${r.androidPackage} (P${r.priority})',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onDeleted: () async {
                                await ref
                                    .read(providerRepositoryProvider)
                                    .softDeletePackage(r.uuid);
                                await ref
                                    .read(notificationCaptureBridgeProvider)
                                    .syncMonitoredPackagesFromDb();
                              },
                            ),
                          ActionChip(
                            label: const Text('+ Pkg'),
                            onPressed: () => showWideProviderPackageDialog(
                              ctx,
                              ref,
                              provider: p,
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        routes.isEmpty
                            ? 'No Android package bound'
                            : routes.map((r) => r.androidPackage).join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WideMerchantsPane extends ConsumerWidget {
  const _WideMerchantsPane();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final aliases =
        ref.watch(merchantAliasesProvider(null)).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final accountNames = {for (final a in accounts) a.uuid: a.name};
    final aliasesByMerchant = <String, List<MerchantAlias>>{};
    for (final a in aliases) {
      aliasesByMerchant.putIfAbsent(a.merchantUuid, () => []).add(a);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PaneHeader(
          title: 'Merchants & Aliases',
          subtitle: 'Stores, billers, employers, and learned OCR/alert patterns',
          action: FilledButton.icon(
            onPressed: () => showWideMerchantDialog(context, ref),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add Merchant'),
          ),
        ),
        Expanded(
          child: merchants.isEmpty
              ? const Center(child: Text('No merchants configured yet.'))
              : ListView.separated(
                  itemCount: merchants.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final m = merchants[i];
                    final mAliases = aliasesByMerchant[m.uuid] ?? const [];
                    return HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  m.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              if (m.defaultExpenseAccountUuid != null)
                                Chip(
                                  label: Text(
                                    accountNames[m.defaultExpenseAccountUuid] ??
                                        '',
                                  ),
                                ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () => showWideMerchantDialog(
                                  ctx,
                                  ref,
                                  existing: m,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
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
                                avatar: const Icon(Icons.add_rounded, size: 15),
                                label: const Text('Add Alias'),
                                onPressed: () => showWideMerchantAliasDialog(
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
    );
  }
}

class _WidePeoplePane extends ConsumerWidget {
  const _WidePeoplePane();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(peopleWithDetailsProvider).asData?.value ?? const [];
    final providers = ref.watch(providersListProvider).asData?.value ?? const [];
    final providerNames = {for (final p in providers) p.uuid: p.name};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PaneHeader(
          title: 'People Directory',
          subtitle: 'Friends, contacts, and InstaPay / e-wallet payment channels',
          action: FilledButton.icon(
            onPressed: () => showWidePersonDialog(context, ref),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text('Add Person'),
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (ctx, i) {
              final d = people[i];
              final p = d.person;
              final color = colorFromHex(
                p.avatarColor,
                fallback: avatarColorForName(p.name),
              );
              return HyperGlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.18),
                          foregroundColor: color,
                          child: Text(
                            p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          p.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        if (p.isSelf) ...[
                          const SizedBox(width: 8),
                          const Chip(label: Text('Self')),
                        ],
                        const Spacer(),
                        OutlinedButton.icon(
                          onPressed: () =>
                              showWidePersonContactDialog(ctx, ref, person: p),
                          icon: const Icon(Icons.add_call, size: 16),
                          label: const Text('Contact'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () =>
                              showWidePersonChannelDialog(ctx, ref, person: p),
                          icon: const Icon(Icons.add_card_rounded, size: 16),
                          label: const Text('Channel'),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () =>
                              showWidePersonDialog(ctx, ref, existing: p),
                        ),
                        if (!p.isSelf)
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                            ),
                            onPressed: () => ref
                                .read(personRepositoryProvider)
                                .softDelete(p.uuid),
                          ),
                      ],
                    ),
                    if (d.contacts.isNotEmpty || d.channels.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in d.contacts)
                            InputChip(
                              avatar: const Icon(Icons.phone_outlined, size: 15),
                              label: Text(
                                '${c.label}: ${c.phone ?? c.email ?? ''}',
                              ),
                              onDeleted: () => ref
                                  .read(personRepositoryProvider)
                                  .softDeleteContact(c.uuid),
                            ),
                          for (final ch in d.channels)
                            InputChip(
                              avatar: const Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 15,
                              ),
                              label: Text(
                                '${providerNames[ch.providerUuid] ?? 'Channel'} • ${ch.accountNumber}'
                                '${ch.senderAlias != null ? ' (${ch.senderAlias})' : ''}',
                              ),
                              onDeleted: () => ref
                                  .read(personRepositoryProvider)
                                  .softDeleteChannel(ch.uuid),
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
    );
  }
}

class _WideTagsPane extends ConsumerWidget {
  const _WideTagsPane();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PaneHeader(
          title: 'Ledger Tags',
          subtitle: 'Analytical flags controlling daily gauge exclusion & tax rules',
          action: FilledButton.icon(
            onPressed: () => showWideTagDialog(context, ref),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('New Tag'),
          ),
        ),
        Expanded(
          child: HyperGlassCard(
            child: ListView.separated(
              itemCount: tags.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (ctx, i) {
                final t = tags[i];
                final c = colorFromHex(t.colorHex);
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
                  subtitle: Text([
                    if (t.excludeFromDailyGauge) 'Excludes Daily Spend Gauge',
                    if (t.isTaxDeductible) 'Tax Deductible',
                  ].join(' • ')),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () =>
                            showWideTagDialog(ctx, ref, existing: t),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        onPressed: () => ref
                            .read(ledgerTagRepositoryProvider)
                            .softDelete(t.uuid),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _WideCurrenciesCadencesPane extends ConsumerWidget {
  const _WideCurrenciesCadencesPane();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PaneHeader(
          title: 'Currencies & Schedule Cadences',
          subtitle: 'Minor-unit integer scaling & recurring intervals',
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const HyperSectionLabel('CURRENCIES'),
                        TextButton.icon(
                          onPressed: () =>
                              showWideCurrencyDialog(context, ref),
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
                            ListTile(
                              leading: CircleAvatar(
                                child: Text(currencies[i].symbol),
                              ),
                              title: Text(
                                currencies[i].code,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                'Factor: ${currencies[i].minorUnitFactor}',
                              ),
                              trailing: currencies[i].isDefault
                                  ? const Chip(label: Text('Default'))
                                  : TextButton(
                                      onPressed: () async {
                                        await ref
                                            .read(currencyRepositoryProvider)
                                            .setDefault(currencies[i].code);
                                        await ref
                                            .read(
                                              appPreferencesRepositoryProvider,
                                            )
                                            .update(
                                              (p) => p.copyWith(
                                                activeCurrencyCode:
                                                    currencies[i].code,
                                              ),
                                            );
                                      },
                                      child: const Text('Set Default'),
                                    ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const HyperSectionLabel('SCHEDULE CADENCES'),
                        TextButton.icon(
                          onPressed: () => showWideCadenceDialog(context, ref),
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
                            ListTile(
                              leading: const Icon(Icons.event_repeat_rounded),
                              title: Text(
                                cadences[i].name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                'Every ${cadences[i].intervalCount} ${cadences[i].intervalUnit.dbValue}'
                                '${cadences[i].dayOfMonthSpec != null ? ' • ${cadences[i].dayOfMonthSpec}' : ''}',
                              ),
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                ),
                                onPressed: () => ref
                                    .read(scheduleCadenceRepositoryProvider)
                                    .softDelete(cadences[i].uuid),
                              ),
                              onTap: () => showWideCadenceDialog(
                                context,
                                ref,
                                existing: cadences[i],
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
        ),
      ],
    );
  }
}

enum _WideSettingsTab { appearance, ledger, lanSync, backups }

class _WideSettingsPane extends ConsumerStatefulWidget {
  const _WideSettingsPane();

  @override
  ConsumerState<_WideSettingsPane> createState() => _WideSettingsPaneState();
}

class _WideSettingsPaneState extends ConsumerState<_WideSettingsPane> {
  _WideSettingsTab _tab = _WideSettingsTab.appearance;
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _limitCtrl = TextEditingController();
  bool _seeded = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _limitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final activeSpec = currencies
            .where((c) => c.code == prefs.activeCurrencyCode)
            .firstOrNull
            ?.toSpec() ??
        CurrencySpec.php;

    if (!_seeded) {
      _nameCtrl.text = prefs.appDisplayName;
      _limitCtrl.text = (prefs.dailySpendLimitMinor / activeSpec.minorUnitFactor)
          .toStringAsFixed(activeSpec.decimalDigits);
      _seeded = true;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PaneHeader(
          title: 'Settings',
          subtitle: 'Appearance, daily gauge targets, LAN sync, and backups',
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: HyperSegmentedControl<_WideSettingsTab>(
            selected: _tab,
            segments: const [
              HyperSegment(
                value: _WideSettingsTab.appearance,
                label: 'Appearance',
                icon: Icons.palette_outlined,
              ),
              HyperSegment(
                value: _WideSettingsTab.ledger,
                label: 'Ledger & Limit',
                icon: Icons.speed_rounded,
              ),
              HyperSegment(
                value: _WideSettingsTab.lanSync,
                label: 'LAN Sync',
                icon: Icons.wifi_tethering_rounded,
              ),
              HyperSegment(
                value: _WideSettingsTab.backups,
                label: 'Backups',
                icon: Icons.backup_rounded,
              ),
            ],
            onChanged: (t) => setState(() => _tab = t),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: ListView(
            children: [
              switch (_tab) {
                _WideSettingsTab.appearance => HyperGlassCard(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Theme Mode',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: HyperSegmentedControl<AppThemePreference>(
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
                              HyperSegment(
                                value: AppThemePreference.oled,
                                label: 'OLED',
                                icon: Icons.contrast_rounded,
                              ),
                            ],
                            onChanged: (mode) => ref
                                .read(appPreferencesRepositoryProvider)
                                .update((p) => p.copyWith(themeMode: mode)),
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Divider(height: 1),
                        const SizedBox(height: 20),
                        Text(
                          'App Display Name',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _nameCtrl,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'App Name',
                                    hintText: 'Red Cracker',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              FilledButton(
                                onPressed: _nameCtrl.text.trim().isEmpty ||
                                        _nameCtrl.text.trim() ==
                                            prefs.appDisplayName
                                    ? null
                                    : () => ref
                                        .read(appPreferencesRepositoryProvider)
                                        .update(
                                          (p) => p.copyWith(
                                            appDisplayName:
                                                _nameCtrl.text.trim(),
                                          ),
                                        ),
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                _WideSettingsTab.ledger => HyperGlassCard(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Daily Spend Limit',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Current target: ${Money(prefs.dailySpendLimitMinor, activeSpec.code).format(activeSpec)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _limitCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: 'Daily Target',
                                    prefixText: '${activeSpec.symbol} ',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              FilledButton(
                                onPressed: () async {
                                  final parsed = Money.tryParse(
                                    _limitCtrl.text,
                                    activeSpec,
                                  );
                                  if (parsed == null || parsed.minor <= 0) {
                                    return;
                                  }
                                  await ref
                                      .read(appPreferencesRepositoryProvider)
                                      .update(
                                        (p) => p.copyWith(
                                          dailySpendLimitMinor: parsed.minor,
                                        ),
                                      );
                                },
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Divider(height: 1),
                        const SizedBox(height: 18),
                        Text(
                          'Start of Week',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final entry in const [
                              (DateTime.sunday, 'Sun'),
                              (DateTime.monday, 'Mon'),
                              (DateTime.tuesday, 'Tue'),
                              (DateTime.wednesday, 'Wed'),
                              (DateTime.thursday, 'Thu'),
                              (DateTime.friday, 'Fri'),
                              (DateTime.saturday, 'Sat'),
                            ])
                              ChoiceChip(
                                label: Text(entry.$2),
                                selected: prefs.weekStartDay == entry.$1,
                                onSelected: (selected) async {
                                  if (!selected) return;
                                  await ref
                                      .read(preferencesActionsProvider)
                                      .setWeekStartDay(entry.$1);
                                },
                              ),
                          ],
                        ),
                        if (currencies.isNotEmpty) ...[
                          const SizedBox(height: 22),
                          const Divider(height: 1),
                          const SizedBox(height: 18),
                          Text(
                            'Default Currency',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final c in currencies)
                                ChoiceChip(
                                  label: Text('${c.code} (${c.symbol})'),
                                  selected: c.code == prefs.activeCurrencyCode,
                                  onSelected: (selected) async {
                                    if (!selected) return;
                                    await ref
                                        .read(currencyRepositoryProvider)
                                        .setDefault(c.code);
                                    await ref
                                        .read(appPreferencesRepositoryProvider)
                                        .update(
                                          (p) => p.copyWith(
                                            activeCurrencyCode: c.code,
                                          ),
                                        );
                                  },
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                _WideSettingsTab.lanSync => const WideLanSyncPanel(),
                _WideSettingsTab.backups => HyperGlassCard(
                    padding: const EdgeInsets.all(22),
                    child: capabilities.supportsLocalSqliteBackup
                        ? Column(
                            children: [
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(
                                  Icons.backup_rounded,
                                  color: Color(0xFF10B981),
                                ),
                                title: const Text('Save Backup File (.sqlite)'),
                                subtitle: const Text(
                                  'Export all wallets, receipts, bills, and history safely',
                                ),
                                trailing: FilledButton(
                                  onPressed: () => ref
                                      .read(backupBridgeProvider)
                                      .exportV4Backup(),
                                  child: const Text('Save Backup'),
                                ),
                              ),
                              const Divider(height: 1),
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(
                                  Icons.restore_rounded,
                                  color: Color(0xFFF97316),
                                ),
                                title: const Text('Restore from Backup'),
                                subtitle: const Text(
                                  'Replace current data with a saved .sqlite backup',
                                ),
                                trailing: OutlinedButton(
                                  onPressed: () => ref
                                      .read(backupBridgeProvider)
                                      .restoreV4Backup(),
                                  child: const Text('Restore'),
                                ),
                              ),
                              const Divider(height: 1),
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(
                                  Icons.table_chart_outlined,
                                  color: Color(0xFF6366F1),
                                ),
                                title: const Text('Export Spreadsheet (CSV)'),
                                subtitle: const Text(
                                  'Download all transactions for Excel or Google Sheets',
                                ),
                                trailing: OutlinedButton(
                                  onPressed: () => ref
                                      .read(backupBridgeProvider)
                                      .exportLedgerCsv(),
                                  child: const Text('Export CSV'),
                                ),
                              ),
                              const Divider(height: 1),
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(
                                  Icons.file_upload_outlined,
                                  color: Color(0xFF2563EB),
                                ),
                                title: const Text(
                                  'Import from Old App (v3 JSON)',
                                ),
                                subtitle: const Text(
                                  'Load a legacy JSON backup (schema v1–v3) & verify every wallet balance',
                                ),
                                trailing: FilledButton.tonal(
                                  onPressed: () async {
                                    final messenger =
                                        ScaffoldMessenger.of(context);
                                    try {
                                      final report = await ref
                                          .read(backupBridgeProvider)
                                          .pickAndImportV3Backup();
                                      if (report == null) return;
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Imported ${report.accountsImported} wallets, '
                                            '${report.receiptsImported} receipts, '
                                            '${report.transactionsImported} transactions '
                                            '(${report.allBalancesMatch ? "All balances match!" : "Check balance diff"}).',
                                          ),
                                        ),
                                      );
                                    } catch (e) {
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text('Import failed: $e'),
                                        ),
                                      );
                                    }
                                  },
                                  child: const Text('Import'),
                                ),
                              ),
                            ],
                          )
                        : const ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.backup_rounded),
                            title: Text('Backups & v3 Import'),
                            subtitle: Text('Available on the Android mobile app'),
                          ),
                  ),
              },
            ],
          ),
        ),
      ],
    );
  }
}
