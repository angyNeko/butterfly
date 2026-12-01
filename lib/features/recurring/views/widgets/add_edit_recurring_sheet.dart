// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/currency_catalog.dart';
import '../../../accounts/controllers/accounts_controller.dart';
import '../../../accounts/models/account_model.dart';
import '../../../accounts/views/widgets/account_picker_sheet.dart';
import '../../../categories/controllers/categories_controller.dart';
import '../../../categories/models/category_model.dart';
import '../../../categories/views/widgets/category_picker_sheet.dart';
import '../../../finance/models/transaction_model.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../controllers/recurring_controller.dart';
import '../../models/recurring_rule_model.dart';

Future<void> showAddEditRecurringSheet(
  BuildContext context, {
  RecurringRule? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _AddEditRecurringSheet(existing: existing),
  );
}

class _AddEditRecurringSheet extends ConsumerStatefulWidget {
  final RecurringRule? existing;

  const _AddEditRecurringSheet({this.existing});

  @override
  ConsumerState<_AddEditRecurringSheet> createState() =>
      _AddEditRecurringSheetState();
}

class _AddEditRecurringSheetState
    extends ConsumerState<_AddEditRecurringSheet> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  TransactionType _type = TransactionType.expense;
  RecurringFrequency _frequency = RecurringFrequency.monthly;
  late DateTime _nextDueDate;
  late String _currency;
  String? _categoryId;
  String? _accountId;
  String? _toAccountId;
  bool _autoLog = false;
  bool _active = true;
  bool _excludeFromDailySpend = true;
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _titleCtrl.text = existing.title;
      _amountCtrl.text = existing.amount.toStringAsFixed(2);
      _notesCtrl.text = existing.notes ?? '';
      _type = existing.type == TransactionType.adjustment
          ? TransactionType.expense
          : existing.type;
      _frequency = existing.frequency;
      _nextDueDate = existing.nextDueDate;
      _currency = existing.currency;
      _categoryId = existing.categoryId;
      _accountId = existing.accountId;
      _toAccountId = existing.toAccountId;
      _autoLog = existing.autoLog;
      _active = existing.active;
      _excludeFromDailySpend = existing.excludeFromDailySpend;
    } else {
      _currency = ref.read(currencyProvider);
      _nextDueDate = RecurringRule.dateOnly(DateTime.now());
      _categoryId = FinanceCategory.billsUtilitiesId;
      _accountId = Account.defaultCashId;
      _excludeFromDailySpend = true;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _switchType(TransactionType next) {
    if (_type == next) return;
    setState(() {
      _type = next;
      _errorText = null;
      if (next == TransactionType.income) {
        _categoryId = FinanceCategory.salaryId;
      } else if (next == TransactionType.expense) {
        _categoryId = FinanceCategory.billsUtilitiesId;
      } else {
        _categoryId = null;
      }
    });
  }

  Future<void> _pickCategory() async {
    final filter = _type == TransactionType.income
        ? CategoryType.income
        : CategoryType.expense;
    final selected = await showCategoryPickerSheet(
      context,
      filterType: filter,
      selectedCategoryId: _categoryId,
      title: _type == TransactionType.income
          ? 'Income Category'
          : 'Bill / Expense Category',
    );
    if (selected != null && selected.isNotEmpty) {
      setState(() => _categoryId = selected);
    }
  }

  Future<void> _pickAccount({required bool isDestination}) async {
    final selected = await showAccountPickerSheet(
      context,
      selectedAccountId: isDestination ? _toAccountId : _accountId,
      excludeAccountId: isDestination ? _accountId : null,
      title: isDestination
          ? 'To Wallet'
          : (_type == TransactionType.income
                ? 'Deposit To Wallet'
                : 'Paid From Wallet'),
    );
    if (selected == null || selected.isEmpty) return;

    final accountsMap = ref.read(accountsMapProvider).asData?.value ?? const {};
    final picked = accountsMap[selected];
    setState(() {
      _errorText = null;
      if (isDestination) {
        _toAccountId = selected;
      } else {
        _accountId = selected;
        if (_toAccountId == selected) _toAccountId = null;
        if (picked != null && widget.existing == null) {
          _currency = picked.currency;
        }
      }
    });
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextDueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _nextDueDate = RecurringRule.dateOnly(picked));
    }
  }

  Future<void> _save() async {
    final parsed = double.tryParse(_amountCtrl.text.trim().replaceAll(',', ''));
    if (parsed == null || parsed <= 0) {
      setState(() => _errorText = 'Enter a valid amount');
      return;
    }
    if (_type == TransactionType.transfer &&
        (_accountId == null ||
            _toAccountId == null ||
            _accountId == _toAccountId)) {
      setState(() => _errorText = 'Select two different wallets for transfer');
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      final ctrl = ref.read(recurringControllerProvider.notifier);
      final title = _titleCtrl.text.trim().isEmpty
          ? (_type == TransactionType.income
                ? 'Recurring Income'
                : 'Recurring Bill')
          : _titleCtrl.text.trim();
      final notes = _notesCtrl.text.trim();

      final existing = widget.existing;
      if (existing != null) {
        await ctrl.updateRule(
          existing.copyWith(
            title: title,
            type: _type,
            amount: parsed,
            currency: _currency,
            categoryId: _type == TransactionType.transfer ? null : _categoryId,
            clearCategory: _type == TransactionType.transfer,
            accountId: _accountId,
            toAccountId: _type == TransactionType.transfer
                ? _toAccountId
                : null,
            clearToAccount: _type != TransactionType.transfer,
            frequency: _frequency,
            nextDueDate: _nextDueDate,
            autoLog: _autoLog,
            active: _active,
            excludeFromDailySpend: _type == TransactionType.expense
                ? _excludeFromDailySpend
                : false,
            notes: notes.isNotEmpty ? notes : null,
          ),
        );
      } else {
        await ctrl.createRule(
          title: title,
          type: _type,
          amount: parsed,
          currency: _currency,
          categoryId: _categoryId,
          accountId: _accountId,
          toAccountId: _toAccountId,
          frequency: _frequency,
          nextDueDate: _nextDueDate,
          autoLog: _autoLog,
          excludeFromDailySpend: _type == TransactionType.expense
              ? _excludeFromDailySpend
              : false,
          notes: notes,
        );
      }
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
        title: const Text('Delete Recurring Rule?'),
        content: Text(
          'Removes "${existing.title}" from your recurring schedule. Previously logged transactions remain.',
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref
        .read(recurringControllerProvider.notifier)
        .deleteRule(existing.ruleId);
    HapticFeedback.lightImpact();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEditing = widget.existing != null;
    final categoriesMap =
        ref.watch(categoriesMapProvider).asData?.value ?? const {};
    final accountsMap =
        ref.watch(accountsMapProvider).asData?.value ?? const {};
    final category = _categoryId != null ? categoriesMap[_categoryId!] : null;
    final account = _accountId != null ? accountsMap[_accountId!] : null;
    final toAccount = _toAccountId != null ? accountsMap[_toAccountId!] : null;

    final currencyOptions = <String>{
      ...CurrencyCatalog.presets.keys,
      _currency,
    }.toList();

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
                      isEditing
                          ? 'Edit Recurring Rule'
                          : 'New Recurring Bill / Income',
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
                      tooltip: 'Delete Rule',
                    ),
                ],
              ),
              const SizedBox(height: 14),

              HyperSegmentedControl<TransactionType>(
                selected: _type,
                onChanged: _switchType,
                segments: const [
                  HyperSegment(
                    value: TransactionType.expense,
                    label: 'Bill / Sub',
                    icon: Icons.arrow_upward_rounded,
                  ),
                  HyperSegment(
                    value: TransactionType.income,
                    label: 'Income',
                    icon: Icons.arrow_downward_rounded,
                  ),
                  HyperSegment(
                    value: TransactionType.transfer,
                    label: 'Transfer',
                    icon: Icons.swap_horiz_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              TextField(
                controller: _titleCtrl,
                textCapitalization: TextCapitalization.sentences,
                autofocus: !isEditing,
                decoration: InputDecoration(
                  labelText: 'Title',
                  hintText: _type == TransactionType.income
                      ? 'e.g. Monthly Salary, Freelance Retainer'
                      : 'e.g. Rent, PLDT Fiber, Spotify, Meralco',
                ),
              ),
              const SizedBox(height: 12),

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
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: InputDecoration(
                        labelText: 'Amount',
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

              const SizedBox(height: 14),
              Text(
                'Repeat Frequency',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: RecurringFrequency.values.map((freq) {
                  final selected = _frequency == freq;
                  return ChoiceChip(
                    label: Text(freq.label),
                    selected: selected,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() => _frequency = freq);
                    },
                  );
                }).toList(),
              ),

              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primary.withValues(
                    alpha: 0.14,
                  ),
                  foregroundColor: theme.colorScheme.primary,
                  child: const Icon(Icons.event_repeat_rounded, size: 20),
                ),
                title: const Text('Next Due Date'),
                subtitle: Text(DateFormat.yMMMd().format(_nextDueDate)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _pickDueDate,
              ),

              if (_type != TransactionType.transfer)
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
                  subtitle: Text(category?.name ?? 'Select category'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _pickCategory,
                ),

              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: (account?.color ?? theme.colorScheme.primary)
                      .withValues(alpha: 0.16),
                  foregroundColor: account?.color ?? theme.colorScheme.primary,
                  child: Icon(
                    account?.icon ?? Icons.account_balance_wallet_outlined,
                    size: 20,
                  ),
                ),
                title: Text(
                  _type == TransactionType.transfer
                      ? 'From Wallet'
                      : (_type == TransactionType.income
                            ? 'Deposit To Wallet'
                            : 'Wallet / Card'),
                ),
                subtitle: Text(account?.name ?? 'Select wallet'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickAccount(isDestination: false),
              ),

              if (_type == TransactionType.transfer)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor:
                        (toAccount?.color ?? theme.colorScheme.secondary)
                            .withValues(alpha: 0.16),
                    foregroundColor:
                        toAccount?.color ?? theme.colorScheme.secondary,
                    child: Icon(
                      toAccount?.icon ?? Icons.account_balance_wallet_outlined,
                      size: 20,
                    ),
                  ),
                  title: const Text('To Wallet'),
                  subtitle: Text(toAccount?.name ?? 'Select destination'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _pickAccount(isDestination: true),
                ),

              if (_type == TransactionType.expense)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _excludeFromDailySpend,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    setState(() => _excludeFromDailySpend = v);
                  },
                  title: const Text(
                    'Fixed Bill (Exclude from Daily Gauge)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Counts in Bills Paid & Monthly Spending without turning today\'s Daily Spend gauge red.',
                  ),
                ),

              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _autoLog,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _autoLog = v);
                },
                title: const Text(
                  'Auto-log on due date',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Automatically posts to Finance when due; otherwise prompts you with one-tap Log Now.',
                ),
              ),

              if (isEditing)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _active,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    setState(() => _active = v);
                  },
                  title: const Text(
                    'Active Schedule',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),

              const SizedBox(height: 8),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notes (Optional)',
                  hintText: 'Account #, reference, or reminder',
                ),
              ),

              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(isEditing ? 'Save Rule' : 'Add Recurring Rule'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
