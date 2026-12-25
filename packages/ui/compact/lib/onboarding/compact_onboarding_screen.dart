// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

enum _StarterBucket { cash, eWallet, bank, creditCard, bnpl }

class _StarterAccountDraft {
  final _StarterBucket bucket;
  final TextEditingController nameCtrl;
  final TextEditingController balanceCtrl;
  final TextEditingController limitCtrl;
  final String colorHex;
  final LedgerAccount? existingAccount;

  _StarterAccountDraft({
    required this.bucket,
    required String initialName,
    this.colorHex = '#0EA5E9',
    this.existingAccount,
  })  : nameCtrl = TextEditingController(text: initialName),
        balanceCtrl = TextEditingController(),
        limitCtrl = TextEditingController();

  bool get isLiability =>
      bucket == _StarterBucket.creditCard || bucket == _StarterBucket.bnpl;

  void dispose() {
    nameCtrl.dispose();
    balanceCtrl.dispose();
    limitCtrl.dispose();
  }
}

/// 4-step First-Time Setup wizard (also re-runnable from Manage -> Settings):
/// 1. Welcome & Restore Backup (skipped when [isRerun] is true)
/// 2. Basics (Name, Theme, Currency, Daily Limit & Scope)
/// 3. Starting Wallets & Cards (PH-aware for PHP, generic otherwise; skippable)
/// 4. Smart Alerts & HyperIsland (Android-only when supported; skippable)
class CompactOnboardingScreen extends ConsumerStatefulWidget {
  /// When `true`, launched from Settings to review/finish setup; skips the
  /// Welcome screen and highlights already-configured items.
  final bool isRerun;

  const CompactOnboardingScreen({super.key, this.isRerun = false});

  @override
  ConsumerState<CompactOnboardingScreen> createState() =>
      _CompactOnboardingScreenState();
}

