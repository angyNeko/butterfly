// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/currency_totals.dart';
import '../../notifications/controllers/notification_inbox_controller.dart';
import '../../receipts/models/item_model.dart';
import '../../settings/controllers/settings_controller.dart';
import '../controllers/people_controller.dart';
import '../models/people_overview.dart';
import '../models/person_model.dart';
import 'widgets/add_person_dialog.dart';
import 'widgets/person_detail_sheet.dart';
import 'widgets/person_list_card.dart';
import 'widgets/settle_balance_dialog.dart';

enum _PeopleFilter { all, owing, youOwe, settled }

class PeopleView extends ConsumerStatefulWidget {
  /// Optional personId whose detail sheet opens automatically on first load.
  final String? initialPersonId;
  final bool showEmbeddedFab;

  const PeopleView({
    super.key,
    this.initialPersonId,
    this.showEmbeddedFab = true,
  });

  @override
  ConsumerState<PeopleView> createState() => _PeopleViewState();
}

class _PeopleViewState extends ConsumerState<PeopleView> {
  String _searchQuery = '';
  bool _isSearching = false;
  bool _didOpenInitialPerson = false;
  bool _batchMode = false;
  final Set<String> _selectedPersonIds = <String>{};
  _PeopleFilter _filter = _PeopleFilter.all;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmDeletePerson(Person person) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Person?'),
        content: Text(
          'Remove "${person.name}" from your people list? They will also be untagged from any items.',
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
          .read(peopleControllerProvider.notifier)
          .deletePerson(person.personId);
    }
  }

  Future<void> _confirmSettlePerson(
    Person person,
    List<Item> unpaidItems,
    CurrencyTotals owed,
  ) async {
    if (unpaidItems.isEmpty) return;
    final cur = ref.read(currencyProvider);

    final result = await showSettleBalanceDialog(
      context,
      person: person,
      itemCount: unpaidItems.length,
      netBalance: owed,
      scopeLabel: 'Settle All?',
    );

    if (result != null) {
      final settlements = await ref
          .read(peopleControllerProvider.notifier)
          .settlePerson(
            person.personId,
            accountId: result.accountId,
            settledDate: result.settledDate,
            note: result.note,
          );
      if (settlements.isNotEmpty) {
        if (result.linkedTransaction != null) {
          await ref
              .read(notificationInboxControllerProvider.notifier)
              .linkTransactionToSettlement(
                tx: result.linkedTransaction!,
                settlement: settlements.first,
              );
        }
        if (mounted) {
          final settledTotals = CurrencyTotals.fromMap({
            for (final s in settlements) s.currency ?? cur: s.amount.abs(),
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Settled ${settledTotals.format(cur)} with ${person.name} (${DateFormat.yMMMd().format(result.settledDate)})',
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _confirmBatchCollect(PeopleOverview overview) async {
    final selectedPeople = overview.people
        .where(
          (p) =>
              _selectedPersonIds.contains(p.personId) &&
              overview.unpaidItemsFor(p.personId).isNotEmpty,
        )
        .toList();
    if (selectedPeople.isEmpty) return;

    final cur = ref.read(currencyProvider);
    final combinedMap = <String, double>{};
    var totalItems = 0;
    for (final p in selectedPeople) {
      totalItems += overview.unpaidItemsFor(p.personId).length;
      for (final entry in overview.balanceFor(p.personId).byCurrency.entries) {
        combinedMap[entry.key] = (combinedMap[entry.key] ?? 0.0) + entry.value;
      }
    }
    final netBalance = CurrencyTotals.fromMap(combinedMap);

    final result = await showBatchSettleBalanceDialog(
      context,
      people: selectedPeople,
      itemCount: totalItems,
      netBalance: netBalance,
    );
    if (result == null || !mounted) return;

    final settlements = await ref
        .read(peopleControllerProvider.notifier)
        .settlePeopleBatch(
          personIds: selectedPeople.map((p) => p.personId).toList(),
          accountId: result.accountId,
          settledDate: result.settledDate,
          note: result.note,
        );

    if (settlements.isNotEmpty && result.linkedTransaction != null) {
      await ref
          .read(notificationInboxControllerProvider.notifier)
          .linkTransactionToSettlement(
            tx: result.linkedTransaction!,
            settlement: settlements.first,
          );
    }

    if (mounted) {
      setState(() {
        _batchMode = false;
        _selectedPersonIds.clear();
      });
      if (settlements.isNotEmpty) {
        final settledMap = <String, double>{};
        for (final s in settlements) {
          final c = s.currency ?? cur;
          settledMap[c] = (settledMap[c] ?? 0.0) + s.amount.abs();
        }
        final formatted = CurrencyTotals.fromMap(settledMap).format(cur);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Batch settled $formatted across ${selectedPeople.length} ${selectedPeople.length == 1 ? "person" : "people"} (${DateFormat.yMMMd().format(result.settledDate)})',
            ),
          ),
        );
      }
    }
  }

  void _openPersonDetail(Person person) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PersonDetailSheet(person: person),
    );
  }

  void _openAddOrEditDialog({Person? personToEdit}) {
    showDialog(
      context: context,
      builder: (context) => AddPersonDialog(personToEdit: personToEdit),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cur = ref.watch(currencyProvider);
    final overviewAsync = ref.watch(peopleControllerProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final overviewData = overviewAsync.asData?.value;
    final unsettledPeopleCount = overviewData == null
        ? 0
        : overviewData.people
              .where((p) => overviewData.unpaidItemsFor(p.personId).isNotEmpty)
              .length;
    final hasUnsettledPeople = unsettledPeopleCount >= 2;

    final headerActions = <Widget>[
      if (hasUnsettledPeople || _batchMode)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: HyperGlassIconButton(
            tooltip: _batchMode ? 'Exit batch collect' : 'Batch collect',
            icon: Icon(
              _batchMode ? Icons.close_rounded : Icons.checklist_rounded,
              size: 20,
              color: _batchMode ? theme.colorScheme.primary : null,
            ),
            onPressed: () {
              setState(() {
                _batchMode = !_batchMode;
                if (_batchMode && overviewData != null) {
                  _selectedPersonIds
                    ..clear()
                    ..addAll(
                      overviewData.people
                          .where(
                            (p) => overviewData
                                .balanceFor(p.personId)
                                .hasPositiveBalance,
                          )
                          .map((p) => p.personId),
                    );
                } else {
                  _selectedPersonIds.clear();
                }
              });
            },
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(right: 12),
        child: HyperGlassIconButton(
          tooltip: _isSearching ? 'Close search' : 'Search people',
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
            automaticallyImplyLeading: widget.initialPersonId != null,
            title: TextField(
              controller: _searchController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Search people...',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintStyle: TextStyle(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
            actions: headerActions,
          )
        : HyperSliverAppBar(
            title: 'People',
            automaticallyImplyLeading: widget.initialPersonId != null,
            collapsedTrailingReserve: (hasUnsettledPeople || _batchMode)
                ? 120
                : 72,
            actions: headerActions,
          );

    return HyperAmbientCanvas(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: overviewAsync.when(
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
                child: Center(child: Text('Error loading people: $err')),
              ),
            ],
          ),
          data: (overview) {
            if (widget.initialPersonId != null && !_didOpenInitialPerson) {
              _didOpenInitialPerson = true;
              final target = overview.people
                  .where((p) => p.personId == widget.initialPersonId)
                  .firstOrNull;
              if (target != null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _openPersonDetail(target);
                });
              }
            }

            if (overview.people.isEmpty) {
              return CustomScrollView(
                slivers: [
                  headerSliver,
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 24, 32, 112),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.people_outline,
                              size: 64,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'No people added yet',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Add friends or housemates to split bills and track balances.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: _openAddOrEditDialog,
                              icon: const Icon(Icons.person_add),
                              label: const Text('Add Person'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }

            final filtered = overview.filterByQuery(_searchQuery).where((p) {
              final bal = overview.balanceFor(p.personId);
              switch (_filter) {
                case _PeopleFilter.all:
                  return true;
                case _PeopleFilter.owing:
                  return bal.hasPositiveBalance;
                case _PeopleFilter.youOwe:
                  return bal.hasNegativeBalance;
                case _PeopleFilter.settled:
                  return !bal.hasNonZeroBalance;
              }
            }).toList();

            return RefreshIndicator(
              onRefresh: () =>
                  ref.read(peopleControllerProvider.notifier).refresh(),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  headerSliver,
                  SliverToBoxAdapter(
                    child: Column(
                      children: [
                        // Top Summary Banner (HyperOS 4 Soft Light Glass)
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 16,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isDark
                                  ? [
                                      const Color(0xFF132D3F),
                                      const Color(0xFF0E1A26),
                                    ]
                                  : [
                                      const Color(0xFF0D9488),
                                      const Color(0xFF0F766E),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(
                              color: Colors.white.withValues(
                                alpha: isDark ? 0.14 : 0.24,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${overview.people.length} ${overview.people.length == 1 ? "Person" : "People"}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Total to Collect',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: Colors.white.withValues(
                                                  alpha: 0.8,
                                                ),
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        overview.grandTotal.format(cur),
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (overview.youOweTotal.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Divider(
                                  height: 1,
                                  color: Colors.white.withValues(alpha: 0.16),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'You Owe Others',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: Colors.white.withValues(
                                                alpha: 0.85,
                                              ),
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      overview.youOweTotal.format(cur),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: Colors.amberAccent.shade100,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),

                        // Filter Chips
                        SizedBox(
                          height: 44,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            children: [
                              FilterChip(
                                label: Text('All (${overview.people.length})'),
                                selected: _filter == _PeopleFilter.all,
                                onSelected: (_) =>
                                    setState(() => _filter = _PeopleFilter.all),
                              ),
                              const SizedBox(width: 8),
                              FilterChip(
                                label: Text(
                                  'Owes You (${overview.owingCount})',
                                ),
                                selected: _filter == _PeopleFilter.owing,
                                onSelected: (_) => setState(
                                  () => _filter = _PeopleFilter.owing,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilterChip(
                                label: Text(
                                  'You Owe (${overview.youOweCount})',
                                ),
                                selected: _filter == _PeopleFilter.youOwe,
                                onSelected: (_) => setState(
                                  () => _filter = _PeopleFilter.youOwe,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilterChip(
                                label: Text(
                                  'Settled (${overview.settledCount})',
                                ),
                                selected: _filter == _PeopleFilter.settled,
                                onSelected: (_) => setState(
                                  () => _filter = _PeopleFilter.settled,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Inline Batch Collect action bar when batch mode is active
                        if (_batchMode) ...[
                          Builder(
                            builder: (context) {
                              final selectable = overview.people
                                  .where(
                                    (p) => overview
                                        .unpaidItemsFor(p.personId)
                                        .isNotEmpty,
                                  )
                                  .toList();
                              final validIds = {
                                for (final p in selectable) p.personId,
                              };
                              _selectedPersonIds.removeWhere(
                                (id) => !validIds.contains(id),
                              );

                              final selectedTotalsMap = <String, double>{};
                              for (final id in _selectedPersonIds) {
                                for (final e
                                    in overview
                                        .balanceFor(id)
                                        .byCurrency
                                        .entries) {
                                  selectedTotalsMap[e.key] =
                                      (selectedTotalsMap[e.key] ?? 0.0) +
                                      e.value;
                                }
                              }
                              final selectedTotals = CurrencyTotals.fromMap(
                                selectedTotalsMap,
                              );
                              final allOwingIds = overview.people
                                  .where(
                                    (p) => overview
                                        .balanceFor(p.personId)
                                        .hasPositiveBalance,
                                  )
                                  .map((p) => p.personId)
                                  .toSet();
                              final hasAllOwingSelected =
                                  allOwingIds.isNotEmpty &&
                                  allOwingIds.every(
                                    _selectedPersonIds.contains,
                                  );

                              return Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  10,
                                ),
                                child: HyperGlassCard(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.checklist_rounded,
                                            size: 18,
                                            color: theme.colorScheme.primary,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              _selectedPersonIds.isEmpty
                                                  ? 'Select people to collect from'
                                                  : '${_selectedPersonIds.length} selected · ${selectedTotals.abs().format(cur)}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelLarge
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                  ),
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                if (hasAllOwingSelected ||
                                                    (_selectedPersonIds
                                                                .length ==
                                                            selectable.length &&
                                                        selectable
                                                            .isNotEmpty)) {
                                                  _selectedPersonIds.clear();
                                                } else if (allOwingIds
                                                    .isNotEmpty) {
                                                  _selectedPersonIds
                                                    ..clear()
                                                    ..addAll(allOwingIds);
                                                } else {
                                                  _selectedPersonIds
                                                    ..clear()
                                                    ..addAll(validIds);
                                                }
                                              });
                                            },
                                            child: Text(
                                              hasAllOwingSelected ||
                                                      (_selectedPersonIds
                                                                  .length ==
                                                              selectable
                                                                  .length &&
                                                          selectable.isNotEmpty)
                                                  ? 'Clear'
                                                  : 'All Owing',
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton(
                                              onPressed: () {
                                                setState(() {
                                                  _batchMode = false;
                                                  _selectedPersonIds.clear();
                                                });
                                              },
                                              child: const Text('Cancel'),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            flex: 2,
                                            child: FilledButton.icon(
                                              onPressed:
                                                  _selectedPersonIds.isEmpty
                                                  ? null
                                                  : () => _confirmBatchCollect(
                                                      overview,
                                                    ),
                                              icon: const Icon(
                                                Icons.done_all_rounded,
                                                size: 18,
                                              ),
                                              label: Text(
                                                'Collect (${_selectedPersonIds.length})',
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (filtered.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          _searchQuery.trim().isNotEmpty
                              ? 'No results for "${_searchQuery.trim()}"'
                              : 'No matching people',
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
                          final person = filtered[index];
                          final unpaidItems = overview.unpaidItemsFor(
                            person.personId,
                          );
                          final personBalance = overview.balanceFor(
                            person.personId,
                          );
                          final isSelected = _selectedPersonIds.contains(
                            person.personId,
                          );

                          return PersonListCard(
                            person: person,
                            balance: personBalance,
                            unpaidItemCount: unpaidItems.length,
                            currency: cur,
                            selectionMode: _batchMode,
                            selected: isSelected,
                            onSelectChanged: (checked) {
                              setState(() {
                                if (checked == true) {
                                  _selectedPersonIds.add(person.personId);
                                } else {
                                  _selectedPersonIds.remove(person.personId);
                                }
                              });
                            },
                            onTap: () => _openPersonDetail(person),
                            onEdit: () =>
                                _openAddOrEditDialog(personToEdit: person),
                            onSettle: () => _confirmSettlePerson(
                              person,
                              unpaidItems,
                              personBalance,
                            ),
                            onDelete: () => _confirmDeletePerson(person),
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
            ? FloatingActionButton.extended(
                heroTag: widget.initialPersonId == null
                    ? 'people_tab_fab'
                    : 'people_pushed_fab',
                onPressed: _openAddOrEditDialog,
                icon: const Icon(Icons.person_add),
                label: const Text('Add Person'),
              )
            : null,
      ),
    );
  }
}
