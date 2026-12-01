// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/currency_catalog.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../controllers/accounts_controller.dart';
import '../../models/account_model.dart';

/// Opens a dialog to create or edit an [Account] (wallet / card / bank).
/// Returns the saved [Account] (or `null` if cancelled / archived).
Future<Account?> showAddEditAccountDialog(
  BuildContext context, {
  Account? existing,
  String? initialSourceName,
}) {
  return showDialog<Account?>(
    context: context,
    builder: (context) => _AddEditAccountDialog(
      existing: existing,
      initialSourceName: initialSourceName,
    ),
  );
}

class _AddEditAccountDialog extends ConsumerStatefulWidget {
  final Account? existing;
  final String? initialSourceName;

  const _AddEditAccountDialog({this.existing, this.initialSourceName});

  @override
  ConsumerState<_AddEditAccountDialog> createState() =>
      _AddEditAccountDialogState();
}

class _AddEditAccountDialogState extends ConsumerState<_AddEditAccountDialog> {
  late final TextEditingController _sourceCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _balanceCtrl;
  late final TextEditingController _creditLimitCtrl;
  late final TextEditingController _lastFourCtrl;
  late final TextEditingController _keywordsCtrl;

  late AccountType _type;
  late String _currency;
  late int _colorValue;
  late bool _showOnHome;
  DateTime? _openingBalanceAt;
  bool _userPickedColor = false;
  bool _userEditedSource = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final defaultCurrency = ref.read(currencyProvider);
    final initialSource =
        existing?.sourceName ??
        (existing != null ? Account.inferSourceName(existing.name) : null) ??
        widget.initialSourceName ??
        '';

