import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/theme/theme_controller.dart';
import '../../../core/utils/currency_catalog.dart';
import '../../../core/views/update_dialog_view.dart';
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

  Future<void> _handleExportBackup() async {
    try {
      final file =
          await ref.read(settingsControllerProvider.notifier).exportBackup();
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup failed: $e')),
      );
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
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore this backup?'),
          content: Text(
            'This will replace your current receipts, items, people, and '
            'settlement history with:\n\n'
            '• ${summary.receiptsCount} receipts\n'
            '• ${summary.itemsCount} items\n'
            '• ${summary.peopleCount} people\n'
            '• ${summary.settlementsCount} settlements\n\n'
            'Your Gemini API key on this device will be kept.',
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
            'Restored ${restored.receiptsCount} receipts and ${restored.itemsCount} items.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('FormatException: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Restore failed: $msg')),
      );
    }
  }

  Future<void> _handleExportCsv() async {
    try {
      final file =
          await ref.read(settingsControllerProvider.notifier).exportCsv();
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('CSV export failed: $e')),
      );
    }
  }

  Future<void> _handleCheckForUpdates() async {
    final state = ref.read(settingsControllerProvider);
    if (state.checkingUpdates) return;

    try {
      final result =
          await ref.read(settingsControllerProvider.notifier).checkForUpdates();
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update check failed: $msg')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTheme = ref.watch(themeControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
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

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // Section 1: Appearance & Currency
          const _SectionTitle('APPEARANCE'),
          Card(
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
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              icon: Icon(Icons.brightness_auto_outlined, size: 17),
                              label: Text('System'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              icon: Icon(Icons.light_mode_outlined, size: 17),
                              label: Text('Light'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              icon: Icon(Icons.dark_mode_outlined, size: 17),
                              label: Text('Dark'),
                            ),
                          ],
                          selected: {currentTheme},
                          onSelectionChanged: (selected) {
                            ref
                                .read(themeControllerProvider.notifier)
                                .setTheme(selected.first);
                          },
                        ),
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
                  ),
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: isPreset ? currentCurrency : 'custom',
                      onChanged: (String? val) {
                        if (val == null) return;
                        if (val == 'custom') {
                          _pickCustomCurrency(currentCurrency);
                        } else {
                          controller.saveCurrency(val);
                        }
                      },
                      items: [
                        ...CurrencyCatalog.presets.keys.map(
                          (symbol) => DropdownMenuItem(
                            value: symbol,
                            child: Text(CurrencyCatalog.shortLabel(symbol)),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'custom',
                          child: Text(
                            isPreset ? 'Custom...' : 'Custom ($currentCurrency)',
                          ),
                        ),
                      ],
                    ),
                  ),
                  onTap: () => _pickCustomCurrency(currentCurrency),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Section 2: AI Receipt Scanning
          const _SectionTitle('AI RECEIPT SCANNING'),
          Card(
            child: Padding(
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
                          fontWeight: FontWeight.w600,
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
                              onPressed: () =>
                                  setState(() => _isObscured = !_isObscured),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          await controller.saveApiKey(_apiKeyController.text);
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
          ),

          const SizedBox(height: 20),

          // Section 3: Data & Backup
          const _SectionTitle('DATA & BACKUP'),
          Card(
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
                    'Save receipts, people & settlements (API key excluded)',
                  ),
                  trailing: settings.busyDataTransfer
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: settings.busyDataTransfer ? null : _handleExportBackup,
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
                    'Pick a saved JSON backup from the backups folder',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      settings.busyDataTransfer ? null : _handleRestoreBackup,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.table_chart_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  title: const Text(
                    'Export Spreadsheet (CSV)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Export all line items for Excel or Google Sheets',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: settings.busyDataTransfer ? null : _handleExportCsv,
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Section 4: Storage & Updates
          const _SectionTitle('STORAGE & UPDATES'),
          Card(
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
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : FilledButton.tonal(
                          onPressed: _handleCheckForUpdates,
                          child: const Text('Check'),
                        ),
                  onTap: settings.checkingUpdates ? null : _handleCheckForUpdates,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
        ),
      ),
    );
  }
}
