// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/theme/hyper_glass.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/utils/currency_catalog.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/views/update_dialog_view.dart';
import '../../accounts/views/manage_accounts_view.dart';
import '../../notifications/controllers/notification_inbox_controller.dart';
import '../../notifications/controllers/notification_settings_controller.dart';
import '../../notifications/views/notification_inbox_view.dart';
import '../../notifications/views/notification_settings_view.dart';
import '../controllers/settings_controller.dart';
import 'widgets/backup_restore_sheet.dart';
import 'widgets/custom_currency_dialog.dart';

class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  final TextEditingController _apiKeyController = TextEditingController();
  bool _isObscured = true;
  bool _syncedInitialApiKey = false;

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _pickCustomCurrency(String currentCurrency) async {
    final custom = await showCustomCurrencyDialog(
      context,
      initialValue: currentCurrency,
    );
    if (custom == null) return;
    await ref.read(settingsControllerProvider.notifier).saveCurrency(custom);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Default currency set to $custom')),
      );
    }
  }

  Future<void> _openCurrencyPickerSheet(String currentCurrency) async {
    final theme = Theme.of(context);
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
                child: Text(
                  'Default Currency',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final entry in CurrencyCatalog.presets.entries)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        title: Text(
                          entry.value,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        trailing: currentCurrency == entry.key
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: theme.colorScheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.pop(sheetCtx, entry.key),
                      ),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: const Icon(Icons.edit_outlined),
                      title: const Text(
                        'Custom Symbol...',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      onTap: () => Navigator.pop(sheetCtx, 'custom'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null) return;
    if (selected == 'custom') {
      await _pickCustomCurrency(currentCurrency);
    } else {
      await ref
          .read(settingsControllerProvider.notifier)
          .saveCurrency(selected);
    }
  }

  Future<void> _editDailySpendLimit(
    double currentLimit,
    String currency,
  ) async {
    final ctrl = TextEditingController(text: currentLimit.toStringAsFixed(0));
    final updated = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Daily Spend Limit'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Daily Limit ($currency)',
            hintText: 'e.g. 1000',
            helperText: 'Home gauge shifts green → amber → red as you approach this limit',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final val = double.tryParse(ctrl.text.trim().replaceAll(',', ''));
              if (val != null && val > 0) Navigator.pop(context, val);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated == null) return;
    await ref
        .read(settingsControllerProvider.notifier)
        .saveDailySpendLimit(updated);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Daily spend limit set to ${formatMoney(updated, currency)}',
          ),
        ),
      );
    }
  }

  Future<void> _handleExportBackup() async {
    try {
      final file = await ref
          .read(settingsControllerProvider.notifier)
          .exportBackup();
      if (!mounted) return;
      final folder = ref.read(settingsControllerProvider).dataLocation;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Backup saved to $folder/backups/${p.basename(file.path)}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Backup failed: $e')));
    }
  }

  Future<void> _handleRestoreBackup() async {
    final controller = ref.read(settingsControllerProvider.notifier);
    final folder = ref.read(settingsControllerProvider).dataLocation;

    try {
      final backups = await controller.listAvailableBackups();
      if (!mounted) return;

      final selected = await showBackupPickerSheet(
        context,
        backups: backups,
        folderLabel: folder,
      );
      if (selected == null || selected.summary == null || !mounted) return;

      final summary = selected.summary!;
      final financeBullets = summary.hasFinanceData
          ? '• ${summary.accountsCount} wallets & cards\n'
                '• ${summary.transactionsCount} transactions\n'
                '• ${summary.recurringRulesCount} recurring rules\n'
                '• ${summary.installmentPlansCount} installment plans\n'
                '• ${summary.budgetsCount} budgets\n'
          : '';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Restore v${summary.schemaVersion} backup?'),
          content: SingleChildScrollView(
            child: Text(
              'This will replace your current wallets, transactions, bills, '
              'receipts, items, people, and settlement history with:\n\n'
              '$financeBullets'
              '• ${summary.receiptsCount} receipts\n'
              '• ${summary.itemsCount} items\n'
              '• ${summary.peopleCount} people\n'
              '• ${summary.settlementsCount} settlements\n\n'
              'Your Gemini API key on this device will be kept.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;
      final restored = await controller.restoreBackup(selected.file);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            restored.hasFinanceData
                ? 'Restored ${restored.accountsCount} wallets, ${restored.transactionsCount} entries & ${restored.receiptsCount} receipts.'
                : 'Restored ${restored.receiptsCount} receipts and ${restored.itemsCount} items.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('FormatException: ', '');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Restore failed: $msg')));
    }
  }

  Future<void> _handleExportFinanceCsv() async {
    try {
      final file = await ref
          .read(settingsControllerProvider.notifier)
          .exportFinanceLedgerCsv();
      if (!mounted) return;
      final folder = ref.read(settingsControllerProvider).dataLocation;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Finance CSV exported to $folder/exports/${p.basename(file.path)}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Finance CSV export failed: $e')));
    }
  }

  Future<void> _handleExportCsv() async {
    try {
      final file = await ref
          .read(settingsControllerProvider.notifier)
          .exportCsv();
      if (!mounted) return;
      final folder = ref.read(settingsControllerProvider).dataLocation;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'CSV exported to $folder/exports/${p.basename(file.path)}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('CSV export failed: $e')));
    }
  }

  Future<void> _handleExportAllDataCsv() async {
    try {
      final file = await ref
          .read(settingsControllerProvider.notifier)
          .exportAllDataCsv();
      if (!mounted) return;
      final folder = ref.read(settingsControllerProvider).dataLocation;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'All-data CSV exported to $folder/exports/${p.basename(file.path)}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('All-data CSV export failed: $e')),
      );
    }
  }

  Future<void> _handleCheckForUpdates() async {
    final state = ref.read(settingsControllerProvider);
    if (state.checkingUpdates) return;

    try {
      final result = await ref
          .read(settingsControllerProvider.notifier)
          .checkForUpdates();
      if (!mounted) return;
      if (result.updateAvailable && result.latestRelease != null) {
        await showUpdateDialog(context, result);
      } else if (result.latestRelease == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No GitHub releases published yet (current: v${result.currentVersion}).',
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('You are up to date (v${result.currentVersion}).'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Update check failed: $msg')));
    }
  }

  Future<void> _showFullLicenseViewer() async {
    final theme = Theme.of(context);
    try {
      final licenseText =
          await DefaultAssetBundle.of(context).loadString('LICENSE');
      if (!mounted) return;
      final paragraphs = licenseText
          .replaceAll('\r\n', '\n')
          .split('\n\n')
          .where((p) => p.trim().isNotEmpty)
          .toList();
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('GNU AGPL-3.0 License'),
          content: SizedBox(
            width: double.maxFinite,
            height: 400,
            child: ListView.builder(
              itemCount: paragraphs.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: SelectableText(
                  paragraphs[index],
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load LICENSE file: $e')),
      );
    }
  }

  void _copyRepoUrl() {
    const url = 'https://github.com/angyNeko/butterfly';
    Clipboard.setData(const ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Repository URL copied: https://github.com/angyNeko/butterfly',
        ),
      ),
    );
  }

  void _showAboutAppDialog(String versionLabel) {
    final theme = Theme.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.all_inclusive_rounded,
              size: 32,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            const Text('Butterfly'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                versionLabel,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Copyright (C) 2026 angyNeko\n\n'
                'Licensed under the GNU Affero General Public License v3.0 or later (AGPL-3.0-or-later).\n\n'
                'This program comes with ABSOLUTELY NO WARRANTY; without even the implied warranty of '
                'MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU Affero General Public License for details.\n\n'
                'Source code: https://github.com/angyNeko/butterfly',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(themeControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
    final notifSettings = ref.watch(notificationSettingsControllerProvider);
    final pendingNotifCount = ref.watch(
      notificationInboxControllerProvider.select(
        (async) => async.asData?.value.length ?? 0,
      ),
    );
    final controller = ref.read(settingsControllerProvider.notifier);
    final theme = Theme.of(context);

    if (!_syncedInitialApiKey &&
        settings.apiKey != null &&
        _apiKeyController.text.isEmpty) {
      _apiKeyController.text = settings.apiKey!;
      _syncedInitialApiKey = true;
    }

    final currentCurrency = settings.currency;
    final isPreset = CurrencyCatalog.isPreset(currentCurrency);

    return HyperAmbientCanvas(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(
              title: 'Settings',
              collapsedTrailingReserve: 24,
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // Section 1: Appearance & Currency
                  const HyperSectionLabel('APPEARANCE'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.palette_outlined,
                                    size: 20,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Theme',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              HyperSegmentedControl<ThemeMode>(
                                selected: currentTheme,
                                segments: const [
                                  HyperSegment(
                                    value: ThemeMode.system,
                                    icon: Icons.brightness_auto_outlined,
                                    label: 'System',
                                  ),
                                  HyperSegment(
                                    value: ThemeMode.light,
                                    icon: Icons.light_mode_outlined,
                                    label: 'Light',
                                  ),
                                  HyperSegment(
                                    value: ThemeMode.dark,
                                    icon: Icons.dark_mode_outlined,
                                    label: 'Dark',
                                  ),
                                ],
                                onChanged: (mode) => ref
                                    .read(themeControllerProvider.notifier)
                                    .setTheme(mode),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.payments_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Default Currency',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            isPreset
                                ? CurrencyCatalog.presets[currentCurrency]!
                                : 'Custom ($currentCurrency)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    HyperTokens.pillRadius,
                                  ),
                                ),
                                child: Text(
                                  isPreset
                                      ? CurrencyCatalog.shortLabel(
                                          currentCurrency,
                                        )
                                      : currentCurrency,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right_rounded),
                            ],
                          ),
                          onTap: () =>
                              _openCurrencyPickerSheet(currentCurrency),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.speed_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Daily Spend Limit',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Controls the Home half-circle gauge warning colors',
                          ),
                          trailing: Text(
                            formatMoney(
                              settings.dailySpendLimit,
                              currentCurrency,
                            ),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.primary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          onTap: () => _editDailySpendLimit(
                            settings.dailySpendLimit,
                            currentCurrency,
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.credit_card_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Wallets & Cards',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Reorder, pick Home visibility & brand colors',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ManageAccountsView(),
                              ),
                            );
                          },
                        ),
                        const Divider(height: 1),
                        SwitchListTile(
                          secondary: Icon(
                            Icons.pie_chart_outline_rounded,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Monthly Budgets',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Show monthly spending limits section on Finance',
                          ),
                          value: settings.enableMonthlyBudgets,
                          onChanged: (enabled) =>
                              controller.setEnableMonthlyBudgets(enabled),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Section 2: AI Receipt Scanning
                  const HyperSectionLabel('AI RECEIPT SCANNING'),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.auto_awesome_outlined,
                              size: 20,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Gemini API Key',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Used on-device to parse line items, discounts, and store info from receipt photos.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _apiKeyController,
                                obscureText: _isObscured,
                                decoration: InputDecoration(
                                  hintText: 'Enter your Gemini API key',
                                  isDense: true,
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _isObscured
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                    ),
                                    onPressed: () => setState(
                                      () => _isObscured = !_isObscured,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () async {
                                await controller.saveApiKey(
                                  _apiKeyController.text,
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Gemini API key saved'),
                                    ),
                                  );
                                }
                              },
                              child: const Text('Save'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Section 2b: Notification Auto-Logging & Background Keep-Alive
                  const HyperSectionLabel('NOTIFICATION AUTO-LOGGING'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(
                            notifSettings.isFullyReady
                                ? Icons.notifications_active_rounded
                                : Icons.notifications_active_outlined,
                            color: notifSettings.isFullyReady
                                ? const Color(0xFF34D399)
                                : theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Auto-Capture & Always-On',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            !notifSettings.isAndroid
                                ? 'Android only'
                                : notifSettings.isFullyReady
                                ? 'Active • No-Sleep Keep-Alive On'
                                : notifSettings.notificationAccessGranted
                                ? 'Listener on • Tap for No-Sleep & Apps'
                                : 'Capture Wallet, GCash, Maya, Security Bank & Lazada alerts',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const NotificationSettingsView(),
                              ),
                            );
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Badge(
                            isLabelVisible: pendingNotifCount > 0,
                            label: Text(
                              pendingNotifCount > 99
                                  ? '99+'
                                  : '$pendingNotifCount',
                            ),
                            child: Icon(
                              Icons.inbox_outlined,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          title: const Text(
                            'Notification Inbox',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            pendingNotifCount > 0
                                ? '$pendingNotifCount captured ${pendingNotifCount == 1 ? "payment" : "payments"} waiting for review'
                                : 'Review captured payment notifications',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const NotificationInboxView(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Section 3: Data & Backup
                  const HyperSectionLabel('DATA & BACKUP'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(
                            Icons.backup_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Create Backup (JSON)',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Save wallets, transactions, bills, budgets & receipts (API key excluded)',
                          ),
                          trailing: settings.busyDataTransfer
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.chevron_right_rounded),
                          onTap: settings.busyDataTransfer
                              ? null
                              : _handleExportBackup,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.restore_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Restore from Backup',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Pick a saved JSON backup (supports v1 & v2)',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: settings.busyDataTransfer
                              ? null
                              : _handleRestoreBackup,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.account_balance_wallet_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Export Finance Ledger (CSV)',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Transactions, bills, transfers & your receipt shares',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: settings.busyDataTransfer
                              ? null
                              : _handleExportFinanceCsv,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.table_chart_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Export Receipt Items (CSV)',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'All itemized receipt rows & splits for Excel or Sheets',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: settings.busyDataTransfer
                              ? null
                              : _handleExportCsv,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.dataset_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Export All Data (CSV)',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Complete dataset: paid, unpaid, pending, installments, bills, splits & wallets',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: settings.busyDataTransfer
                              ? null
                              : _handleExportAllDataCsv,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Section 4: Storage & Updates
                  const HyperSectionLabel('STORAGE & UPDATES'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(
                            Icons.folder_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Data Folder',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            settings.dataLocation,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.system_update_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'App Updates',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(settings.versionLabel),
                          trailing: settings.checkingUpdates
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : FilledButton.tonal(
                                  onPressed: _handleCheckForUpdates,
                                  child: const Text('Check'),
                                ),
                          onTap: settings.checkingUpdates
                              ? null
                              : _handleCheckForUpdates,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Section 5: About & License
                  const HyperSectionLabel('ABOUT & LICENSE'),
                  HyperGlassCard(
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(
                            Icons.info_outline,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'About Butterfly',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${settings.versionLabel} • Copyright (C) 2026 angyNeko\n'
                            'GNU AGPL-3.0-or-later • NO WARRANTY',
                          ),
                          isThreeLine: true,
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _showAboutAppDialog(settings.versionLabel),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.gavel_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'View AGPL-3.0 License',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Full text of the GNU Affero General Public License v3.0',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _showFullLicenseViewer,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.code_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Source Repository',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'https://github.com/angyNeko/butterfly',
                          ),
                          trailing: const Icon(Icons.copy_rounded),
                          onTap: _copyRepoUrl,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.article_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          title: const Text(
                            'Open-Source Licenses',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Third-party package attributions & license notices',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => showLicensePage(
                            context: context,
                            applicationName: 'Butterfly',
                            applicationVersion: settings.versionLabel,
                            applicationIcon: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Icon(
                                Icons.all_inclusive_rounded,
                                size: 40,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
