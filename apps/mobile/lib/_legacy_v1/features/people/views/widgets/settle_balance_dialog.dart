// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/currency_totals.dart';
import '../../../../core/utils/money_format.dart';
import '../../../accounts/controllers/accounts_controller.dart';
import '../../../accounts/models/account_model.dart';
import '../../../accounts/views/widgets/account_picker_sheet.dart';
import '../../../finance/models/transaction_model.dart';
import '../../../notifications/controllers/notification_inbox_controller.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../models/person_model.dart';

class SettleDialogResult {
  final String? accountId;
  final DateTime settledDate;
  final String? note;

  /// Optional existing income/expense transaction (pending notification or
  /// already confirmed wallet entry) to link to the newly created settlement
  /// so the wallet balance is not double-counted.
  final FinanceTransaction? linkedTransaction;

  const SettleDialogResult({
    this.accountId,
    required this.settledDate,
    this.note,
    this.linkedTransaction,
  });
}

/// Confirmation dialog for recording a full or partial settlement with [person],
/// letting the user choose which wallet received or sent the payment, pick or
/// backdate the settlement date, and add an optional note.
/// Returns `null` if cancelled, or a [SettleDialogResult] when confirmed.
Future<SettleDialogResult?> showSettleBalanceDialog(
  BuildContext context, {
  required Person person,
  required int itemCount,
  required CurrencyTotals netBalance,
  String? scopeLabel,
}) {
  return showDialog<SettleDialogResult?>(
    context: context,
    builder: (context) => _SettleBalanceDialog(
      people: [person],
      itemCount: itemCount,
      netBalance: netBalance,
      scopeLabel: scopeLabel,
    ),
  );
}

/// Confirmation dialog for batch-collecting / settling balances across multiple
/// [people] in one atomic transaction sharing the same date, wallet, and note.
Future<SettleDialogResult?> showBatchSettleBalanceDialog(
  BuildContext context, {
  required List<Person> people,
  required int itemCount,
  required CurrencyTotals netBalance,
}) {
  return showDialog<SettleDialogResult?>(
    context: context,
    builder: (context) => _SettleBalanceDialog(
      people: people,
      itemCount: itemCount,
      netBalance: netBalance,
      scopeLabel: 'Batch Collect (${people.length} People)?',
    ),
  );
}

class _SettleBalanceDialog extends ConsumerStatefulWidget {
  final List<Person> people;
  final int itemCount;
  final CurrencyTotals netBalance;
  final String? scopeLabel;

  const _SettleBalanceDialog({
    required this.people,
    required this.itemCount,
    required this.netBalance,
    this.scopeLabel,
  });

  @override
  ConsumerState<_SettleBalanceDialog> createState() =>
      _SettleBalanceDialogState();
}

class _SettleBalanceDialogState extends ConsumerState<_SettleBalanceDialog> {
  String? _selectedAccountId = Account.defaultCashId;
  DateTime _settledDate = DateTime.now();
  late final TextEditingController _noteCtrl;
  FinanceTransaction? _matchedTx;
  bool _linkMatchedTx = true;
  bool _walletManuallyChanged = false;

