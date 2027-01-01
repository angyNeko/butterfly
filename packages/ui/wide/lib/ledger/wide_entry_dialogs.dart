// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';
import 'wide_convert_to_installment_dialog.dart';

enum WideEntryMode { expense, income, payslip, transfer, refund, opening }

/// Centered HyperGlass modal dialog for posting Expense (with tags), Cash In /
/// Income, multi-line PH Payslip, Transfer/CC Payment, Refund, or Opening
/// Balance (and Void & Repost).
Future<String?> showWideEntryDialog(
  BuildContext context,
  WidgetRef ref, {
  WideEntryMode initialMode = WideEntryMode.expense,
  String? preselectedAccountUuid,
  String? replaceEntryUuid,
  EntryWithDetails? initialDetails,
  String? initialMemo,
  String? initialDate,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HyperTokens.sheetRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 740),
        child: _WideEntryDialogBody(
          initialMode: initialMode,
          preselectedAccountUuid: preselectedAccountUuid,
          replaceEntryUuid: replaceEntryUuid,
          initialDetails: initialDetails,
          initialMemo: initialMemo,
          initialDate: initialDate,
        ),
      ),
    ),
  );
}

class _WidePayslipRow {
  String? accountUuid;
  final TextEditingController amountCtrl;
  _WidePayslipRow({this.accountUuid, String initial = ''})
      : amountCtrl = TextEditingController(text: initial);
  void dispose() => amountCtrl.dispose();
}

class _WideEntryDialogBody extends ConsumerStatefulWidget {
  final WideEntryMode initialMode;
  final String? preselectedAccountUuid;
  final String? replaceEntryUuid;
  final EntryWithDetails? initialDetails;
  final String? initialMemo;
  final String? initialDate;

  const _WideEntryDialogBody({
    required this.initialMode,
    this.preselectedAccountUuid,
    this.replaceEntryUuid,
    this.initialDetails,
    this.initialMemo,
    this.initialDate,
  });

  @override
  ConsumerState<_WideEntryDialogBody> createState() =>
      _WideEntryDialogBodyState();
}

class _WideEntryDialogBodyState extends ConsumerState<_WideEntryDialogBody> {
  late WideEntryMode _mode = widget.initialMode;
  late String _date = widget.initialDate ?? todayIsoDate();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _feeCtrl = TextEditingController();
  late final TextEditingController _memoCtrl =
      TextEditingController(text: widget.initialMemo ?? '');

