import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/money_format.dart';
import '../../settings/controllers/settings_controller.dart';
import '../controllers/receipts_controller.dart';
import 'receipt_detail_view.dart';

enum _ReceiptFilter { all, needsTagging, tagged }

class ReceiptsView extends ConsumerStatefulWidget {
  const ReceiptsView({super.key});

  @override
  ConsumerState<ReceiptsView> createState() => _ReceiptsViewState();
}

class _ReceiptsViewState extends ConsumerState<ReceiptsView> {
  String _searchQuery = '';
  bool _isSearching = false;
  _ReceiptFilter _filter = _ReceiptFilter.all;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _createManualReceipt() async {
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

      if (created != true || !mounted) return;
      final receipt = await ref
          .read(receiptsControllerProvider.notifier)
          .createManualReceipt(
            store: storeController.text,
            date: selectedDate,
          );

      if (mounted) {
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
  Widget build(BuildContext context) {
    final receiptsAsync = ref.watch(receiptsControllerProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search receipts...',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintStyle: TextStyle(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
              )
            : const Text('Receipts'),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            tooltip: _isSearching ? 'Close search' : 'Search receipts',
            onPressed: () {
              setState(() {
                if (_isSearching) {
                  _isSearching = false;
                  _searchQuery = '';
                  _searchController.clear();
                } else {
                  _isSearching = true;
                }
              });
            },
          ),
        ],
      ),
      body: receiptsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading receipts: $err')),
        data: (summaries) {
          if (summaries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 64,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 14),
                    Text('No receipts yet', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                      'Scan a receipt from Home or add one manually.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _createManualReceipt,
                      icon: const Icon(Icons.add),
                      label: const Text('New Manual Receipt'),
                    ),
                  ],
                ),
              ),
            );
          }

          final filtered = summaries.where((s) {
            if (_searchQuery.isNotEmpty &&
                !s.receipt.store.toLowerCase().contains(_searchQuery)) {
              return false;
            }
            switch (_filter) {
              case _ReceiptFilter.all:
                return true;
              case _ReceiptFilter.needsTagging:
                return s.untaggedCount > 0;
              case _ReceiptFilter.tagged:
                return s.isFullyTagged;
            }
          }).toList();

          return Column(
            children: [
              // Filter Chips
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    FilterChip(
                      label: Text('All (${summaries.length})'),
                      selected: _filter == _ReceiptFilter.all,
                      onSelected: (_) => setState(() => _filter = _ReceiptFilter.all),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text(
                        'Needs Tagging (${summaries.where((s) => s.untaggedCount > 0).length})',
                      ),
                      selected: _filter == _ReceiptFilter.needsTagging,
                      onSelected: (_) =>
                          setState(() => _filter = _ReceiptFilter.needsTagging),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text(
                        'Tagged (${summaries.where((s) => s.isFullyTagged).length})',
                      ),
                      selected: _filter == _ReceiptFilter.tagged,
                      onSelected: (_) => setState(() => _filter = _ReceiptFilter.tagged),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'No matching receipts',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () =>
                            ref.read(receiptsControllerProvider.notifier).refresh(),
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final summary = filtered[index];
                            final receipt = summary.receipt;
                            final cur = (receipt.currency?.isNotEmpty == true)
                                ? receipt.currency!
                                : defaultCurrency;

                            return Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          ReceiptDetailView(receipt: receipt),
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 22,
                                        backgroundColor:
                                            theme.colorScheme.primaryContainer,
                                        foregroundColor:
                                            theme.colorScheme.onPrimaryContainer,
                                        child: Icon(
                                          receipt.receiptImg != null
                                              ? Icons.receipt_long
                                              : Icons.edit_note,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              receipt.store,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${DateFormat.yMMMd().format(receipt.date)} • '
                                              '${summary.itemCount} ${summary.itemCount == 1 ? "item" : "items"}',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: theme
                                                    .colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            formatMoney(summary.total, cur),
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: theme.colorScheme.primary,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          if (summary.itemCount > 0)
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: summary.isFullyTagged
                                                    ? Colors.green
                                                        .withValues(alpha: 0.14)
                                                    : Colors.amber
                                                        .withValues(alpha: 0.16),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                summary.isFullyTagged
                                                    ? '✓ Tagged'
                                                    : '${summary.untaggedCount} untagged',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: summary.isFullyTagged
                                                      ? Colors.green.shade600
                                                      : (isDark
                                                          ? Colors.amber.shade300
                                                          : Colors.amber.shade900),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'receipts_fab',
        onPressed: _createManualReceipt,
        icon: const Icon(Icons.add),
        label: const Text('Manual Receipt'),
      ),
    );
  }
}
