// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/currency_catalog.dart';
import '../../../categories/controllers/categories_controller.dart';
import '../../../categories/models/category_model.dart';
import '../../../categories/views/widgets/category_picker_sheet.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../controllers/budgets_controller.dart';
import '../../models/budget_model.dart';

Future<void> showAddEditBudgetSheet(
  BuildContext context, {
  Budget? existing,
  String? initialCategoryId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _AddEditBudgetSheet(
      existing: existing,
      initialCategoryId: initialCategoryId,
    ),
  );
}

class _AddEditBudgetSheet extends ConsumerStatefulWidget {
  final Budget? existing;
  final String? initialCategoryId;

  const _AddEditBudgetSheet({this.existing, this.initialCategoryId});

  @override
  ConsumerState<_AddEditBudgetSheet> createState() =>
      _AddEditBudgetSheetState();
}

class _AddEditBudgetSheetState extends ConsumerState<_AddEditBudgetSheet> {
  final _amountCtrl = TextEditingController();
  bool _isOverall = true;
  String? _categoryId;
  late String _currency;
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _isOverall = existing.isOverall;
      _categoryId = existing.categoryId;
      _currency = existing.currency;
      _amountCtrl.text = existing.amount.toStringAsFixed(2);
    } else {
      _currency = ref.read(currencyProvider);
      if (widget.initialCategoryId != null &&
          widget.initialCategoryId!.isNotEmpty) {
        _isOverall = false;
        _categoryId = widget.initialCategoryId;
      } else {
        _isOverall = true;
        _categoryId = FinanceCategory.foodDiningId;
      }
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final selected = await showCategoryPickerSheet(
      context,
      filterType: CategoryType.expense,
      selectedCategoryId: _categoryId,
      title: 'Budget Category',
    );
    if (selected != null && selected.isNotEmpty) {
      setState(() {
        _categoryId = selected;
        _errorText = null;
      });
    }
  }

  Future<void> _save() async {
    final parsed = double.tryParse(_amountCtrl.text.trim().replaceAll(',', ''));
    if (parsed == null || parsed <= 0) {
      setState(() => _errorText = 'Enter a valid monthly budget amount');
      return;
    }
    if (!_isOverall && (_categoryId == null || _categoryId!.isEmpty)) {
      setState(() => _errorText = 'Pick a category for this budget');
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      await ref
          .read(budgetsControllerProvider.notifier)
          .saveBudget(
            existingBudgetId: widget.existing?.budgetId,
            categoryId: _isOverall ? null : _categoryId,
            amount: parsed,
            currency: _currency,
          );
      HapticFeedback.lightImpact();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Budget?'),
        content: const Text(
          'Your past transactions stay intact — only this monthly ceiling is removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref
        .read(budgetsControllerProvider.notifier)
        .deleteBudget(existing.budgetId);
    HapticFeedback.lightImpact();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEditing = widget.existing != null;
    final categoriesMap =
        ref.watch(categoriesMapProvider).asData?.value ?? const {};
    final category = _categoryId != null ? categoriesMap[_categoryId!] : null;

    final currencyOptions = <String>{
      ...CurrencyCatalog.presets.keys,
      _currency,
    }.toList();

    final presets = _isOverall
        ? const [10000.0, 15000.0, 25000.0, 40000.0]
        : const [2000.0, 3000.0, 5000.0, 8000.0];

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEditing ? 'Edit Monthly Budget' : 'New Monthly Budget',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (isEditing)
                    IconButton(
                      onPressed: _saving ? null : _delete,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: theme.colorScheme.error,
                      ),
                      tooltip: 'Remove Budget',
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Scope switcher: Overall vs Per Category
              HyperSegmentedControl<bool>(
                selected: _isOverall,
                onChanged: (val) => setState(() {
                  _isOverall = val;
                  _errorText = null;
                }),
                segments: const [
                  HyperSegment(
                    value: true,
                    label: 'Overall Month',
                    icon: Icons.pie_chart_outline_rounded,
                  ),
                  HyperSegment(
                    value: false,
                    label: 'By Category',
                    icon: Icons.category_outlined,
                  ),
                ],
              ),

              if (!_isOverall) ...[
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor:
                        (category?.color ?? theme.colorScheme.primary)
                            .withValues(alpha: 0.16),
                    foregroundColor:
                        category?.color ?? theme.colorScheme.primary,
                    child: Icon(
                      category?.icon ?? Icons.category_outlined,
                      size: 20,
                    ),
                  ),
                  title: const Text('Category'),
                  subtitle: Text(category?.name ?? 'Select expense category'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _pickCategory,
                ),
              ],

              const SizedBox(height: 14),

              // Currency + Amount
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: DropdownButtonFormField<String>(
                      initialValue: _currency,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Currency'),
                      items: currencyOptions
                          .map(
                            (sym) => DropdownMenuItem(
                              value: sym,
                              child: Text(
                                CurrencyCatalog.shortLabel(sym),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _currency = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 7,
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      autofocus: !isEditing,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: InputDecoration(
                        labelText: 'Monthly Limit',
                        hintText: '0.00',
                        prefixText: '$_currency ',
                        errorText: _errorText,
                      ),
                      onChanged: (_) {
                        if (_errorText != null) {
                          setState(() => _errorText = null);
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: presets.map((val) {
                  final kLabel = val >= 1000
                      ? '$_currency${(val / 1000).toStringAsFixed(0)}k'
                      : '$_currency${val.toStringAsFixed(0)}';
                  return ActionChip(
                    label: Text(kLabel),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _amountCtrl.text = val.toStringAsFixed(0);
                        _errorText = null;
                      });
                    },
                  );
                }).toList(),
              ),

              const SizedBox(height: 12),
              Text(
                _isOverall
                    ? 'Tracks all personal spending this month and calculates your daily safe-to-spend allowance after upcoming recurring bills.'
                    : 'Tracks both direct expenses and your "Me" share of scanned receipts tagged to this category.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),

              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(isEditing ? 'Save Changes' : 'Set Monthly Budget'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
