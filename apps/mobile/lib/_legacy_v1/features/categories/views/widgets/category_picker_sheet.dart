// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../controllers/categories_controller.dart';
import '../../models/category_model.dart';

/// Opens a bottom sheet to select a [FinanceCategory].
/// Returns:
/// - a `categoryId` string when selected
/// - `''` (empty string) when cleared (if [allowClear] is true)
/// - `null` when dismissed without selection
Future<String?> showCategoryPickerSheet(
  BuildContext context, {
  CategoryType filterType = CategoryType.expense,
  String? selectedCategoryId,
  bool allowClear = false,
  String title = 'Select Category',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _CategoryPickerSheet(
      filterType: filterType,
      selectedCategoryId: selectedCategoryId,
      allowClear: allowClear,
      title: title,
    ),
  );
}

class _CategoryPickerSheet extends ConsumerWidget {
  final CategoryType filterType;
  final String? selectedCategoryId;
  final bool allowClear;
  final String title;

  const _CategoryPickerSheet({
    required this.filterType,
    required this.selectedCategoryId,
    required this.allowClear,
    required this.title,
  });

  Future<void> _openCreateDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    var selectedIcon = FinanceCategory.selectableIconKeys.first;
    var selectedColor = FinanceCategory.selectableColors.first;

    try {
      final created = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('New Category'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Category Name',
                      hintText: 'e.g. Pets, Rent, Subscriptions',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Color', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cVal in FinanceCategory.selectableColors)
                        InkWell(
                          onTap: () =>
                              setDialogState(() => selectedColor = cVal),
                          borderRadius: BorderRadius.circular(20),
                          child: CircleAvatar(
                            radius: 15,
                            backgroundColor: Color(cVal),
                            child: selectedColor == cVal
                                ? const Icon(
                                    Icons.check,
                                    size: 16,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('Icon', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final key in FinanceCategory.selectableIconKeys)
                        InkWell(
                          onTap: () => setDialogState(() => selectedIcon = key),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: selectedIcon == key
                                  ? Color(selectedColor).withValues(alpha: 0.2)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selectedIcon == key
                                    ? Color(selectedColor)
                                    : Theme.of(context)
                                          .colorScheme
                                          .outlineVariant,
                              ),
                            ),
                            child: Icon(
                              FinanceCategory.iconForKey(key),
                              size: 20,
                              color: selectedIcon == key
                                  ? Color(selectedColor)
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty) return;
                  Navigator.pop(context, true);
                },
                child: const Text('Create'),
              ),
            ],
          ),
        ),
      );

      if (created == true) {
        final newCat = await ref
            .read(categoriesControllerProvider.notifier)
            .addCategory(
              name: nameCtrl.text,
              iconKey: selectedIcon,
              colorValue: selectedColor,
              type: filterType,
            );
        if (context.mounted) {
          Navigator.pop(context, newCat.categoryId);
        }
      }
    } finally {
      nameCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoriesControllerProvider);
    final usageCounts =
        ref.watch(categoryUsageCountsProvider).asData?.value ??
        const <String, int>{};
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openCreateDialog(context, ref),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(),
            Flexible(
              child: categoriesAsync.when(
                loading: () => const SizedBox(
                  height: 160,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Error: $e'),
                ),
                data: (categories) {
                  final indexed = categories
                      .where((c) => c.matchesType(filterType))
                      .toList()
                      .asMap()
                      .entries
                      .toList();
                  indexed.sort((a, b) {
                    final aUsage = usageCounts[a.value.categoryId] ?? 0;
                    final bUsage = usageCounts[b.value.categoryId] ?? 0;
                    if (aUsage != bUsage) return bUsage.compareTo(aUsage);
                    return a.key.compareTo(b.key);
                  });
                  final visible = [for (final e in indexed) e.value];

                  return ListView(
                    shrinkWrap: true,
                    children: [
                      if (allowClear && selectedCategoryId != null)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor:
                                theme.colorScheme.surfaceContainerHighest,
                            child: const Icon(Icons.clear, size: 18),
                          ),
                          title: const Text('Uncategorized'),
                          onTap: () => Navigator.pop(context, ''),
                        ),
                      for (final cat in visible)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: cat.color.withValues(alpha: 0.16),
                            foregroundColor: cat.color,
                            child: Icon(cat.icon, size: 20),
                          ),
                          title: Text(
                            cat.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          trailing: selectedCategoryId == cat.categoryId
                              ? Icon(
                                  Icons.check_circle,
                                  color: theme.colorScheme.primary,
                                )
                              : null,
                          onTap: () => Navigator.pop(context, cat.categoryId),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
