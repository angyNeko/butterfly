// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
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
import '../../../settings/controllers/settings_controller.dart';
import '../../controllers/finance_controller.dart';
import '../../models/transaction_model.dart';

Future<void> showAddEditTransactionSheet(
  BuildContext context, {
  FinanceTransaction? existing,
  TransactionType initialType = TransactionType.expense,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) =>
        _AddEditTransactionSheet(existing: existing, initialType: initialType),
  );
}

class _AddEditTransactionSheet extends ConsumerStatefulWidget {
  final FinanceTransaction? existing;
  final TransactionType initialType;

  const _AddEditTransactionSheet({this.existing, required this.initialType});

  @override
  ConsumerState<_AddEditTransactionSheet> createState() =>
      _AddEditTransactionSheetState();
}

class _AddEditTransactionSheetState
    extends ConsumerState<_AddEditTransactionSheet> {
  late TransactionType _type;
  late TextEditingController _amountCtrl;
  late TextEditingController _titleCtrl;
  late TextEditingController _notesCtrl;

  late String _currency;
  String? _categoryId;
  String? _accountId;
  String? _toAccountId;
  late DateTime _date;
  bool _excludeFromDailySpend = false;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final defaultCurrency = ref.read(currencyProvider);

    _type = existing?.type ?? widget.initialType;
    _amountCtrl = TextEditingController(
      text: existing != null ? existing.amount.toStringAsFixed(2) : '',
    );
    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _notesCtrl = TextEditingController(text: existing?.notes ?? '');
    _currency = existing?.currency ?? defaultCurrency;
    _categoryId =
        existing?.categoryId ??
        (_type == TransactionType.income
            ? FinanceCategory.salaryId
            : _type == TransactionType.expense
            ? FinanceCategory.foodDiningId
            : null);
    _accountId = existing?.accountId ?? Account.defaultCashId;
    _toAccountId = existing?.toAccountId;
    _date = existing?.date ?? DateTime.now();
    _excludeFromDailySpend = existing?.excludeFromDailySpend ?? false;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _onTypeChanged(TransactionType next) {
    if (_type == next) return;
    setState(() {
      _type = next;
      _errorText = null;
      if (next == TransactionType.income) {
        _categoryId = FinanceCategory.salaryId;
      } else if (next == TransactionType.expense) {
        _categoryId = FinanceCategory.foodDiningId;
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
          : 'Expense Category',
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
                : _type == TransactionType.transfer
                ? 'From Wallet'
                : 'Paid With Wallet'),
    );
    if (selected == null || selected.isEmpty) return;

    final accountsMap = ref.read(accountsMapProvider).asData?.value ?? const {};
    final pickedAccount = accountsMap[selected];

    setState(() {
      _errorText = null;
      if (isDestination) {
        _toAccountId = selected;
      } else {
        _accountId = selected;
        if (_toAccountId == selected) _toAccountId = null;
        if (pickedAccount != null && widget.existing == null) {
          _currency = pickedAccount.currency;
        }
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      );
    });
  }

  Future<void> _save() async {
    final parsedAmount = double.tryParse(
      _amountCtrl.text.trim().replaceAll(',', ''),
    );
    final isAdjustment = _type == TransactionType.adjustment;
    if (parsedAmount == null ||
        (!isAdjustment && parsedAmount <= 0) ||
        (isAdjustment && parsedAmount.abs() < 0.005)) {
      setState(
        () => _errorText = isAdjustment
            ? 'Please enter a non-zero adjustment amount (positive or negative).'
            : 'Please enter a valid amount greater than 0.',
      );
      return;
    }

    if (_type == TransactionType.transfer) {
      if (_accountId == null || _toAccountId == null) {
        setState(
          () => _errorText = 'Select both source and destination wallets.',
        );
        return;
      }
      if (_accountId == _toAccountId) {
        setState(
          () => _errorText = 'Source and destination wallets must differ.',
        );
        return;
      }
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      final ctrl = ref.read(financeControllerProvider.notifier);
      final title = _titleCtrl.text.trim().isEmpty
          ? (_type == TransactionType.transfer
                ? 'Wallet Transfer'
                : _type.label)
          : _titleCtrl.text.trim();
      final notes = _notesCtrl.text.trim();

      final existing = widget.existing;
      if (existing != null) {
        existing.type = _type;
        existing.amount = parsedAmount;
        existing.currency = _currency;
        existing.title = title;
        existing.notes = notes.isNotEmpty ? notes : null;
        existing.categoryId =
            (_type == TransactionType.transfer || isAdjustment)
            ? null
            : _categoryId;
        existing.accountId = _accountId;
        existing.toAccountId = _type == TransactionType.transfer
            ? _toAccountId
            : null;
        existing.date = _date;
        existing.excludeFromDailySpend = _type == TransactionType.expense
            ? _excludeFromDailySpend
            : false;
        await ctrl.updateTransaction(existing);
      } else {
        await ctrl.addTransaction(
          type: _type,
          amount: parsedAmount,
          currency: _currency,
          title: title,
          categoryId: _categoryId,
          accountId: _accountId,
          toAccountId: _toAccountId,
          notes: notes,
          date: _date,
          excludeFromDailySpend: _excludeFromDailySpend,
        );
      }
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
      builder: (context) => AlertDialog(
        title: const Text('Delete Transaction?'),
        content: Text('Remove "${existing.title}" from your records?'),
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
    if (confirmed != true) return;
    await ref
        .read(financeControllerProvider.notifier)
        .deleteTransaction(existing.txId);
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
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEditing ? 'Edit Transaction' : 'New Transaction',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (isEditing)
                    IconButton(
                      onPressed: _saving ? null : _delete,
                      icon: Icon(
                        Icons.delete_outline,
                        color: theme.colorScheme.error,
                      ),
                      tooltip: 'Delete Transaction',
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Transaction type toggle (HyperOS 4 overflow-proof sliding pill)
              if (_type == TransactionType.adjustment ||
                  _type == TransactionType.collection)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    avatar: Icon(
                      _type == TransactionType.collection
                          ? Icons.handshake_outlined
                          : Icons.tune,
                      size: 16,
                    ),
                    label: Text(
                      _type == TransactionType.collection
                          ? 'Split Collection'
                          : 'Ledger Adjustment',
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                )
              else
                HyperSegmentedControl<TransactionType>(
                  selected: _type,
                  segments: const [
                    HyperSegment(
                      value: TransactionType.expense,
                      label: 'Expense',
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
                  onChanged: _onTypeChanged,
                ),

              const SizedBox(height: 14),

              // Amount + Currency row
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 118,
                    child: DropdownButtonFormField<String>(
                      initialValue: _currency,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Currency',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                      ),
                      items: [
                        for (final symbol in currencyOptions)
                          DropdownMenuItem(
                            value: symbol,
                            child: Text(
                              CurrencyCatalog.shortLabel(symbol),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _currency = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      autofocus: !isEditing,
                      keyboardType: TextInputType.numberWithOptions(
                        decimal: true,
                        signed: _type == TransactionType.adjustment,
                      ),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: InputDecoration(
                        labelText: _type == TransactionType.adjustment
                            ? 'Adjustment (+/-)'
                            : 'Amount',
                        hintText: '0.00',
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              TextField(
                controller: _titleCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: _type == TransactionType.income
                      ? 'Source / Title'
                      : _type == TransactionType.transfer
                      ? 'Description (Optional)'
                      : _type == TransactionType.adjustment
                      ? 'Adjustment Label'
                      : 'Merchant / Title',
                  hintText: _type == TransactionType.income
                      ? 'e.g. Monthly Salary, Freelance'
                      : _type == TransactionType.transfer
                      ? 'e.g. Cash-in to GCash'
                      : _type == TransactionType.adjustment
                      ? 'e.g. Opening Balance, Balance Adjustment'
                      : 'e.g. Coffee, Grab Ride, Electric Bill',
                ),
              ),

              const SizedBox(height: 10),

              // Category selector (hidden for transfers & ledger adjustments)
              if (_type != TransactionType.transfer &&
                  _type != TransactionType.adjustment)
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
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _pickCategory,
                ),

              // Primary wallet selector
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
                            ? 'To Wallet'
                            : 'Wallet'),
                ),
                subtitle: Text(account?.name ?? 'Select wallet'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickAccount(isDestination: false),
              ),

              // Destination wallet selector (Transfer only)
              if (_type == TransactionType.transfer) ...[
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
                  title: Text(
                    toAccount?.isCreditCard == true
                        ? 'Pay Credit Card'
                        : 'To Wallet',
                  ),
                  subtitle: Text(
                    toAccount != null
                        ? (toAccount.isCreditCard
                              ? '${toAccount.name} • Restores credit limit'
                              : toAccount.name)
                        : 'Choose destination wallet or card',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _pickAccount(isDestination: true),
                ),
                if (toAccount?.isCreditCard == true)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.45,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.credit_score_outlined,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Deducts from ${account?.name ?? "source"} and restores ${toAccount!.name} credit limit in real time.',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],

              // Date selector
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  foregroundColor: theme.colorScheme.onSurfaceVariant,
                  child: const Icon(Icons.calendar_today_outlined, size: 18),
                ),
                title: const Text('Date'),
                subtitle: Text(DateFormat.yMMMd().format(_date)),
                trailing: const Icon(Icons.chevron_right),
                onTap: _pickDate,
              ),

              if (_type == TransactionType.expense)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _excludeFromDailySpend,
                  onChanged: (v) => setState(() => _excludeFromDailySpend = v),
                  title: const Text(
                    'Fixed Bill (Exclude from Daily Gauge)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Still counts in Bills Paid, Monthly Spending & Wallet Balance.',
                  ),
                ),

              const SizedBox(height: 6),

              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notes (Optional)',
                  hintText: 'Add details...',
                ),
              ),

              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],

              const SizedBox(height: 16),

              FilledButton(
                onPressed: _saving ? null : _save,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(isEditing ? 'Save Changes' : 'Save Transaction'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
