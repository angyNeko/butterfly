// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

/// Prompts the user to enter a custom currency symbol or ISO code.
/// Returns the trimmed input, or null if cancelled/empty.
Future<String?> showCustomCurrencyDialog(
  BuildContext context, {
  String initialValue = '',
  String title = 'Custom Currency Symbol',
  String labelText = 'Currency Symbol / Code',
}) async {
  final controller = TextEditingController(text: initialValue);
  try {
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: labelText,
            hintText: 'e.g. CHF, R\$, kr, ฿',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (val) => Navigator.pop(context, val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null || result.isEmpty) return null;
    return result;
  } finally {
    controller.dispose();
  }
}
