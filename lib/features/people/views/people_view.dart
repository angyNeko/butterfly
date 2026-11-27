import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/currency_totals.dart';
import '../../receipts/models/item_model.dart';
import '../../settings/controllers/settings_controller.dart';
import '../controllers/people_controller.dart';
import '../models/person_model.dart';
import 'widgets/add_person_dialog.dart';
import 'widgets/person_detail_sheet.dart';
import 'widgets/person_list_card.dart';

enum _PeopleFilter { all, owing, settled }

class PeopleView extends ConsumerStatefulWidget {
  /// Optional personId whose detail sheet opens automatically on first load.
  final String? initialPersonId;

  const PeopleView({super.key, this.initialPersonId});

  @override
  ConsumerState<PeopleView> createState() => _PeopleViewState();
}

class _PeopleViewState extends ConsumerState<PeopleView> {
  String _searchQuery = '';
  bool _isSearching = false;
  bool _didOpenInitialPerson = false;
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
    final owedFormatted = owed.format(cur);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Settle Balance?'),
        content: Text(
          'Record that ${person.name} paid you $owedFormatted for '
          '${unpaidItems.length} ${unpaidItems.length == 1 ? "item" : "items"}? '
          'The items stay tagged, so everyone else\'s share (including yours) is '
          'unchanged. You can see the payment in their settlement history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Settle All'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final settlements = await ref
          .read(peopleControllerProvider.notifier)
          .settlePerson(person.personId);
      if (settlements.isNotEmpty && mounted) {
        final settledTotals = CurrencyTotals.fromMap({
          for (final s in settlements) s.currency ?? cur: s.amount,
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Settled ${settledTotals.format(cur)} with ${person.name}',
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
      builder: (sheetContext) => PersonDetailSheet(
        person: person,
        onSettleAll: (unpaidItems, owed) {
          Navigator.pop(sheetContext);
          _confirmSettlePerson(person, unpaidItems, owed);
        },
      ),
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

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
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
              )
            : const Text('People'),
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            tooltip: _isSearching ? 'Close search' : 'Search people',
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
      body: overviewAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading people: $err')),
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
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.people_outline,
                      size: 64,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 14),
                    Text('No people added yet', style: theme.textTheme.titleMedium),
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
            );
          }

          final filtered = overview.filterByQuery(_searchQuery).where((p) {
            final isOwing = overview.balanceFor(p.personId).hasPositiveBalance;
            switch (_filter) {
              case _PeopleFilter.all:
                return true;
              case _PeopleFilter.owing:
                return isOwing;
              case _PeopleFilter.settled:
                return !isOwing;
            }
          }).toList();

          return Column(
            children: [
              // Top Summary Banner
              Container(
                margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${overview.people.length} ${overview.people.length == 1 ? "Person" : "People"}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Total to Collect',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer
                                .withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          overview.grandTotal.format(cur),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onPrimaryContainer,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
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
                      label: Text('Owes You (${overview.owingCount})'),
                      selected: _filter == _PeopleFilter.owing,
                      onSelected: (_) =>
                          setState(() => _filter = _PeopleFilter.owing),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text('Settled (${overview.settledCount})'),
                      selected: _filter == _PeopleFilter.settled,
                      onSelected: (_) =>
                          setState(() => _filter = _PeopleFilter.settled),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // People List
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          _searchQuery.trim().isNotEmpty
                              ? 'No results for "${_searchQuery.trim()}"'
                              : 'No matching people',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () =>
                            ref.read(peopleControllerProvider.notifier).refresh(),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final person = filtered[index];
                            final unpaidItems =
                                overview.unpaidItemsFor(person.personId);
                            final personBalance =
                                overview.balanceFor(person.personId);

                            return PersonListCard(
                              person: person,
                              balance: personBalance,
                              unpaidItemCount: unpaidItems.length,
                              currency: cur,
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
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: widget.initialPersonId == null
            ? 'people_tab_fab'
            : 'people_pushed_fab',
        onPressed: _openAddOrEditDialog,
        icon: const Icon(Icons.person_add),
        label: const Text('Add Person'),
      ),
    );
  }
}