    _type = existing?.type ?? AccountType.ewallet;
    _sourceCtrl = TextEditingController(text: initialSource);
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    if (existing == null) {
      _nameCtrl.addListener(_onNameChanged);
      _sourceCtrl.addListener(_onSourceChanged);
    }
    final initialBal = existing != null
        ? (_type == AccountType.creditCard
              ? (existing.openingBalance <= 0
                    ? (-existing.openingBalance).toStringAsFixed(2)
                    : existing.openingBalance.toStringAsFixed(2))
              : existing.openingBalance.toStringAsFixed(2))
        : '0.00';
    _balanceCtrl = TextEditingController(text: initialBal);
    _creditLimitCtrl = TextEditingController(
      text: (existing?.creditLimit != null && existing!.creditLimit! > 0)
          ? existing.creditLimit!.toStringAsFixed(2)
          : '',
    );
    _lastFourCtrl = TextEditingController(text: existing?.lastFourDigits ?? '');
    _keywordsCtrl = TextEditingController(
      text: existing?.matchKeywords.join(', ') ?? '',
    );
    _currency = existing?.currency ?? defaultCurrency;
    final initialBrandColor = existing == null && initialSource.isNotEmpty
        ? Account.suggestColorForName(initialSource)
        : null;
    _colorValue =
        existing?.colorValue ??
        initialBrandColor ??
        Account.selectableColors.first;
    _showOnHome = existing?.showOnHome ?? true;
    _openingBalanceAt = existing?.openingBalanceAt;
    _userPickedColor = existing != null;
    _userEditedSource = existing != null || initialSource.isNotEmpty;
  }

  void _onSourceChanged() {
    if (_userPickedColor) return;
    final suggested = Account.suggestColorForName(
      '${_sourceCtrl.text} ${_nameCtrl.text}',
    );
    if (suggested != null && suggested != _colorValue && mounted) {
      setState(() => _colorValue = suggested);
    }
  }

  void _onNameChanged() {
    if (!_userEditedSource) {
      final inferred = Account.inferSourceName(_nameCtrl.text);
      if (inferred != null && _sourceCtrl.text != inferred) {
        _sourceCtrl.text = inferred;
      }
    }
    if (_userPickedColor) return;
    final suggested = Account.suggestColorForName(
      '${_nameCtrl.text} ${_sourceCtrl.text}',
    );
    if (suggested != null && suggested != _colorValue && mounted) {
      setState(() => _colorValue = suggested);
    }
  }

  @override
  void dispose() {
    _sourceCtrl.dispose();
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    _creditLimitCtrl.dispose();
    _lastFourCtrl.dispose();
    _keywordsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    final rawBalance =
        double.tryParse(_balanceCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
    // For Credit Cards, the user enters how much is currently owed (e.g. 3500),
    // which maps to openingBalance = -3500 so paying the card brings it back to 0.
    final openingBalance = _type == AccountType.creditCard
        ? -rawBalance.abs()
        : rawBalance;
    final parsedLimit = double.tryParse(
      _creditLimitCtrl.text.trim().replaceAll(',', ''),
    );
    final creditLimit =
        _type == AccountType.creditCard &&
            parsedLimit != null &&
            parsedLimit > 0
        ? parsedLimit
        : null;
    final digits = _lastFourCtrl.text.trim();
    final keywords = _keywordsCtrl.text
        .split(',')
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList();

    final source = _sourceCtrl.text.trim();
    final cleanSource = source.isNotEmpty ? source : null;

    setState(() => _saving = true);
    try {
      final ctrl = ref.read(accountsControllerProvider.notifier);
      final existing = widget.existing;
      if (existing != null) {
        existing.name = name;
        existing.type = _type;
        existing.currency = _currency;
        existing.creditLimit = creditLimit;
        existing.lastFourDigits = digits.isNotEmpty ? digits : null;
        existing.matchKeywords = keywords;
        existing.colorValue = _colorValue;
        existing.sourceName = cleanSource;
        existing.showOnHome = _showOnHome;
        existing.openingBalanceAt = _openingBalanceAt;
        await ctrl.updateAccount(existing);
        if (_openingBalanceAt != null) {
          await ctrl.setOpeningBalanceAnchor(existing, _openingBalanceAt);
        }
        if (mounted) Navigator.pop(context, existing);
      } else {
        final now = DateTime.now();
        final effectiveAnchor =
            _openingBalanceAt ??
            (openingBalance.abs() >= 0.005
                ? DateTime(now.year, now.month, now.day)
                : null);
        final created = await ctrl.addAccount(
          name: name,
          type: _type,
          currency: _currency,
          openingBalance: openingBalance,
          openingBalanceAt: effectiveAnchor,
          creditLimit: creditLimit,
          lastFourDigits: digits.isNotEmpty ? digits : null,
          matchKeywords: keywords,
          colorValue: _colorValue,
          sourceName: cleanSource,
          showOnHome: _showOnHome,
        );
        if (mounted) Navigator.pop(context, created);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _archive() async {
    final existing = widget.existing;
    if (existing == null || existing.isDefault) return;
    await ref
        .read(accountsControllerProvider.notifier)
        .archiveAccount(existing);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final isCreditCard = _type == AccountType.creditCard;
    final theme = Theme.of(context);
    final currencyOptions = <String>{
      ...CurrencyCatalog.presets.keys,
      _currency,
    }.toList();

    return AlertDialog(
      title: Text(
        isEditing
            ? (isCreditCard ? 'Edit Credit Card' : 'Edit Wallet')
            : (isCreditCard ? 'New Credit Card' : 'New Wallet'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _sourceCtrl,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                _userEditedSource = true;
                setState(() {});
              },
              decoration: const InputDecoration(
                labelText: 'Source / Provider (Optional)',
                hintText: 'e.g. Maya, BPI, BDO, GCash, Atome',
                helperText:
                    'Groups wallets, savings & cards under one bank/app',
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 34,
              child: Builder(
                builder: (context) {
                  final existingAccounts =
                      ref.watch(accountsControllerProvider).asData?.value ??
                      const <AccountBalance>[];
                  final chipSources = <String>{
                    for (final b in existingAccounts)
                      b.account.effectiveSourceName,
                    ...Account.knownSources,
                  }.toList();
                  final currentLower = _sourceCtrl.text.trim().toLowerCase();
                  return ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: chipSources.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final src = chipSources[index];
                      final selected = src.toLowerCase() == currentLower;
                      return ChoiceChip(
                        label: Text(
                          src,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        selected: selected,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) {
                          setState(() {
                            _userEditedSource = true;
                            _sourceCtrl.text = src;
                            if (!_userPickedColor) {
                              final c = Account.suggestColorForName(src);
                              if (c != null) _colorValue = c;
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
            TextField(
              controller: _nameCtrl,
              autofocus: !isEditing,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: isCreditCard ? 'Card Name' : 'Wallet / Bank Name',
                hintText: isCreditCard
                    ? 'e.g. Landers CC, Black CC, BPI Visa'
                    : 'e.g. Maya Wallet, Savings, GCash',
              ),
            ),
            const SizedBox(height: 12),
            Text('Type', style: theme.textTheme.labelMedium),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in AccountType.values)
                  ChoiceChip(
                    avatar: Icon(t.icon, size: 16),
                    label: Text(t.label),
                    selected: _type == t,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _type = t),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (isCreditCard) ...[
              TextField(
                controller: _creditLimitCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Credit Limit ($_currency)',
                  hintText: 'e.g. 50000',
                  helperText: 'Auto-updates as you spend or pay this card',
                ),
              ),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              initialValue: _currency,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Currency'),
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
            if (!isEditing) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _balanceCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: isCreditCard
                      ? 'Starting Balance Owed ($_currency)'
                      : 'Opening Balance ($_currency)',
                  hintText: '0.00',
                  helperText:
                      'Anchored to opening date so older entries do not double-count',
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _openingBalanceAt != null
                        ? 'Balance Anchor: ${DateFormat.yMMMd().format(_openingBalanceAt!)}'
                        : (isEditing
                              ? 'Balance Anchor: Auto (Opening tx)'
                              : 'Balance Anchor: Today (if opening ≠ 0)'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _openingBalanceAt ?? now,
                      firstDate: DateTime(2020),
                      lastDate: now.add(const Duration(days: 365)),
                    );
                    if (picked != null && mounted) {
                      setState(
                        () => _openingBalanceAt = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                        ),
                      );
                    }
                  },
                  child: Text(_openingBalanceAt == null ? 'Set Date' : 'Change'),
                ),
                if (_openingBalanceAt != null)
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    tooltip: 'Clear anchor date',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _openingBalanceAt = null),
                  ),
              ],
            ),
            if (isEditing) ...[
              const SizedBox(height: 4),
              Text(
                'Use Reconcile on the account ledger sheet to adjust your live balance.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _lastFourCtrl,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: 'Last 4 Digits (Optional)',
                hintText: 'e.g. 1234',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _keywordsCtrl,
              decoration: InputDecoration(
                labelText: 'Notification Keywords (Optional)',
                hintText: isCreditCard
                    ? 'e.g. BPI, Visa, BPI Visa'
                    : 'e.g. Maya Wallet, Maya Savings, GCash',
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Show on Home',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
              subtitle: const Text(
                'Pin in Home Wallets & Cards strip',
                style: TextStyle(fontSize: 11.5),
              ),
              value: _showOnHome,
              onChanged: (v) => setState(() => _showOnHome = v),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('Color', style: theme.textTheme.labelMedium),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    Account.colorNameFor(_colorValue) ?? 'Custom',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Color(_colorValue),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in Account.colorPresets)
                  Tooltip(
                    message: preset.name,
                    child: InkWell(
                      onTap: () => setState(() {
                        _colorValue = preset.colorValue;
                        _userPickedColor = true;
                      }),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: preset.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _colorValue == preset.colorValue
                                ? theme.colorScheme.onSurface
                                : Colors.white.withValues(alpha: 0.22),
                            width: _colorValue == preset.colorValue ? 2.4 : 1,
                          ),
                        ),
                        child: _colorValue == preset.colorValue
                            ? Icon(
                                Icons.check_rounded,
                                size: 16,
                                color:
                                    ThemeData.estimateBrightnessForColor(
                                          preset.color,
                                        ) ==
                                        Brightness.light
                                    ? Colors.black87
                                    : Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        if (isEditing && !widget.existing!.isDefault)
          TextButton(
            onPressed: _saving ? null : _archive,
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            child: const Text('Archive'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(isEditing ? 'Save' : 'Create'),
        ),
      ],
    );
  }
}