  @override
  void initState() {
    super.initState();
    _noteCtrl = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshMatchingTransaction();
    });
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshMatchingTransaction() async {
    if (!mounted) return;
    // Match single-currency non-offset settlements (single person or batch
    // where one incoming payment covers the total).
    final nonZero = widget.netBalance.byCurrency.entries
        .where((e) => e.value.abs() >= 0.005)
        .toList();
    if (nonZero.length != 1) {
      if (_matchedTx != null) setState(() => _matchedTx = null);
      return;
    }

    final entry = nonZero.first;
    final matches = await ref
        .read(notificationInboxControllerProvider.notifier)
        .findMatchingTransactionsForSettlement(
          signedAmount: entry.value,
          settlementDate: _settledDate,
          currency: entry.key,
          accountId: _walletManuallyChanged ? _selectedAccountId : null,
        );
    if (!mounted) return;

    final best = matches.firstOrNull;
    setState(() {
      _matchedTx = best;
      if (best != null &&
          !_walletManuallyChanged &&
          best.accountId != null &&
          best.accountId!.isNotEmpty) {
        _selectedAccountId = best.accountId;
      }
    });
  }

  Future<void> _pickWallet(bool isYouOwe) async {
    final selected = await showAccountPickerSheet(
      context,
      selectedAccountId: _selectedAccountId,
      allowedTypes: const {
        AccountType.cash,
        AccountType.ewallet,
        AccountType.bank,
      },
      allowClear: true,
      title: isYouOwe ? 'Pay From Wallet' : 'Received Into Wallet',
    );
    if (selected == null) return;
    setState(() {
      _walletManuallyChanged = true;
      _selectedAccountId = selected.isEmpty ? null : selected;
    });
    await _refreshMatchingTransaction();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _settledDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'Date Settled',
    );
    if (picked == null) return;
    final isToday =
        picked.year == now.year &&
        picked.month == now.month &&
        picked.day == now.day;
    setState(() {
      _settledDate = isToday
          ? now
          : DateTime(picked.year, picked.month, picked.day, 12, 0);
    });
    await _refreshMatchingTransaction();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cur = ref.watch(currencyProvider);
    final accountsMap =
        ref.watch(accountsMapProvider).asData?.value ?? const {};
    final account = _selectedAccountId != null
        ? accountsMap[_selectedAccountId!]
        : null;

    final isBatch = widget.people.length > 1;
    final isYouOwe = widget.netBalance.isNetYouOwe;
    final isOffset = !widget.netBalance.hasNonZeroBalance;
    final amountText = isYouOwe
        ? widget.netBalance.abs().format(cur)
        : widget.netBalance.format(cur);
    final itemLabel =
        '${widget.itemCount} ${widget.itemCount == 1 ? "item" : "items"}';

    final now = DateTime.now();
    final isToday =
        _settledDate.year == now.year &&
        _settledDate.month == now.month &&
        _settledDate.day == now.day;
    final dateLabel = isToday
        ? 'Today (${DateFormat.yMMMd().format(_settledDate)})'
        : DateFormat.yMMMd().format(_settledDate);

    final String leadText;
    if (isBatch) {
      final names = widget.people.map((p) => p.name).toList();
      final preview = names.length <= 3
          ? names.join(', ')
          : '${names.take(3).join(', ')} +${names.length - 3} more';
      leadText = isYouOwe
          ? 'Settle $itemLabel across ${widget.people.length} people ($preview) for net $amountText paid out?'
          : 'Collect $itemLabel from ${widget.people.length} people ($preview) totaling $amountText?';
    } else {
      final personName = widget.people.first.name;
      if (isOffset) {
        leadText =
            'Mark $itemLabel as settled with $personName (both sides cancel out to $amountText)?';
      } else if (isYouOwe) {
        leadText =
            'Record that you paid $personName $amountText for $itemLabel?';
      } else {
        leadText =
            'Record that $personName paid you $amountText for $itemLabel?';
      }
    }

    return AlertDialog(
      title: Text(widget.scopeLabel ?? 'Settle Balance?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(leadText),
            const SizedBox(height: 6),
            Text(
              'Items stay tagged so everyone else\'s shares (including yours) remain accurate. You can undo this later from settlement history.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.primary.withValues(
                  alpha: 0.14,
                ),
                foregroundColor: theme.colorScheme.primary,
                child: const Icon(Icons.event_available_outlined, size: 18),
              ),
              title: Text(
                'Date Settled',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              subtitle: Text(
                dateLabel,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: _pickDate,
            ),
            if (!isOffset) ...[
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor:
                      (account?.color ??
                              theme.colorScheme.surfaceContainerHighest)
                          .withValues(alpha: 0.16),
                  foregroundColor:
                      account?.color ?? theme.colorScheme.onSurfaceVariant,
                  child: Icon(
                    account?.icon ?? Icons.account_balance_wallet_outlined,
                    size: 18,
                  ),
                ),
                title: Text(
                  isYouOwe ? 'Pay From Wallet' : 'Receive Into Wallet',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                subtitle: Text(
                  account?.name ?? 'No wallet (don\'t update balances)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => _pickWallet(isYouOwe),
              ),
            ],
            if (!isOffset && _matchedTx != null) ...[
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final tx = _matchedTx!;
                  final txAccName = tx.accountId != null
                      ? accountsMap[tx.accountId!]?.name
                      : null;
                  final statusLabel = tx.isPending
                      ? 'Pending notification'
                      : 'Already logged';
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () =>
                        setState(() => _linkMatchedTx = !_linkMatchedTx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer.withValues(
                          alpha: _linkMatchedTx ? 0.45 : 0.18,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: _linkMatchedTx ? 0.45 : 0.2,
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              value: _linkMatchedTx,
                              onChanged: (v) => setState(
                                () => _linkMatchedTx = v ?? false,
                              ),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Link to "${tx.title}" (${formatMoney(tx.amount, tx.currency.isEmpty ? cur : tx.currency)})',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$statusLabel${txAccName != null ? " · $txAccName" : ""} · Prevents double-counting',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Payday batch, GCash transfer',
                isDense: true,
              ),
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
          onPressed: () {
            final cleanNote = _noteCtrl.text.trim();
            Navigator.pop(
              context,
              SettleDialogResult(
                accountId: isOffset ? null : _selectedAccountId,
                settledDate: _settledDate,
                note: cleanNote.isEmpty ? null : cleanNote,
                linkedTransaction:
                    (!isOffset && _linkMatchedTx) ? _matchedTx : null,
              ),
            );
          },
          child: Text(
            isBatch
                ? (isYouOwe ? 'Settle All' : 'Collect All')
                : (isYouOwe ? 'Mark Paid' : 'Settle'),
          ),
        ),
      ],
    );
  }
}
