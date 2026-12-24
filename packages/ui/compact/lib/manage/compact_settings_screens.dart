// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../onboarding/compact_onboarding_screen.dart';
import '../shared/ui_helpers.dart';
import 'compact_hyper_island_screen.dart';
import 'compact_lan_sync_screen.dart';
import 'compact_notifications_screen.dart';

// ---------------------------------------------------------------------------
// Settings Hub — Each category opens its own clean, dedicated page.
// ---------------------------------------------------------------------------

class CompactSettingsScreen extends ConsumerWidget {
  const CompactSettingsScreen({super.key});

  String _themeLabel(AppThemePreference mode) => switch (mode) {
        AppThemePreference.system => 'System theme',
        AppThemePreference.light => 'Light mode',
        AppThemePreference.dark => 'Dark mode',
        AppThemePreference.oled => 'True OLED',
      };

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
    final formattedLimit =
        Money(prefs.dailySpendLimitMinor, activeSpec.code).format(activeSpec);
    const shortWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final weekStartShort =
        shortWeekdays[(prefs.weekStartDay - 1).clamp(0, 6)];

    void open(Widget screen) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => screen),
      );
    }

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: const Color(0xFF8B5CF6),
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'Settings'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  const HyperSectionLabel('PERSONALIZATION'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        _SettingsCategoryTile(
                          icon: Icons.palette_outlined,
                          color: const Color(0xFF8B5CF6),
                          title: 'Appearance',
                          subtitle:
                              '${_themeLabel(prefs.themeMode)} · ${prefs.appDisplayName}',
                          onTap: () =>
                              open(const CompactAppearanceSettingsScreen()),
                        ),
                        const _InsetDivider(),
                        _SettingsCategoryTile(
                          icon: Icons.speed_rounded,
                          color: const Color(0xFF4F46E5),
                          title: 'Ledger & Daily Limit',
                          subtitle:
                              '$formattedLimit / day · ${activeSpec.code} · Week starts $weekStartShort',
                          onTap: () =>
                              open(const CompactLedgerSettingsScreen()),
                        ),
                        const _InsetDivider(),
                        _SettingsCategoryTile(
                          icon: Icons.checklist_rounded,
                          color: const Color(0xFF10B981),
                          title: 'Setup Checklist',
                          subtitle:
                              'Re-run first-time setup · skips configured steps',
                          onTap: () => open(
                            const CompactOnboardingScreen(isRerun: true),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (capabilities.supportsNotificationCapture ||
                      ref.watch(hyperIslandBridgeProvider).isSupported ||
                      capabilities.supportsGeminiOcr) ...[
                    const SizedBox(height: 22),
                    const HyperSectionLabel('AUTOMATION & AI'),
                    HyperGlassCard(
                      child: Column(
                        children: [
                          if (capabilities.supportsNotificationCapture)
                            Consumer(
                              builder: (context, ref, _) {
                                final pending = ref
                                        .watch(pendingStagedCountProvider)
                                        .asData
                                        ?.value ??
                                    0;
                                return _SettingsCategoryTile(
                                  icon: Icons.notifications_active_rounded,
                                  color: const Color(0xFF0EA5E9),
                                  title: 'Captured Alerts',
                                  subtitle: pending > 0
                                      ? '$pending alert(s) waiting for review'
                                      : 'Auto-detect bank & e-wallet alerts',
                                  badgeText: pending > 0 ? '$pending' : null,
                                  badgeColor: const Color(0xFF0EA5E9),
                                  onTap: () => open(
                                    const CompactNotificationsScreen(),
                                  ),
                                );
                              },
                            ),
                          if (capabilities.supportsNotificationCapture &&
                              (ref.watch(hyperIslandBridgeProvider).isSupported ||
                                  capabilities.supportsGeminiOcr))
                            const _InsetDivider(),
                          if (ref.watch(hyperIslandBridgeProvider).isSupported)
                            _SettingsCategoryTile(
                              icon: Icons.blur_on_rounded,
                              color: const Color(0xFF38BDF8),
                              title: 'HyperIsland & Live Updates',
                              subtitle:
                                  'Payment alerts, spend pill & transfer progress',
                              onTap: () => open(
                                const CompactHyperIslandSettingsScreen(),
                              ),
                            ),
                          if (ref.watch(hyperIslandBridgeProvider).isSupported &&
                              capabilities.supportsGeminiOcr)
                            const _InsetDivider(),
                          if (capabilities.supportsGeminiOcr)
                            Consumer(
                              builder: (context, ref, _) {
                                final steps = ref
                                        .watch(aiReceiptPipelineProvider)
                                        .asData
                                        ?.value ??
                                    const [];
                                final activeCount =
                                    steps.where((s) => s.step.enabled).length;
                                final subtitle = activeCount > 0
                                    ? '$activeCount active model${activeCount == 1 ? '' : 's'} in scanning order'
                                    : 'On-device AI Core & cloud models';
                                return _SettingsCategoryTile(
                                  icon: Icons.auto_awesome_rounded,
                                  color: const Color(0xFF7C3AED),
                                  title: 'AI Engine & Scanner',
                                  subtitle: subtitle,
                                  onTap: () =>
                                      open(const CompactAiSettingsScreen()),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (capabilities.supportsLanSync ||
                      capabilities.supportsLocalSqliteBackup ||
                      capabilities.supportsOtaUpdates) ...[
                    const SizedBox(height: 22),
                    const HyperSectionLabel('DATA & UPDATES'),
                    HyperGlassCard(
                      child: Column(
                        children: [
                          if (capabilities.supportsLanSync)
                            Consumer(
                              builder: (context, ref, _) {
                                final syncState = ref
                                    .watch(lanSyncStateProvider)
                                    .asData
                                    ?.value;
                                final subtitle = syncState?.isPaired == true
                                    ? 'Paired with ${syncState!.hostName ?? syncState.hostAddress}'
                                    : 'Encrypted 2-way Wi-Fi sync with Butterfly Web';
                                return _SettingsCategoryTile(
                                  icon: Icons.wifi_tethering_rounded,
                                  color: const Color(0xFF0EA5E9),
                                  title: 'LAN Sync (Web)',
                                  subtitle: subtitle,
                                  onTap: () => open(
                                    const CompactLanSyncSettingsScreen(),
                                  ),
                                );
                              },
                            ),
                          if (capabilities.supportsLanSync &&
                              (capabilities.supportsLocalSqliteBackup ||
                                  capabilities.supportsOtaUpdates))
                            const _InsetDivider(),
                          if (capabilities.supportsLocalSqliteBackup)
                            _SettingsCategoryTile(
                              icon: Icons.backup_rounded,
                              color: const Color(0xFF10B981),
                              title: 'Backups & Import',
                              subtitle:
                                  'Backup, restore, CSV & legacy JSON import',
                              onTap: () =>
                                  open(const CompactBackupsSettingsScreen()),
                            ),
                          if (capabilities.supportsLocalSqliteBackup &&
                              capabilities.supportsOtaUpdates)
                            const _InsetDivider(),
                          if (capabilities.supportsOtaUpdates)
                            _SettingsCategoryTile(
                              icon: Icons.system_update_rounded,
                              color: const Color(0xFF0284C7),
                              title: 'App Updates',
                              subtitle: 'Check GitHub Releases & release notes',
                              onTap: () =>
                                  open(const CompactUpdatesSettingsScreen()),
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
}

// ---------------------------------------------------------------------------
// 1. Appearance Settings Page
// ---------------------------------------------------------------------------

class CompactAppearanceSettingsScreen extends ConsumerStatefulWidget {
  const CompactAppearanceSettingsScreen({super.key});

  @override
  ConsumerState<CompactAppearanceSettingsScreen> createState() =>
      _CompactAppearanceSettingsScreenState();
}

class _CompactAppearanceSettingsScreenState
    extends ConsumerState<CompactAppearanceSettingsScreen> {
  final TextEditingController _nameCtrl = TextEditingController();
  bool _seededName = false;
  bool _savingName = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveName(String currentName) async {
    final trimmed = _nameCtrl.text.trim();
    if (trimmed.isEmpty || trimmed == currentName || _savingName) return;
    FocusScope.of(context).unfocus();
    setState(() => _savingName = true);
    try {
      await ref
          .read(appPreferencesRepositoryProvider)
          .update((p) => p.copyWith(appDisplayName: trimmed));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('App display name updated to "$trimmed".')),
      );
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    if (!_seededName) {
      _nameCtrl.text = prefs.appDisplayName;
      _seededName = true;
    }

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: const Color(0xFF8B5CF6),
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'Appearance'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  const HyperSectionLabel('THEME'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        _ThemeOptionRow(
                          icon: Icons.brightness_auto_rounded,
                          color: const Color(0xFF6366F1),
                          title: 'System Default',
                          subtitle: 'Automatically matches your device setting',
                          selected:
                              prefs.themeMode == AppThemePreference.system,
                          onTap: () => ref
                              .read(appPreferencesRepositoryProvider)
                              .update(
                                (p) => p.copyWith(
                                  themeMode: AppThemePreference.system,
                                ),
                              ),
                        ),
                        const _InsetDivider(),
                        _ThemeOptionRow(
                          icon: Icons.light_mode_rounded,
                          color: const Color(0xFFF59E0B),
                          title: 'Light',
                          subtitle: 'Crisp soft-light glass surfaces',
                          selected: prefs.themeMode == AppThemePreference.light,
                          onTap: () => ref
                              .read(appPreferencesRepositoryProvider)
                              .update(
                                (p) => p.copyWith(
                                  themeMode: AppThemePreference.light,
                                ),
                              ),
                        ),
                        const _InsetDivider(),
                        _ThemeOptionRow(
                          icon: Icons.dark_mode_rounded,
                          color: const Color(0xFF8B5CF6),
                          title: 'Dark',
                          subtitle: 'Deep twilight dark glass surfaces',
                          selected: prefs.themeMode == AppThemePreference.dark,
                          onTap: () => ref
                              .read(appPreferencesRepositoryProvider)
                              .update(
                                (p) => p.copyWith(
                                  themeMode: AppThemePreference.dark,
                                ),
                              ),
                        ),
                        const _InsetDivider(),
                        _ThemeOptionRow(
                          icon: Icons.contrast_rounded,
                          color: const Color(0xFF7BC8FF),
                          title: 'True OLED',
                          subtitle: 'Pure #000000 black with matte cards',
                          selected: prefs.themeMode == AppThemePreference.oled,
                          onTap: () => ref
                              .read(appPreferencesRepositoryProvider)
                              .update(
                                (p) => p.copyWith(
                                  themeMode: AppThemePreference.oled,
                                ),
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('APP IDENTITY'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Display Name',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Used across headers and exported spreadsheets.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _nameCtrl,
                          textInputAction: TextInputAction.done,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _saveName(prefs.appDisplayName),
                          decoration: const InputDecoration(
                            labelText: 'App Name',
                            hintText: 'Red Cracker',
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _savingName ||
                                  _nameCtrl.text.trim().isEmpty ||
                                  _nameCtrl.text.trim() == prefs.appDisplayName
                              ? null
                              : () => _saveName(prefs.appDisplayName),
                          child: const Text('Save Display Name'),
                        ),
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

class _ThemeOptionRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOptionRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            _SquircleIconBadge(icon: icon, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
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
            const SizedBox(width: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? color : Colors.transparent,
                border: Border.all(
                  color: selected
                      ? color
                      : theme.colorScheme.outline.withValues(alpha: 0.45),
                  width: 1.8,
                ),
              ),
              child: selected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: Colors.white,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Ledger & Daily Limit Settings Page
// ---------------------------------------------------------------------------

class CompactLedgerSettingsScreen extends ConsumerStatefulWidget {
  const CompactLedgerSettingsScreen({super.key});

  @override
  ConsumerState<CompactLedgerSettingsScreen> createState() =>
      _CompactLedgerSettingsScreenState();
}

class _CompactLedgerSettingsScreenState
    extends ConsumerState<CompactLedgerSettingsScreen> {
  final TextEditingController _limitCtrl = TextEditingController();
  bool _seededLimit = false;
  bool _savingLimit = false;
  bool _refreshingFx = false;

  static const _presetMajorAmounts = <int>[300, 500, 1000, 1500, 2000];

  @override
  void dispose() {
    _limitCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshFxRates(String baseCurrency) async {
    if (_refreshingFx) return;
    setState(() => _refreshingFx = true);
    try {
      final res = await ref
          .read(fxRateBridgeProvider)
          .fetchLatestRates(baseCurrency: baseCurrency);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.success
                ? 'Updated ${res.rates.length} exchange rates (${res.source ?? 'live'}).'
                : (res.error ?? 'Could not refresh live rates.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _refreshingFx = false);
    }
  }

  Future<void> _editFxRateDialog({
    required String foreignCode,
    required CurrencySpec activeSpec,
    required double currentRate,
  }) async {
    final ctrl = TextEditingController(
      text: CurrencyConverter.formatRate(currentRate),
    );
    final saved = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit $foreignCode → ${activeSpec.code} Rate'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '1 $foreignCode equals',
            prefixText: '${activeSpec.symbol} ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = CurrencyConverter.parseRate(ctrl.text);
              if (parsed != null) Navigator.pop(ctx, parsed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null || !mounted) return;
    final key = CurrencyConverter.pairKey(foreignCode, activeSpec.code);
    await ref.read(appPreferencesRepositoryProvider).update(
          (p) => p.copyWith(
            fxRates: {...p.fxRates, key: saved},
            fxRatesUpdatedEpochMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  String _formatFxUpdated(int? epochMs) {
    if (epochMs == null) return 'Using built-in offline default rates';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return 'Updated ${formatHumanDate(formatIsoDate(dt))} at $hh:$mm';
  }

  Future<void> _saveLimit(CurrencySpec spec) async {
    final parsed = Money.tryParse(_limitCtrl.text, spec);
    if (parsed == null || parsed.minor <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a daily limit greater than zero.')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _savingLimit = true);
    try {
      await ref.read(appPreferencesRepositoryProvider).update(
            (p) => p.copyWith(dailySpendLimitMinor: parsed.minor),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Daily spend limit set to ${Money(parsed.minor, spec.code).format(spec)}.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingLimit = false);
    }
  }

  void _applyPreset(int majorAmount, CurrencySpec spec) {
    HapticFeedback.selectionClick();
    _limitCtrl.text = majorAmount.toDouble().toStringAsFixed(spec.decimalDigits);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final activeSpec = currencies
            .where((c) => c.code == prefs.activeCurrencyCode)
            .firstOrNull
            ?.toSpec() ??
        CurrencySpec.php;

    if (!_seededLimit) {
      _limitCtrl.text = (prefs.dailySpendLimitMinor / activeSpec.minorUnitFactor)
          .toStringAsFixed(activeSpec.decimalDigits);
      _seededLimit = true;
    }

    final parsedInput = Money.tryParse(_limitCtrl.text, activeSpec);
    final canSave = !_savingLimit &&
        parsedInput != null &&
        parsedInput.minor > 0 &&
        parsedInput.minor != prefs.dailySpendLimitMinor;

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: const Color(0xFF4F46E5),
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'Ledger & Daily Limit'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  const HyperSectionLabel('DAILY SPEND TARGET'),
                  HyperGlassCard(
                    tintColor: const Color(0xFF4F46E5),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const _SquircleIconBadge(
                              icon: Icons.speed_rounded,
                              color: Color(0xFF4F46E5),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Current Daily Limit',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    Money(
                                      prefs.dailySpendLimitMinor,
                                      activeSpec.code,
                                    ).format(activeSpec),
                                    style:
                                        theme.textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Powers your Home daily speedometer and Android home-screen widgets.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _limitCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.done,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _saveLimit(activeSpec),
                          decoration: InputDecoration(
                            labelText: 'Daily Target',
                            prefixText: '${activeSpec.symbol} ',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final amount in _presetMajorAmounts)
                              ActionChip(
                                label: Text('${activeSpec.symbol}$amount'),
                                onPressed: () =>
                                    _applyPreset(amount, activeSpec),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed:
                              canSave ? () => _saveLimit(activeSpec) : null,
                          child: const Text('Save Daily Limit'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('START OF WEEK'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Choose which day starts your week in Weekly Activity and Monthly calendars.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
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
                                  HapticFeedback.selectionClick();
                                  await ref
                                      .read(preferencesActionsProvider)
                                      .setWeekStartDay(entry.$1);
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('REPORTS & DAILY LIMIT SCOPE'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Daily Spend Limit Scope',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Choose whether your Home daily gauge and HyperIsland count Cash + Credit swipes or Cash & E-Wallet only.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final scope in DailySpendScope.values)
                              ChoiceChip(
                                label: Text(scope.label),
                                selected: prefs.dailySpendScope == scope,
                                onSelected: (selected) async {
                                  if (!selected) return;
                                  HapticFeedback.selectionClick();
                                  await ref
                                      .read(preferencesActionsProvider)
                                      .setDailySpendScope(scope);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Default Report View',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Choose which view opens first in Daily, Weekly, and Monthly reports.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final lens in ReportLedgerLens.values)
                              ChoiceChip(
                                label: Text(lens.label),
                                selected: prefs.defaultReportLens == lens,
                                onSelected: (selected) async {
                                  if (!selected) return;
                                  HapticFeedback.selectionClick();
                                  await ref
                                      .read(preferencesActionsProvider)
                                      .setDefaultReportLens(lens);
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('DEFAULT CURRENCY'),
                  HyperGlassCard(
                    child: currencies.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              'No currencies configured yet.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : Column(
                            children: [
                              for (var i = 0; i < currencies.length; i++) ...[
                                if (i > 0) const _InsetDivider(),
                                () {
                                  final c = currencies[i];
                                  final isSelected =
                                      c.code == prefs.activeCurrencyCode;
                                  final spec = c.toSpec();
                                  return InkWell(
                                    onTap: () async {
                                      HapticFeedback.selectionClick();
                                      if (isSelected) return;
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
                                      if (!context.mounted) return;
                                      _limitCtrl.text =
                                          (prefs.dailySpendLimitMinor /
                                                  spec.minorUnitFactor)
                                              .toStringAsFixed(
                                                spec.decimalDigits,
                                              );
                                      setState(() {});
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 14,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 42,
                                            height: 42,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF0D9488)
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(13),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              c.symbol,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                color: const Color(0xFF0D9488),
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  c.code,
                                                  style: theme
                                                      .textTheme.titleSmall
                                                      ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  isSelected
                                                      ? 'Active default currency'
                                                      : '${spec.decimalDigits} decimal places',
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                    color: theme.colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (isSelected)
                                            const _StatusPill(
                                              label: 'Active',
                                              color: Color(0xFF10B981),
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                }(),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('EXCHANGE RATES (FX)'),
                  HyperGlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
                          child: Row(
                            children: [
                              const _SquircleIconBadge(
                                icon: Icons.currency_exchange_rounded,
                                color: Color(0xFFF59E0B),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Foreign Payment Rates',
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _formatFxUpdated(
                                        prefs.fxRatesUpdatedEpochMs,
                                      ),
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: _refreshingFx
                                    ? null
                                    : () => _refreshFxRates(activeSpec.code),
                                icon: _refreshingFx
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.refresh_rounded,
                                        size: 16,
                                      ),
                                label: const Text('Refresh'),
                              ),
                            ],
                          ),
                        ),
                        const _InsetDivider(),
                        () {
                          final foreignCodes = CurrencyConverter
                              .commonForeignCodes
                              .where(
                                (code) =>
                                    code != activeSpec.code.toUpperCase(),
                              )
                              .take(8)
                              .toList();
                          return Column(
                            children: [
                              for (var i = 0; i < foreignCodes.length; i++) ...[
                                if (i > 0) const _InsetDivider(),
                                () {
                                  final code = foreignCodes[i];
                                  final fSpec = CurrencyConverter.specForCode(
                                    code,
                                    currencies,
                                  );
                                  final rate = CurrencyConverter.resolveRate(
                                        code,
                                        activeSpec.code,
                                        prefs.fxRates,
                                      ) ??
                                      1.0;
                                  final isLiveOrSaved =
                                      CurrencyConverter.hasStoredRate(
                                    code,
                                    activeSpec.code,
                                    prefs.fxRates,
                                  );
                                  return InkWell(
                                    onTap: () => _editFxRateDialog(
                                      foreignCode: code,
                                      activeSpec: activeSpec,
                                      currentRate: rate,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 44,
                                            child: Text(
                                              code,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              '1 ${fSpec.symbol.trim()} $code = ${activeSpec.symbol}${CurrencyConverter.formatRate(rate)}',
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ),
                                          Text(
                                            isLiveOrSaved
                                                ? 'Edit'
                                                : 'Default · Edit',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                              color: theme.colorScheme.primary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }(),
                              ],
                            ],
                          );
                        }(),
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
// 3. AI Engine & Receipt Scanner Settings Page
// ---------------------------------------------------------------------------

class CompactAiSettingsScreen extends ConsumerStatefulWidget {
  const CompactAiSettingsScreen({super.key});

  @override
  ConsumerState<CompactAiSettingsScreen> createState() =>
      _CompactAiSettingsScreenState();
}

class _CompactAiSettingsScreenState
    extends ConsumerState<CompactAiSettingsScreen> {
  final Map<String, bool> _keyPresence = {};
  final Set<String> _downloadingModelIds = {};
  bool _syncingCatalog = false;
  bool _refreshingKeys = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _syncCatalog(force: false));
  }

  Future<void> _syncCatalog({
    required bool force,
    String? providerUuid,
  }) async {
    if (_syncingCatalog) return;
    if (mounted) setState(() => _syncingCatalog = true);
    try {
      final ocr = ref.read(ocrBridgeProvider);
      await ocr.syncCatalog(force: force, providerUuid: providerUuid);
      await _refreshKeyPresence();
    } catch (_) {
      // Errors per provider are already persisted into ai_providers.lastError.
    } finally {
      if (mounted) setState(() => _syncingCatalog = false);
    }
  }

  Future<void> _refreshKeyPresence([List<AiProviderRecord>? providers]) async {
    if (_refreshingKeys) return;
    _refreshingKeys = true;
    try {
      final list =
          providers ?? await ref.read(aiConfigRepositoryProvider).getProviders();
      final ocr = ref.read(ocrBridgeProvider);
      final next = <String, bool>{};
      for (final p in list) {
        if (p.origin.requiresApiKey) {
          next[p.uuid] = await ocr.hasProviderApiKey(p.uuid);
        }
      }
      if (!mounted) return;
      setState(() {
        _keyPresence
          ..clear()
          ..addAll(next);
      });
    } catch (_) {
      // Ignore secure storage read failures in tests / unsupported platforms.
    } finally {
      _refreshingKeys = false;
    }
  }

  Future<void> _downloadAiCoreProfile(AiModelRecord model) async {
    if (_downloadingModelIds.contains(model.modelId)) return;
    setState(() => _downloadingModelIds.add(model.modelId));
    try {
      await ref.read(ocrBridgeProvider).downloadAiCoreModel(model.modelId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated ${model.displayName} status.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _downloadingModelIds.remove(model.modelId));
      }
    }
  }

  Future<void> _moveStep(
    List<AiPipelineStepWithModel> pipeline,
    int index,
    int delta,
  ) async {
    final target = index + delta;
    if (target < 0 || target >= pipeline.length) return;
    HapticFeedback.selectionClick();
    final ids = [for (final item in pipeline) item.step.uuid];
    final moved = ids.removeAt(index);
    ids.insert(target, moved);
    await ref
        .read(aiConfigRepositoryProvider)
        .reorderPipelineSteps(AiTaskType.receiptOcr, ids);
  }

  Future<void> _toggleStep(AiPipelineStep step, bool enabled) async {
    HapticFeedback.selectionClick();
    await ref
        .read(aiConfigRepositoryProvider)
        .setPipelineStepEnabled(step.uuid, enabled);
  }

  Future<void> _removeStep(AiPipelineStepWithModel item) async {
    HapticFeedback.selectionClick();
    await ref
        .read(aiConfigRepositoryProvider)
        .removePipelineStep(item.step.uuid);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Removed ${item.model.displayName} from scanning order.'),
      ),
    );
  }

  Future<void> _addModelToOrder(AiModelRecord model) async {
    HapticFeedback.selectionClick();
    await ref.read(aiConfigRepositoryProvider).addPipelineStep(
          taskType: AiTaskType.receiptOcr,
          modelUuid: model.uuid,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added ${model.displayName} to scanning order.'),
      ),
    );
  }

  Future<void> _openAddModelSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _AddPipelineModelSheet(),
    );
  }

  Future<void> _openAddProviderSheet() async {
    final addedUuid = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _AddCustomProviderSheet(),
    );
    if (addedUuid != null && mounted) {
      await _refreshKeyPresence();
    }
  }

  Future<void> _deleteCustomProvider(AiProviderRecord provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${provider.name}?'),
        content: const Text(
          'This removes the provider, its discovered models, any scanning order steps using it, and its saved API key.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(ocrBridgeProvider).clearProviderApiKey(provider.uuid);
    await ref.read(aiConfigRepositoryProvider).deleteProvider(provider.uuid);
    await _refreshKeyPresence();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Removed provider "${provider.name}".')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final providersAsync = ref.watch(aiProvidersProvider);
    final modelsAsync = ref.watch(aiModelsProvider);
    final pipelineAsync = ref.watch(aiReceiptPipelineProvider);

    final providers = providersAsync.asData?.value ?? const [];
    final models = modelsAsync.asData?.value ?? const [];
    final pipeline = pipelineAsync.asData?.value ?? const [];

    // Ensure key presence is loaded for any newly visible cloud provider.
    final needsKeyProbe = providers.any(
      (p) => p.origin.requiresApiKey && !_keyPresence.containsKey(p.uuid),
    );
    if (needsKeyProbe && !_refreshingKeys) {
      Future.microtask(() => _refreshKeyPresence(providers));
    }

    final isInitialLoading =
        providersAsync.isLoading && providers.isEmpty && pipeline.isEmpty;

    final pipelineModelUuids = {for (final item in pipeline) item.model.uuid};
    final aiCoreModels = models
        .where((m) => m.providerUuid == AiProviderIds.aicore)
        .toList()
      ..sort((a, b) {
        final rankDiff = _availabilitySortRank(a.availability)
            .compareTo(_availabilitySortRank(b.availability));
        if (rankDiff != 0) return rankDiff;
        return a.modelId.compareTo(b.modelId);
      });
    final cloudProviders =
        providers.where((p) => p.origin.requiresApiKey).toList();

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: const Color(0xFF7C3AED),
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'AI Engine & Scanner'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  if (isInitialLoading)
                    const HyperGlassCard(
                      padding: EdgeInsets.all(28),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    // 1. SCANNING ORDER
                    _AiSectionHeader(
                      label: 'SCANNING ORDER',
                      trailing: FilledButton.tonalIcon(
                        onPressed: _openAddModelSheet,
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text('Add Model'),
                      ),
                    ),
                    HyperGlassCard(
                      child: pipeline.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'No models in scanning order yet.',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Add an on-device AI Core profile or cloud model to start scanning receipts.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  FilledButton.icon(
                                    onPressed: _openAddModelSheet,
                                    icon:
                                        const Icon(Icons.add_rounded, size: 18),
                                    label: const Text('Add Model'),
                                  ),
                                ],
                              ),
                            )
                          : Column(
                              children: [
                                for (var i = 0; i < pipeline.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 1,
                                      indent: 16,
                                      endIndent: 16,
                                    ),
                                  _PipelineStepCardRow(
                                    index: i,
                                    total: pipeline.length,
                                    item: pipeline[i],
                                    hasProviderKey: !pipeline[i]
                                            .provider
                                            .origin
                                            .requiresApiKey ||
                                        (_keyPresence[
                                                pipeline[i].provider.uuid] ??
                                            false),
                                    onMoveUp: i > 0
                                        ? () => _moveStep(pipeline, i, -1)
                                        : null,
                                    onMoveDown: i < pipeline.length - 1
                                        ? () => _moveStep(pipeline, i, 1)
                                        : null,
                                    onToggle: (v) =>
                                        _toggleStep(pipeline[i].step, v),
                                    onRemove: () => _removeStep(pipeline[i]),
                                  ),
                                ],
                              ],
                            ),
                    ),
                    const SizedBox(height: 22),

                    // 2. ON-DEVICE AI CORE PROFILES
                    _AiSectionHeader(
                      label: 'ON-DEVICE AI CORE',
                      trailing: TextButton.icon(
                        onPressed: _syncingCatalog
                            ? null
                            : () => _syncCatalog(
                                  force: true,
                                  providerUuid: AiProviderIds.aicore,
                                ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: _syncingCatalog
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 17),
                        label: const Text('Recheck'),
                      ),
                    ),
                    HyperGlassCard(
                      child: aiCoreModels.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                'No on-device AI Core profiles detected yet. Tap Recheck to probe this device.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : Column(
                              children: [
                                for (var i = 0; i < aiCoreModels.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 1,
                                      indent: 16,
                                      endIndent: 16,
                                    ),
                                  _AiCoreProfileRow(
                                    model: aiCoreModels[i],
                                    inPipeline: pipelineModelUuids
                                        .contains(aiCoreModels[i].uuid),
                                    downloading: _downloadingModelIds
                                        .contains(aiCoreModels[i].modelId),
                                    onDownload: () =>
                                        _downloadAiCoreProfile(aiCoreModels[i]),
                                    onAddToOrder: () =>
                                        _addModelToOrder(aiCoreModels[i]),
                                  ),
                                ],
                              ],
                            ),
                    ),
                    const SizedBox(height: 22),

                    // 3. CLOUD PROVIDERS
                    _AiSectionHeader(
                      label: 'CLOUD PROVIDERS',
                      trailing: TextButton.icon(
                        onPressed: _openAddProviderSheet,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text('Add Provider'),
                      ),
                    ),
                    for (var i = 0; i < cloudProviders.length; i++) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _ProviderCredentialCard(
                        key: ValueKey(cloudProviders[i].uuid),
                        provider: cloudProviders[i],
                        discoveredCount: models
                            .where(
                              (m) =>
                                  m.providerUuid == cloudProviders[i].uuid &&
                                  m.availability !=
                                      AiModelAvailability.deprecated,
                            )
                            .length,
                        hasKey: _keyPresence[cloudProviders[i].uuid] ?? false,
                        onKeyChanged: () => _refreshKeyPresence(providers),
                        onDeleteProvider: cloudProviders[i].isBuiltIn
                            ? null
                            : () => _deleteCustomProvider(cloudProviders[i]),
                      ),
                    ],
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

class _AiSectionHeader extends StatelessWidget {
  final String label;
  final Widget? trailing;

  const _AiSectionHeader({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

int _availabilitySortRank(AiModelAvailability availability) =>
    switch (availability) {
      AiModelAvailability.available => 0,
      AiModelAvailability.downloadable => 1,
      AiModelAvailability.downloading => 2,
      AiModelAvailability.unknown => 3,
      AiModelAvailability.unavailable => 4,
      AiModelAvailability.deprecated => 5,
    };

Color _availabilityColor(AiModelAvailability availability) =>
    switch (availability) {
      AiModelAvailability.available => const Color(0xFF10B981),
      AiModelAvailability.downloadable => const Color(0xFF0EA5E9),
      AiModelAvailability.downloading => const Color(0xFFF59E0B),
      AiModelAvailability.deprecated => const Color(0xFFEF4444),
      AiModelAvailability.unknown => const Color(0xFF6366F1),
      AiModelAvailability.unavailable => const Color(0xFF64748B),
    };

String _originShortLabel(AiProviderOrigin origin) => switch (origin) {
      AiProviderOrigin.aicore => 'AI Core',
      AiProviderOrigin.geminiStudio => 'AI Studio',
      AiProviderOrigin.openaiCompatible => 'OpenAI',
    };

Color _originColor(AiProviderOrigin origin) => switch (origin) {
      AiProviderOrigin.aicore => const Color(0xFF10B981),
      AiProviderOrigin.geminiStudio => const Color(0xFF6366F1),
      AiProviderOrigin.openaiCompatible => const Color(0xFF0EA5E9),
    };

String _formatTokenCount(int? tokens) {
  if (tokens == null || tokens <= 0) return '';
  if (tokens >= 1000000) {
    final m = tokens / 1000000;
    return '${m.toStringAsFixed(m == m.roundToDouble() ? 0 : 1)}M ctx';
  }
  if (tokens >= 1000) {
    final k = tokens / 1000;
    return '${k.toStringAsFixed(k == k.roundToDouble() ? 0 : 1)}K ctx';
  }
  return '$tokens ctx';
}

String _formatRelativeSync(int? epochMs) {
  if (epochMs == null || epochMs <= 0) return 'Not synced yet';
  final diff = DateTime.now().millisecondsSinceEpoch - epochMs;
  if (diff < 60 * 1000) return 'Synced just now';
  if (diff < 60 * 60 * 1000) {
    return 'Synced ${(diff / (60 * 1000)).floor()}m ago';
  }
  if (diff < 24 * 60 * 60 * 1000) {
    return 'Synced ${(diff / (60 * 60 * 1000)).floor()}h ago';
  }
  return 'Synced ${(diff / (24 * 60 * 60 * 1000)).floor()}d ago';
}

class _PipelineStepCardRow extends StatelessWidget {
  final int index;
  final int total;
  final AiPipelineStepWithModel item;
  final bool hasProviderKey;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRemove;

  const _PipelineStepCardRow({
    required this.index,
    required this.total,
    required this.item,
    required this.hasProviderKey,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onToggle,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final step = item.step;
    final model = item.model;
    final provider = item.provider;

    final String statusLabel;
    final Color statusColor;
    if (!step.enabled) {
      statusLabel = 'Paused';
      statusColor = const Color(0xFF64748B);
    } else if (provider.origin.requiresApiKey && !hasProviderKey) {
      statusLabel = 'Needs key';
      statusColor = const Color(0xFFF59E0B);
    } else {
      statusLabel = model.availability.label;
      statusColor = _availabilityColor(model.availability);
    }

    final metaParts = <String>[
      if (model.baseModelName != null && model.baseModelName!.isNotEmpty)
        model.baseModelName!
      else
        model.modelId,
      if (model.inputTokenLimit != null && model.inputTokenLimit! > 0)
        _formatTokenCount(model.inputTokenLimit),
    ];

    return Opacity(
      opacity: step.enabled ? 1.0 : 0.65,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusColor.withValues(alpha: 0.16),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${index + 1}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        model.displayName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _StatusPill(
                            label: provider.isBuiltIn
                                ? _originShortLabel(provider.origin)
                                : provider.name,
                            color: _originColor(provider.origin),
                          ),
                          _StatusPill(
                            label: statusLabel,
                            color: statusColor,
                          ),
                        ],
                      ),
                      if (metaParts.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          metaParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (step.lastError != null &&
                          step.lastError!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Last issue: ${step.lastError}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: const Color(0xFFF59E0B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const SizedBox(width: 34),
                IconButton(
                  tooltip: 'Move up',
                  visualDensity: VisualDensity.compact,
                  onPressed: onMoveUp,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                ),
                IconButton(
                  tooltip: 'Move down',
                  visualDensity: VisualDensity.compact,
                  onPressed: onMoveDown,
                  icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                ),
                IconButton(
                  tooltip: 'Remove from order',
                  visualDensity: VisualDensity.compact,
                  onPressed: onRemove,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: theme.colorScheme.error.withValues(alpha: 0.85),
                  ),
                ),
                const Spacer(),
                Text(
                  step.enabled ? 'Active' : 'Off',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                Switch.adaptive(
                  value: step.enabled,
                  onChanged: onToggle,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AiCoreProfileRow extends StatelessWidget {
  final AiModelRecord model;
  final bool inPipeline;
  final bool downloading;
  final VoidCallback onDownload;
  final VoidCallback onAddToOrder;

  const _AiCoreProfileRow({
    required this.model,
    required this.inPipeline,
    required this.downloading,
    required this.onDownload,
    required this.onAddToOrder,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badgeColor = _availabilityColor(model.availability);
    final details = <String>[
      if (model.baseModelName != null && model.baseModelName!.isNotEmpty)
        model.baseModelName!,
      if (model.inputTokenLimit != null && model.inputTokenLimit! > 0)
        _formatTokenCount(model.inputTokenLimit),
      if (model.availabilityMessage != null &&
          model.availabilityMessage!.trim().isNotEmpty &&
          model.availability != AiModelAvailability.available)
        model.availabilityMessage!.trim(),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SquircleIconBadge(
                icon: Icons.memory_rounded,
                color: badgeColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      model.displayName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        details.join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(
                label: model.availability.label,
                color: badgeColor,
              ),
            ],
          ),
          if (model.availability == AiModelAvailability.downloadable ||
              !inPipeline) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (model.availability == AiModelAvailability.downloadable) ...[
                  FilledButton.tonalIcon(
                    onPressed: downloading ? null : onDownload,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: downloading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 16),
                    label: Text(downloading ? 'Downloading…' : 'Download'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (!inPipeline)
                  OutlinedButton.icon(
                    onPressed: onAddToOrder,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add to Order'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ProviderCredentialCard extends ConsumerStatefulWidget {
  final AiProviderRecord provider;
  final int discoveredCount;
  final bool hasKey;
  final Future<void> Function() onKeyChanged;
  final VoidCallback? onDeleteProvider;

  const _ProviderCredentialCard({
    super.key,
    required this.provider,
    required this.discoveredCount,
    required this.hasKey,
    required this.onKeyChanged,
    this.onDeleteProvider,
  });

  @override
  ConsumerState<_ProviderCredentialCard> createState() =>
      _ProviderCredentialCardState();
}

class _ProviderCredentialCardState
    extends ConsumerState<_ProviderCredentialCard> {
  final TextEditingController _apiKeyCtrl = TextEditingController();
  bool _obscureKey = true;
  bool _busy = false;
  bool _syncing = false;

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    final clean = _apiKeyCtrl.text.trim();
    if (clean.isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await ref
          .read(ocrBridgeProvider)
          .saveProviderApiKey(widget.provider.uuid, clean);
      await widget.onKeyChanged();
      if (!mounted) return;
      _apiKeyCtrl.clear();
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.provider.name} API key saved securely on this device.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save API key: $e')),
      );
    }
  }

  Future<void> _removeKey() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await ref
          .read(ocrBridgeProvider)
          .clearProviderApiKey(widget.provider.uuid);
      await widget.onKeyChanged();
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved ${widget.provider.name} API key removed.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not remove API key: $e')),
      );
    }
  }

  Future<void> _refreshModels() async {
    if (_syncing || _busy) return;
    setState(() => _syncing = true);
    try {
      await ref.read(ocrBridgeProvider).syncCatalog(
            force: true,
            providerUuid: widget.provider.uuid,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Refreshed ${widget.provider.name} model list.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Refresh failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = widget.provider;
    final accent = _originColor(provider.origin);
    final hasKey = widget.hasKey;

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _SquircleIconBadge(
                icon: provider.origin == AiProviderOrigin.geminiStudio
                    ? Icons.auto_awesome_rounded
                    : Icons.hub_outlined,
                color: accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      provider.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.discoveredCount} model${widget.discoveredCount == 1 ? '' : 's'} · ${_formatRelativeSync(provider.lastSyncedAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              _StatusPill(
                label: hasKey ? 'Saved on device' : 'Not set',
                color: hasKey
                    ? const Color(0xFF10B981)
                    : const Color(0xFF64748B),
              ),
              if (widget.onDeleteProvider != null)
                IconButton(
                  tooltip: 'Remove provider',
                  visualDensity: VisualDensity.compact,
                  onPressed: _busy ? null : widget.onDeleteProvider,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: theme.colorScheme.error,
                  ),
                ),
            ],
          ),
          if (provider.baseUrl != null &&
              provider.baseUrl!.trim().isNotEmpty &&
              !provider.isBuiltIn) ...[
            const SizedBox(height: 8),
            Text(
              provider.baseUrl!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (provider.lastError != null &&
              provider.lastError!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              provider.lastError!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFFF59E0B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            hasKey
                ? 'Stored securely on this device and never included in backups. Enter a new key below to replace it.'
                : 'Stored securely on this device and never included in backups.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _apiKeyCtrl,
            obscureText: _obscureKey,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _saveKey(),
            decoration: InputDecoration(
              labelText: 'API Key',
              hintText: provider.origin == AiProviderOrigin.geminiStudio
                  ? 'AIza...'
                  : 'sk-...',
              suffixIcon: IconButton(
                tooltip: _obscureKey ? 'Show key' : 'Hide key',
                icon: Icon(
                  _obscureKey
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed:
                _busy || _apiKeyCtrl.text.trim().isEmpty ? null : _saveKey,
            child: Text(hasKey ? 'Update API Key' : 'Save API Key'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _syncing || _busy ? null : _refreshModels,
                  icon: _syncing
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Refresh Models'),
                ),
              ),
              if (hasKey) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _removeKey,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                      side: BorderSide(
                        color:
                            theme.colorScheme.error.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Text('Remove Saved Key'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _AddPipelineModelSheet extends ConsumerStatefulWidget {
  const _AddPipelineModelSheet();

  @override
  ConsumerState<_AddPipelineModelSheet> createState() =>
      _AddPipelineModelSheetState();
}

class _AddPipelineModelSheetState
    extends ConsumerState<_AddPipelineModelSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _customIdCtrl = TextEditingController();
  final TextEditingController _customNameCtrl = TextEditingController();
  String? _selectedCustomProviderUuid;
  bool _showCustomForm = false;
  bool _saving = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _customIdCtrl.dispose();
    _customNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickModel(AiModelRecord model) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(aiConfigRepositoryProvider).addPipelineStep(
            taskType: AiTaskType.receiptOcr,
            modelUuid: model.uuid,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addCustomModel(List<AiProviderRecord> cloudProviders) async {
    final modelId = _customIdCtrl.text.trim();
    if (modelId.isEmpty || _saving) return;
    final providerUuid = _selectedCustomProviderUuid ??
        (cloudProviders.isNotEmpty
            ? cloudProviders.first.uuid
            : AiProviderIds.geminiStudio);
    final displayName = _customNameCtrl.text.trim().isNotEmpty
        ? _customNameCtrl.text.trim()
        : (formatAiModelDisplayName(modelId) ?? modelId);

    setState(() => _saving = true);
    try {
      final repo = ref.read(aiConfigRepositoryProvider);
      final created = await repo.addCustomModel(
        providerUuid: providerUuid,
        modelId: modelId,
        displayName: displayName,
      );
      await repo.addPipelineStep(
        taskType: AiTaskType.receiptOcr,
        modelUuid: created.uuid,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final providers = ref.watch(aiProvidersProvider).asData?.value ?? const [];
    final models = ref.watch(aiModelsProvider).asData?.value ?? const [];
    final pipeline =
        ref.watch(aiReceiptPipelineProvider).asData?.value ?? const [];
    final inOrderUuids = {for (final s in pipeline) s.model.uuid};
    final query = _searchCtrl.text.trim().toLowerCase();

    final cloudProviders =
        providers.where((p) => p.origin.requiresApiKey).toList();
    final effectiveProviderUuid = _selectedCustomProviderUuid ??
        (cloudProviders.isNotEmpty
            ? cloudProviders.first.uuid
            : AiProviderIds.geminiStudio);

    final filteredModels = models.where((m) {
      if (query.isEmpty) return true;
      return m.displayName.toLowerCase().contains(query) ||
          m.modelId.toLowerCase().contains(query) ||
          (m.baseModelName?.toLowerCase().contains(query) ?? false);
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Add Model to Order',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _showCustomForm = !_showCustomForm),
                      icon: Icon(
                        _showCustomForm
                            ? Icons.list_rounded
                            : Icons.edit_note_rounded,
                        size: 18,
                      ),
                      label: Text(
                        _showCustomForm ? 'Browse List' : 'Custom ID',
                      ),
                    ),
                  ],
                ),
              ),
              if (!_showCustomForm)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'Search models (e.g. nano, flash, pro)…',
                    ),
                  ),
                ),
              Expanded(
                child: _showCustomForm
                    ? ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        children: [
                          Text(
                            'Add any model ID supported by your provider (for preview or newly released models).',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (cloudProviders.isNotEmpty) ...[
                            DropdownButtonFormField<String>(
                              initialValue: effectiveProviderUuid,
                              decoration: const InputDecoration(
                                labelText: 'Provider',
                              ),
                              items: [
                                for (final p in cloudProviders)
                                  DropdownMenuItem(
                                    value: p.uuid,
                                    child: Text(p.name),
                                  ),
                              ],
                              onChanged: (v) => setState(
                                () => _selectedCustomProviderUuid = v,
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          TextField(
                            controller: _customIdCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Model ID',
                              hintText: 'e.g. gemini-2.5-pro or gpt-4o-mini',
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _customNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Display Name (optional)',
                              hintText: 'e.g. Gemini 2.5 Pro',
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _saving ||
                                    _customIdCtrl.text.trim().isEmpty
                                ? null
                                : () => _addCustomModel(cloudProviders),
                            child: const Text('Add & Append to Order'),
                          ),
                        ],
                      )
                    : ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        children: [
                          for (final provider in providers) ...[
                            () {
                              final groupModels = filteredModels
                                  .where((m) => m.providerUuid == provider.uuid)
                                  .toList()
                                ..sort((a, b) {
                                  final r = _availabilitySortRank(a.availability)
                                      .compareTo(
                                    _availabilitySortRank(b.availability),
                                  );
                                  if (r != 0) return r;
                                  return a.displayName
                                      .compareTo(b.displayName);
                                });
                              if (groupModels.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding:
                                        const EdgeInsets.fromLTRB(4, 10, 4, 6),
                                    child: Text(
                                      provider.name.toUpperCase(),
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                  ),
                                  for (final m in groupModels)
                                    () {
                                      final alreadyAdded =
                                          inOrderUuids.contains(m.uuid);
                                      final meta = <String>[
                                        if (m.baseModelName != null &&
                                            m.baseModelName!.isNotEmpty)
                                          m.baseModelName!
                                        else
                                          m.modelId,
                                        if (m.inputTokenLimit != null &&
                                            m.inputTokenLimit! > 0)
                                          _formatTokenCount(m.inputTokenLimit),
                                      ].join(' · ');
                                      return ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 2,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        title: Text(
                                          m.displayName,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        subtitle: Text(
                                          meta,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing: alreadyAdded
                                            ? const _StatusPill(
                                                label: 'In order',
                                                color: Color(0xFF10B981),
                                              )
                                            : _StatusPill(
                                                label: m.availability.label,
                                                color: _availabilityColor(
                                                  m.availability,
                                                ),
                                              ),
                                        onTap: alreadyAdded || _saving
                                            ? null
                                            : () => _pickModel(m),
                                      );
                                    }(),
                                ],
                              );
                            }(),
                          ],
                          if (filteredModels.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'No models matched your search. Tap "Custom ID" above to add any model manually.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AddCustomProviderSheet extends ConsumerStatefulWidget {
  const _AddCustomProviderSheet();

  @override
  ConsumerState<_AddCustomProviderSheet> createState() =>
      _AddCustomProviderSheetState();
}

class _AddCustomProviderSheetState
    extends ConsumerState<_AddCustomProviderSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _baseUrlCtrl = TextEditingController();
  final TextEditingController _apiKeyCtrl = TextEditingController();
  bool _obscureKey = true;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final baseUrl = _baseUrlCtrl.text.trim();
    final apiKey = _apiKeyCtrl.text.trim();
    if (name.isEmpty || baseUrl.isEmpty || _saving) return;
    final parsed = Uri.tryParse(baseUrl);
    if (parsed == null || !parsed.hasScheme || !parsed.hasAuthority) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid URL starting with https:// or http://.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final uuid = newUuidV7();
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await ref.read(aiConfigRepositoryProvider).upsertProvider(
            AiProviderRecord(
              uuid: uuid,
              name: name,
              origin: AiProviderOrigin.openaiCompatible,
              baseUrl: baseUrl,
              enabled: true,
              createdAt: nowMs,
            ),
          );
      final ocr = ref.read(ocrBridgeProvider);
      if (apiKey.isNotEmpty) {
        await ocr.saveProviderApiKey(uuid, apiKey);
      } else {
        await ocr.syncCatalog(force: true, providerUuid: uuid);
      }
      if (!mounted) return;
      Navigator.of(context).pop(uuid);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add provider: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSave = !_saving &&
        _nameCtrl.text.trim().isNotEmpty &&
        _baseUrlCtrl.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Add Custom AI Provider',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Connect any OpenAI-compatible API (OpenRouter, Groq, Ollama, Together, etc.).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Provider Name',
                hintText: 'e.g. OpenRouter',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _baseUrlCtrl,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Base URL',
                hintText: 'https://openrouter.ai/api/v1',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _apiKeyCtrl,
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText: 'API Key (optional for local servers)',
                hintText: 'sk-...',
                suffixIcon: IconButton(
                  tooltip: _obscureKey ? 'Show key' : 'Hide key',
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: canSave ? _save : null,
              child: Text(_saving ? 'Saving…' : 'Save & Discover Models'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Backups & Import Settings Page (+ Dedicated Full-Screen Import Report)
// ---------------------------------------------------------------------------

class CompactBackupsSettingsScreen extends ConsumerStatefulWidget {
  const CompactBackupsSettingsScreen({super.key});

  @override
  ConsumerState<CompactBackupsSettingsScreen> createState() =>
      _CompactBackupsSettingsScreenState();
}

class _CompactBackupsSettingsScreenState
    extends ConsumerState<CompactBackupsSettingsScreen> {
  String? _busyAction;
  AutoBackupInfo? _autoBackupInfo;

  @override
  void initState() {
    super.initState();
    _loadAutoBackupInfo();
  }

  Future<void> _loadAutoBackupInfo() async {
    try {
      final info =
          await ref.read(backupBridgeProvider).getLatestAutoBackupInfo();
      if (!mounted) return;
      setState(() => _autoBackupInfo = info);
    } catch (_) {}
  }

  Future<void> _runExportV4() async {
    if (_busyAction != null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyAction = 'export_v4');
    try {
      final saved = await ref.read(backupBridgeProvider).exportV4Backup();
      if (saved == null || !mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Backup saved: $saved')),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Backup failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  Future<void> _runRestoreV4() async {
    if (_busyAction != null) return;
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
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyAction = 'restore_v4');
    try {
      final ok = await ref.read(backupBridgeProvider).restoreV4Backup();
      if (!ok || !mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Backup restored successfully!')),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Restore failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  Future<void> _runRestoreAutoBackup() async {
    if (_busyAction != null || _autoBackupInfo == null) return;
    final info = _autoBackupInfo!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Auto-Backup?'),
        content: Text(
          'This replaces your current wallets, receipts, friends, and history with the pre-update auto-backup (${info.fileName}). Your Gemini API key will stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyAction = 'restore_auto');
    try {
      final ok = await ref.read(backupBridgeProvider).restoreLatestAutoBackup();
      if (!mounted) return;
      if (!ok) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Auto-backup file was not found.')),
        );
        await _loadAutoBackupInfo();
        return;
      }
      messenger.showSnackBar(
        const SnackBar(content: Text('Auto-backup restored successfully!')),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Restore failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  Future<void> _runExportCsv() async {
    if (_busyAction != null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyAction = 'export_csv');
    try {
      final saved = await ref.read(backupBridgeProvider).exportLedgerCsv();
      if (saved == null || !mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Spreadsheet saved: $saved')),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  Future<void> _runV3Import(List<CurrencyRecord> currencies) async {
    if (_busyAction != null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyAction = 'import_v3');
    try {
      final report =
          await ref.read(backupBridgeProvider).pickAndImportV3Backup();
      if (report == null || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CompactV3ImportReportScreen(
            report: report,
            currencies: currencies,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final autoBackup = _autoBackupInfo;

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: const Color(0xFF10B981),
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'Backups & Import'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  const HyperSectionLabel('SQLITE BACKUP'),
                  _ActionDetailCard(
                    icon: Icons.backup_rounded,
                    color: const Color(0xFF10B981),
                    title: 'Save Backup File',
                    subtitle:
                        'Exports all wallets, receipts, bills, and history as a .sqlite file. Your Gemini API key is excluded.',
                    buttonLabel: 'Save Backup',
                    primary: true,
                    busy: _busyAction == 'export_v4',
                    disabled: _busyAction != null,
                    onPressed: _runExportV4,
                  ),
                  const SizedBox(height: 12),
                  _ActionDetailCard(
                    icon: Icons.restore_rounded,
                    color: const Color(0xFFF97316),
                    title: 'Restore from Backup',
                    subtitle:
                        'Replaces current app data with a saved .sqlite backup file. Your Gemini API key stays saved.',
                    buttonLabel: 'Choose Backup File',
                    primary: false,
                    busy: _busyAction == 'restore_v4',
                    disabled: _busyAction != null,
                    onPressed: _runRestoreV4,
                  ),
                  if (capabilities.supportsOtaUpdates) ...[
                    const SizedBox(height: 22),
                    const HyperSectionLabel('OTA AUTO-BACKUP'),
                    if (autoBackup != null)
                      _ActionDetailCard(
                        icon: Icons.history_rounded,
                        color: const Color(0xFF0EA5E9),
                        title: 'Pre-Update Auto-Backup',
                        subtitle: [
                          autoBackup.locationLabel,
                          '${_formatBackupBytes(autoBackup.sizeBytes)} · ${_formatBackupTimestamp(autoBackup.updatedAtEpochMs)}',
                          if (autoBackup.fromVersion != null &&
                              autoBackup.targetVersion != null)
                            'Saved before v${autoBackup.fromVersion} → v${autoBackup.targetVersion} update',
                          'Single rolling file (overwrites previous auto-backup to avoid duplicates).',
                        ].join('\n'),
                        buttonLabel: 'Restore Auto-Backup',
                        primary: false,
                        busy: _busyAction == 'restore_auto',
                        disabled: _busyAction != null,
                        onPressed: _runRestoreAutoBackup,
                      )
                    else
                      HyperGlassCard(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SquircleIconBadge(
                              icon: Icons.verified_user_outlined,
                              color: Color(0xFF0EA5E9),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Automatic Pre-Update Backup',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Before every OTA update, a clean SQLite backup is saved automatically to Downloads/Butterfly/ using a single rolling file so backups never duplicate.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 22),
                  const HyperSectionLabel('SPREADSHEET'),
                  _ActionDetailCard(
                    icon: Icons.table_chart_outlined,
                    color: const Color(0xFF6366F1),
                    title: 'Export Transactions (CSV)',
                    subtitle:
                        'Download every ledger transaction formatted cleanly for Excel or Google Sheets.',
                    buttonLabel: 'Export CSV',
                    primary: false,
                    busy: _busyAction == 'export_csv',
                    disabled: _busyAction != null,
                    onPressed: _runExportCsv,
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('MIGRATION'),
                  _ActionDetailCard(
                    icon: Icons.file_upload_outlined,
                    color: const Color(0xFF2563EB),
                    title: 'Import from Old App (v3 JSON)',
                    subtitle:
                        'Load a legacy Butterfly JSON backup (schema v1–v3) and verify every wallet balance automatically.',
                    buttonLabel: 'Pick v3 JSON File',
                    primary: false,
                    busy: _busyAction == 'import_v3',
                    disabled: _busyAction != null,
                    onPressed: () => _runV3Import(currencies),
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

class CompactV3ImportReportScreen extends StatelessWidget {
  final V3ImportReport report;
  final List<CurrencyRecord> currencies;

  const CompactV3ImportReportScreen({
    super.key,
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
    final statusColor =
        allOk ? const Color(0xFF10B981) : const Color(0xFFF59E0B);

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: statusColor,
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'Import Report'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  HyperGlassCard(
                    tintColor: statusColor,
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        _SquircleIconBadge(
                          icon: allOk
                              ? Icons.check_circle_rounded
                              : Icons.warning_amber_rounded,
                          color: statusColor,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                allOk
                                    ? 'All Balances Verified'
                                    : 'Imported with Differences',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                allOk
                                    ? 'Every wallet matches your old backup with zero ledger discrepancies.'
                                    : 'Review the wallet balance check below for details.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const HyperSectionLabel('IMPORTED SUMMARY'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _KeyValueRow(
                          label: 'Wallets & Cards',
                          value: '${report.accountsImported}',
                        ),
                        const Divider(height: 18),
                        _KeyValueRow(
                          label: 'Friends',
                          value: '${report.peopleImported}',
                        ),
                        const Divider(height: 18),
                        _KeyValueRow(
                          label: 'Split Receipts',
                          value:
                              '${report.receiptsImported} (${report.receiptItemsImported} items)',
                        ),
                        const Divider(height: 18),
                        _KeyValueRow(
                          label: 'Friend Payments',
                          value: '${report.settlementsImported}',
                        ),
                        const Divider(height: 18),
                        _KeyValueRow(
                          label: 'Transactions',
                          value: '${report.transactionsImported}',
                        ),
                        const Divider(height: 18),
                        _KeyValueRow(
                          label: 'Bills & Installments',
                          value:
                              '${report.recurringImported + report.installmentsImported}',
                        ),
                      ],
                    ),
                  ),
                  if (report.skippedDedupedTxns > 0 ||
                      report.skippedIgnoredTxns > 0 ||
                      report.skippedPreAnchorTxns > 0) ...[
                    const SizedBox(height: 22),
                    const HyperSectionLabel('AUTOMATIC CLEANUP'),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _KeyValueRow(
                            label: 'Duplicate links skipped',
                            value: '${report.skippedDedupedTxns}',
                          ),
                          const Divider(height: 18),
                          _KeyValueRow(
                            label: 'Ignored / pending alerts',
                            value:
                                '${report.skippedIgnoredTxns} / ${report.skippedPendingTxns}',
                          ),
                          const Divider(height: 18),
                          _KeyValueRow(
                            label: 'Pre-anchor entries skipped',
                            value: '${report.skippedPreAnchorTxns}',
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (report.balanceDiffs.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const HyperSectionLabel('WALLET BALANCE CHECK'),
                    HyperGlassCard(
                      child: Column(
                        children: [
                          for (var i = 0; i < report.balanceDiffs.length; i++) ...[
                            if (i > 0) const _InsetDivider(),
                            () {
                              final diff = report.balanceDiffs[i];
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 13,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      diff.matches
                                          ? Icons.check_circle_outline_rounded
                                          : Icons.error_outline_rounded,
                                      size: 20,
                                      color: diff.matches
                                          ? const Color(0xFF10B981)
                                          : const Color(0xFFEF4444),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        diff.accountName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      Money(
                                        diff.driftDerivedMinor,
                                        diff.currencyCode,
                                      ).format(_specFor(diff.currencyCode)),
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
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
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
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
// 5. App Updates Settings Page
// ---------------------------------------------------------------------------

class CompactUpdatesSettingsScreen extends ConsumerStatefulWidget {
  const CompactUpdatesSettingsScreen({super.key});

  @override
  ConsumerState<CompactUpdatesSettingsScreen> createState() =>
      _CompactUpdatesSettingsScreenState();
}

class _CompactUpdatesSettingsScreenState
    extends ConsumerState<CompactUpdatesSettingsScreen> {
  OtaCheckSummary? _summary;
  AutoBackupInfo? _autoBackupInfo;
  bool _checking = true;
  bool _downloading = false;
  double? _downloadProgress;
  String? _statusMessage;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkForUpdates();
    _loadAutoBackupInfo();
  }

  Future<void> _loadAutoBackupInfo() async {
    try {
      final info =
          await ref.read(backupBridgeProvider).getLatestAutoBackupInfo();
      if (!mounted) return;
      setState(() => _autoBackupInfo = info);
    } catch (_) {}
  }

  Future<void> _checkForUpdates() async {
    if (_downloading) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final info = await ref.read(otaUpdateBridgeProvider).checkForUpdate();
      if (!mounted) return;
      setState(() {
        _summary = info;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not check for updates: $e';
        _checking = false;
      });
    }
  }

  Future<void> _downloadAndInstall() async {
    final summary = _summary;
    if (summary == null || !summary.updateAvailable || _downloading) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _downloading = true;
      _downloadProgress = 0;
      _statusMessage = 'Downloading update…';
    });
    try {
      final started = await ref.read(otaUpdateBridgeProvider).downloadAndInstall(
            summary,
            onProgress: (p) {
              if (!mounted) return;
              setState(() => _downloadProgress = p.clamp(0.0, 1.0));
            },
            onStatus: (status) {
              if (!mounted) return;
              setState(() {
                _statusMessage = status;
                if (!status.startsWith('Downloading')) {
                  _downloadProgress = null;
                }
              });
            },
          );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadProgress = null;
        _statusMessage = null;
      });
      await _loadAutoBackupInfo();
      if (!started) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not start update installer.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadProgress = null;
        _statusMessage = null;
      });
      messenger.showSnackBar(
        SnackBar(content: Text('Update failed: $e')),
      );
    }
  }

  String _formatBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _summary;
    final autoBackup = _autoBackupInfo;
    final hasUpdate = summary?.updateAvailable ?? false;
    final accentColor = hasUpdate
        ? const Color(0xFF0EA5E9)
        : _error != null
            ? const Color(0xFFEF4444)
            : const Color(0xFF10B981);

    return Scaffold(
      body: HyperAmbientCanvas(
        accentColor: const Color(0xFF0284C7),
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'App Updates'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  const HyperSectionLabel('RELEASE STATUS'),
                  HyperGlassCard(
                    tintColor: _checking ? const Color(0xFF0284C7) : accentColor,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            _SquircleIconBadge(
                              icon: _checking
                                  ? Icons.sync_rounded
                                  : hasUpdate
                                      ? Icons.system_update_rounded
                                      : _error != null
                                          ? Icons.cloud_off_rounded
                                          : Icons.verified_rounded,
                              color: _checking
                                  ? const Color(0xFF0284C7)
                                  : accentColor,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _checking
                                        ? 'Checking GitHub Releases…'
                                        : _error != null
                                            ? 'Update Check Failed'
                                            : hasUpdate
                                                ? 'Update Available: v${summary!.latestVersion}'
                                                : 'You’re Up to Date',
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (summary != null) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      [
                                        'Installed v${summary.currentVersion}',
                                        if (hasUpdate &&
                                            summary.apkSizeBytes != null)
                                          _formatBytes(summary.apkSizeBytes!),
                                      ].join(' · '),
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ],
                        if (_downloading) ...[
                          const SizedBox(height: 16),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: _downloadProgress,
                              minHeight: 8,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _downloadProgress == null
                                ? (_statusMessage ?? 'Preparing update…')
                                : 'Downloading update… ${(_downloadProgress! * 100).round()}%',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (hasUpdate) ...[
                          FilledButton.icon(
                            onPressed:
                                _downloading ? null : _downloadAndInstall,
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: Text(
                              _downloading
                                  ? (_statusMessage ?? 'Updating…')
                                  : 'Download & Install v${summary!.latestVersion}',
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        OutlinedButton.icon(
                          onPressed: _checking || _downloading
                              ? null
                              : _checkForUpdates,
                          icon: _checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Check for Updates'),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                autoBackup != null
                                    ? 'Auto-backup runs before install (single rolling file · last saved ${_formatBackupTimestamp(autoBackup.updatedAtEpochMs)}).'
                                    : 'A single rolling SQLite backup is saved automatically before install (never duplicates).',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if ((summary?.releaseNotes ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 22),
                    HyperSectionLabel(
                      hasUpdate
                          ? 'WHAT’S NEW'
                          : 'RELEASE OVERVIEW · v${summary!.latestVersion ?? summary.currentVersion}',
                    ),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        summary!.releaseNotes!.trim(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.5,
                        ),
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
}

String _formatBackupBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1)} MB';
}

String _formatBackupTimestamp(int epochMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs).toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} $hour12:$minute $period';
}

// ---------------------------------------------------------------------------
// Shared Settings Visual Primitives
// ---------------------------------------------------------------------------

class _SettingsCategoryTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? badgeText;
  final Color? badgeColor;
  final VoidCallback onTap;

  const _SettingsCategoryTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badgeText,
    this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            _SquircleIconBadge(icon: icon, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (badgeText != null) ...[
              const SizedBox(width: 8),
              _StatusPill(
                label: badgeText!,
                color: badgeColor ?? color,
              ),
            ],
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionDetailCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final bool primary;
  final bool busy;
  final bool disabled;
  final VoidCallback onPressed;

  const _ActionDetailCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.primary,
    required this.busy,
    required this.disabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = busy ? 'Working…' : buttonLabel;

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SquircleIconBadge(icon: icon, color: color),
              const SizedBox(width: 14),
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
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (primary)
            FilledButton(
              onPressed: disabled ? null : onPressed,
              child: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(label),
            )
          else
            FilledButton.tonal(
              onPressed: disabled ? null : onPressed,
              child: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(label),
            ),
        ],
      ),
    );
  }
}

class _SquircleIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _SquircleIconBadge({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(13),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 21, color: color),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

class _InsetDivider extends StatelessWidget {
  const _InsetDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(height: 1, indent: 72, endIndent: 16);
  }
}

class _KeyValueRow extends StatelessWidget {
  final String label;
  final String value;

  const _KeyValueRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
