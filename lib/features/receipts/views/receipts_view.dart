// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/money_format.dart';
import '../../settings/controllers/settings_controller.dart';
import '../controllers/receipts_controller.dart';
import '../controllers/untagged_items_controller.dart';
import 'receipt_detail_view.dart';
import 'untagged_items_view.dart';
import 'widgets/new_manual_receipt_dialog.dart';
import 'widgets/scan_receipt_flow.dart';

enum _ReceiptFilter { all, needsTagging, tagged }

class ReceiptsView extends ConsumerStatefulWidget {
  final bool showEmbeddedFab;

  const ReceiptsView({super.key, this.showEmbeddedFab = true});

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
    final receipt = await showNewManualReceiptDialog(context);
    if (receipt != null && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ReceiptDetailView(receipt: receipt),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final receiptsAsync = ref.watch(receiptsControllerProvider);
    final untaggedState = ref
        .watch(untaggedItemsControllerProvider)
        .asData
        ?.value;
    final untaggedCount = untaggedState?.totalCount ?? 0;
    final defaultCurrency = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final headerActions = <Widget>[
      if (!_isSearching) ...[
        HyperGlassIconButton(
          tooltip: 'Untagged items',
          icon: Badge(
            isLabelVisible: untaggedCount > 0,
            label: Text(untaggedCount > 99 ? '99+' : '$untaggedCount'),
            child: const Icon(Icons.label_off_outlined, size: 20),
          ),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const UntaggedItemsView(),
              ),
            );
          },
        ),
        const SizedBox(width: 8),
      ],
      Padding(
        padding: const EdgeInsets.only(right: 12),
        child: HyperGlassIconButton(
          tooltip: _isSearching ? 'Close search' : 'Search receipts',
          icon: Icon(
            _isSearching ? Icons.close_rounded : Icons.search_rounded,
            size: 20,
          ),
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
      ),
    ];

    final Widget headerSliver = _isSearching
        ? SliverAppBar(
            pinned: true,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            automaticallyImplyLeading: false,
            title: TextField(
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
              onChanged: (val) =>
                  setState(() => _searchQuery = val.trim().toLowerCase()),
            ),
            actions: headerActions,
          )
        : HyperSliverAppBar(
            title: 'Receipts',
            automaticallyImplyLeading: false,
            collapsedTrailingReserve: 118,
            actions: headerActions,
          );

    return HyperAmbientCanvas(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: receiptsAsync.when(
          loading: () => CustomScrollView(
            slivers: [
              headerSliver,
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
          error: (err, _) => CustomScrollView(
            slivers: [
              headerSliver,
              SliverFillRemaining(
                child: Center(child: Text('Error loading receipts: $err')),
              ),
            ],
          ),
          data: (summaries) {
            if (summaries.isEmpty) {
              return CustomScrollView(
                slivers: [
                  headerSliver,
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 24, 28, 112),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 64,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'No receipts yet',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Scan a receipt with AI or add one manually.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 18),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FilledButton.icon(
                                  onPressed: () => scanReceiptAndOpenDetail(
                                    context,
                                    ref,
                                    ImageSource.gallery,
                                  ),
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                  ),
                                  label: const Text('Add Receipt'),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: () => scanReceiptAndOpenDetail(
                                    context,
                                    ref,
                                    ImageSource.camera,
                                  ),
                                  icon: const Icon(Icons.camera_alt_outlined),
                                  label: const Text('Camera'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _createManualReceipt,
                                  icon: const Icon(Icons.edit_note),
                                  label: const Text('Manual'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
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

            return RefreshIndicator(
              onRefresh: () =>
                  ref.read(receiptsControllerProvider.notifier).refresh(),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  headerSliver,
                  SliverToBoxAdapter(
                    child: Column(
                      children: [
                        if (untaggedCount > 0)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                            child: HyperGlassCard(
                              borderRadius: 20,
                              tintColor: Colors.amber.shade700,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const UntaggedItemsView(),
                                  ),
                                );
                              },
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.label_off_outlined,
                                    size: 20,
                                    color: isDark
                                        ? Colors.amber.shade300
                                        : Colors.amber.shade900,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '$untaggedCount untagged ${untaggedCount == 1 ? "item" : "items"} waiting',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 110,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        untaggedState!.totalAmount.format(
                                          defaultCurrency,
                                        ),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),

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
                                onSelected: (_) => setState(
                                  () => _filter = _ReceiptFilter.all,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilterChip(
                                label: Text(
                                  'Needs Tagging (${summaries.where((s) => s.untaggedCount > 0).length})',
                                ),
                                selected:
                                    _filter == _ReceiptFilter.needsTagging,
                                onSelected: (_) => setState(
                                  () => _filter = _ReceiptFilter.needsTagging,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilterChip(
                                label: Text(
                                  'Tagged (${summaries.where((s) => s.isFullyTagged).length})',
                                ),
                                selected: _filter == _ReceiptFilter.tagged,
                                onSelected: (_) => setState(
                                  () => _filter = _ReceiptFilter.tagged,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                  if (filtered.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          'No matching receipts',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        16,
                        4,
                        16,
                        HyperTokens.floatingNavClearance,
                      ),
                      sliver: SliverList.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final summary = filtered[index];
                          final receipt = summary.receipt;
                          final cur = (receipt.currency?.isNotEmpty == true)
                              ? receipt.currency!
                              : defaultCurrency;

                          return HyperGlassCard(
                            borderRadius: 22,
                            padding: const EdgeInsets.all(14),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      ReceiptDetailView(receipt: receipt),
                                ),
                              );
                            },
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
                                        ? Icons.receipt_long_rounded
                                        : Icons.edit_note_rounded,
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
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      formatMoney(summary.total, cur),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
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
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: summary.isFullyTagged
                                              ? Colors.green.withValues(
                                                  alpha: 0.14,
                                                )
                                              : Colors.amber.withValues(
                                                  alpha: 0.16,
                                                ),
                                          borderRadius: BorderRadius.circular(
                                            HyperTokens.pillRadius,
                                          ),
                                        ),
                                        child: Text(
                                          summary.isFullyTagged
                                              ? '✓ Tagged'
                                              : '${summary.untaggedCount} untagged',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: summary.isFullyTagged
                                                ? (isDark
                                                      ? const Color(0xFF34D399)
                                                      : Colors.green.shade700)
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
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        floatingActionButton: widget.showEmbeddedFab
            ? SpeedDial(
                heroTag: 'receipts_fab',
                icon: Icons.add,
                activeIcon: Icons.close,
                spacing: 12,
                overlayColor: Colors.black,
                overlayOpacity: 0.45,
                children: [
                  SpeedDialChild(
                    child: const Icon(Icons.photo_library_outlined),
                    backgroundColor: theme.colorScheme.primaryContainer,
                    foregroundColor: theme.colorScheme.onPrimaryContainer,
                    label: 'Add Receipt',
                    onTap: () => scanReceiptAndOpenDetail(
                      context,
                      ref,
                      ImageSource.gallery,
                    ),
                  ),
                  SpeedDialChild(
                    child: const Icon(Icons.camera_alt_outlined),
                    backgroundColor: theme.colorScheme.secondaryContainer,
                    foregroundColor: theme.colorScheme.onSecondaryContainer,
                    label: 'Take Photo',
                    onTap: () => scanReceiptAndOpenDetail(
                      context,
                      ref,
                      ImageSource.camera,
                    ),
                  ),
                  SpeedDialChild(
                    child: const Icon(Icons.edit_note),
                    backgroundColor: theme.colorScheme.tertiaryContainer,
                    foregroundColor: theme.colorScheme.onTertiaryContainer,
                    label: 'Manual Receipt',
                    onTap: _createManualReceipt,
                  ),
                ],
              )
            : null,
      ),
    );
  }
}
