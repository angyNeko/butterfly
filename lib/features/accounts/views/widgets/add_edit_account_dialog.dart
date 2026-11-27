import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency_catalog.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../controllers/accounts_controller.dart';
import '../../models/account_model.dart';

/// Opens a dialog to create or edit an [Account] (wallet / card / bank).
/// Returns the saved [Account] (or `null` if cancelled / archived).
Future<Account?> showAddEditAccountDialog(
  BuildContext context, {
  Account? existing,
}) {
  return showDialog<Account?>(
    context: context,
    builder: (context) => _AddEditAccountDialog(existing: existing),
  );
}

class _AddEditAccountDialog extends ConsumerStatefulWidget {
  final Account? existing;

  const _AddEditAccountDialog({this.existing});

  @override
  ConsumerState<_AddEditAccountDialog> createState() =>
      _AddEditAccountDialogState();
}

class _AddEditAccountDialogState extends ConsumerState<_AddEditAccountDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _balanceCtrl;
  late final TextEditingController _lastFourCtrl;
  late final TextEditingController _keywordsCtrl;

  late AccountType _type;
  late String _currency;
  late int _colorValue;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final defaultCurrency = ref.read(currencyProvider);

    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _balanceCtrl = TextEditingController(
      text: existing != null
          ? existing.openingBalance.toStringAsFixed(2)
          : '0.00',
    );
    _lastFourCtrl = TextEditingController(text: existing?.lastFourDigits ?? '');
    _keywordsCtrl = TextEditingController(
      text: existing?.matchKeywords.join(', ') ?? '',
    );
    _type = existing?.type ?? AccountType.ewallet;
    _currency = existing?.currency ?? defaultCurrency;
    _colorValue = existing?.colorValue ?? Account.selectableColors.first;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    _lastFourCtrl.dispose();
    _keywordsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    final balance =
        double.tryParse(_balanceCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
    final digits = _lastFourCtrl.text.trim();
    final keywords = _keywordsCtrl.text
        .split(',')
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList();

    setState(() => _saving = true);
    try {
      final ctrl = ref.read(accountsControllerProvider.notifier);
      final existing = widget.existing;
      if (existing != null) {
        existing.name = name;
        existing.type = _type;
        existing.currency = _currency;
        existing.openingBalance = balance;
        existing.lastFourDigits = digits.isNotEmpty ? digits : null;
        existing.matchKeywords = keywords;
        existing.colorValue = _colorValue;
        await ctrl.updateAccount(existing);
        if (mounted) Navigator.pop(context, existing);
      } else {
        final created = await ctrl.addAccount(
          name: name,
          type: _type,
          currency: _currency,
          openingBalance: balance,
          lastFourDigits: digits.isNotEmpty ? digits : null,
          matchKeywords: keywords,
          colorValue: _colorValue,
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
    await ref.read(accountsControllerProvider.notifier).archiveAccount(existing);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final theme = Theme.of(context);
    final currencyOptions = <String>{
      ...CurrencyCatalog.presets.keys,
      _currency,
    }.toList();

    return AlertDialog(
      title: Text(isEditing ? 'Edit Wallet' : 'New Wallet'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameCtrl,
              autofocus: !isEditing,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Wallet Name',
                hintText: 'e.g. GCash, BDO Visa, Maya',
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
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: _currency,
                    decoration: const InputDecoration(labelText: 'Currency'),
                    items: [
                      for (final symbol in currencyOptions)
                        DropdownMenuItem(
                          value: symbol,
                          child: Text(CurrencyCatalog.shortLabel(symbol)),
                        ),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _currency = val);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _balanceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Opening Balance',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _lastFourCtrl,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: 'Last 4 Digits (Optional)',
                hintText: 'e.g. 4242',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _keywordsCtrl,
              decoration: const InputDecoration(
                labelText: 'Notification Keywords (Optional)',
                hintText: 'e.g. GCash, BDO, Visa',
              ),
            ),
            const SizedBox(height: 14),
            Text('Color', style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cVal in Account.selectableColors)
                  InkWell(
                    onTap: () => setState(() => _colorValue = cVal),
                    borderRadius: BorderRadius.circular(20),
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: Color(cVal),
                      child: _colorValue == cVal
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
