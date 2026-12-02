// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/money_format.dart';
import '../../accounts/controllers/accounts_controller.dart';
import '../../categories/controllers/categories_controller.dart';
import '../../categories/models/category_model.dart';
import '../../notifications/controllers/notification_inbox_controller.dart';
import '../../recurring/controllers/recurring_controller.dart';
import '../../settings/controllers/settings_controller.dart';
import '../controllers/finance_controller.dart';
import '../models/finance_summary.dart';
import 'widgets/activity_feed_tile.dart';
import 'widgets/add_edit_transaction_sheet.dart';

enum ActivityFilter {
  movements,
  payments,
  transfers,
  income,
  receipts,
  adjustments,
  all,
}

/// Dedicated full-screen Activity page showing monthly movements (payments,
/// transfers, income, receipts) and ledger adjustments with search, filters,
/// and date grouping.
class ActivityView extends ConsumerStatefulWidget {
  final ActivityFilter initialFilter;

  const ActivityView({
    super.key,
    this.initialFilter = ActivityFilter.movements,
  });

  @override
  ConsumerState<ActivityView> createState() => _ActivityViewState();
}

class _ActivityViewState extends ConsumerState<ActivityView> {
  late ActivityFilter _filter;
  String? _selectedCategoryId;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<FinanceFeedItem> _applyFilter(List<FinanceFeedItem> items) {
    var filtered = switch (_filter) {
      ActivityFilter.movements => items.where((i) => i.isMovement),
      ActivityFilter.payments => items.where(
        (i) =>
            i.kind == FinanceFeedKind.expense ||
            i.kind == FinanceFeedKind.receipt,
      ),
      ActivityFilter.transfers => items.where(
        (i) => i.kind == FinanceFeedKind.transfer,
      ),
      ActivityFilter.income => items.where(
        (i) => i.kind == FinanceFeedKind.income,
      ),
      ActivityFilter.receipts => items.where(
        (i) => i.kind == FinanceFeedKind.receipt,
      ),
      ActivityFilter.adjustments => items.where(
        (i) => i.kind == FinanceFeedKind.adjustment,
      ),
      ActivityFilter.all => items,
    };

    if (_selectedCategoryId != null) {
      filtered = filtered.where(
        (i) => i.category?.categoryId == _selectedCategoryId,
      );
    }

    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return filtered.toList();

    return filtered.where((item) {
      if (item.title.toLowerCase().contains(q)) return true;
      if (item.subtitle.toLowerCase().contains(q)) return true;
      if (item.account?.name.toLowerCase().contains(q) ?? false) return true;
      if (item.toAccount?.name.toLowerCase().contains(q) ?? false) return true;
      if (item.category?.name.toLowerCase().contains(q) ?? false) return true;
      return false;
    }).toList();
  }

  String _filterLabel(ActivityFilter filter) {
    switch (filter) {
      case ActivityFilter.movements:
        return 'Movements';
      case ActivityFilter.payments:
        return 'Payments';
      case ActivityFilter.transfers:
        return 'Transfers';
      case ActivityFilter.income:
        return 'Income';
      case ActivityFilter.receipts:
        return 'Receipts';
      case ActivityFilter.adjustments:
        return 'Adjustments';
      case ActivityFilter.all:
        return 'All';
    }
  }

  String _dayGroupLabel(DateTime date, DateTime now) {
    final d = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (date.year == now.year) return DateFormat('EEE, MMM d').format(date);
    return DateFormat('EEE, MMM d, y').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(financeControllerProvider);
    final selectedMonth = ref.watch(selectedMonthProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final allCategories =
        ref.watch(categoriesControllerProvider).asData?.value ??
        const <FinanceCategory>[];
    final usageCounts =
        ref.watch(categoryUsageCountsProvider).asData?.value ??
        const <String, int>{};
    final usedCategories =
        allCategories
            .where((c) => (usageCounts[c.categoryId] ?? 0) > 0)
            .toList()
          ..sort(
            (a, b) => (usageCounts[b.categoryId] ?? 0).compareTo(
              usageCounts[a.categoryId] ?? 0,
            ),
          );
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final monthLabel = DateFormat.yMMM().format(selectedMonth);

    final headerSliver = HyperSliverAppBar(
      title: 'Activity',
      collapsedTrailingReserve: 72,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: HyperGlassIconButton(
            tooltip: 'Add Entry',
            icon: const Icon(Icons.add_rounded, size: 22),
            onPressed: () => showAddEditTransactionSheet(context),
          ),
        ),
      ],
    );

