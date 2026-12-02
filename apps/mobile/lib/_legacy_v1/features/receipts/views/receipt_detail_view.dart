// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/money_format.dart';
import '../../accounts/controllers/accounts_controller.dart';
import '../../accounts/views/widgets/account_picker_sheet.dart';
import '../../categories/controllers/categories_controller.dart';
import '../../categories/models/category_model.dart';
import '../../categories/views/widgets/category_picker_sheet.dart';
import '../../notifications/controllers/notification_inbox_controller.dart';
import '../../notifications/models/captured_notification.dart';
import '../../settings/controllers/settings_controller.dart';
import '../controllers/receipt_detail_controller.dart';
import '../models/item_model.dart';
import '../models/receipt_model.dart';
import 'widgets/add_edit_item_dialog.dart';
import 'widgets/currency_override_dialog.dart';
import 'widgets/payer_picker_sheet.dart';
import 'widgets/receipt_image_preview.dart';
import 'widgets/receipt_item_card.dart';
import 'widgets/receipt_split_summary_card.dart';
import 'widgets/reconcile_payment_sheet.dart';
import 'widgets/scan_receipt_flow.dart';
import 'widgets/tag_item_sheet.dart';

class ReceiptDetailView extends ConsumerStatefulWidget {
  final Receipt receipt;
  final String? initialParseError;

  const ReceiptDetailView({
    super.key,
    required this.receipt,
    this.initialParseError,
  });

  @override
  ConsumerState<ReceiptDetailView> createState() => _ReceiptDetailViewState();
}

class _ReceiptDetailViewState extends ConsumerState<ReceiptDetailView> {
  bool _showImage = true;
  bool _splitExpanded = false;
  String? _parseError;

  @override
  void initState() {
    super.initState();
    _parseError = widget.initialParseError;
  }

  Receipt get receipt => widget.receipt;

