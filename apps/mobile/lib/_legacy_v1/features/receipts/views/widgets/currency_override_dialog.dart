// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../core/utils/currency_catalog.dart';
import '../../../settings/views/widgets/custom_currency_dialog.dart';

/// Prompts the user to pick a per-receipt currency override (or revert to default).
/// Returns:
/// - `''` (empty string) to clear the override and use the default currency
/// - a non-empty currency symbol/code to override
/// - `null` if cancelled
Future<String?> showReceiptCurrencyDialog(
  BuildContext context, {
  required String? currentOverride,
  required String defaultCurrency,
}) async {
  final isCustom =
      currentOverride != null &&
      currentOverride.isNotEmpty &&
      !CurrencyCatalog.quickSymbols.contains(currentOverride);

  final selected = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Currency for this Receipt'),
      children: [
        ListTile(
          leading: const Icon(Icons.restore),
          title: Text('Use Default ($defaultCurrency)'),
          selected: currentOverride == null || currentOverride.isEmpty,
          onTap: () => Navigator.pop(context, '__DEFAULT__'),
        ),
        const Divider(),
        for (final symbol in CurrencyCatalog.quickSymbols)
          ListTile(
            leading: Text(
              symbol,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            title: Text(CurrencyCatalog.nameLabel(symbol)),
            selected: currentOverride == symbol,
            onTap: () => Navigator.pop(context, symbol),
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: Text(
            isCustom ? 'Custom ($currentOverride)' : 'Custom Currency...',
          ),
          onTap: () => Navigator.pop(context, '__CUSTOM__'),
        ),
      ],
    ),
  );

  if (selected == null) return null;
  if (selected == '__DEFAULT__') return '';
  if (selected == '__CUSTOM__') {
    if (!context.mounted) return null;
    return showCustomCurrencyDialog(
      context,
      initialValue: currentOverride ?? '',
      title: 'Custom Currency',
      labelText: 'Symbol / Code',
    );
  }
  return selected;
}