  String? _paymentAccountUuid;
  String? _depositAccountUuid;
  String? _expenseAccountUuid;
  String? _feeAccountUuid;
  String? _incomeAccountUuid;
  String? _fromAccountUuid;
  String? _toAccountUuid;
  String? _openingAccountUuid;
  String? _merchantUuid;
  String? _preservedExternalRef;
  final Set<String> _tagUuids = {};
  final List<_WidePayslipRow> _incomeRows = [];
  final List<_WidePayslipRow> _deductionRows = [];
  bool _init = false;
  String? _hydratedEntryUuid;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _feeCtrl.dispose();
    _memoCtrl.dispose();
    for (final r in _incomeRows) {
      r.dispose();
    }
    for (final r in _deductionRows) {
      r.dispose();
    }
    super.dispose();
  }

  void _initDefaults(
    List<LedgerAccount> accounts,
    List<CurrencyRecord> currencies,
    EntryWithDetails? existing,
  ) {
    if (accounts.isEmpty) return;

    final user = accounts.where((a) => !a.isSystem).toList();
    final liquid = user
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
    final assets = user.where((a) => a.nature == AccountNature.asset).toList();
    final expenses = user
        .where(
          (a) => a.nature == AccountNature.expense && a.taxTag == TaxTag.none,
        )
        .toList();
    final incomes =
        user.where((a) => a.nature == AccountNature.income).toList();
    final taxStat = user
        .where(
          (a) =>
              a.taxTag == TaxTag.withholdingTax || a.taxTag == TaxTag.statutory,
        )
        .toList();

    if (!_init) {
      _init = true;
      final preselectedAsset = widget.preselectedAccountUuid != null &&
              assets.any((a) => a.uuid == widget.preselectedAccountUuid)
          ? widget.preselectedAccountUuid
          : null;
      _paymentAccountUuid =
          widget.preselectedAccountUuid ?? liquid.firstOrNull?.uuid;
      _depositAccountUuid = preselectedAsset ?? assets.firstOrNull?.uuid;
      _expenseAccountUuid = expenses.firstOrNull?.uuid;
      _feeAccountUuid = EntryActions.pickDefaultFeeExpenseUuid(expenses);
      _incomeAccountUuid = incomes
              .where((a) => a.taxTag == TaxTag.none)
              .firstOrNull
              ?.uuid ??
          incomes.firstOrNull?.uuid;
      _fromAccountUuid =
          widget.preselectedAccountUuid ?? liquid.firstOrNull?.uuid;
      _toAccountUuid =
          liquid.length > 1 ? liquid[1].uuid : liquid.firstOrNull?.uuid;
      _openingAccountUuid =
          widget.preselectedAccountUuid ?? liquid.firstOrNull?.uuid;

      if (incomes.isNotEmpty) {
        final gross = incomes
                .where((a) => a.taxTag == TaxTag.taxableIncome)
                .firstOrNull ??
            incomes.first;
        _incomeRows.add(_WidePayslipRow(accountUuid: gross.uuid));
        final deMin = incomes
            .where((a) => a.taxTag == TaxTag.nonTaxableIncome)
            .firstOrNull;
        if (deMin != null && deMin.uuid != gross.uuid) {
          _incomeRows.add(_WidePayslipRow(accountUuid: deMin.uuid));
        }
      }
      for (final acc in taxStat.take(4)) {
        _deductionRows.add(_WidePayslipRow(accountUuid: acc.uuid));
      }
    }

    if (existing != null && _hydratedEntryUuid != existing.entry.uuid) {
      _hydratedEntryUuid = existing.entry.uuid;
      final accById = {for (final a in accounts) a.uuid: a};
      final ccy = existing.postings.firstOrNull?.currencyCode ?? 'PHP';
      final spec = wideResolveCurrency(currencies, ccy);

      _date = widget.initialDate ?? existing.entry.date;
      _memoCtrl.text = widget.initialMemo ?? existing.entry.memo ?? '';
      _merchantUuid = existing.entry.merchantUuid;
      _preservedExternalRef =
          widget.replaceEntryUuid != null ? existing.entry.externalRef : null;
      _tagUuids
        ..clear()
        ..addAll(existing.postings.expand((p) => p.tagUuids));

      switch (_mode) {
        case WideEntryMode.expense:
          final expPostings = existing.postings
              .where(
                (p) =>
                    p.debitMinor > 0 &&
                    accById[p.accountUuid]?.nature == AccountNature.expense,
              )
              .toList();
          final expPosting = expPostings.firstOrNull;
          final feePosting = expPostings.length >= 2 ? expPostings[1] : null;
          final payPosting = existing.postings
              .where((p) => p.creditMinor > 0)
              .firstOrNull;
          if (expPosting != null) {
            _expenseAccountUuid = expPosting.accountUuid;
            _amountCtrl.text = wideEditableMajor(expPosting.debitMinor, spec);
          } else if (existing.totalDebitMinor > 0) {
            _amountCtrl.text =
                wideEditableMajor(existing.totalDebitMinor, spec);
          }
          if (feePosting != null) {
            _feeAccountUuid = feePosting.accountUuid;
            _feeCtrl.text = wideEditableMajor(feePosting.debitMinor, spec);
          }
          if (payPosting != null) {
            _paymentAccountUuid = payPosting.accountUuid;
          }

        case WideEntryMode.income:
          final depositPosting = existing.postings
                  .where(
                    (p) =>
                        p.debitMinor > 0 &&
                        accById[p.accountUuid]?.nature == AccountNature.asset,
                  )
                  .firstOrNull ??
              existing.postings.where((p) => p.debitMinor > 0).firstOrNull;
          final incPosting = existing.postings
                  .where(
                    (p) =>
                        p.creditMinor > 0 &&
                        accById[p.accountUuid]?.nature == AccountNature.income,
                  )
                  .firstOrNull ??
              existing.postings.where((p) => p.creditMinor > 0).firstOrNull;
          if (depositPosting != null) {
            _depositAccountUuid = depositPosting.accountUuid;
            _amountCtrl.text =
                wideEditableMajor(depositPosting.debitMinor, spec);
          } else if (incPosting != null) {
            _amountCtrl.text =
                wideEditableMajor(incPosting.creditMinor, spec);
          }
          if (incPosting != null) {
            _incomeAccountUuid = incPosting.accountUuid;
          }

        case WideEntryMode.refund:
          if (existing.entry.kind == EntryKind.refund) {
            final payPosting = existing.postings
                .where((p) => p.debitMinor > 0)
                .firstOrNull;
            final expPosting = existing.postings
                .where(
                  (p) =>
                      p.creditMinor > 0 &&
                      accById[p.accountUuid]?.nature == AccountNature.expense,
                )
                .firstOrNull;
            if (payPosting != null) {
              _paymentAccountUuid = payPosting.accountUuid;
              _amountCtrl.text = wideEditableMajor(payPosting.debitMinor, spec);
            }
            if (expPosting != null) {
              _expenseAccountUuid = expPosting.accountUuid;
            }
          } else {
            final payPosting = existing.postings
                .where(
                  (p) =>
                      p.creditMinor > 0 &&
                      accById[p.accountUuid]?.isSystem != true &&
                      (accById[p.accountUuid]?.nature == AccountNature.asset ||
                          accById[p.accountUuid]?.nature ==
                              AccountNature.liability),
                )
                .firstOrNull;
            final expPostings = existing.postings
                .where(
                  (p) =>
                      p.debitMinor > 0 &&
                      accById[p.accountUuid]?.isSystem != true &&
                      accById[p.accountUuid]?.nature == AccountNature.expense &&
                      accById[p.accountUuid]?.taxTag == TaxTag.none,
                )
                .toList();
            final primaryExp = expPostings.isEmpty
                ? null
                : expPostings.reduce(
                    (a, b) => a.debitMinor >= b.debitMinor ? a : b,
                  );
            if (payPosting != null) {
              _paymentAccountUuid = payPosting.accountUuid;
            }
            if (primaryExp != null) {
              _expenseAccountUuid = primaryExp.accountUuid;
              final refundMinor = existing.entry.kind == EntryKind.receipt
                  ? expPostings.fold<int>(0, (s, p) => s + p.debitMinor)
                  : primaryExp.debitMinor;
              _amountCtrl.text = wideEditableMajor(refundMinor, spec);
            } else if (payPosting != null) {
              _amountCtrl.text =
                  wideEditableMajor(payPosting.creditMinor, spec);
            }
          }

        case WideEntryMode.transfer:
          final toPosting = existing.postings
                  .where(
                    (p) =>
                        p.debitMinor > 0 &&
                        (accById[p.accountUuid]?.nature == AccountNature.asset ||
                            accById[p.accountUuid]?.nature ==
                                AccountNature.liability),
                  )
                  .firstOrNull ??
              existing.postings.where((p) => p.debitMinor > 0).firstOrNull;
          final feePosting = existing.postings
              .where(
                (p) =>
                    p.debitMinor > 0 &&
                    accById[p.accountUuid]?.nature == AccountNature.expense,
              )
              .firstOrNull;
          final fromPosting = existing.postings
              .where((p) => p.creditMinor > 0)
              .firstOrNull;
          if (fromPosting != null) {
            _fromAccountUuid = fromPosting.accountUuid;
          }
          if (toPosting != null) {
            _toAccountUuid = toPosting.accountUuid;
            _amountCtrl.text = wideEditableMajor(toPosting.debitMinor, spec);
          } else if (fromPosting != null) {
            _amountCtrl.text =
                wideEditableMajor(fromPosting.creditMinor, spec);
          }
          if (feePosting != null) {
            _feeAccountUuid = feePosting.accountUuid;
            _feeCtrl.text = wideEditableMajor(feePosting.debitMinor, spec);
          }

        case WideEntryMode.opening:
          final targetPosting = existing.postings
              .where((p) => accById[p.accountUuid]?.isSystem != true)
              .firstOrNull;
          if (targetPosting != null) {
            _openingAccountUuid = targetPosting.accountUuid;
            final acc = accById[targetPosting.accountUuid];
            final signedMinor = acc?.nature == AccountNature.liability
                ? targetPosting.creditMinor - targetPosting.debitMinor
                : targetPosting.debitMinor - targetPosting.creditMinor;
            _amountCtrl.text = wideEditableMajor(signedMinor, spec);
          }

        case WideEntryMode.payslip:
          final depositPosting = existing.postings
              .where(
                (p) =>
                    p.debitMinor > 0 &&
                    accById[p.accountUuid]?.nature == AccountNature.asset,
              )
              .firstOrNull;
          if (depositPosting != null) {
            _depositAccountUuid = depositPosting.accountUuid;
          }
          final existingIncomes = existing.postings
              .where(
                (p) =>
                    p.creditMinor > 0 &&
                    accById[p.accountUuid]?.nature == AccountNature.income,
              )
              .toList();
          final existingDeductions = existing.postings
              .where(
                (p) =>
                    p.debitMinor > 0 &&
                    accById[p.accountUuid]?.nature == AccountNature.expense,
              )
              .toList();
          if (existingIncomes.isNotEmpty) {
            for (final r in _incomeRows) {
              r.dispose();
            }
            _incomeRows
              ..clear()
              ..addAll(
                existingIncomes.map(
                  (p) => _WidePayslipRow(
                    accountUuid: p.accountUuid,
                    initial: wideEditableMajor(p.creditMinor, spec),
                  ),
                ),
              );
          }
          if (existingDeductions.isNotEmpty) {
            for (final r in _deductionRows) {
              r.dispose();
            }
            _deductionRows
              ..clear()
              ..addAll(
                existingDeductions.map(
                  (p) => _WidePayslipRow(
                    accountUuid: p.accountUuid,
                    initial: wideEditableMajor(p.debitMinor, spec),
                  ),
                ),
              );
          }
      }
    }
  }

  int _sumRows(List<_WidePayslipRow> rows, CurrencySpec spec) {
    var total = 0;
    for (final r in rows) {
      final v = wideParseMinor(r.amountCtrl.text, spec);
      if (v != null && v > 0) total += v;
    }
    return total;
  }

  Future<void> _submit(
    List<LedgerAccount> accounts,
    List<CurrencyRecord> currencies,
    List<LedgerTag> tags,
    String defaultCurrency,
  ) async {
    setState(() {
      _error = null;
      _saving = true;
    });

    final kind = switch (_mode) {
      WideEntryMode.expense => ManualEntryKind.expense,
      WideEntryMode.income => ManualEntryKind.income,
      WideEntryMode.payslip => ManualEntryKind.payslip,
      WideEntryMode.transfer => ManualEntryKind.transfer,
      WideEntryMode.refund => ManualEntryKind.refund,
      WideEntryMode.opening => ManualEntryKind.opening,
    };

    final effectivePaymentAccountUuid =
        (_mode == WideEntryMode.income || _mode == WideEntryMode.payslip)
            ? _depositAccountUuid
            : _paymentAccountUuid;

    final result = await ref.read(entryActionsProvider).submitManualEntry(
          ManualEntrySubmission(
            kind: kind,
            date: _date,
            replaceEntryUuid: widget.replaceEntryUuid,
            preservedExternalRef: _preservedExternalRef,
            memo: _memoCtrl.text,
            merchantUuid: _merchantUuid,
            amountText: _amountCtrl.text,
            feeAmountText: (_mode == WideEntryMode.transfer ||
                    _mode == WideEntryMode.expense)
                ? _feeCtrl.text
                : null,
            feeAccountUuid: _feeAccountUuid,
            paymentAccountUuid: effectivePaymentAccountUuid,
            expenseAccountUuid: _expenseAccountUuid,
            incomeAccountUuid: _incomeAccountUuid,
            fromAccountUuid: _fromAccountUuid,
            toAccountUuid: _toAccountUuid,
            openingAccountUuid: _openingAccountUuid,
            tagUuids: _tagUuids.toList(),
            incomeLines: _incomeRows
                .map(
                  (r) => EntryAmountLine(
                    accountUuid: r.accountUuid,
                    amountText: r.amountCtrl.text,
                  ),
                )
                .toList(),
            deductionLines: _deductionRows
                .map(
                  (r) => EntryAmountLine(
                    accountUuid: r.accountUuid,
                    amountText: r.amountCtrl.text,
                  ),
                )
                .toList(),
          ),
          accounts: accounts,
          currencies: currencies,
          tags: tags,
          defaultCurrency: defaultCurrency,
        );

    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(result.entryUuid);
    } else {
      setState(() {
        _error = result.error;
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final existingDetails = widget.initialDetails ??
        (widget.replaceEntryUuid == null
            ? null
            : ref
                .watch(entryDetailsProvider(widget.replaceEntryUuid!))
                .asData
                ?.value);

    _initDefaults(accounts, currencies, existingDetails);

    final user = accounts.where((a) => !a.isSystem).toList();
    final liquid = user
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
    final assets = user.where((a) => a.nature == AccountNature.asset).toList();
    final expenses =
        user.where((a) => a.nature == AccountNature.expense).toList();
    final incomes =
        user.where((a) => a.nature == AccountNature.income).toList();
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);

    final gross = _sumRows(_incomeRows, spec);
    final ded = _sumRows(_deductionRows, spec);
    final net = gross - ded;

    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.replaceEntryUuid != null
                      ? 'Void & Repost Entry'
                      : 'Add Transaction',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await widePickDate(context, _date);
                  if (picked != null) setState(() => _date = picked);
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 15),
                label: Text(_date),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final m in WideEntryMode.values)
                ChoiceChip(
                  label: Text(
                    switch (m) {
                      WideEntryMode.expense => 'Expense',
                      WideEntryMode.income => 'Cash In',
                      WideEntryMode.payslip => 'PH Payslip',
                      WideEntryMode.transfer => 'Transfer / CC',
                      WideEntryMode.refund => 'Refund',
                      WideEntryMode.opening => 'Starting Bal.',
                    },
                  ),
                  selected: _mode == m,
                  onSelected: (_) => setState(() {
                    _mode = m;
                    _error = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              children: [
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_mode != WideEntryMode.payslip) ...[
                  TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Amount (${spec.code})',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_mode == WideEntryMode.expense ||
                    _mode == WideEntryMode.refund) ...[
                  if (_mode == WideEntryMode.refund) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF06B6D4).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF06B6D4).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        'Credits your wallet or card and offsets spending in the original category. Edit the amount for partial refunds.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF06B6D4),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('wide_exp_$_hydratedEntryUuid'),
                          isExpanded: true,
                          initialValue: expenses
                                  .any((a) => a.uuid == _expenseAccountUuid)
                              ? _expenseAccountUuid
                              : null,
                          decoration: InputDecoration(
                            labelText: _mode == WideEntryMode.refund
                                ? 'Original Expense Category'
                                : 'Expense Category',
                          ),
                          items: [
                            for (final a in expenses)
                              DropdownMenuItem(
                                value: a.uuid,
                                child: Text(a.name),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _expenseAccountUuid = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('wide_pay_$_hydratedEntryUuid'),
                          isExpanded: true,
                          initialValue: liquid
                                  .any((a) => a.uuid == _paymentAccountUuid)
                              ? _paymentAccountUuid
                              : null,
                          decoration: InputDecoration(
                            labelText: _mode == WideEntryMode.refund
                                ? 'Refund To'
                                : 'Paid From',
                          ),
                          items: [
                            for (final a in liquid)
                              DropdownMenuItem(
                                value: a.uuid,
                                child: Text(a.name),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _paymentAccountUuid = v),
                        ),
                      ),
                    ],
                  ),
                  if (_mode == WideEntryMode.expense) ...[
                    const SizedBox(height: 12),
                    _buildWideFeeSection(
                      theme: theme,
                      spec: spec,
                      expenses: expenses,
                      totalLabel: 'Total Charged',
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    key: ValueKey('wide_merch_$_hydratedEntryUuid'),
                    initialValue: _merchantUuid,
                    decoration: const InputDecoration(
                      labelText: 'Merchant (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final m in merchants)
                        DropdownMenuItem<String?>(
                          value: m.uuid,
                          child: Text(m.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _merchantUuid = v),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final t in tags)
                        FilterChip(
                          label: Text(t.name),
                          selected: _tagUuids.contains(t.uuid),
                          onSelected: (sel) => setState(() {
                            if (sel) {
                              _tagUuids.add(t.uuid);
                            } else {
                              _tagUuids.remove(t.uuid);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
                if (_mode == WideEntryMode.income) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(
                            'wide_inc_${_hydratedEntryUuid}_$_incomeAccountUuid',
                          ),
                          isExpanded: true,
                          initialValue: incomes
                                  .any((a) => a.uuid == _incomeAccountUuid)
                              ? _incomeAccountUuid
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Income Category',
                          ),
                          items: [
                            for (final a in incomes)
                              DropdownMenuItem(
                                value: a.uuid,
                                child: Text(a.name),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _incomeAccountUuid = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(
                            'wide_inc_dep_${_hydratedEntryUuid}_$_depositAccountUuid',
                          ),
                          isExpanded: true,
                          initialValue: assets
                                  .any((a) => a.uuid == _depositAccountUuid)
                              ? _depositAccountUuid
                              : assets.firstOrNull?.uuid,
                          decoration: const InputDecoration(
                            labelText: 'Deposit To Wallet',
                          ),
                          items: [
                            for (final a in assets)
                              DropdownMenuItem(
                                value: a.uuid,
                                child: Text(a.name),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _depositAccountUuid = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    key: ValueKey('wide_inc_merch_$_hydratedEntryUuid'),
                    initialValue: _merchantUuid,
                    decoration: const InputDecoration(
                      labelText: 'Source / Store (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final m in merchants)
                        DropdownMenuItem<String?>(
                          value: m.uuid,
                          child: Text(m.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _merchantUuid = v),
                  ),
                ],
                if (_mode == WideEntryMode.transfer) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('wide_from_$_hydratedEntryUuid'),
                          isExpanded: true,
                          initialValue: liquid
                                  .any((a) => a.uuid == _fromAccountUuid)
                              ? _fromAccountUuid
                              : null,
                          decoration: const InputDecoration(labelText: 'From'),
                          items: [
                            for (final a in liquid)
                              DropdownMenuItem(
                                value: a.uuid,
                                child: Text(a.name),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _fromAccountUuid = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('wide_to_$_hydratedEntryUuid'),
                          isExpanded: true,
                          initialValue:
                              liquid.any((a) => a.uuid == _toAccountUuid)
                                  ? _toAccountUuid
                                  : null,
                          decoration: const InputDecoration(
                            labelText: 'To / Credit Card',
                          ),
                          items: [
                            for (final a in liquid)
                              DropdownMenuItem(
                                value: a.uuid,
                                child: Text(a.name),
                              ),
                          ],
                          onChanged: (v) => setState(() => _toAccountUuid = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildWideFeeSection(
                    theme: theme,
                    spec: spec,
                    expenses: expenses,
                    totalLabel: 'Total Deducted',
                  ),
                ],
                if (_mode == WideEntryMode.opening)
                  DropdownButtonFormField<String>(
                    key: ValueKey('wide_open_$_hydratedEntryUuid'),
                    initialValue:
                        liquid.any((a) => a.uuid == _openingAccountUuid)
                            ? _openingAccountUuid
                            : null,
                    decoration:
                        const InputDecoration(labelText: 'Target Account'),
                    items: [
                      for (final a in liquid)
                        DropdownMenuItem(value: a.uuid, child: Text(a.name)),
                    ],
                    onChanged: (v) => setState(() => _openingAccountUuid = v),
                  ),
                if (_mode == WideEntryMode.payslip) ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey(
                      'wide_dep_${_hydratedEntryUuid}_$_depositAccountUuid',
                    ),
                    initialValue:
                        assets.any((a) => a.uuid == _depositAccountUuid)
                            ? _depositAccountUuid
                            : assets.firstOrNull?.uuid,
                    decoration: const InputDecoration(
                      labelText: 'Deposit Bank / Wallet',
                    ),
                    items: [
                      for (final a in assets)
                        DropdownMenuItem(value: a.uuid, child: Text(a.name)),
                    ],
                    onChanged: (v) => setState(() => _depositAccountUuid = v),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(child: HyperSectionLabel('EARNINGS')),
                      TextButton.icon(
                        onPressed: () => setState(
                          () => _incomeRows.add(
                            _WidePayslipRow(
                              accountUuid: incomes.firstOrNull?.uuid,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  for (var i = 0; i < _incomeRows.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey(
                                'wide_inc_${_hydratedEntryUuid}_$i',
                              ),
                              isExpanded: true,
                              initialValue: incomes.any(
                                (a) => a.uuid == _incomeRows[i].accountUuid,
                              )
                                  ? _incomeRows[i].accountUuid
                                  : null,
                              decoration: const InputDecoration(isDense: true),
                              items: [
                                for (final a in incomes)
                                  DropdownMenuItem(
                                    value: a.uuid,
                                    child: Text(a.name),
                                  ),
                              ],
                              onChanged: (v) => setState(
                                () => _incomeRows[i].accountUuid = v,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _incomeRows[i].amountCtrl,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: spec.symbol,
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      const Expanded(
                        child: HyperSectionLabel('TAX & STATUTORY DEDUCTIONS'),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(
                          () => _deductionRows.add(
                            _WidePayslipRow(
                              accountUuid: expenses.firstOrNull?.uuid,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  for (var i = 0; i < _deductionRows.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey(
                                'wide_ded_${_hydratedEntryUuid}_$i',
                              ),
                              isExpanded: true,
                              initialValue: expenses.any(
                                (a) => a.uuid == _deductionRows[i].accountUuid,
                              )
                                  ? _deductionRows[i].accountUuid
                                  : null,
                              decoration: const InputDecoration(isDense: true),
                              items: [
                                for (final a in expenses)
                                  DropdownMenuItem(
                                    value: a.uuid,
                                    child: Text(a.name),
                                  ),
                              ],
                              onChanged: (v) => setState(
                                () => _deductionRows[i].accountUuid = v,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _deductionRows[i].amountCtrl,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: spec.symbol,
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  HyperGlassCard(
                    tintColor: const Color(0xFF10B981),
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Net Deposit (${wideFormatMinor(gross, spec)} − ${wideFormatMinor(ded, spec)})',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          wideFormatMinor(net, spec),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFF10B981),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _memoCtrl,
                  decoration: InputDecoration(
                    labelText: 'Memo / Description',
                    hintText: _mode == WideEntryMode.income
                        ? 'e.g. Christmas Raffle Prize, Cash Gift, Cashback'
                        : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _saving
                    ? null
                    : () => _submit(
                          accounts,
                          currencies,
                          tags,
                          prefs.activeCurrencyCode,
                        ),
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  widget.replaceEntryUuid != null
                      ? 'Save Replacement'
                      : 'Save Transaction',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWideFeeSection({
    required ThemeData theme,
    required CurrencySpec spec,
    required List<LedgerAccount> expenses,
    required String totalLabel,
  }) {
    final feeMinor = wideParseMinor(_feeCtrl.text, spec) ?? 0;
    final amountMinor = wideParseMinor(_amountCtrl.text, spec) ?? 0;
    final countable = expenses
        .where((a) => !a.isSystem && a.taxTag == TaxTag.none)
        .toList();
    final safeFeeUuid = countable.any((a) => a.uuid == _feeAccountUuid)
        ? _feeAccountUuid
        : EntryActions.pickDefaultFeeExpenseUuid(countable);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _feeCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: 'Transaction Fee (optional)',
                  prefixText: '${spec.symbol} ',
                  hintText: '0.00',
                ),
              ),
            ),
            if (feeMinor > 0) ...[
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('wide_fee_${_hydratedEntryUuid}_$safeFeeUuid'),
                  isExpanded: true,
                  initialValue: safeFeeUuid,
                  decoration: const InputDecoration(
                    labelText: 'Fee Category',
                  ),
                  items: [
                    for (final a in countable)
                      DropdownMenuItem(
                        value: a.uuid,
                        child: Text(a.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _feeAccountUuid = v),
                ),
              ),
            ],
          ],
        ),
        if (feeMinor > 0 && amountMinor > 0) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  totalLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  wideFormatMinor(amountMinor + feeMinor, spec),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Centered modal inspecting Receipt Details / Notification Detail / Summary
/// and full Debit/Credit Money Flow with Void & Void+Repost.
Future<void> showWideEntryDetailDialog(
  BuildContext context,
  WidgetRef ref,
  String entryUuid,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HyperTokens.sheetRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 700),
        child: _WideEntryDetailBody(entryUuid: entryUuid),
      ),
    ),
  );
}

enum _WideDetailTab { receipt, notification, summary, moneyFlow }

class _WideEntryDetailBody extends ConsumerStatefulWidget {
  final String entryUuid;
  const _WideEntryDetailBody({required this.entryUuid});

  @override
  ConsumerState<_WideEntryDetailBody> createState() =>
      _WideEntryDetailBodyState();
}

class _WideEntryDetailBodyState extends ConsumerState<_WideEntryDetailBody> {
  final PageController _pageCtrl = PageController();
  late String _currentEntryUuid = widget.entryUuid;
  int _pageIndex = 0;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    if (_pageIndex == index) return;
    setState(() => _pageIndex = index);
    if (_pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        index,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _linkToExistingReceipt({
    required EntryWithDetails details,
    required List<StagedEvent> notifications,
    required List<CurrencyRecord> currencies,
    required CurrencySpec spec,
  }) async {
    final actions = ref.read(entryActionsProvider);
    final receipts = await actions.loadActiveReceipts(
      excludeEntryUuid: details.entry.uuid,
    );
    if (!mounted) return;
    final picked = await showDialog<EntryWithDetails>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link to Existing Split Receipt'),
        content: SizedBox(
          width: 460,
          child: receipts.isEmpty
              ? const Text('No split receipts posted yet.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: receipts.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = receipts[i];
                    final rSpec = wideResolveCurrency(
                      currencies,
                      r.postings.firstOrNull?.currencyCode,
                    );
                    return ListTile(
                      onTap: () => Navigator.pop(ctx, r),
                      title: Text(
                        r.entry.memo ?? r.merchantName ?? 'Split Receipt',
                      ),
                      subtitle: Text(
                        '${r.entry.date} · ${r.receiptItems.length} item(s)',
                      ),
                      trailing: Text(
                        wideFormatMinor(r.totalDebitMinor, rSpec),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Link & Merge with Split Receipt?'),
        content: Text(
          notifications.isNotEmpty
              ? 'Moves ${notifications.length} notification(s) onto "${picked.entry.memo ?? picked.merchantName ?? 'Split Receipt'}" and cancels this duplicate ${wideFormatMinor(details.totalDebitMinor, spec)} expense.'
              : 'Cancels this duplicate ${wideFormatMinor(details.totalDebitMinor, spec)} expense and opens "${picked.entry.memo ?? picked.merchantName ?? 'Split Receipt'}".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Link & Merge'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await actions.mergeDuplicateEntryInto(
      duplicateEntryUuid: details.entry.uuid,
      targetEntryUuid: picked.entry.uuid,
    );
    if (!mounted) return;
    setState(() {
      _currentEntryUuid = picked.entry.uuid;
      _pageIndex = 0;
    });
    if (_pageCtrl.hasClients) _pageCtrl.jumpToPage(0);
  }

  Future<void> _linkNotification({
    required EntryWithDetails details,
    required Map<String, FinancialProvider> providerById,
    required List<CurrencyRecord> currencies,
    required CurrencySpec spec,
  }) async {
    final actions = ref.read(entryActionsProvider);
    final allEvents = await actions.loadLinkableStagedEvents(
      excludeEntryUuid: details.entry.uuid,
    );
    if (!mounted) return;
    final picked = await showDialog<StagedEvent>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link Captured Notification'),
        content: SizedBox(
          width: 480,
          child: allEvents.isEmpty
              ? const Text('No captured notifications available.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: allEvents.length.clamp(0, 30),
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final ev = allEvents[i];
                    final prov = ev.resolvedProviderUuid == null
                        ? null
                        : providerById[ev.resolvedProviderUuid];
                    final evSpec = wideResolveCurrency(
                      currencies,
                      ev.parsedCurrency ?? spec.code,
                    );
                    return ListTile(
                      onTap: () => Navigator.pop(ctx, ev),
                      title: Text(
                        prov?.name ??
                            (ev.rawTitle.trim().isNotEmpty
                                ? ev.rawTitle
                                : ev.androidPackage),
                      ),
                      subtitle: Text(
                        ev.rawBody,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: ev.parsedAmountMinor != null
                          ? Text(
                              wideFormatMinor(ev.parsedAmountMinor!, evSpec),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            )
                          : null,
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;

    final otherUuid = picked.linkedEntryUuid;
    final other =
        otherUuid == null ? null : await actions.loadEntryDetails(otherUuid);
    final hasActiveOther = other != null &&
        other.entry.status == EntryStatus.posted &&
        other.entry.reversedEntryUuid == null &&
        other.entry.uuid != details.entry.uuid;
    if (hasActiveOther && mounted) {
      final cancelDup = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: const Text('Cancel duplicate linked entry?'),
          content: Text(
            'This alert is linked to "${other.entry.memo ?? other.merchantName ?? 'Transaction'}". Cancel that duplicate entry when moving the alert?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: const Text('Move Alert Only'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text('Link & Cancel Duplicate'),
            ),
          ],
        ),
      );
      if (cancelDup == null || !mounted) return;
      if (cancelDup) {
        await actions.mergeDuplicateEntryInto(
          duplicateEntryUuid: other.entry.uuid,
          targetEntryUuid: details.entry.uuid,
        );
        return;
      }
    }
    await actions.linkStagedEventToEntry(
      stagedEventUuid: picked.uuid,
      targetEntryUuid: details.entry.uuid,
    );
  }

  List<_WideDetailTab> _resolveTabs(
    EntryWithDetails details,
    List<StagedEvent> notifications,
  ) {
    final hasReceipt = details.receiptItems.isNotEmpty ||
        details.entry.kind == EntryKind.receipt;
    final hasNotif = notifications.isNotEmpty;
    if (hasReceipt && hasNotif) {
      return const [
        _WideDetailTab.receipt,
        _WideDetailTab.notification,
        _WideDetailTab.moneyFlow,
      ];
    }
    if (hasReceipt) {
      return const [_WideDetailTab.receipt, _WideDetailTab.moneyFlow];
    }
    if (hasNotif) {
      return const [_WideDetailTab.notification, _WideDetailTab.moneyFlow];
    }
    return const [_WideDetailTab.summary, _WideDetailTab.moneyFlow];
  }

  String _tabLabel(_WideDetailTab t) => switch (t) {
        _WideDetailTab.receipt => 'Receipt Details',
        _WideDetailTab.notification => 'Notification Detail',
        _WideDetailTab.summary => 'Summary',
        _WideDetailTab.moneyFlow => 'Money Flow',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detailAsync = ref.watch(entryDetailsProvider(_currentEntryUuid));
    final notifications = ref
            .watch(stagedEventsForEntryProvider(_currentEntryUuid))
            .asData
            ?.value ??
        const <StagedEvent>[];
    final allStagedEvents =
        ref.watch(stagedEventsProvider(null)).asData?.value ??
            const <StagedEvent>[];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final accById = {for (final a in accounts) a.uuid: a};
    final personById = {for (final p in people) p.uuid: p};
    final tagById = {for (final t in tags) t.uuid: t};
    final providerById = {for (final p in providers) p.uuid: p};

    return detailAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (details) {
        if (details == null) {
          return const Center(child: Text('Entry not found.'));
        }
        final entry = details.entry;
        final isVoid = entry.status == EntryStatus.voided;
        final isReversal = entry.reversedEntryUuid != null;
        final canModify = entry.status == EntryStatus.posted && !isReversal;
        final ccy = details.postings.firstOrNull?.currencyCode ?? 'PHP';
        final spec = wideResolveCurrency(currencies, ccy);
        final totalDr =
            details.postings.fold<int>(0, (s, p) => s + p.debitMinor);
        final totalCr =
            details.postings.fold<int>(0, (s, p) => s + p.creditMinor);

        final tabs = _resolveTabs(details, notifications);
        final activeIndex = _pageIndex.clamp(0, tabs.length - 1);
        final self = people.where((p) => p.isSelf).firstOrNull;

        return Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor:
                        wideEntryColor(entry.kind).withValues(alpha: 0.16),
                    foregroundColor: wideEntryColor(entry.kind),
                    child: Icon(wideEntryIcon(entry.kind)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.memo ??
                              details.merchantName ??
                              wideEntryLabel(entry.kind),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${entry.date} · ${wideEntryLabel(entry.kind)} · ${isVoid ? 'CANCELLED' : isReversal ? 'REVERSED' : 'SAVED'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    ChoiceChip(
                      label: Text(_tabLabel(tabs[i])),
                      selected: activeIndex == i,
                      onSelected: (_) => _goToPage(i),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: PageView.builder(
                  controller: _pageCtrl,
                  itemCount: tabs.length,
                  onPageChanged: (idx) => setState(() => _pageIndex = idx),
                  itemBuilder: (_, idx) {
                    switch (tabs[idx]) {
                      case _WideDetailTab.receipt:
                        final splitMap = <String, int>{};
                        var receiptTotal = 0;
                        for (final item in details.receiptItems) {
                          receiptTotal += item.lineTotalMinor;
                          if (item.assigneePersonUuids.isEmpty ||
                              item.lineTotalMinor <= 0) {
                            continue;
                          }
                          final sorted =
                              List<String>.from(item.assigneePersonUuids)
                                ..sort((a, b) {
                                  if (a == self?.uuid && b != self?.uuid) {
                                    return -1;
                                  }
                                  if (b == self?.uuid && a != self?.uuid) {
                                    return 1;
                                  }
                                  return a.compareTo(b);
                                });
                          final shares = Money.splitEvenly(
                            item.lineTotalMinor,
                            sorted.length,
                          );
                          for (var i = 0; i < sorted.length; i++) {
                            splitMap[sorted[i]] =
                                (splitMap[sorted[i]] ?? 0) + shares[i];
                          }
                        }
                        if (receiptTotal == 0) receiptTotal = totalDr;
                        return ListView(
                          children: [
                            HyperGlassCard(
                              tintColor: const Color(0xFFF97316),
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Who Owes What',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        wideFormatMinor(receiptTotal, spec),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (splitMap.isNotEmpty) ...[
                                    const Divider(height: 14),
                                    for (final e in splitMap.entries)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              personById[e.key]?.isSelf == true
                                                  ? 'Me (My Spend)'
                                                  : (personById[e.key]?.name ??
                                                      'Friend'),
                                            ),
                                            Text(
                                              wideFormatMinor(e.value, spec),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final item in details.receiptItems)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  [
                                    if (accById[item.expenseAccountUuid] !=
                                        null)
                                      accById[item.expenseAccountUuid]!.name,
                                    'Split: ${item.assigneePersonUuids.map((id) => personById[id]?.isSelf == true ? 'Me' : (personById[id]?.name ?? '?')).join(', ')}',
                                  ].join(' · '),
                                ),
                                trailing: Text(
                                  wideFormatMinor(item.lineTotalMinor, spec),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        );

                      case _WideDetailTab.notification:
                        return ListView(
                          children: [
                            for (final ev in notifications) ...[
                              HyperGlassCard(
                                tintColor: const Color(0xFF3B82F6),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          (ev.resolvedProviderUuid != null
                                                  ? providerById[
                                                          ev.resolvedProviderUuid]
                                                      ?.name
                                                  : null) ??
                                              ev.androidPackage,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        if (ev.parsedAmountMinor != null)
                                          Text(
                                            wideFormatMinor(
                                              ev.parsedAmountMinor!,
                                              wideResolveCurrency(
                                                currencies,
                                                ev.parsedCurrency ?? spec.code,
                                              ),
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    if (ev.rawTitle.trim().isNotEmpty)
                                      Text(
                                        ev.rawTitle,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    const SizedBox(height: 4),
                                    SelectableText(ev.rawBody),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        );

                      case _WideDetailTab.summary:
                        final cats = details.postings
                            .map((p) => accById[p.accountUuid])
                            .whereType<LedgerAccount>()
                            .where(
                              (a) =>
                                  a.nature == AccountNature.expense ||
                                  a.nature == AccountNature.income,
                            )
                            .map((a) => a.name)
                            .toSet();
                        final accts = details.postings
                            .map((p) => accById[p.accountUuid])
                            .whereType<LedgerAccount>()
                            .where(
                              (a) =>
                                  !a.isSystem &&
                                  (a.nature == AccountNature.asset ||
                                      a.nature == AccountNature.liability),
                            )
                            .map((a) => a.name)
                            .toSet();
                        final expDebits = details.postings
                            .where(
                              (p) =>
                                  p.debitMinor > 0 &&
                                  accById[p.accountUuid]?.nature ==
                                      AccountNature.expense,
                            )
                            .toList();
                        final transferTo = entry.kind == EntryKind.transfer
                            ? details.postings
                                .where(
                                  (p) =>
                                      p.debitMinor > 0 &&
                                      (accById[p.accountUuid]?.nature ==
                                              AccountNature.asset ||
                                          accById[p.accountUuid]?.nature ==
                                              AccountNature.liability),
                                )
                                .firstOrNull
                            : null;
                        return ListView(
                          children: [
                            HyperGlassCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    wideFormatMinor(totalDr, spec),
                                    style:
                                        theme.textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  if (entry.kind == EntryKind.transfer &&
                                      transferTo != null &&
                                      expDebits.isNotEmpty) ...[
                                    Text(
                                      'Transfer Amount: ${wideFormatMinor(transferTo.debitMinor, spec)}',
                                    ),
                                    Text(
                                      'Transaction Fee: ${wideFormatMinor(expDebits.fold<int>(0, (s, p) => s + p.debitMinor), spec)}',
                                    ),
                                    Text(
                                      'Total Deducted: ${wideFormatMinor(totalDr, spec)}',
                                    ),
                                  ] else if (entry.kind == EntryKind.expense &&
                                      expDebits.length >= 2) ...[
                                    Text(
                                      'Amount: ${wideFormatMinor(expDebits.first.debitMinor, spec)}',
                                    ),
                                    Text(
                                      'Transaction Fee: ${wideFormatMinor(expDebits.skip(1).fold<int>(0, (s, p) => s + p.debitMinor), spec)}',
                                    ),
                                    Text(
                                      'Total Paid: ${wideFormatMinor(totalDr, spec)}',
                                    ),
                                  ],
                                  if (cats.isNotEmpty)
                                    Text('Category: ${cats.join(', ')}'),
                                  if (accts.isNotEmpty)
                                    Text('Account: ${accts.join(' → ')}'),
                                  if (details.merchantName != null)
                                    Text('Merchant: ${details.merchantName}'),
                                  if (entry.memo != null)
                                    Text('Memo: ${entry.memo}'),
                                ],
                              ),
                            ),
                          ],
                        );

                      case _WideDetailTab.moneyFlow:
                        return ListView(
                          children: [
                            DataTable(
                              headingRowHeight: 36,
                              columns: const [
                                DataColumn(label: Text('Account / Category')),
                                DataColumn(label: Text('Person / Tags')),
                                DataColumn(label: Text('In (+)'), numeric: true),
                                DataColumn(
                                  label: Text('Out (-)'),
                                  numeric: true,
                                ),
                              ],
                              rows: [
                                for (final p in details.postings)
                                  DataRow(
                                    cells: [
                                      DataCell(
                                        Text(
                                          accById[p.accountUuid]?.name ??
                                              p.accountUuid,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          [
                                            if (p.personUuid != null)
                                              personById[p.personUuid]?.name ??
                                                  'Person',
                                            for (final t in p.tagUuids)
                                              tagById[t]?.name ?? 'Tag',
                                          ].join(', '),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          p.debitMinor > 0
                                              ? wideFormatMinor(
                                                  p.debitMinor,
                                                  wideResolveCurrency(
                                                    currencies,
                                                    p.currencyCode,
                                                  ),
                                                )
                                              : '—',
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          p.creditMinor > 0
                                              ? wideFormatMinor(
                                                  p.creditMinor,
                                                  wideResolveCurrency(
                                                    currencies,
                                                    p.currencyCode,
                                                  ),
                                                )
                                              : '—',
                                        ),
                                      ),
                                    ],
                                  ),
                                DataRow(
                                  cells: [
                                    const DataCell(
                                      Text(
                                        'Total',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const DataCell(Text('')),
                                    DataCell(
                                      Text(
                                        wideFormatMinor(totalDr, spec),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        wideFormatMinor(totalCr, spec),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        );
                    }
                  },
                ),
              ),
              if (canModify) ...[
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (entry.kind == EntryKind.expense ||
                        (entry.kind == EntryKind.receipt &&
                            details.postings.any(
                              (p) =>
                                  p.debitMinor > 0 &&
                                  accById[p.accountUuid]?.nature ==
                                      AccountNature.expense &&
                                  accById[p.accountUuid]?.taxTag ==
                                      TaxTag.none,
                            )))
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          foregroundColor: const Color(0xFF06B6D4),
                          backgroundColor:
                              const Color(0xFF06B6D4).withValues(alpha: 0.14),
                        ),
                        onPressed: () {
                          final baseLabel =
                              (entry.memo ?? details.merchantName ?? '').trim();
                          final refundMemo = baseLabel.isEmpty
                              ? 'Refund'
                              : (baseLabel.toLowerCase().startsWith('refund')
                                  ? baseLabel
                                  : 'Refund · $baseLabel');
                          final nav = Navigator.of(context);
                          nav.pop();
                          showWideEntryDialog(
                            nav.context,
                            ref,
                            initialMode: WideEntryMode.refund,
                            initialDetails: details,
                            initialMemo: refundMemo,
                            initialDate: todayIsoDate(),
                          );
                        },
                        icon: const Icon(Icons.replay_rounded, size: 18),
                        label: const Text('Record Refund'),
                      ),
                    if (entry.kind == EntryKind.expense) ...[
                      () {
                        final liabCredit = details.postings
                            .where(
                              (p) =>
                                  p.creditMinor > 0 &&
                                  accById[p.accountUuid]?.nature ==
                                      AccountNature.liability,
                            )
                            .firstOrNull;
                        final liabAcc = liabCredit != null
                            ? accById[liabCredit.accountUuid]
                            : null;
                        final expDebit = details.postings
                            .where(
                              (p) =>
                                  p.debitMinor > 0 &&
                                  accById[p.accountUuid]?.nature ==
                                      AccountNature.expense,
                            )
                            .firstOrNull;
                        if (liabAcc == null || liabCredit!.creditMinor <= 0) {
                          return const SizedBox.shrink();
                        }
                        return FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            foregroundColor:
                                ReportLensColors.cardAndLoanPayments,
                            backgroundColor: ReportLensColors
                                .cardAndLoanPayments
                                .withValues(alpha: 0.14),
                          ),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final created =
                                await showWideConvertToInstallmentDialog(
                              context,
                              details: details,
                              liabilityAccount: liabAcc,
                              principalMinor: liabCredit.creditMinor,
                              expenseCategoryAccountUuid: expDebit?.accountUuid,
                            );
                            if (created == true && context.mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Installment plan created for ${liabAcc.name}.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(
                            Icons.calendar_month_rounded,
                            size: 18,
                          ),
                          label: const Text('Convert to Installment'),
                        );
                      }(),
                      FilledButton.tonalIcon(
                        onPressed: () => _linkToExistingReceipt(
                          details: details,
                          notifications: notifications,
                          currencies: currencies,
                          spec: spec,
                        ),
                        icon: const Icon(Icons.receipt_long_rounded, size: 18),
                        label: const Text('Link Receipt'),
                      ),
                    ],
                    if (allStagedEvents.length > notifications.length)
                      FilledButton.tonalIcon(
                        onPressed: () => _linkNotification(
                          details: details,
                          providerById: providerById,
                          currencies: currencies,
                          spec: spec,
                        ),
                        icon: const Icon(
                          Icons.notifications_active_rounded,
                          size: 18,
                        ),
                        label: Text(
                          notifications.isEmpty
                              ? 'Link Notification'
                              : 'Link Another Alert',
                        ),
                      ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: () async {
                        final linkedDueCount = (ref
                                    .read(allScheduleOccurrencesProvider)
                                    .asData
                                    ?.value ??
                                const [])
                            .where((o) => o.linkedEntryUuid == entry.uuid)
                            .length;
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (dCtx) => AlertDialog(
                            title: const Text('Cancel this transaction?'),
                            content: Text(
                              CreditReconciliationTheme
                                  .voidTransactionDialogBody(
                                linkedDueCount: linkedDueCount,
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx, false),
                                child: const Text('Keep'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dCtx, true),
                                child: const Text('Cancel It'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await ref
                              .read(entryActionsProvider)
                              .voidEntry(entry.uuid);
                          if (context.mounted) Navigator.pop(context);
                        }
                      },
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: const Text('Cancel Transaction'),
                    ),
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        final mode = switch (entry.kind) {
                          EntryKind.income =>
                            EntryActions.isMultiLineIncomeEntry(
                              details,
                              accById,
                            )
                                ? WideEntryMode.payslip
                                : WideEntryMode.income,
                          EntryKind.transfer => WideEntryMode.transfer,
                          EntryKind.refund => WideEntryMode.refund,
                          EntryKind.opening => WideEntryMode.opening,
                          _ => WideEntryMode.expense,
                        };
                        showWideEntryDialog(
                          context,
                          ref,
                          initialMode: mode,
                          replaceEntryUuid: entry.uuid,
                          initialDetails: details,
                          initialMemo: entry.memo,
                          initialDate: entry.date,
                        );
                      },
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('Edit & Replace'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
