// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

/// Opens a bottom sheet to convert an already-posted liability expense (e.g.
/// a full BNPL or credit-card purchase) — or, when [details] is null, a full
/// or partial revolving credit-card statement balance — into a monthly
/// installment schedule linked to [liabilityAccount] without double-counting
/// the original expense.
Future<bool?> showConvertToInstallmentSheet(
  BuildContext context, {
  EntryWithDetails? details,
  required LedgerAccount liabilityAccount,
  required int principalMinor,
  String? expenseCategoryAccountUuid,
  String? anchorDate,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ConvertToInstallmentSheet(
      details: details,
      liabilityAccount: liabilityAccount,
      principalMinor: principalMinor,
      expenseCategoryAccountUuid: expenseCategoryAccountUuid,
      anchorDate: anchorDate,
    ),
  );
}

class _ConvertToInstallmentSheet extends ConsumerStatefulWidget {
  final EntryWithDetails? details;
  final LedgerAccount liabilityAccount;
  final int principalMinor;
  final String? expenseCategoryAccountUuid;
  final String? anchorDate;

  const _ConvertToInstallmentSheet({
    this.details,
    required this.liabilityAccount,
    required this.principalMinor,
    this.expenseCategoryAccountUuid,
    this.anchorDate,
  });

  @override
  ConsumerState<_ConvertToInstallmentSheet> createState() =>
      _ConvertToInstallmentSheetState();
}

