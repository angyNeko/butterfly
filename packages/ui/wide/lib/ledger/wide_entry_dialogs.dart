// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';

enum WideEntryMode { expense, payslip, transfer, refund, opening }

/// Centered HyperGlass modal dialog for posting Expense (with tags), multi-line
/// PH Payslip, Transfer/CC Payment, Refund, or Opening Balance (and Void & Repost).
Future<String?> showWideEntryDialog(
  BuildContext context,
  WidgetRef ref, {
  WideEntryMode initialMode = WideEntryMode.expense,
  String? preselectedAccountUuid,
  String? replaceEntryUuid,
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
          initialMemo: initialMemo,
          initialDate: initialDate,
        ),
      ),
    ),
  );
}

class _WidePayslipRow {
  String? accountUuid;
  final TextEditingController amountCtrl = TextEditingController();
  _WidePayslipRow({this.accountUuid});
  void dispose() => amountCtrl.dispose();
}

class _WideEntryDialogBody extends ConsumerStatefulWidget {
  final WideEntryMode initialMode;
  final String? preselectedAccountUuid;
  final String? replaceEntryUuid;
  final String? initialMemo;
  final String? initialDate;

  const _WideEntryDialogBody({
    required this.initialMode,
    this.preselectedAccountUuid,
    this.replaceEntryUuid,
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
  late final TextEditingController _memoCtrl =
      TextEditingController(text: widget.initialMemo ?? '');

  String? _paymentAccountUuid;
  String? _expenseAccountUuid;
  String? _fromAccountUuid;
  String? _toAccountUuid;
  String? _openingAccountUuid;
  String? _merchantUuid;
  final Set<String> _tagUuids = {};
  final List<_WidePayslipRow> _incomeRows = [];
  final List<_WidePayslipRow> _deductionRows = [];
  bool _init = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _memoCtrl.dispose();
    for (final r in _incomeRows) {
      r.dispose();
    }
    for (final r in _deductionRows) {
      r.dispose();
    }
    super.dispose();
  }

  void _initDefaults(List<LedgerAccount> accounts) {
    if (_init || accounts.isEmpty) return;
    _init = true;
    final user = accounts.where((a) => !a.isSystem).toList();
    final liquid = user
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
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

    _paymentAccountUuid =
        widget.preselectedAccountUuid ?? liquid.firstOrNull?.uuid;
    _expenseAccountUuid = expenses.firstOrNull?.uuid;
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
    try {
      final ledger = ref.read(ledgerRepositoryProvider);
      final memo = _memoCtrl.text.trim().isEmpty ? null : _memoCtrl.text.trim();
      final byId = {for (final a in accounts) a.uuid: a};
      String result;

      switch (_mode) {
        case WideEntryMode.expense:
          if (_paymentAccountUuid == null || _expenseAccountUuid == null) {
            throw StateError('Select expense category and payment account.');
          }
          final ccy = byId[_paymentAccountUuid]?.currencyCode ?? defaultCurrency;
          final spec = wideResolveCurrency(currencies, ccy);
          final minor = wideParseMinor(_amountCtrl.text, spec);
          if (minor == null || minor <= 0) {
            throw StateError('Enter an amount greater than 0.');
          }
          if (widget.replaceEntryUuid != null) {
            result = await ledger.voidAndRepost(
              widget.replaceEntryUuid!,
              replacement: EntryDraft(
                date: _date,
                kind: EntryKind.expense,
                merchantUuid: _merchantUuid,
                memo: memo,
                postings: [
                  PostingDraft.debit(
                    accountUuid: _expenseAccountUuid!,
                    amountMinor: minor,
                    currencyCode: ccy,
                    tagUuids: _tagUuids.toList(),
                  ),
                  PostingDraft.credit(
                    accountUuid: _paymentAccountUuid!,
                    amountMinor: minor,
                    currencyCode: ccy,
                  ),
                ],
              ),
            );
          } else {
            result = await ledger.postExpense(
              date: _date,
              expenseAccountUuid: _expenseAccountUuid!,
              paymentAccountUuid: _paymentAccountUuid!,
              amountMinor: minor,
              currencyCode: ccy,
              merchantUuid: _merchantUuid,
              memo: memo,
              tagUuids: _tagUuids.toList(),
            );
          }

        case WideEntryMode.payslip:
          if (_paymentAccountUuid == null) {
            throw StateError('Select a deposit account.');
          }
          final ccy = byId[_paymentAccountUuid]?.currencyCode ?? defaultCurrency;
          final spec = wideResolveCurrency(currencies, ccy);
          final incMap = <String, int>{};
          for (final r in _incomeRows) {
            final v = wideParseMinor(r.amountCtrl.text, spec);
            if (r.accountUuid != null && v != null && v > 0) {
              incMap[r.accountUuid!] = (incMap[r.accountUuid!] ?? 0) + v;
            }
          }
          final dedMap = <String, int>{};
          for (final r in _deductionRows) {
            final v = wideParseMinor(r.amountCtrl.text, spec);
            if (r.accountUuid != null && v != null && v > 0) {
              dedMap[r.accountUuid!] = (dedMap[r.accountUuid!] ?? 0) + v;
            }
          }
          final gross = incMap.values.fold<int>(0, (s, v) => s + v);
          final ded = dedMap.values.fold<int>(0, (s, v) => s + v);
          final net = gross - ded;
          if (gross <= 0 || net <= 0) {
            throw StateError('Gross earnings must exceed total deductions.');
          }
          final statTag = tags
              .where((t) => t.name.toLowerCase().contains('statutory'))
              .firstOrNull;
          final dedTags = <String>[
            ..._tagUuids,
            if (statTag != null && !_tagUuids.contains(statTag.uuid))
              statTag.uuid,
          ];
          if (widget.replaceEntryUuid != null) {
            result = await ledger.voidAndRepost(
              widget.replaceEntryUuid!,
              replacement: EntryDraft(
                date: _date,
                kind: EntryKind.income,
                merchantUuid: _merchantUuid,
                memo: memo ?? 'Payslip',
                postings: [
                  PostingDraft.debit(
                    accountUuid: _paymentAccountUuid!,
                    amountMinor: net,
                    currencyCode: ccy,
                  ),
                  for (final d in dedMap.entries)
                    PostingDraft.debit(
                      accountUuid: d.key,
                      amountMinor: d.value,
                      currencyCode: ccy,
                      tagUuids: dedTags,
                    ),
                  for (final i in incMap.entries)
                    PostingDraft.credit(
                      accountUuid: i.key,
                      amountMinor: i.value,
                      currencyCode: ccy,
                    ),
                ],
              ),
            );
          } else {
            result = await ledger.postPayslip(
              date: _date,
              depositAccountUuid: _paymentAccountUuid!,
              netDepositMinor: net,
              currencyCode: ccy,
              incomeByAccountUuid: incMap,
              deductionsByAccountUuid: dedMap,
              merchantUuid: _merchantUuid,
              memo: memo ?? 'Payslip',
              deductionTagUuids: dedTags,
            );
          }

        case WideEntryMode.transfer:
          if (_fromAccountUuid == null ||
              _toAccountUuid == null ||
              _fromAccountUuid == _toAccountUuid) {
            throw StateError('Choose two different accounts.');
          }
          final ccy = byId[_fromAccountUuid]?.currencyCode ?? defaultCurrency;
          final spec = wideResolveCurrency(currencies, ccy);
          final minor = wideParseMinor(_amountCtrl.text, spec);
          if (minor == null || minor <= 0) {
            throw StateError('Enter a valid transfer amount.');
          }
          result = widget.replaceEntryUuid != null
              ? await ledger.voidAndRepost(
                  widget.replaceEntryUuid!,
                  replacement: EntryDraft(
                    date: _date,
                    kind: EntryKind.transfer,
                    memo: memo,
                    postings: [
                      PostingDraft.debit(
                        accountUuid: _toAccountUuid!,
                        amountMinor: minor,
                        currencyCode: ccy,
                      ),
                      PostingDraft.credit(
                        accountUuid: _fromAccountUuid!,
                        amountMinor: minor,
                        currencyCode: ccy,
                      ),
                    ],
                  ),
                )
              : await ledger.postTransfer(
                  date: _date,
                  fromAccountUuid: _fromAccountUuid!,
                  toAccountUuid: _toAccountUuid!,
                  amountMinor: minor,
                  currencyCode: ccy,
                  memo: memo,
                );

        case WideEntryMode.refund:
          if (_paymentAccountUuid == null || _expenseAccountUuid == null) {
            throw StateError('Select destination account and category.');
          }
          final ccy = byId[_paymentAccountUuid]?.currencyCode ?? defaultCurrency;
          final spec = wideResolveCurrency(currencies, ccy);
          final minor = wideParseMinor(_amountCtrl.text, spec);
          if (minor == null || minor <= 0) {
            throw StateError('Enter a valid refund amount.');
          }
          final draft = EntryDraft(
            date: _date,
            kind: EntryKind.refund,
            merchantUuid: _merchantUuid,
            memo: memo ?? 'Refund',
            postings: [
              PostingDraft.debit(
                accountUuid: _paymentAccountUuid!,
                amountMinor: minor,
                currencyCode: ccy,
              ),
              PostingDraft.credit(
                accountUuid: _expenseAccountUuid!,
                amountMinor: minor,
                currencyCode: ccy,
                tagUuids: _tagUuids.toList(),
              ),
            ],
          );
          result = widget.replaceEntryUuid != null
              ? await ledger.voidAndRepost(
                  widget.replaceEntryUuid!,
                  replacement: draft,
                )
              : await ledger.postEntry(draft);

        case WideEntryMode.opening:
          if (_openingAccountUuid == null) {
            throw StateError('Select a target account.');
          }
          final ccy = byId[_openingAccountUuid]?.currencyCode ?? defaultCurrency;
          final spec = wideResolveCurrency(currencies, ccy);
          final minor = wideParseMinor(_amountCtrl.text, spec);
          if (minor == null || minor == 0) {
            throw StateError('Enter a non-zero opening balance.');
          }
          result = await ledger.postOpeningBalance(
            accountUuid: _openingAccountUuid!,
            amountMinor: minor,
            currencyCode: ccy,
            date: _date,
            memo: memo,
          );
      }

      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Bad state: ', '');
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

    _initDefaults(accounts);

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
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: expenses
                                  .any((a) => a.uuid == _expenseAccountUuid)
                              ? _expenseAccountUuid
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Expense Category',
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
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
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
                if (_mode == WideEntryMode.transfer)
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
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
                if (_mode == WideEntryMode.opening)
                  DropdownButtonFormField<String>(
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
                    initialValue:
                        assets.any((a) => a.uuid == _paymentAccountUuid)
                            ? _paymentAccountUuid
                            : assets.firstOrNull?.uuid,
                    decoration:
                        const InputDecoration(labelText: 'Deposit Bank / Wallet'),
                    items: [
                      for (final a in assets)
                        DropdownMenuItem(value: a.uuid, child: Text(a.name)),
                    ],
                    onChanged: (v) => setState(() => _paymentAccountUuid = v),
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
                  decoration: const InputDecoration(
                    labelText: 'Memo / Description',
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
}

/// Centered modal inspecting full Debit/Credit postings with Void & Void+Repost.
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
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: _WideEntryDetailBody(entryUuid: entryUuid),
      ),
    ),
  );
}

class _WideEntryDetailBody extends ConsumerWidget {
  final String entryUuid;
  const _WideEntryDetailBody({required this.entryUuid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final detailAsync = ref.watch(entryDetailsProvider(entryUuid));
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final accById = {for (final a in accounts) a.uuid: a};
    final personById = {for (final p in people) p.uuid: p};
    final tagById = {for (final t in tags) t.uuid: t};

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
              const SizedBox(height: 16),
              Expanded(
                child: ListView(
                  children: [
                    DataTable(
                      headingRowHeight: 36,
                      columns: const [
                        DataColumn(label: Text('Account / Category')),
                        DataColumn(label: Text('Person / Tags')),
                        DataColumn(label: Text('In (+)'), numeric: true),
                        DataColumn(label: Text('Out (-)'), numeric: true),
                      ],
                      rows: [
                        for (final p in details.postings)
                          DataRow(
                            cells: [
                              DataCell(
                                Text(
                                  accById[p.accountUuid]?.name ?? p.accountUuid,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  [
                                    if (p.personUuid != null)
                                      personById[p.personUuid]?.name ?? 'Person',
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
                                style: TextStyle(fontWeight: FontWeight.w800),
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
                ),
              ),
              if (canModify) ...[
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: () async {
                        await ref
                            .read(ledgerRepositoryProvider)
                            .voidAndRepost(entry.uuid);
                        if (context.mounted) Navigator.pop(context);
                      },
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: const Text('Cancel Transaction'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        final mode = switch (entry.kind) {
                          EntryKind.income => WideEntryMode.payslip,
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