    return HyperAmbientCanvas(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: summaryAsync.when(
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
                child: Center(child: Text('Error loading activity: $err')),
              ),
            ],
          ),
          data: (summary) {
            final filtered = _applyFilter(summary.feedItems);
            final now = DateTime.now();

            // Group filtered items by calendar day (preserving newest-first order).
            final grouped = <String, List<FinanceFeedItem>>{};
            for (final item in filtered) {
              final label = _dayGroupLabel(item.date, now);
              grouped.putIfAbsent(label, () => []).add(item);
            }
            final groups = grouped.entries.toList();

            var totalOutflow = 0.0;
            var totalInflow = 0.0;
            final primaryCur = summary.primaryCurrency.isNotEmpty
                ? summary.primaryCurrency
                : defaultCurrency;
            for (final item in filtered) {
              if (item.currency != primaryCur) continue;
              if (item.isNegative) {
                totalOutflow += item.amount.abs();
              } else if (item.isPositive) {
                totalInflow += item.amount.abs();
              }
            }

            final negativeColor = isDark
                ? ActivityFeedTile.negativeDark
                : ActivityFeedTile.negativeLight;
            final positiveColor = isDark
                ? ActivityFeedTile.positiveDark
                : ActivityFeedTile.positiveLight;

            return RefreshIndicator(
              onRefresh: () async {
                await ref
                    .read(notificationInboxControllerProvider.notifier)
                    .drainNativeInbox();
                await ref
                    .read(recurringControllerProvider.notifier)
                    .processAutoLogDueRules();
                await Future.wait([
                  ref.read(financeControllerProvider.notifier).refresh(),
                  ref.read(accountsControllerProvider.notifier).refresh(),
                ]);
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  headerSliver,
                  SliverPadding(
                    padding: const EdgeInsets.only(bottom: 36),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        // 1. Month Switcher Pill
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                          child: HyperGlassCard(
                            borderRadius: HyperTokens.pillRadius,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.chevron_left_rounded),
                                  tooltip: 'Previous Month',
                                  onPressed: () => ref
                                      .read(selectedMonthProvider.notifier)
                                      .previousMonth(),
                                ),
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      HyperTokens.pillRadius,
                                    ),
                                    onTap: () => ref
                                        .read(selectedMonthProvider.notifier)
                                        .resetToCurrent(),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        DateFormat.yMMMM().format(
                                          selectedMonth,
                                        ),
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.chevron_right_rounded),
                                  tooltip: 'Next Month',
                                  onPressed: () => ref
                                      .read(selectedMonthProvider.notifier)
                                      .nextMonth(),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // 2. Search Bar
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: HyperGlassCard(
                            borderRadius: 18,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 2,
                            ),
                            child: TextField(
                              controller: _searchCtrl,
                              onChanged: (v) => setState(() => _query = v),
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                hintText:
                                    'Search merchant, wallet, or category...',
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                ),
                                prefixIconConstraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                suffixIcon: _query.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          _searchCtrl.clear();
                                          setState(() => _query = '');
                                        },
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),

                        // 3. Filter Chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Row(
                            children: [
                              for (final f in ActivityFilter.values) ...[
                                FilterChip(
                                  label: Text(_filterLabel(f)),
                                  selected: _filter == f,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) =>
                                      setState(() => _filter = f),
                                ),
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),

                        // 3b. Active Category Filter Chips (hides zero-usage categories)
                        if (usedCategories.isNotEmpty)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: Row(
                              children: [
                                if (_selectedCategoryId != null) ...[
                                  ActionChip(
                                    label: const Text('All Categories'),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => setState(
                                      () => _selectedCategoryId = null,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                for (final cat in usedCategories) ...[
                                  FilterChip(
                                    avatar: Icon(
                                      cat.icon,
                                      size: 14,
                                      color: cat.color,
                                    ),
                                    label: Text(cat.name),
                                    selected:
                                        _selectedCategoryId == cat.categoryId,
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (selected) => setState(
                                      () => _selectedCategoryId = selected
                                          ? cat.categoryId
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),

                        // 4. Compact Count & Cashflow Strip
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                          child: Row(
                            children: [
                              Text(
                                '${filtered.length} ${filtered.length == 1 ? "entry" : "entries"}',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              if (totalInflow > 0.005) ...[
                                Text(
                                  '+${formatMoney(totalInflow, primaryCur)}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: positiveColor,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                if (totalOutflow > 0.005)
                                  Text(
                                    ' · ',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                              ],
                              if (totalOutflow > 0.005)
                                Text(
                                  '-${formatMoney(totalOutflow, primaryCur)}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: negativeColor,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),

                        // 5. Grouped Activity List
                        if (groups.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: HyperGlassCard(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.receipt_long_outlined,
                                    size: 36,
                                    color: theme.colorScheme.outline,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No matching activity',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _query.trim().isNotEmpty
                                        ? 'No entries match "${_query.trim()}" in $monthLabel.'
                                        : 'Nothing recorded for ${_filterLabel(_filter).toLowerCase()} in $monthLabel.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          for (final group in groups) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
                              child: Text(
                                group.key,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: HyperGlassCard(
                                child: Column(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < group.value.length;
                                      i++
                                    ) ...[
                                      ActivityFeedTile(
                                        item: group.value[i],
                                        showDateInSubtitle: false,
                                      ),
                                      if (i < group.value.length - 1)
                                        const Divider(height: 1, indent: 68),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                      ]),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