class _ConvertToInstallmentSheetState
    extends ConsumerState<_ConvertToInstallmentSheet> {
  static const _presetTerms = [3, 6, 9, 12];

  late final TextEditingController _nameCtrl;
  final TextEditingController _principalCtrl = TextEditingController();
  late final TextEditingController _monthsCtrl;
  final TextEditingController _monthlyCtrl = TextEditingController();
  late String _anchorDate;
  late String _firstDueDate;
  String? _paymentAccountUuid;
  String? _interestExpenseUuid;
  bool _init = false;
  bool _submitted = false;
  bool _saving = false;

  bool get _isBalanceConversion => widget.details == null;

  @override
  void initState() {
    super.initState();
    final memo =
        (widget.details?.entry.memo ?? widget.details?.merchantName ?? '')
            .trim();
    final defaultName = _isBalanceConversion
        ? '${widget.liabilityAccount.name} Balance Installment'
        : (memo.isEmpty
            ? '${widget.liabilityAccount.name} Installment'
            : '${widget.liabilityAccount.name} · $memo');
    _nameCtrl = TextEditingController(text: defaultName);
    _monthsCtrl = TextEditingController(text: '3');
    _anchorDate = widget.details?.entry.date ??
        widget.anchorDate ??
        formatIsoDate(DateTime.now());
    _firstDueDate = _suggestFirstDueDate(
      _anchorDate,
      widget.liabilityAccount.dueDay,
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _principalCtrl.dispose();
    _monthsCtrl.dispose();
    _monthlyCtrl.dispose();
    super.dispose();
  }

  static String _suggestFirstDueDate(String entryIsoDate, int? dueDay) {
    final base = parseIsoDate(entryIsoDate) ?? DateTime.now();
    if (dueDay != null && dueDay >= 1 && dueDay <= 31) {
      final thisMonthDue = clampCalendarDate(base.year, base.month, dueDay);
      if (thisMonthDue.isAfter(base)) {
        return formatIsoDate(thisMonthDue);
      }
      return formatIsoDate(
        clampCalendarDate(base.year, base.month + 1, dueDay),
      );
    }
    return formatIsoDate(clampCalendarDate(base.year, base.month + 1, base.day));
  }

  void _applyTerm(int months, CurrencySpec spec) {
    _monthsCtrl.text = months.toString();
    final effectivePrincipal = _isBalanceConversion
        ? (parseMinorInput(_principalCtrl.text, spec) ?? widget.principalMinor)
        : widget.principalMinor;
    final perMonth = effectivePrincipal ~/ months;
    _monthlyCtrl.text = editableMajor(perMonth, spec);
  }

  static String? _defaultInterestExpenseUuid(List<LedgerAccount> expenses) {
    if (expenses.isEmpty) return null;
    const patterns = ['interest', 'finance', 'bank', 'fees', 'charge'];
    for (final kw in patterns) {
      final hit = expenses
          .where((a) => a.name.toLowerCase().contains(kw))
          .firstOrNull;
      if (hit != null) return hit.uuid;
    }
    return expenses.first.uuid;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final groups = ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(
      currencies,
      widget.liabilityAccount.currencyCode,
    );

    final userAccounts =
        accounts.where((a) => !a.isSystem && !a.archived).toList();
    final assetAccounts =
        userAccounts.where((a) => a.nature == AccountNature.asset).toList();
    final expenseAccounts =
        userAccounts.where((a) => a.nature == AccountNature.expense).toList();
    final groupById = {for (final g in groups) g.uuid: g};
    final isRevolvingCc = isRevolvingCreditCardAccount(
      widget.liabilityAccount,
      groupById,
    );

    if (!_init && accounts.isNotEmpty) {
      _init = true;
      if (_isBalanceConversion) {
        _principalCtrl.text = editableMajor(widget.principalMinor, spec);
      }
      _applyTerm(3, spec);
      _interestExpenseUuid = _defaultInterestExpenseUuid(expenseAccounts);
    }
    if (!expenseAccounts.any((e) => e.uuid == _interestExpenseUuid)) {
      _interestExpenseUuid = _defaultInterestExpenseUuid(expenseAccounts);
    }

    final effectivePrincipalMinor = _isBalanceConversion
        ? (parseMinorInput(_principalCtrl.text, spec) ?? 0)
        : widget.principalMinor;
    final months = int.tryParse(_monthsCtrl.text.trim()) ?? 0;
    final monthlyMinor = parseMinorInput(_monthlyCtrl.text, spec) ?? 0;
    final totalPayableMinor =
        months > 0 && monthlyMinor > 0 ? monthlyMinor * months : 0;
    final isZeroPercentFloor = totalPayableMinor > 0 &&
        effectivePrincipalMinor > 0 &&
        totalPayableMinor < effectivePrincipalMinor &&
        (effectivePrincipalMinor - totalPayableMinor) < months;
    final totalInterestMinor = totalPayableMinor > effectivePrincipalMinor
        ? totalPayableMinor - effectivePrincipalMinor
        : 0;

    final nameHasError = _submitted && _nameCtrl.text.trim().isEmpty;
    final principalHasError = _submitted && effectivePrincipalMinor <= 0;
    final monthsHasError = _submitted && months < 1;
    final monthlyHasError = _submitted && monthlyMinor <= 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        4,
        18,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              _isBalanceConversion
                  ? 'Convert Balance to Installment'
                  : 'Convert to Installment',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ReportLensColors.cardAndLoanPayments
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: ReportLensColors.cardAndLoanPayments
                      .withValues(alpha: 0.30),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.credit_score_rounded,
                        size: 18,
                        color: ReportLensColors.cardAndLoanPayments,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${widget.liabilityAccount.name} · ${formatMinor(effectivePrincipalMinor > 0 ? effectivePrincipalMinor : widget.principalMinor, spec)}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: ReportLensColors.cardAndLoanPayments,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isBalanceConversion
                        ? 'Converts a full or partial statement balance on ${widget.liabilityAccount.name} into monthly installments. Zero ledger entry is posted today — future payments reduce card liability and book interest as paid.'
                        : (isRevolvingCc
                            ? 'Creates a monthly installment plan on ${widget.liabilityAccount.name}.'
                            : 'Creates a monthly installment plan linked to ${widget.liabilityAccount.name}. Zero duplicate expense is logged — each future payment reduces your balance owed.'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (_isBalanceConversion) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _principalCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: hyperInputDecoration(
                  context,
                  label: 'Principal to Convert (${spec.code})',
                  prefixText: '${spec.symbol} ',
                  required: true,
                  hasError: principalHasError,
                  errorText: 'Enter a valid amount',
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Statement / Anchor Date'),
                subtitle: Text(_anchorDate),
                trailing: const Icon(Icons.calendar_today_rounded, size: 18),
                onTap: () async {
                  final initial = parseIsoDate(_anchorDate) ?? DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: initial,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() => _anchorDate = formatIsoDate(picked));
                  }
                },
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              onChanged: (_) {
                if (_submitted) setState(() {});
              },
              decoration: hyperInputDecoration(
                context,
                label: 'Plan Name',
                required: true,
                hasError: nameHasError,
                errorText: 'Enter a plan name',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final term in _presetTerms)
                  ChoiceChip(
                    label: Text('$term mos'),
                    selected: months == term,
                    onSelected: (_) => setState(() => _applyTerm(term, spec)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 108,
                  child: TextField(
                    controller: _monthsCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (raw) => setState(() {
                      final parsed = int.tryParse(raw.trim());
                      if (parsed != null && parsed >= 1 && parsed <= 120) {
                        final perMonth = widget.principalMinor ~/ parsed;
                        _monthlyCtrl.text = editableMajor(perMonth, spec);
                      }
                    }),
                    decoration: hyperInputDecoration(
                      context,
                      label: 'Months',
                      required: true,
                      hasError: monthsHasError,
                      errorText: '≥ 1',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _monthlyCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: hyperInputDecoration(
                      context,
                      label: 'Monthly Payment (${spec.code})',
                      required: true,
                      hasError: monthlyHasError,
                      errorText: 'Enter > 0',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
              ],
            ),
            if (totalPayableMinor > 0) ...[
              const SizedBox(height: 8),
              Text(
                totalInterestMinor > 0
                    ? 'Total: ${formatMinor(totalPayableMinor, spec)} (${formatMinor(widget.principalMinor, spec)} principal + ${formatMinor(totalInterestMinor, spec)} interest/fee)'
                    : isZeroPercentFloor
                        ? 'Total: ${formatMinor(widget.principalMinor, spec)} · 0% interest (final month +${formatMinor(widget.principalMinor - totalPayableMinor, spec)})'
                        : 'Total: ${formatMinor(totalPayableMinor, spec)} · 0% interest',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: totalInterestMinor > 0
                      ? ReportLensColors.cardAndLoanPayments
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await pickIsoDate(context, _firstDueDate);
                      if (picked != null) {
                        setState(() => _firstDueDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text('First due: $_firstDueDate'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue:
                  assetAccounts.any((a) => a.uuid == _paymentAccountUuid)
                      ? _paymentAccountUuid
                      : null,
              decoration: const InputDecoration(
                labelText: 'Default Pay-From Wallet (optional)',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Choose when paying'),
                ),
                for (final a in assetAccounts)
                  DropdownMenuItem<String?>(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _paymentAccountUuid = v),
            ),
            if (totalInterestMinor > 0 && expenseAccounts.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue:
                    expenseAccounts.any((a) => a.uuid == _interestExpenseUuid)
                        ? _interestExpenseUuid
                        : null,
                decoration: const InputDecoration(
                  labelText: 'Interest / Fee Category',
                ),
                items: [
                  for (final a in expenseAccounts)
                    DropdownMenuItem<String?>(
                      value: a.uuid,
                      child: Text(a.name),
                    ),
                ],
                onChanged: (v) => setState(() => _interestExpenseUuid = v),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            final name = _nameCtrl.text.trim();
                            if (name.isEmpty ||
                                effectivePrincipalMinor <= 0 ||
                                months < 1 ||
                                monthlyMinor <= 0) {
                              setState(() => _submitted = true);
                              return;
                            }
                            setState(() => _saving = true);
                            try {
                              await ref
                                  .read(scheduleActionsProvider)
                                  .convertLiabilityChargeToInstallment(
                                    name: name,
                                    liabilityAccountUuid:
                                        widget.liabilityAccount.uuid,
                                    totalPrincipalMinor:
                                        effectivePrincipalMinor,
                                    months: months,
                                    monthlyAmountMinor: monthlyMinor,
                                    firstDueDate: _firstDueDate,
                                    currencyCode: spec.code,
                                    paymentAccountUuid: _paymentAccountUuid,
                                    expenseCategoryAccountUuid:
                                        widget.expenseCategoryAccountUuid,
                                    interestExpenseAccountUuid:
                                        totalInterestMinor > 0
                                            ? _interestExpenseUuid
                                            : null,
                                    sourceEntryUuid: widget.details?.entry.uuid,
                                    sourceEntryDate: _anchorDate,
                                    merchantUuid:
                                        widget.details?.entry.merchantUuid,
                                    providerUuid:
                                        widget.liabilityAccount.providerUuid,
                                  );
                              if (context.mounted) {
                                Navigator.pop(context, true);
                              }
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          },
                    icon: const Icon(Icons.calendar_month_rounded, size: 18),
                    label: const Text('Create Installment Plan'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
