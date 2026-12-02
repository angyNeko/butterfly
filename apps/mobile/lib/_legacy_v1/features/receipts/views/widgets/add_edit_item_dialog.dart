// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../models/item_model.dart';

class AddOrEditItemDialog extends StatefulWidget {
  final Item? existingItem;
  final String currency;
  final Future<void> Function(String name, double price, int qty) onSubmit;

  const AddOrEditItemDialog({
    super.key,
    this.existingItem,
    required this.currency,
    required this.onSubmit,
  });

  @override
  State<AddOrEditItemDialog> createState() => _AddOrEditItemDialogState();
}

class _AddOrEditItemDialogState extends State<AddOrEditItemDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _qtyController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.existingItem?.itemName ?? '',
    );
    _priceController = TextEditingController(
      text: widget.existingItem != null
          ? widget.existingItem!.itemPrice.toStringAsFixed(2)
          : '',
    );
    _qtyController = TextEditingController(text: '1');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    final name = _nameController.text.trim();
    final priceText = _priceController.text.trim();
    if (name.isEmpty || priceText.isEmpty) return;

    final price = double.tryParse(priceText) ?? 0.0;
    final qty = int.tryParse(_qtyController.text.trim()) ?? 1;

    await widget.onSubmit(name, price, qty);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingItem != null;

    return AlertDialog(
      title: Text(isEditing ? 'Edit Item' : 'New Item'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Item Name',
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _priceController,
                    decoration: InputDecoration(
                      labelText: 'Price',
                      border: const OutlineInputBorder(),
                      prefixText: widget.currency,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
                if (!isEditing) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 1,
                    child: TextField(
                      controller: _qtyController,
                      decoration: const InputDecoration(
                        labelText: 'Qty',
                        border: OutlineInputBorder(),
                        helperText: 'Creates 1 per qty',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _handleSubmit,
          child: Text(isEditing ? 'Update' : 'Add'),
        ),
      ],
    );
  }
}