class _CompactOnboardingScreenState
    extends ConsumerState<CompactOnboardingScreen> with WidgetsBindingObserver {
  late final PageController _pageCtrl = PageController(
    initialPage: widget.isRerun ? 1 : 0,
  );
  late int _stepIndex = widget.isRerun ? 1 : 0;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _limitCtrl = TextEditingController();
  final List<_StarterAccountDraft> _starterAccounts = [];

  bool _init = false;
  bool _seededCashRow = false;
  bool _saving = false;
  bool _restoring = false;

  AppThemePreference _themeMode = AppThemePreference.system;
  String _currencyCode = 'PHP';
  DailySpendScope _dailySpendScope = DailySpendScope.all;
  bool _notifCaptureEnabled = true;

  NotificationBridgeStatus? _notifStatus;
  HyperIslandStatus? _islandStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshPermissionStatus());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageCtrl.dispose();
    _nameCtrl.dispose();
    _limitCtrl.dispose();
    for (final s in _starterAccounts) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshPermissionStatus());
    }
  }

  Future<void> _refreshPermissionStatus() async {
    final caps = ref.read(platformCapabilitiesProvider);
    final island = ref.read(hyperIslandBridgeProvider);
    NotificationBridgeStatus? notifStatus;
    HyperIslandStatus? islandStatus;
    if (caps.supportsNotificationCapture) {
      try {
        notifStatus =
            await ref.read(notificationCaptureBridgeProvider).getStatus();
      } catch (_) {}
    }
    if (island.isSupported) {
      try {
        islandStatus = await island.getStatus();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _notifStatus = notifStatus;
      _islandStatus = islandStatus;
    });
  }

  bool get _hasSmartStep {
    final caps = ref.read(platformCapabilitiesProvider);
    final island = ref.read(hyperIslandBridgeProvider);
    return caps.supportsNotificationCapture || island.isSupported;
  }

  int get _lastStepIndex => _hasSmartStep ? 3 : 2;

  void _goToStep(int idx) {
    final clamped = idx.clamp(widget.isRerun ? 1 : 0, _lastStepIndex);
    setState(() => _stepIndex = clamped);
    if (_pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        clamped,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _restoreBackup() async {
    if (_restoring) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _restoring = true);
    try {
      final restored = await ref.read(backupBridgeProvider).restoreV4Backup();
      if (!mounted) return;
      if (restored) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Backup restored successfully!')),
        );
        if (widget.isRerun && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Restore failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  AccountGroup? _resolveGroupForBucket(
    _StarterBucket bucket,
    List<AccountGroup> groups,
  ) {
    for (final g in groups) {
      switch (bucket) {
        case _StarterBucket.cash:
          if (g.liquidMoneyBucket == LiquidMoneyBucket.cash) return g;
        case _StarterBucket.eWallet:
          if (g.liquidMoneyBucket == LiquidMoneyBucket.eWallet) return g;
        case _StarterBucket.bank:
          if (g.liquidMoneyBucket == LiquidMoneyBucket.bank) return g;
        case _StarterBucket.creditCard:
          if (g.nature == AccountNature.liability &&
              g.name.toLowerCase().contains('credit')) {
            return g;
          }
        case _StarterBucket.bnpl:
          if (g.nature == AccountNature.liability &&
              (g.name.toLowerCase().contains('bnpl') ||
                  g.name.toLowerCase().contains('loan'))) {
            return g;
          }
      }
    }
    final wantNature = (bucket == _StarterBucket.creditCard ||
            bucket == _StarterBucket.bnpl)
        ? AccountNature.liability
        : AccountNature.asset;
    return groups.where((g) => g.nature == wantNature).firstOrNull;
  }

  void _addStarterPreset({
    required _StarterBucket bucket,
    required String name,
    required String colorHex,
  }) {
    setState(() {
      _starterAccounts.add(
        _StarterAccountDraft(
          bucket: bucket,
          initialName: name,
          colorHex: colorHex,
        ),
      );
    });
  }

  Future<void> _commitWalletsAndFinish({
    required List<AccountGroup> groups,
    required List<CurrencyRecord> currencies,
    required CurrencySpec spec,
    required bool saveWallets,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (saveWallets) {
        final accountActions = ref.read(accountActionsProvider);
        final today = todayIsoDate();
        for (final item in _starterAccounts) {
          final trimmedName = item.nameCtrl.text.trim();
          final balText = item.balanceCtrl.text.trim();
          final parsedBal = parseMinorInput(balText, spec);

          if (item.existingAccount != null) {
            // Update opening balance for existing seeded Cash wallet only if
            // the user actually entered a non-zero starting balance.
            if (parsedBal != null && parsedBal > 0) {
              await accountActions.postOpeningBalance(
                account: item.existingAccount!,
                spec: spec,
                amountText: balText,
                dateText: today,
              );
            }
            continue;
          }

          if (trimmedName.isEmpty) continue;
          final grp = _resolveGroupForBucket(item.bucket, groups);
          if (grp == null) continue;

          final saved = await accountActions.saveAccount(
            AccountDraft(
              group: grp,
              currencyCode: spec.code,
              colorHex: item.colorHex,
              name: trimmedName,
              creditLimit: item.isLiability ? item.limitCtrl.text.trim() : '',
              showOnHome: true,
            ),
            currencies,
          );
          if (parsedBal != null && parsedBal > 0) {
            await accountActions.postOpeningBalance(
              account: saved,
              spec: spec,
              amountText: balText,
              dateText: today,
            );
          }
        }
      }

      final parsedLimit = parseMinorInput(_limitCtrl.text, spec);
      await ref.read(preferencesActionsProvider).completeOnboarding(
            appDisplayName: _nameCtrl.text.trim().isEmpty
                ? 'Butterfly'
                : _nameCtrl.text.trim(),
            themeMode: _themeMode,
            activeCurrencyCode: _currencyCode,
            dailySpendLimitMinor:
                (parsedLimit != null && parsedLimit > 0) ? parsedLimit : null,
            dailySpendScope: _dailySpendScope,
            notificationCaptureEnabled: _notifCaptureEnabled,
          );

      if (mounted && widget.isRerun && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final groups = ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final caps = ref.watch(platformCapabilitiesProvider);
    final island = ref.watch(hyperIslandBridgeProvider);

    final activeCurrencies = currencies.where((c) => c.active).toList();
    final spec = resolveCurrencySpec(currencies, _currencyCode);

    if (!_init && currencies.isNotEmpty) {
      _init = true;
      _nameCtrl.text = prefs.appDisplayName;
      _themeMode = prefs.themeMode;
      _currencyCode = activeCurrencies.any(
        (c) => c.code.toUpperCase() == prefs.activeCurrencyCode.toUpperCase(),
      )
          ? prefs.activeCurrencyCode.toUpperCase()
          : (activeCurrencies.firstOrNull?.code ?? 'PHP');
      final initSpec = resolveCurrencySpec(currencies, _currencyCode);
      _limitCtrl.text = editableMajor(prefs.dailySpendLimitMinor, initSpec);
      _dailySpendScope = prefs.dailySpendScope;
      _notifCaptureEnabled = prefs.notificationCaptureEnabled;
    }

    final existingUserWallets = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    final balanceByAccId = {
      for (final b in balances) b.account.uuid: b.balanceMinor,
    };

    if (!_seededCashRow && accounts.isNotEmpty) {
      _seededCashRow = true;
      final seededCash = existingUserWallets
          .where((a) => a.code == '1000')
          .firstOrNull;
      final cashBal = seededCash != null
          ? (balanceByAccId[seededCash.uuid] ?? 0)
          : 0;
      if (seededCash != null && cashBal == 0) {
        _starterAccounts.add(
          _StarterAccountDraft(
            bucket: _StarterBucket.cash,
            initialName: seededCash.name,
            colorHex: seededCash.colorHex ?? '#10B981',
            existingAccount: seededCash,
          ),
        );
      }
    }

    final hasExistingWalletsConfigured = existingUserWallets.any(
      (a) => a.code != '1000' || (balanceByAccId[a.uuid] ?? 0) != 0,
    );
    final hasPermissionsConfigured =
        (!caps.supportsNotificationCapture ||
            (_notifStatus?.hasNotificationAccess ?? false)) &&
        (!island.isSupported || (_islandStatus?.enabled ?? false));

    final visibleSteps = _hasSmartStep
        ? (widget.isRerun ? 3 : 4)
        : (widget.isRerun ? 2 : 3);
    final displayStepNumber = widget.isRerun ? _stepIndex : _stepIndex + 1;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      if (_stepIndex > (widget.isRerun ? 1 : 0))
                        IconButton(
                          tooltip: 'Back',
                          onPressed: _saving
                              ? null
                              : () => _goToStep(_stepIndex - 1),
                          icon: const Icon(Icons.arrow_back_rounded),
                        )
                      else
                        const SizedBox(width: 48),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              widget.isRerun
                                  ? 'Setup Checklist'
                                  : 'First-Time Setup',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: (displayStepNumber / visibleSteps)
                                    .clamp(0.0, 1.0),
                                minHeight: 5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.isRerun)
                        IconButton(
                          tooltip: 'Close',
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        )
                      else
                        const SizedBox(width: 48),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pageCtrl,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _buildWelcomeStep(theme, caps),
                      _buildBasicsStep(theme, activeCurrencies, spec),
                      _buildWalletsStep(
                        theme,
                        spec,
                        existingUserWallets,
                        balanceByAccId,
                        hasExistingWalletsConfigured,
                        groups,
                        currencies,
                      ),
                      if (_hasSmartStep)
                        _buildSmartStep(
                          theme,
                          caps,
                          island,
                          hasPermissionsConfigured,
                          groups,
                          currencies,
                          spec,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeStep(ThemeData theme, PlatformCapabilities caps) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.35),
              ),
            ),
            child: Icon(
              Icons.account_balance_wallet_rounded,
              size: 38,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Welcome to Butterfly',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Offline-first personal finance with true double-entry accuracy, daily spending control, and cash-flow forecasting.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        const HyperGlassCard(
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              _OnboardingFeatureRow(
                icon: Icons.speed_rounded,
                color: Color(0xFF4ADE80),
                title: 'Daily Spending Ring',
                subtitle:
                    'Track today’s budget with Cash, E-Wallet, Bank, and Credit breakdowns.',
              ),
              SizedBox(height: 14),
              _OnboardingFeatureRow(
                icon: Icons.credit_card_rounded,
                color: ReportLensColors.creditAndBnpl,
                title: 'Cards, BNPL & Installments',
                subtitle:
                    'Separate credit swipes from repayments, split partial payments, and project dues.',
              ),
              SizedBox(height: 14),
              _OnboardingFeatureRow(
                icon: Icons.lock_outline_rounded,
                color: Color(0xFF0EA5E9),
                title: '100% Local & Private',
                subtitle:
                    'All data lives on your device with one-tap local SQLite backups.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _restoring ? null : () => _goToStep(1),
          icon: const Icon(Icons.arrow_forward_rounded),
          label: const Text('Get Started'),
        ),
        if (caps.supportsLocalSqliteBackup) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _restoring ? null : _restoreBackup,
            icon: _restoring
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.restore_rounded),
            label: Text(
              _restoring ? 'Restoring Backup...' : 'Restore from Backup',
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBasicsStep(
    ThemeData theme,
    List<CurrencyRecord> activeCurrencies,
    CurrencySpec spec,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Your Basics',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (widget.isRerun)
              _ConfiguredPill(label: 'Configured', color: const Color(0xFF10B981)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Personalize your workspace, currency, and daily budget target.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(
            labelText: 'App / Workspace Name',
            hintText: 'e.g. Butterfly',
          ),
        ),
        const SizedBox(height: 16),
        const HyperSectionLabel('THEME'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final mode in AppThemePreference.values)
              ChoiceChip(
                label: Text(_themeLabel(mode)),
                selected: _themeMode == mode,
                onSelected: (_) => setState(() => _themeMode = mode),
              ),
          ],
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: activeCurrencies.any((c) => c.code == _currencyCode)
              ? _currencyCode
              : (activeCurrencies.firstOrNull?.code ?? 'PHP'),
          decoration: const InputDecoration(labelText: 'Primary Currency'),
          items: [
            for (final c in activeCurrencies)
              DropdownMenuItem(
                value: c.code,
                child: Text('${c.code} (${c.symbol})'),
              ),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() => _currencyCode = v);
          },
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _limitCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Daily Spending Limit (${spec.code})',
            prefixText: '${spec.symbol} ',
          ),
        ),
        const SizedBox(height: 14),
        const HyperSectionLabel('COUNT TOWARD DAILY LIMIT'),
        SegmentedButton<DailySpendScope>(
          segments: const [
            ButtonSegment(
              value: DailySpendScope.all,
              label: Text('All + Credit'),
            ),
            ButtonSegment(
              value: DailySpendScope.liquidOnly,
              label: Text('Cash / E-Wallet'),
            ),
          ],
          selected: {_dailySpendScope},
          onSelectionChanged: (sel) =>
              setState(() => _dailySpendScope = sel.first),
        ),
        const SizedBox(height: 6),
        Text(
          _dailySpendScope == DailySpendScope.all
              ? 'Counts Cash, Bank, E-Wallet, and Credit Card swipes. Card, BNPL, and loan payments stay excluded.'
              : 'Counts Cash, Bank, and E-Wallet only. Credit Card swipes and repayments stay excluded.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => _goToStep(2),
          icon: const Icon(Icons.arrow_forward_rounded),
          label: Text(widget.isRerun ? 'Next · Wallets & Cards' : 'Continue'),
        ),
      ],
    );
  }

  Widget _buildWalletsStep(
    ThemeData theme,
    CurrencySpec spec,
    List<LedgerAccount> existingUserWallets,
    Map<String, int> balanceByAccId,
    bool hasExistingWalletsConfigured,
    List<AccountGroup> groups,
    List<CurrencyRecord> currencies,
  ) {
    final isPh = _currencyCode.toUpperCase() == 'PHP';
    final presets = isPh
        ? const [
            (
              bucket: _StarterBucket.eWallet,
              label: '+ GCash',
              name: 'GCash',
              color: '#007DFE',
            ),
            (
              bucket: _StarterBucket.eWallet,
              label: '+ Maya Wallet',
              name: 'Maya Wallet',
              color: '#10B981',
            ),
            (
              bucket: _StarterBucket.bank,
              label: '+ Bank Account',
              name: 'Bank Account',
              color: '#6366F1',
            ),
            (
              bucket: _StarterBucket.creditCard,
              label: '+ Credit Card',
              name: 'Credit Card',
              color: '#F59E0B',
            ),
            (
              bucket: _StarterBucket.bnpl,
              label: '+ BNPL / Loan',
              name: 'BNPL / Loan',
              color: '#EC4899',
            ),
          ]
        : const [
            (
              bucket: _StarterBucket.eWallet,
              label: '+ E-Wallet',
              name: 'E-Wallet',
              color: '#0EA5E9',
            ),
            (
              bucket: _StarterBucket.bank,
              label: '+ Bank Account',
              name: 'Bank Account',
              color: '#6366F1',
            ),
            (
              bucket: _StarterBucket.creditCard,
              label: '+ Credit Card',
              name: 'Credit Card',
              color: '#F59E0B',
            ),
            (
              bucket: _StarterBucket.bnpl,
              label: '+ BNPL / Loan',
              name: 'Loan / BNPL',
              color: '#EC4899',
            ),
          ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Wallets & Cards',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (hasExistingWalletsConfigured)
              _ConfiguredPill(
                label: '${existingUserWallets.length} active',
                color: const Color(0xFF10B981),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          hasExistingWalletsConfigured
              ? 'Your wallets are already set up. Add any new ones below, or skip ahead.'
              : 'Add your main wallets and starting balances. You can always add or edit them later.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (hasExistingWalletsConfigured) ...[
          const SizedBox(height: 12),
          HyperGlassCard(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final acc in existingUserWallets.take(8))
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${acc.name} · ${formatMinor(balanceByAccId[acc.uuid] ?? 0, spec)}',
                    ),
                  ),
                if (existingUserWallets.length > 8)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('+${existingUserWallets.length - 8} more'),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        const HyperSectionLabel('QUICK ADD'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final p in presets)
              ActionChip(
                label: Text(p.label),
                onPressed: () => _addStarterPreset(
                  bucket: p.bucket,
                  name: p.name,
                  colorHex: p.color,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < _starterAccounts.length; i++) ...[
          HyperGlassCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _starterAccounts[i].nameCtrl,
                        readOnly: _starterAccounts[i].existingAccount != null,
                        decoration: InputDecoration(
                          labelText: _starterAccounts[i].isLiability
                              ? 'Card / Loan Name'
                              : 'Wallet Name',
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_starterAccounts[i].existingAccount == null)
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => setState(() {
                          _starterAccounts.removeAt(i).dispose();
                        }),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _starterAccounts[i].balanceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: _starterAccounts[i].isLiability
                              ? 'Current Owed (${spec.code})'
                              : 'Starting Balance (${spec.code})',
                          prefixText: '${spec.symbol} ',
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_starterAccounts[i].isLiability) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _starterAccounts[i].limitCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Credit Limit (opt.)',
                            prefixText: '${spec.symbol} ',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _saving
                    ? null
                    : () {
                        if (_hasSmartStep) {
                          _goToStep(3);
                        } else {
                          unawaited(
                            _commitWalletsAndFinish(
                              groups: groups,
                              currencies: currencies,
                              spec: spec,
                              saveWallets: false,
                            ),
                          );
                        }
                      },
                child: const Text('Skip'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: _saving
                    ? null
                    : () {
                        if (_hasSmartStep) {
                          _goToStep(3);
                        } else {
                          unawaited(
                            _commitWalletsAndFinish(
                              groups: groups,
                              currencies: currencies,
                              spec: spec,
                              saveWallets: true,
                            ),
                          );
                        }
                      },
                icon: Icon(
                  _hasSmartStep
                      ? Icons.arrow_forward_rounded
                      : Icons.check_circle_rounded,
                ),
                label: Text(_hasSmartStep ? 'Continue' : 'Finish Setup'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSmartStep(
    ThemeData theme,
    PlatformCapabilities caps,
    HyperIslandBridgeContract island,
    bool hasPermissionsConfigured,
    List<AccountGroup> groups,
    List<CurrencyRecord> currencies,
    CurrencySpec spec,
  ) {
    final hasNotifAccess = _notifStatus?.hasNotificationAccess ?? false;
    final islandEnabled = _islandStatus?.enabled ?? false;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Smart Alerts & Live Pill',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (hasPermissionsConfigured)
              _ConfiguredPill(label: 'Ready', color: const Color(0xFF10B981)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Optional Android automations that capture bank/e-wallet alerts and show live spend progress.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        if (caps.supportsNotificationCapture) ...[
          HyperGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_rounded,
                      color: Color(0xFF0EA5E9),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Bank & E-Wallet Alert Capture',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _ConfiguredPill(
                      label: hasNotifAccess ? 'Granted' : 'Optional',
                      color: hasNotifAccess
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Stages payment notifications for 1-tap confirmation on your Home screen.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _notifCaptureEnabled,
                  onChanged: (v) => setState(() => _notifCaptureEnabled = v),
                  title: const Text('Enable alert capture'),
                ),
                if (!hasNotifAccess)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await ref
                          .read(notificationCaptureBridgeProvider)
                          .openNotificationAccessSettings();
                    },
                    icon: const Icon(Icons.settings_rounded, size: 18),
                    label: const Text('Grant Notification Access'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (island.isSupported) ...[
          HyperGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.blur_on_rounded,
                      color: Color(0xFF38BDF8),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'HyperIsland & Live Spend Pill',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _ConfiguredPill(
                      label: islandEnabled ? 'On' : 'Off',
                      color: islandEnabled
                          ? const Color(0xFF10B981)
                          : theme.colorScheme.outline,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Shows a compact live pill for your daily spend percentage and captured alerts.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: islandEnabled,
                  onChanged: (v) async {
                    final updated = await island.updateConfig(enabled: v);
                    if (mounted) setState(() => _islandStatus = updated);
                  },
                  title: const Text('Enable HyperIsland pill'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _saving
              ? null
              : () => _commitWalletsAndFinish(
                    groups: groups,
                    currencies: currencies,
                    spec: spec,
                    saveWallets: true,
                  ),
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_circle_rounded),
          label: Text(
            widget.isRerun ? 'Save & Done' : 'Start Using Butterfly',
          ),
        ),
      ],
    );
  }

  static String _themeLabel(AppThemePreference pref) => switch (pref) {
        AppThemePreference.system => 'System',
        AppThemePreference.light => 'Light',
        AppThemePreference.dark => 'Dark',
        AppThemePreference.oled => 'OLED',
      };
}

class _OnboardingFeatureRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  const _OnboardingFeatureRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ConfiguredPill extends StatelessWidget {
  final String label;
  final Color color;

  const _ConfiguredPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