  Future<void> _resendToGemini(
    BuildContext context,
    Receipt current, {
    required int existingItemCount,
  }) async {
    if (existingItemCount > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Resend to Gemini?'),
          content: Text(
            'This will re-read the receipt photo with Gemini (up to 3 models) '
            'and replace the existing $existingItemCount '
            '${existingItemCount == 1 ? 'item' : 'items'}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogCtx, true),
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: const Text('Resend'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }

    final error = await resendReceiptToGemini(context, ref, receipt: current);
    if (!mounted) return;
    setState(() => _parseError = error);
  }

  Future<void> _editStoreName(BuildContext context, Receipt current) async {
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

  Future<void> _editReceiptDate(BuildContext context, Receipt current) async {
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

  Future<void> _editCategory(BuildContext context, Receipt current) async {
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
    Receipt current, {
    required bool isAlreadyLinked,
  }) async {
    final selected = await showAccountPickerSheet(
      context,
      selectedAccountId: current.accountId,
      allowClear: true,
      title: 'Paid With Card / Wallet',
    );
    if (selected == null) return;
    final nextAccountId = selected.isEmpty ? null : selected;
    await ref
        .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
        .setAccount(current, nextAccountId);

    // If the user just assigned a card/wallet on an unlinked receipt and a
    // matching Google Wallet / card notification exists, offer to reconcile
    // immediately so the card is never double-charged.
    if (!isAlreadyLinked && nextAccountId != null && context.mounted) {
      final matches = await ref
          .read(notificationInboxControllerProvider.notifier)
          .findMatchingTransactionsForReceiptModel(current);
      if (matches.isEmpty || !context.mounted) return;
      final best = matches.firstWhere(
        (tx) => tx.accountId == nextAccountId,
        orElse: () => matches.first,
      );
      final sourceLabel = SupportedFinanceApp.displayNameForPackage(
        best.notificationPackage,
      );
      final shouldLink = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          icon: Icon(
            Icons.link_rounded,
            color: Theme.of(dialogCtx).colorScheme.primary,
          ),
          title: const Text('Reconcile Matching Payment?'),
          content: Text(
            'Found a $sourceLabel payment for "${best.title}" '
            '(${formatMoney(best.amount, best.currency)}). Link it to this '
            'receipt so your card is only deducted once for the full receipt total?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Not Now'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogCtx, true),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Link Payment'),
            ),
          ],
        ),
      );
      if (shouldLink == true && context.mounted) {
        await ref
            .read(notificationInboxControllerProvider.notifier)
            .linkTransactionToReceipt(tx: best, receipt: current);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Reconciled with "${best.title}" payment')),
          );
        }
      }
    }
  }

  Future<void> _editPaidBy(BuildContext context, Receipt current) async {
    final selected = await showPayerPickerSheet(
      context,
      selectedPersonId: current.paidByPersonId,
    );
    if (selected == null) return;
    await ref
        .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
        .setPaidBy(current, selected);
  }

  Future<void> _confirmDeleteReceipt(
    BuildContext context,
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Deleted "${current.store}"')));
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
    String currency, {
    Item? existingItem,
  }) {
    final ctrl = ref.read(
      receiptDetailControllerProvider(receipt.receiptId).notifier,
    );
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

  Future<void> _confirmDeleteItem(BuildContext context, Item item) async {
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
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(
      receiptDetailControllerProvider(receipt.receiptId),
    );
    final defaultCurrency = ref.watch(currencyProvider);
    final theme = Theme.of(context);

    final currentReceipt = detailAsync.asData?.value?.receipt ?? receipt;
    final isOverridden =
        currentReceipt.currency != null && currentReceipt.currency!.isNotEmpty;
    final activeCurrency = isOverridden
        ? currentReceipt.currency!
        : defaultCurrency;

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
              onTap: () => _editReceiptDate(context, currentReceipt),
              borderRadius: BorderRadius.circular(6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      (currentReceipt.date.hour == 0 &&
                              currentReceipt.date.minute == 0)
                          ? DateFormat.yMMMd().format(currentReceipt.date)
                          : DateFormat.yMMMd().add_jm().format(
                              currentReceipt.date,
                            ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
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
                _editCurrency(context, currentReceipt, defaultCurrency),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit Store Name',
            onPressed: () => _editStoreName(context, currentReceipt),
          ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            onSelected: (choice) {
              if (choice == 'paid_by') {
                _editPaidBy(context, currentReceipt);
              } else if (choice == 'delete') {
                _confirmDeleteReceipt(context, currentReceipt);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'paid_by',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    currentReceipt.isPaidBySelf
                        ? Icons.person_outline
                        : Icons.person,
                    size: 20,
                  ),
                  title: Text(
                    currentReceipt.isPaidBySelf
                        ? 'Paid by someone else...'
                        : 'Change payer...',
                  ),
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    'Delete Receipt',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: detailAsync.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading receipt: $err')),
        data: (detail) {
          if (detail == null) {
            return const Center(child: Text('Receipt not found.'));
          }

          final orderedItems = detail.orderedItems;
          final hasBothGroups =
              detail.untaggedCount > 0 && detail.taggedCount > 0;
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
          final linkedTx = ref
              .watch(linkedTransactionForReceiptProvider(receipt.receiptId))
              .asData
              ?.value;
          final matchingTxs =
              ref
                  .watch(
                    matchingTransactionsForReceiptProvider(receipt.receiptId),
                  )
                  .asData
                  ?.value ??
              const [];
          final hasImage =
              detail.receipt.receiptImg != null &&
              detail.receipt.receiptImg!.isNotEmpty;

          return Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    // Collapsible Receipt Header: scrolls away cleanly as you
                    // browse items so maximum screen space is dedicated to items.
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (hasImage)
                            ReceiptImagePreview(
                              imagePath: detail.receipt.receiptImg!,
                              storeName: detail.receipt.store,
                              isExpanded: _showImage,
                              onExpandedChanged: (visible) =>
                                  setState(() => _showImage = visible),
                            ),

                          if (hasImage && _parseError != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.errorContainer
                                      .withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: theme.colorScheme.error.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          size: 20,
                                          color: theme
                                              .colorScheme
                                              .onErrorContainer,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Gemini couldn\'t read this receipt',
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: theme
                                                          .colorScheme
                                                          .onErrorContainer,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                _parseError!,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: theme
                                                          .colorScheme
                                                          .onErrorContainer,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          icon: Icon(
                                            Icons.close,
                                            size: 18,
                                            color: theme
                                                .colorScheme
                                                .onErrorContainer,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          tooltip: 'Dismiss',
                                          onPressed: () => setState(
                                            () => _parseError = null,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        onPressed: () => _resendToGemini(
                                          context,
                                          detail.receipt,
                                          existingItemCount:
                                              detail.items.length,
                                        ),
                                        icon: const Icon(
                                          Icons.auto_awesome_outlined,
                                          size: 16,
                                        ),
                                        label: const Text('Resend to Gemini'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                          // Metadata Chips (Category + Paid By + Paid With Wallet)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ActionChip(
                                  avatar: Icon(
                                    currentCategory?.icon ??
                                        Icons.label_outline,
                                    size: 16,
                                    color:
                                        currentCategory?.color ??
                                        theme.colorScheme.onSurfaceVariant,
                                  ),
                                  label: Text(
                                    currentCategory?.name ?? 'Add Category',
                                  ),
                                  backgroundColor: currentCategory?.color
                                      .withValues(alpha: 0.12),
                                  side: currentCategory != null
                                      ? BorderSide(
                                          color: currentCategory.color
                                              .withValues(alpha: 0.35),
                                        )
                                      : null,
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      _editCategory(context, detail.receipt),
                                ),
                                if (!detail.receipt.isPaidBySelf)
                                  ActionChip(
                                    avatar: Icon(
                                      Icons.person,
                                      size: 16,
                                      color: Colors.amber.shade800,
                                    ),
                                    label: Text(
                                      'Paid by ${payerDisplayName(detail.receipt.paidByPersonId, detail.peopleMap)}',
                                    ),
                                    backgroundColor: Colors.amber.withValues(
                                      alpha: 0.16,
                                    ),
                                    side: BorderSide(
                                      color: Colors.amber.shade700.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () =>
                                        _editPaidBy(context, detail.receipt),
                                  ),
                                if (detail.receipt.isPaidBySelf) ...[
                                  ActionChip(
                                    avatar: Icon(
                                      currentAccount?.icon ??
                                          Icons.credit_card_outlined,
                                      size: 16,
                                      color:
                                          currentAccount?.color ??
                                          (detail.items.isNotEmpty
                                              ? Colors.amber.shade700
                                              : theme
                                                    .colorScheme
                                                    .onSurfaceVariant),
                                    ),
                                    label: Text(
                                      currentAccount?.name ?? 'Paid With',
                                    ),
                                    backgroundColor: currentAccount != null
                                        ? currentAccount.color.withValues(
                                            alpha: 0.12,
                                          )
                                        : (detail.items.isNotEmpty
                                              ? Colors.amber.withValues(
                                                  alpha: 0.12,
                                                )
                                              : null),
                                    side: currentAccount != null
                                        ? BorderSide(
                                            color: currentAccount.color
                                                .withValues(alpha: 0.35),
                                          )
                                        : (detail.items.isNotEmpty
                                              ? BorderSide(
                                                  color: Colors.amber.shade700
                                                      .withValues(alpha: 0.45),
                                                )
                                              : null),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => _editAccount(
                                      context,
                                      detail.receipt,
                                      isAlreadyLinked: linkedTx != null,
                                    ),
                                  ),
                                  ActionChip(
                                    avatar: Icon(
                                      linkedTx != null
                                          ? Icons.verified_outlined
                                          : Icons.link_rounded,
                                      size: 16,
                                      color: linkedTx != null
                                          ? Colors.green.shade600
                                          : (matchingTxs.isNotEmpty
                                                ? theme.colorScheme.primary
                                                : theme
                                                      .colorScheme
                                                      .onSurfaceVariant),
                                    ),
                                    label: Text(
                                      linkedTx != null
                                          ? 'Linked · ${SupportedFinanceApp.displayNameForPackage(linkedTx.notificationPackage)}'
                                          : (matchingTxs.isNotEmpty
                                                ? 'Link Payment (${matchingTxs.length})'
                                                : 'Link Payment'),
                                    ),
                                    backgroundColor: linkedTx != null
                                        ? Colors.green.withValues(alpha: 0.12)
                                        : (matchingTxs.isNotEmpty
                                              ? theme.colorScheme.primary
                                                    .withValues(alpha: 0.12)
                                              : null),
                                    side: linkedTx != null
                                        ? BorderSide(
                                            color: Colors.green.withValues(
                                              alpha: 0.4,
                                            ),
                                          )
                                        : (matchingTxs.isNotEmpty
                                              ? BorderSide(
                                                  color: theme
                                                      .colorScheme
                                                      .primary
                                                      .withValues(alpha: 0.4),
                                                )
                                              : null),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => showReconcilePaymentSheet(
                                      context,
                                      receipt: detail.receipt,
                                      receiptTotal: detail.total,
                                      currency: activeCurrency,
                                    ),
                                  ),
                                ],
                                if (hasImage)
                                  ActionChip(
                                    avatar: Icon(
                                      Icons.auto_awesome_outlined,
                                      size: 16,
                                      color: theme.colorScheme.primary,
                                    ),
                                    label: const Text('Resend to Gemini'),
                                    backgroundColor: theme.colorScheme.primary
                                        .withValues(alpha: 0.10),
                                    side: BorderSide(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.32),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => _resendToGemini(
                                      context,
                                      detail.receipt,
                                      existingItemCount: detail.items.length,
                                    ),
                                  ),
                              ],
                            ),
                          ),

                          if (detail.receipt.isPaidBySelf &&
                              linkedTx == null &&
                              matchingTxs.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer
                                      .withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.link_rounded,
                                      size: 20,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Matches ${SupportedFinanceApp.displayNameForPackage(matchingTxs.first.notificationPackage)} payment (${formatMoney(matchingTxs.first.amount, matchingTxs.first.currency)})',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelLarge
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          Text(
                                            'Link so your card is only deducted once',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton.tonal(
                                      style: FilledButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                      ),
                                      onPressed: () =>
                                          showReconcilePaymentSheet(
                                            context,
                                            receipt: detail.receipt,
                                            receiptTotal: detail.total,
                                            currency: activeCurrency,
                                          ),
                                      child: const Text('Reconcile'),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                          // Collapsible Per-Receipt Split Summary + Copy Split
                          ReceiptSplitSummaryCard(
                            detail: detail,
                            currency: activeCurrency,
                            isExpanded: _splitExpanded,
                            onExpandedChanged: (expanded) =>
                                setState(() => _splitExpanded = expanded),
                          ),
                        ],
                      ),
                    ),

                    // Pinned Items Header + Progress Bar (stays sticky while
                    // everything above minimizes/scrolls out of the way).
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _PinnedItemsHeaderDelegate(
                        itemCount: detail.items.length,
                        untaggedCount: detail.untaggedCount,
                        progress: progress,
                        hasImage: hasImage,
                        onOpenReceiptImage: hasImage
                            ? () => ReceiptImagePreview.openFullscreen(
                                context,
                                imagePath: detail.receipt.receiptImg!,
                                storeName: detail.receipt.store,
                              )
                            : null,
                        onTagAll: () => _openBulkTagSheet(
                          context,
                          detail.items,
                          activeCurrency,
                        ),
                      ),
                    ),

                    // Items List (Untagged always pinned to top)
                    if (orderedItems.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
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
                                  hasImage
                                      ? 'Resend this photo to Gemini or tap "Add Item" below.'
                                      : 'Tap "Add Item" below to create items.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall,
                                ),
                                if (hasImage) ...[
                                  const SizedBox(height: 16),
                                  FilledButton.tonalIcon(
                                    onPressed: () => _resendToGemini(
                                      context,
                                      detail.receipt,
                                      existingItemCount: detail.items.length,
                                    ),
                                    icon: const Icon(
                                      Icons.auto_awesome_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Resend to Gemini'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final item = orderedItems[index];
                            final showTaggedHeader =
                                hasBothGroups && index == detail.untaggedCount;

                            return Column(
                              key: ValueKey(item.itemId),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (showTaggedHeader)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      4,
                                      10,
                                      4,
                                      8,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.check_circle_outline,
                                          size: 14,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'TAGGED (${detail.taggedCount})',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 0.8,
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Divider(
                                            height: 1,
                                            color: theme
                                                .colorScheme
                                                .outlineVariant
                                                .withValues(alpha: 0.6),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                Padding(
                                  padding: EdgeInsets.only(
                                    bottom: index < orderedItems.length - 1
                                        ? 8
                                        : 0,
                                  ),
                                  child: ReceiptItemCard(
                                    item: item,
                                    peopleMap: detail.peopleMap,
                                    currency: activeCurrency,
                                    onTag: () => _openTagSheet(
                                      context,
                                      item,
                                      activeCurrency,
                                    ),
                                    onEdit: () => _openAddOrEditItem(
                                      context,
                                      activeCurrency,
                                      existingItem: item,
                                    ),
                                    onDelete: () =>
                                        _confirmDeleteItem(context, item),
                                  ),
                                ),
                              ],
                            );
                          }, childCount: orderedItems.length),
                        ),
                      ),
                  ],
                ),
              ),

              // Bottom Summary Bar (HyperOS 4 glass footer, overflow-proof)
              SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: HyperTokens.frostedFill(theme.brightness),
                    border: Border(
                      top: BorderSide(
                        color: HyperTokens.glassBorder(theme.brightness),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              detail.receipt.isPaidBySelf &&
                                      currentAccount != null
                                  ? 'Total (${detail.items.length} ${detail.items.length == 1 ? "item" : "items"}) · ${currentAccount.name}'
                                  : 'Total (${detail.items.length} ${detail.items.length == 1 ? "item" : "items"})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                formatMoney(detail.total, activeCurrency),
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: theme.colorScheme.primary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: () =>
                            _openAddOrEditItem(context, activeCurrency),
                        icon: const Icon(Icons.add_rounded),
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

/// Sticky items bar that stays pinned beneath the AppBar once the receipt photo,
/// metadata chips, and split summary scroll away.
class _PinnedItemsHeaderDelegate extends SliverPersistentHeaderDelegate {
  final int itemCount;
  final int untaggedCount;
  final double progress;
  final bool hasImage;
  final VoidCallback? onOpenReceiptImage;
  final VoidCallback onTagAll;

  const _PinnedItemsHeaderDelegate({
    required this.itemCount,
    required this.untaggedCount,
    required this.progress,
    required this.hasImage,
    required this.onOpenReceiptImage,
    required this.onTagAll,
  });

  double get _height => itemCount > 0 ? 74.0 : 58.0;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isPinned = shrinkOffset > 0 || overlapsContent;

    return Material(
      color: isPinned
          ? theme.colorScheme.surfaceContainerLow
          : theme.scaffoldBackgroundColor,
      elevation: isPinned ? 1.5 : 0,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Items ($itemCount)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (hasImage && isPinned && onOpenReceiptImage != null) ...[
                  IconButton(
                    icon: const Icon(Icons.receipt_outlined, size: 19),
                    tooltip: 'View Receipt Image',
                    visualDensity: VisualDensity.compact,
                    onPressed: onOpenReceiptImage,
                  ),
                  const SizedBox(width: 4),
                ],
                if (untaggedCount > 0) ...[
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: onTagAll,
                    icon: const Icon(Icons.done_all, size: 16),
                    label: Text('Tag All ($untaggedCount)'),
                  ),
                ] else if (itemCount > 0) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '✓ All Tagged',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.green.shade300
                            : Colors.green.shade700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (itemCount > 0) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 4,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  color: untaggedCount == 0
                      ? Colors.green
                      : theme.colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PinnedItemsHeaderDelegate oldDelegate) {
    return oldDelegate.itemCount != itemCount ||
        oldDelegate.untaggedCount != untaggedCount ||
        oldDelegate.progress != progress ||
        oldDelegate.hasImage != hasImage;
  }
}
