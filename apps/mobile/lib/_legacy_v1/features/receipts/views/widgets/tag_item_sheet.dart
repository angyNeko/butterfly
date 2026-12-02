// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/avatar_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../people/models/person_model.dart';
import '../../../people/views/widgets/add_person_dialog.dart';
import '../../controllers/receipt_detail_controller.dart';
import '../../controllers/untagged_items_controller.dart';
import '../../models/item_model.dart';

/// Shared bottom sheet for assigning one or more people to an [Item], or
/// bulk-tagging multiple untagged items when [bulkItems] is provided.
class TagItemSheet extends ConsumerStatefulWidget {
  final Item? item;
  final List<Item>? bulkItems;
  final String currency;
  final Future<void> Function(List<String> personIds, bool splitEqually)?
  onBulkSave;

  const TagItemSheet({
    super.key,
    required Item this.item,
    required this.currency,
  }) : bulkItems = null,
       onBulkSave = null;

  const TagItemSheet.bulk({
    super.key,
    required List<Item> this.bulkItems,
    required this.currency,
    required Future<void> Function(List<String> personIds, bool splitEqually)
    this.onBulkSave,
  }) : item = null;

  @override
  ConsumerState<TagItemSheet> createState() => _TagItemSheetState();
}

class _TagItemSheetState extends ConsumerState<TagItemSheet> {
  late List<String> _selectedIds;
  late bool _splitEqually;

  bool get _isBulk => widget.bulkItems != null;

  @override
  void initState() {
    super.initState();
    _selectedIds = List<String>.from(
      widget.item?.assignedPersonIds ?? const [],
    );
    _splitEqually = (widget.item?.splitType ?? 'equal') == 'equal';
  }

  Future<void> _saveTags() async {
    if (_isBulk) {
      if (_selectedIds.isEmpty) return;
      await widget.onBulkSave!(_selectedIds, _splitEqually);
    } else {
      await ref
          .read(itemTaggingControllerProvider)
          .saveTags(
            widget.item!,
            assignedPersonIds: _selectedIds,
            splitEqually: _splitEqually,
          );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final peopleAsync = ref.watch(activePeopleForTaggingProvider);
    final c = widget.currency;

    final title = _isBulk
        ? 'Tag ${widget.bulkItems!.length} Untagged Items'
        : widget.item!.itemName;
    final subtitle = _isBulk ? null : widget.item!.componentsLabel;
    final totalAmount = _isBulk
        ? widget.bulkItems!.fold<double>(
            0.0,
            (sum, i) => sum + (i.itemPrice * i.itemQty),
          )
        : (widget.item!.itemPrice * widget.item!.itemQty);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        formatMoney(totalAmount, c),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (context) => const AddPersonDialog(),
                    );
                  },
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('New'),
                ),
                if (_selectedIds.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => _selectedIds.clear()),
                    child: const Text('Clear'),
                  ),
              ],
            ),

            const SizedBox(height: 10),

            // Split preview banner
            if (_selectedIds.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      _selectedIds.length == 1
                          ? Icons.person
                          : Icons.call_split,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _selectedIds.length == 1
                            ? 'Assigned to 1 person (${formatMoney(totalAmount, c)})'
                            : 'Split ${_selectedIds.length} ways: ${formatMoney(totalAmount / _selectedIds.length, c)} each'
                                  '${_selectedIds.contains(Person.selfId) ? " (your share isn't collected)" : ''}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],

            const Divider(),

            // People selection list
            Expanded(
              child: peopleAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('Error: $err')),
                data: (people) {
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: people.length,
                    itemBuilder: (context, index) {
                      final person = people[index];
                      final isSelected = _selectedIds.contains(person.personId);
                      final avatarColor = person.isSelf
                          ? theme.colorScheme.primary
                          : avatarColorForName(person.name);

                      return CheckboxListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        value: isSelected,
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                person.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (person.isSelf) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'You',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: person.isSelf
                            ? const Text(
                                'My spending — excluded from collection',
                              )
                            : null,
                        secondary: CircleAvatar(
                          backgroundColor: isSelected
                              ? avatarColor
                              : avatarColor.withValues(alpha: 0.18),
                          foregroundColor: isSelected
                              ? Colors.white
                              : avatarColor,
                          child: person.isSelf
                              ? const Icon(Icons.person, size: 20)
                              : Text(
                                  person.name.isNotEmpty
                                      ? person.name[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        onChanged: (checked) {
                          setState(() {
                            if (checked == true) {
                              _selectedIds.add(person.personId);
                            } else {
                              _selectedIds.remove(person.personId);
                            }
                          });
                        },
                      );
                    },
                  );
                },
              ),
            ),

            const SizedBox(height: 12),

            FilledButton(
              onPressed: (_isBulk && _selectedIds.isEmpty) ? null : _saveTags,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                _isBulk
                    ? 'Apply to ${widget.bulkItems!.length} Items'
                    : (_selectedIds.isEmpty
                          ? 'Remove Tagging'
                          : 'Save Assignment (${_selectedIds.length})'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
