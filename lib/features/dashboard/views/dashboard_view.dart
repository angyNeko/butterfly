import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../core/views/main_view.dart';
import '../../people/views/people_view.dart';
import '../../people/views/widgets/add_person_dialog.dart';
import '../../receipts/controllers/receipts_controller.dart';
import '../../receipts/views/receipt_detail_view.dart';
import '../../settings/controllers/settings_controller.dart';
import '../../settings/views/settings_view.dart';
import '../controllers/dashboard_controller.dart';
import 'widgets/grand_total_card.dart';
import 'widgets/person_balance_card.dart';
import 'widgets/recent_receipt_tile.dart';

class DashboardView extends ConsumerWidget {
  const DashboardView({super.key});

  Future<void> _scanReceipt(
    BuildContext context,
    WidgetRef ref,
    ImageSource source,
  ) async {
    final controller = ref.read(dashboardControllerProvider.notifier);
    final apiKey = await controller.getGeminiApiKey();

    if (apiKey.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Please set your Gemini API key in Settings first'),
            action: SnackBarAction(
              label: 'Settings',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsView()),
                );
              },
            ),
          ),
        );
      }
      return;
    }

    final pickedFile = await ImagePicker().pickImage(source: source);
    if (pickedFile == null || !context.mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 20),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scanning receipt...',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Gemini Vision is reading line items',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final outcome = await controller.importAndParseReceipt(
        pickedFile.path,
        apiKey,
      );

      if (!context.mounted) return;
      Navigator.pop(context); // Dismiss loading dialog
      if (outcome.parseNote != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Receipt saved! (Note: ${outcome.parseNote})')),
        );
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ReceiptDetailView(receipt: outcome.receipt),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.pop(context);
      final errorMsg = e.toString().replaceAll('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Scan failed: $errorMsg')),
      );
    }
  }

  Future<void> _createManualReceipt(BuildContext context, WidgetRef ref) async {
    final storeController = TextEditingController();
    DateTime selectedDate = DateTime.now();

    try {
      final created = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('New Manual Receipt'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: storeController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Store or Place',
                    hintText: 'e.g. Jollibee, Grab, Dinner',
                    prefixIcon: Icon(Icons.storefront_outlined),
                  ),
                  onSubmitted: (_) {
                    if (storeController.text.trim().isNotEmpty) {
                      Navigator.pop(context, true);
                    }
                  },
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_outlined, size: 20),
                  title: Text(DateFormat.yMMMd().format(selectedDate)),
                  trailing: const Text('Change'),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: selectedDate,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setDialogState(() => selectedDate = picked);
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (storeController.text.trim().isEmpty) return;
                  Navigator.pop(context, true);
                },
                child: const Text('Create'),
              ),
            ],
          ),
        ),
      );

      if (created != true || !context.mounted) return;
      final receipt = await ref
          .read(receiptsControllerProvider.notifier)
          .createManualReceipt(
            store: storeController.text,
            date: selectedDate,
          );

      if (context.mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ReceiptDetailView(receipt: receipt),
          ),
        );
      }
    } finally {
      storeController.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(dashboardControllerProvider);
    final cur = ref.watch(currencyProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Butterfly'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsView()),
              );
            },
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading dashboard: $err')),
        data: (summary) => RefreshIndicator(
          onRefresh: () =>
              ref.read(dashboardControllerProvider.notifier).refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              // 1. Hero Total Card
              GrandTotalCard(
                total: summary.grandTotal,
                myShare: summary.myShare,
                currency: cur,
                peopleCount: summary.people.length,
                receiptsCount: summary.recentReceipts.length,
                untaggedCount: summary.untaggedCount,
                onUntaggedTap: () =>
                    ref.read(navigationTabProvider.notifier).selectTab(3),
              ),

              // 2. People Balances Section
              _SectionHeader(
                title: 'People Balances',
                onViewAll: () =>
                    ref.read(navigationTabProvider.notifier).selectTab(2),
              ),
              if (summary.people.isEmpty)
                _EmptyCard(
                  icon: Icons.person_add_outlined,
                  title: 'No people added yet',
                  subtitle: 'Add friends or housemates to start splitting bills',
                  action: FilledButton.tonalIcon(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => const AddPersonDialog(),
                      );
                    },
                    icon: const Icon(Icons.person_add, size: 18),
                    label: const Text('Add Person'),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12.0,
                      mainAxisSpacing: 12.0,
                      childAspectRatio: 1.08,
                    ),
                    itemCount:
                        summary.people.length > 4 ? 4 : summary.people.length,
                    itemBuilder: (context, index) {
                      final person = summary.people[index];
                      return PersonBalanceCard(
                        person: person,
                        total: summary.balanceFor(person.personId),
                        unpaidItemCount:
                            summary.unpaidItemCountFor(person.personId),
                        currency: cur,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  PeopleView(initialPersonId: person.personId),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),

              const SizedBox(height: 18),

              // 3. Recent Receipts Section
              _SectionHeader(
                title: 'Recent Receipts',
                onViewAll: () =>
                    ref.read(navigationTabProvider.notifier).selectTab(1),
              ),
              if (summary.recentReceipts.isEmpty)
                const _EmptyCard(
                  icon: Icons.receipt_long_outlined,
                  title: 'No receipts yet',
                  subtitle: 'Scan a receipt or create one manually using + below',
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: summary.recentReceipts.length > 5
                      ? 5
                      : summary.recentReceipts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final receipt = summary.recentReceipts[index];
                    return RecentReceiptTile(
                      receipt: receipt,
                      total: summary.totalForReceipt(receipt.receiptId),
                      itemCount: summary.itemCountForReceipt(receipt.receiptId),
                      untaggedCount:
                          summary.untaggedCountForReceipt(receipt.receiptId),
                      defaultCurrency: cur,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                ReceiptDetailView(receipt: receipt),
                          ),
                        );
                      },
                    );
                  },
                ),
            ],
          ),
        ),
      ),
      floatingActionButton: SpeedDial(
        heroTag: 'dashboard_fab',
        icon: Icons.add,
        activeIcon: Icons.close,
        spacing: 12,
        overlayColor: Colors.black,
        overlayOpacity: 0.45,
        children: [
          SpeedDialChild(
            child: const Icon(Icons.camera_alt_outlined),
            backgroundColor: theme.colorScheme.primaryContainer,
            foregroundColor: theme.colorScheme.onPrimaryContainer,
            label: 'Scan Receipt',
            onTap: () => _scanReceipt(context, ref, ImageSource.camera),
          ),
          SpeedDialChild(
            child: const Icon(Icons.photo_library_outlined),
            backgroundColor: theme.colorScheme.secondaryContainer,
            foregroundColor: theme.colorScheme.onSecondaryContainer,
            label: 'Upload from Gallery',
            onTap: () => _scanReceipt(context, ref, ImageSource.gallery),
          ),
          SpeedDialChild(
            child: const Icon(Icons.edit_note),
            backgroundColor: theme.colorScheme.tertiaryContainer,
            foregroundColor: theme.colorScheme.onTertiaryContainer,
            label: 'Manual Receipt',
            onTap: () => _createManualReceipt(context, ref),
          ),
          SpeedDialChild(
            child: const Icon(Icons.person_add_outlined),
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            foregroundColor: theme.colorScheme.onSurface,
            label: 'Add Person',
            onTap: () {
              showDialog(
                context: context,
                builder: (context) => const AddPersonDialog(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback onViewAll;

  const _SectionHeader({required this.title, required this.onViewAll});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          TextButton(
            onPressed: onViewAll,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('View All'),
                SizedBox(width: 2),
                Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const _EmptyCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Icon(icon, size: 38, color: theme.colorScheme.outline),
              const SizedBox(height: 10),
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: 14),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
