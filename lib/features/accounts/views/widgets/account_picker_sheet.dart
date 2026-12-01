// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/money_format.dart';
import '../../controllers/accounts_controller.dart';
import '../../models/account_model.dart';
import 'add_edit_account_dialog.dart';

/// Opens a bottom sheet to select an active wallet/account.
/// Returns:
/// - `accountId` string when chosen
/// - `''` (empty string) when cleared (if [allowClear] is true)
/// - `null` when dismissed without selection
Future<String?> showAccountPickerSheet(
  BuildContext context, {
  String? selectedAccountId,
  String? excludeAccountId,
  Set<AccountType>? allowedTypes,
  bool allowClear = false,
  String title = 'Select Wallet',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _AccountPickerSheet(
      selectedAccountId: selectedAccountId,
      excludeAccountId: excludeAccountId,
      allowedTypes: allowedTypes,
      allowClear: allowClear,
      title: title,
    ),
  );
}

class _AccountPickerSheet extends ConsumerWidget {
  final String? selectedAccountId;
  final String? excludeAccountId;
  final Set<AccountType>? allowedTypes;
  final bool allowClear;
  final String title;

  const _AccountPickerSheet({
    required this.selectedAccountId,
    required this.excludeAccountId,
    required this.allowedTypes,
    required this.allowClear,
    required this.title,
  });

  Future<void> _createNew(BuildContext context) async {
    final created = await showAddEditAccountDialog(context);
    if (created != null &&
        context.mounted &&
        (allowedTypes == null || allowedTypes!.contains(created.type))) {
      Navigator.pop(context, created.accountId);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(accountsControllerProvider);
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
                  onPressed: () => _createNew(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New Wallet'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(),
            Flexible(
              child: accountsAsync.when(
                loading: () => const SizedBox(
                  height: 160,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Error: $e'),
                ),
                data: (balances) {
                  final visible = balances
                      .where(
                        (b) =>
                            b.account.accountId != excludeAccountId &&
                            (allowedTypes == null ||
                                allowedTypes!.contains(b.account.type)),
                      )
                      .toList();

                  final grouped = <String, List<AccountBalance>>{};
                  for (final item in visible) {
                    final groupKey = item.account.effectiveSourceName;
                    grouped
                        .putIfAbsent(groupKey, () => <AccountBalance>[])
                        .add(item);
                  }
                  final showGroupHeaders = grouped.length > 1;

                  Widget buildTile(AccountBalance item) {
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: item.account.color.withValues(
                          alpha: 0.16,
                        ),
                        foregroundColor: item.account.color,
                        child: Icon(item.account.icon, size: 20),
                      ),
                      title: Text(
                        item.account.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        item.availableCredit != null
                            ? '${item.account.subtitle} • Owed ${formatMoney(item.amountOwed, item.account.currency)}'
                            : item.account.subtitle,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                formatMoney(
                                  item.availableCredit ?? item.currentBalance,
                                  item.account.currency,
                                ),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              if (item.availableCredit != null)
                                Text(
                                  'Avail. limit',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                          if (selectedAccountId == item.account.accountId) ...[
                            const SizedBox(width: 8),
                            Icon(
                              Icons.check_circle,
                              color: theme.colorScheme.primary,
                              size: 20,
                            ),
                          ],
                        ],
                      ),
                      onTap: () =>
                          Navigator.pop(context, item.account.accountId),
                    );
                  }

                  return ListView(
                    shrinkWrap: true,
                    children: [
                      if (allowClear && selectedAccountId != null)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor:
                                theme.colorScheme.surfaceContainerHighest,
                            child: const Icon(Icons.clear, size: 18),
                          ),
                          title: const Text('No Wallet'),
                          onTap: () => Navigator.pop(context, ''),
                        ),
                      for (final entry in grouped.entries) ...[
                        if (showGroupHeaders)
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 2),
                            child: Text(
                              entry.key,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        for (final item in entry.value) buildTile(item),
                      ],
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
