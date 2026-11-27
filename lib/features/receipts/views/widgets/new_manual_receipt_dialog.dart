import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../accounts/controllers/accounts_controller.dart';
import '../../../accounts/views/widgets/account_picker_sheet.dart';
import '../../../categories/controllers/categories_controller.dart';
import '../../../categories/models/category_model.dart';
import '../../../categories/views/widgets/category_picker_sheet.dart';
import '../../controllers/receipts_controller.dart';
import '../../models/receipt_model.dart';

/// Opens a dialog to create a manual receipt with Store, Date, optional
/// Category, and optional Paid With Wallet. Returns the created [Receipt].
Future<Receipt?> showNewManualReceiptDialog(BuildContext context) {
  return showDialog<Receipt?>(
    context: context,
    builder: (context) => const _NewManualReceiptDialog(),
  );
}

class _NewManualReceiptDialog extends ConsumerStatefulWidget {
  const _NewManualReceiptDialog();

  @override
  ConsumerState<_NewManualReceiptDialog> createState() =>
      _NewManualReceiptDialogState();
}

class _NewManualReceiptDialogState
    extends ConsumerState<_NewManualReceiptDialog> {
  final _storeController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  String? _categoryId;
  String? _accountId;
  bool _saving = false;

  @override
  void dispose() {
    _storeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final store = _storeController.text.trim();
    if (store.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final receipt = await ref
          .read(receiptsControllerProvider.notifier)
          .createManualReceipt(
            store: store,
            date: _selectedDate,
            categoryId: _categoryId,
            accountId: _accountId,
          );
      if (mounted) Navigator.pop(context, receipt);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesMap =
        ref.watch(categoriesMapProvider).asData?.value ?? const {};
    final accountsMap = ref.watch(accountsMapProvider).asData?.value ?? const {};
    final category = _categoryId != null ? categoriesMap[_categoryId!] : null;
    final account = _accountId != null ? accountsMap[_accountId!] : null;

    return AlertDialog(
      title: const Text('New Manual Receipt'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _storeController,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Store or Place',
                hintText: 'e.g. Jollibee, Grab, Dinner',
                prefixIcon: Icon(Icons.storefront_outlined),
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_outlined, size: 20),
              title: Text(DateFormat.yMMMd().format(_selectedDate)),
              trailing: const Text('Change'),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) {
                  setState(() => _selectedDate = picked);
                }
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                category?.icon ?? Icons.label_outline,
                size: 20,
                color: category?.color,
              ),
              title: Text(category?.name ?? 'Category (Optional)'),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () async {
                final selected = await showCategoryPickerSheet(
                  context,
                  filterType: CategoryType.expense,
                  selectedCategoryId: _categoryId,
                  allowClear: true,
                  title: 'Receipt Category',
                );
                if (selected != null) {
                  setState(
                    () => _categoryId = selected.isEmpty ? null : selected,
                  );
                }
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                account?.icon ?? Icons.account_balance_wallet_outlined,
                size: 20,
                color: account?.color,
              ),
              title: Text(account?.name ?? 'Paid With Wallet (Optional)'),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () async {
                final selected = await showAccountPickerSheet(
                  context,
                  selectedAccountId: _accountId,
                  allowClear: true,
                  title: 'Paid With Wallet',
                );
                if (selected != null) {
                  setState(
                    () => _accountId = selected.isEmpty ? null : selected,
                  );
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Create'),
        ),
      ],
    );
  }
}
