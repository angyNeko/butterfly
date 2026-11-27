import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/money_format.dart';
import '../../accounts/controllers/accounts_controller.dart';
import '../../accounts/views/widgets/account_picker_sheet.dart';
import '../../categories/controllers/categories_controller.dart';
import '../../categories/models/category_model.dart';
import '../../categories/views/widgets/category_picker_sheet.dart';
import '../../settings/controllers/settings_controller.dart';
import '../controllers/receipt_detail_controller.dart';
import '../models/item_model.dart';
import '../models/receipt_model.dart';
import 'widgets/add_edit_item_dialog.dart';
import 'widgets/currency_override_dialog.dart';
import 'widgets/receipt_image_preview.dart';
import 'widgets/receipt_item_card.dart';
import 'widgets/tag_item_sheet.dart';

class ReceiptDetailView extends ConsumerWidget {
  final Receipt receipt;

  const ReceiptDetailView({super.key, required this.receipt});

  Future<void> _editStoreName(
    BuildContext context,
    WidgetRef ref,
    Receipt current,
  ) async {
    final controller = TextEditingController(text: current.store);
    try {
      final newStore = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Edit Store Name'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Store Name'),
            onSubmitted: (val) => Navigator.pop(context, val.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        ),
      );

      if (newStore != null && newStore.isNotEmpty) {
        await ref
            .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
            .renameStore(current, newStore);
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _editReceiptDate(
    BuildContext context,
    WidgetRef ref,
    Receipt current,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current.date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    await ref
        .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
        .updateDate(current, picked);
  }

  Future<void> _editCurrency(
    BuildContext context,
    WidgetRef ref,
    Receipt current,
    String defaultCurrency,
  ) async {
    final selected = await showReceiptCurrencyDialog(
      context,
      currentOverride: current.currency,
      defaultCurrency: defaultCurrency,
    );
    if (selected == null) return;
    await ref
        .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
        .setCurrency(current, selected.isEmpty ? null : selected);
  }

  Future<void> _editCategory(
    BuildContext context,
    WidgetRef ref,
    Receipt current,
  ) async {
    final selected = await showCategoryPickerSheet(
      context,
      filterType: CategoryType.expense,
      selectedCategoryId: current.categoryId,
      allowClear: true,
      title: 'Receipt Category',
    );
    if (selected == null) return;
    await ref
        .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
        .setCategory(current, selected.isEmpty ? null : selected);
  }

  Future<void> _editAccount(
    BuildContext context,
    WidgetRef ref,
    Receipt current,
  ) async {
    final selected = await showAccountPickerSheet(
      context,
      selectedAccountId: current.accountId,
      allowClear: true,
      title: 'Paid With Wallet',
    );
    if (selected == null) return;
    await ref
        .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
        .setAccount(current, selected.isEmpty ? null : selected);
  }

  Future<void> _confirmDeleteReceipt(
    BuildContext context,
    WidgetRef ref,
    Receipt current,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Receipt?'),
        content: Text(
          'Are you sure you want to delete "${current.store}" and all its items?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref
          .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
          .deleteReceipt();
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Deleted "${current.store}"')),
        );
      }
    }
  }

  void _openTagSheet(BuildContext context, Item item, String currency) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => TagItemSheet(item: item, currency: currency),
    );
  }

  void _openBulkTagSheet(
    BuildContext context,
    WidgetRef ref,
    List<Item> items,
    String currency,
  ) {
    final untagged = items.where((i) => i.assignedPersonIds.isEmpty).toList();
    if (untagged.isEmpty) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => TagItemSheet.bulk(
        bulkItems: untagged,
        currency: currency,
        onBulkSave: (personIds, splitEqually) => ref
            .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
            .tagAllUntagged(
              items,
              assignedPersonIds: personIds,
              splitEqually: splitEqually,
            ),
      ),
    );
  }

  void _openAddOrEditItem(
    BuildContext context,
    WidgetRef ref,
    String currency, {
    Item? existingItem,
  }) {
    final ctrl = ref.read(receiptDetailControllerProvider(receipt.receiptId).notifier);
    showDialog(
      context: context,
      builder: (context) => AddOrEditItemDialog(
        existingItem: existingItem,
        currency: currency,
        onSubmit: (name, price, qty) async {
          if (existingItem != null) {
            await ctrl.updateItem(existingItem, name: name, price: price);
          } else {
            await ctrl.addItems(name: name, price: price, qty: qty);
          }
        },
      ),
    );
  }

  Future<void> _confirmDeleteItem(
    BuildContext context,
    WidgetRef ref,
    Item item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Item?'),
        content: Text('Remove "${item.itemName}" from this receipt?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref
          .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
          .deleteItem(item.itemId);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(receiptDetailControllerProvider(receipt.receiptId));
    final defaultCurrency = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final currentReceipt = detailAsync.asData?.value?.receipt ?? receipt;
    final isOverridden =
        currentReceipt.currency != null && currentReceipt.currency!.isNotEmpty;
    final activeCurrency =
        isOverridden ? currentReceipt.currency! : defaultCurrency;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              currentReceipt.store,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              overflow: TextOverflow.ellipsis,
            ),
            InkWell(
              onTap: () => _editReceiptDate(context, ref, currentReceipt),
              borderRadius: BorderRadius.circular(6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    DateFormat.yMMMd().add_jm().format(currentReceipt.date),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.calendar_today,
                    size: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  if (isOverridden) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        activeCurrency,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(isOverridden ? Icons.paid : Icons.payments_outlined),
            tooltip:
                'Currency: $activeCurrency ${isOverridden ? "(Custom)" : "(Default)"}',
            onPressed: () =>
                _editCurrency(context, ref, currentReceipt, defaultCurrency),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit Store Name',
            onPressed: () => _editStoreName(context, ref, currentReceipt),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Delete Receipt',
            onPressed: () => _confirmDeleteReceipt(context, ref, currentReceipt),
          ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading receipt: $err')),
        data: (detail) {
          if (detail == null) {
            return const Center(child: Text('Receipt not found.'));
          }

          final progress = detail.items.isEmpty
              ? 1.0
              : detail.taggedCount / detail.items.length;
          final categoriesMap =
              ref.watch(categoriesMapProvider).asData?.value ?? const {};
          final currentCategory = detail.receipt.categoryId != null
              ? categoriesMap[detail.receipt.categoryId]
              : null;
          final accountsMap =
              ref.watch(accountsMapProvider).asData?.value ?? const {};
          final currentAccount = detail.receipt.accountId != null
              ? accountsMap[detail.receipt.accountId]
              : null;

          return Column(
            children: [
              if (detail.receipt.receiptImg != null &&
                  detail.receipt.receiptImg!.isNotEmpty)
                ReceiptImagePreview(
                  imagePath: detail.receipt.receiptImg!,
                  storeName: detail.receipt.store,
                ),

              // Metadata Chips (Category + Paid With Wallet)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        avatar: Icon(
                          currentCategory?.icon ?? Icons.label_outline,
                          size: 16,
                          color: currentCategory?.color ??
                              theme.colorScheme.onSurfaceVariant,
                        ),
                        label: Text(currentCategory?.name ?? 'Add Category'),
                        backgroundColor:
                            currentCategory?.color.withValues(alpha: 0.12),
                        side: currentCategory != null
                            ? BorderSide(
                                color: currentCategory.color
                                    .withValues(alpha: 0.35),
                              )
                            : null,
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            _editCategory(context, ref, detail.receipt),
                      ),
                      ActionChip(
                        avatar: Icon(
                          currentAccount?.icon ??
                              Icons.account_balance_wallet_outlined,
                          size: 16,
                          color: currentAccount?.color ??
                              theme.colorScheme.onSurfaceVariant,
                        ),
                        label: Text(currentAccount?.name ?? 'Paid With'),
                        backgroundColor:
                            currentAccount?.color.withValues(alpha: 0.12),
                        side: currentAccount != null
                            ? BorderSide(
                                color: currentAccount.color
                                    .withValues(alpha: 0.35),
                              )
                            : null,
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            _editAccount(context, ref, detail.receipt),
                      ),
                    ],
                  ),
                ),
              ),

              // Items Header + Quick Tag All
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Row(
                  children: [
                    Text(
                      'Items (${detail.items.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    if (detail.untaggedCount > 0) ...[
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () => _openBulkTagSheet(
                          context,
                          ref,
                          detail.items,
                          activeCurrency,
                        ),
                        icon: const Icon(Icons.done_all, size: 16),
                        label: Text('Tag All (${detail.untaggedCount})'),
                      ),
                    ] else if (detail.items.isNotEmpty) ...[
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '✓ All Tagged',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.green.shade300 : Colors.green.shade700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (detail.items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                      color: detail.untaggedCount == 0
                          ? Colors.green
                          : theme.colorScheme.primary,
                    ),
                  ),
                ),

              // Items List
              Expanded(
                child: detail.items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 64,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No items in this receipt.',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Tap "Add Item" below to create items.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: detail.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = detail.items[index];
                          return ReceiptItemCard(
                            item: item,
                            peopleMap: detail.peopleMap,
                            currency: activeCurrency,
                            onTag: () => _openTagSheet(context, item, activeCurrency),
                            onEdit: () => _openAddOrEditItem(
                              context,
                              ref,
                              activeCurrency,
                              existingItem: item,
                            ),
                            onDelete: () => _confirmDeleteItem(context, ref, item),
                          );
                        },
                      ),
              ),

              // Bottom Summary Bar
              SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainer,
                    border: Border(
                      top: BorderSide(
                        color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total (${detail.items.length} ${detail.items.length == 1 ? "item" : "items"})',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            formatMoney(detail.total, activeCurrency),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.primary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed: () =>
                            _openAddOrEditItem(context, ref, activeCurrency),
                        icon: const Icon(Icons.add),
                        label: const Text('Add Item'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
