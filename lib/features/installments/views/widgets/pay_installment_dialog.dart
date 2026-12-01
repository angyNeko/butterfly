// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/money_format.dart';
import '../../../accounts/controllers/accounts_controller.dart';
import '../../../accounts/models/account_model.dart';
import '../../controllers/installments_controller.dart';
import '../../models/installment_plan_model.dart';

/// Prompts the user to pay an unpaid [InstallmentMini] (picking which wallet
/// paid or marking paid externally), updating card Owed, Available Credit,
/// paying wallet, and Option 1 Daily Spend in one tap.
Future<bool?> showPayInstallmentMiniDialog(
  BuildContext context, {
  required InstallmentPlan plan,
  required InstallmentMini mini,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _PayInstallmentMiniDialog(plan: plan, mini: mini),
  );
}

class _PayInstallmentMiniDialog extends ConsumerStatefulWidget {
  final InstallmentPlan plan;
  final InstallmentMini mini;

  const _PayInstallmentMiniDialog({required this.plan, required this.mini});

  @override
  ConsumerState<_PayInstallmentMiniDialog> createState() =>
      _PayInstallmentMiniDialogState();
}

class _PayInstallmentMiniDialogState
    extends ConsumerState<_PayInstallmentMiniDialog> {
  String? _selectedWalletId;
  bool _initializedWallet = false;
  bool _isPartial = false;
  bool _excludeFromDailySpend = true;
  DateTime _paymentDate = DateTime.now();
  late final TextEditingController _partialAmountCtrl;
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final half = widget.mini.remainingAmount / 2;
    _partialAmountCtrl = TextEditingController(
      text: half >= 1 ? half.toStringAsFixed(2) : '',
    );
  }

  @override
  void dispose() {
    _partialAmountCtrl.dispose();
    super.dispose();
  }

  double? get _parsedPartial =>
      double.tryParse(_partialAmountCtrl.text.trim().replaceAll(',', ''));

  bool get _isFuturePaymentDate {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final chosen = DateTime(
      _paymentDate.year,
      _paymentDate.month,
      _paymentDate.day,
    );
    return chosen.isAfter(today);
  }

  Future<void> _pickPaymentDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _paymentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() {
        _paymentDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          now.hour,
          now.minute,
        );
      });
    }
  }

  Future<bool> _confirmFutureDateIfNeeded() async {
    if (!_isFuturePaymentDate) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Future-Dated Payment?'),
        content: Text(
          'Payment date ${DateFormat.yMMMd().format(_paymentDate)} is in the future. '
          'Confirmed payments are normally logged on today\'s date. Proceed anyway?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Change Date'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log Anyway'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _submit() async {
    if (_isPartial) {
      final partial = _parsedPartial;
      if (partial == null || partial <= 0.005) {
        setState(() => _errorText = 'Enter an advance amount > 0');
        return;
      }
      if (!await _confirmFutureDateIfNeeded()) return;
      setState(() {
        _saving = true;
        _errorText = null;
      });
      try {
        await ref
            .read(installmentsControllerProvider.notifier)
            .payMiniPartial(
              plan: widget.plan,
              miniIndex: widget.mini.index,
              amountPaid: partial,
              fromAccountId: _selectedWalletId,
              paidDate: _paymentDate,
              excludeFromDailySpend: _excludeFromDailySpend,
            );
        if (mounted) Navigator.pop(context, true);
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      return;
    }

    if (!await _confirmFutureDateIfNeeded()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(installmentsControllerProvider.notifier)
          .payMini(
            plan: widget.plan,
            miniIndex: widget.mini.index,
            fromAccountId: _selectedWalletId,
            paidDate: _paymentDate,
            excludeFromDailySpend: _excludeFromDailySpend,
          );
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountsControllerProvider).asData?.value ??
        const <AccountBalance>[];
    final payingWallets = balances
        .where(
          (b) =>
              !b.isCreditCard && b.account.accountId != widget.plan.accountId,
        )
        .toList();

    if (!_initializedWallet) {
      _initializedWallet = true;
      if (payingWallets.isNotEmpty) {
        final preferred =
            payingWallets
                .where((b) => b.account.accountId != Account.defaultCashId)
                .firstOrNull ??
            payingWallets.first;
        _selectedWalletId = preferred.account.accountId;
      }
    }

    final plan = widget.plan;
    final mini = widget.mini;
    final cur = plan.currency;
    final remaining = mini.remainingAmount;

    return AlertDialog(
      title: Text('Pay Mini ${mini.index}/${plan.termMonths}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.6,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    mini.hasPartialPayment
                        ? 'Due ${DateFormat.yMMMd().format(mini.dueDate)} · ${formatMoney(mini.paidAmount, cur)} paid already'
                        : 'Due ${DateFormat.yMMMd().format(mini.dueDate)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    formatMoney(remaining, cur),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Full vs. Advance/Partial toggle
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: Text(
                    mini.hasPartialPayment ? 'Pay Left' : 'Full Mini',
                  ),
                  selected: !_isPartial,
                  onSelected: (_) => setState(() {
                    _isPartial = false;
                    _errorText = null;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Advance / Partial'),
                  selected: _isPartial,
                  onSelected: (_) => setState(() {
                    _isPartial = true;
                    _excludeFromDailySpend = true;
                    _errorText = null;
                  }),
                ),
              ],
            ),

            if (_isPartial) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _partialAmountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() => _errorText = null),
                decoration: InputDecoration(
                  labelText: 'Advance Amount ($cur)',
                  prefixText: '$cur ',
                  isDense: true,
                  errorText: _errorText,
                ),
              ),
            ],

            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickPaymentDate,
              icon: const Icon(Icons.event_outlined, size: 17),
              label: Text(
                'Payment Date: ${DateFormat.yMMMd().format(_paymentDate)}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_isFuturePaymentDate) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 17,
                      color: Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Future date selected. Confirmed payments normally use today\'s date.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFFF59E0B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _selectedWalletId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pay From Wallet',
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('External / No wallet debit'),
                ),
                for (final b in payingWallets)
                  DropdownMenuItem<String?>(
                    value: b.account.accountId,
                    child: Text(
                      '${b.account.name} (${formatMoney(b.currentBalance, b.account.currency)})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (val) => setState(() => _selectedWalletId = val),
            ),
            if (plan.countsMiniPaymentAsSpending) ...[
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _excludeFromDailySpend,
                onChanged: (v) => setState(() => _excludeFromDailySpend = v),
                title: const Text(
                  'Exclude from Daily Gauge',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Still counts in Bills Paid & Monthly Spending.',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              plan.isStandaloneLoan
                  ? (_isPartial
                        ? 'Logs a Bills & Utilities repayment from the selected wallet and keeps this mini open for the remaining balance.'
                        : 'Logs a Bills & Utilities repayment of ${formatMoney(remaining, cur)} in Bills Paid without needing a separate loan wallet.')
                  : (_isPartial
                        ? 'Restores available credit and lowers Total Owed right away, keeping this mini open for the remaining balance.'
                        : (plan.countsMiniPaymentAsSpending
                              ? 'Restores available credit, lowers Total Owed, and counts ${formatMoney(remaining, cur)} in Bills Paid.'
                              : 'Restores available credit and lowers Total Owed without double-counting spending.')),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.check, size: 18),
          label: Text(_isPartial ? 'Pay Advance' : 'Mark Paid'),
        ),
      ],
    );
  }
}
