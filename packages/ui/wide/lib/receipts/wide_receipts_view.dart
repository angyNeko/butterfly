// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/wide_entry_dialogs.dart';
import '../shared/wide_helpers.dart';

class _WideReceiptLine {
  String name;
  double qty;
  int lineTotalMinor;
  String expenseAccountUuid;
  final Set<String> assignees;
  final List<String> components;

  _WideReceiptLine({
    required this.name,
    this.qty = 1.0,
    required this.lineTotalMinor,
    required this.expenseAccountUuid,
    required Set<String> assignees,
    List<String> components = const [],
  })  : assignees = Set<String>.from(assignees),
        components = List<String>.from(components);
}

/// Wide Master-Detail Receipts workspace:
/// Left column lists posted split receipts; right pane is a live interactive
/// Receipt Split Editor with multi-person assignee chips, bundle components,
/// per-item expense account override, live per-person totals, and Save/Repost.
class WideReceiptsView extends ConsumerStatefulWidget {
  const WideReceiptsView({super.key});

  @override
  ConsumerState<WideReceiptsView> createState() => _WideReceiptsViewState();
}

class _WideReceiptsViewState extends ConsumerState<WideReceiptsView> {
  String? _selectedEntryUuid;
  bool _creatingNew = false;

  late String _date = todayIsoDate();
  final TextEditingController _memoCtrl = TextEditingController();
  final TextEditingController _newMerchantCtrl = TextEditingController();
  String? _merchantUuid;
  String? _payerPersonUuid;
  String? _paymentAccountUuid;
  String? _linkedExpenseUuid;
  String? _linkedExpenseExternalRef;
  final List<_WideReceiptLine> _lines = [];
  String? _loadedKey;
  bool _saving = false;
  String? _error;

  static int _expenseAmountMinor(
    EntryWithDetails exp,
    Map<String, LedgerAccount> accById,
  ) {
    final expPosting = exp.postings
        .where(
          (p) =>
              p.debitMinor > 0 &&
              accById[p.accountUuid]?.nature == AccountNature.expense,
        )
        .firstOrNull;
    return expPosting?.debitMinor ?? exp.totalDebitMinor;
  }

  static String? _expensePaymentAccountUuid(
    EntryWithDetails exp,
    Map<String, LedgerAccount> accById,
  ) {
    return exp.postings
        .where(
          (p) =>
              p.creditMinor > 0 &&
              accById[p.accountUuid]?.isSystem != true,
        )
        .firstOrNull
        ?.accountUuid;
  }

  void _applyLinkedExpense(
    EntryWithDetails exp,
    Map<String, LedgerAccount> accById,
  ) {
    _linkedExpenseUuid = exp.entry.uuid;
    _linkedExpenseExternalRef = exp.entry.externalRef;
    _date = exp.entry.date;
    final payUuid = _expensePaymentAccountUuid(exp, accById);
    if (payUuid != null) _paymentAccountUuid = payUuid;
    if (_merchantUuid == null && exp.entry.merchantUuid != null) {
      _merchantUuid = exp.entry.merchantUuid;
    }
    if (_memoCtrl.text.trim().isEmpty) {
      _memoCtrl.text = exp.entry.memo ?? exp.merchantName ?? '';
    }
  }

  @override
  void dispose() {
    _memoCtrl.dispose();
    _newMerchantCtrl.dispose();
    super.dispose();
  }

  void _startNew(List<Person> people, List<LedgerAccount> accounts) {
    final self = people.where((p) => p.isSelf).firstOrNull ?? people.firstOrNull;
    final liquid = accounts
        .where(
          (a) =>
              !a.isSystem &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    setState(() {
      _creatingNew = true;
      _selectedEntryUuid = null;
      _loadedKey = 'new';
      _date = todayIsoDate();
      _memoCtrl.clear();
      _newMerchantCtrl.clear();
      _merchantUuid = null;
      _payerPersonUuid = self?.uuid;
      _paymentAccountUuid = liquid.firstOrNull?.uuid;
      _linkedExpenseUuid = null;
      _linkedExpenseExternalRef = null;
      _lines.clear();
      _error = null;
    });
  }

  void _loadFromEntry(
    EntryWithDetails details,
    List<Person> people,
    List<LedgerAccount> accounts,
  ) {
    final self = people.where((p) => p.isSelf).firstOrNull ?? people.firstOrNull;
    final liquid = accounts
        .where(
          (a) =>
              !a.isSystem &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    _loadedKey = details.entry.uuid;
    _date = details.entry.date;
    _memoCtrl.text = details.entry.memo ?? '';
    _newMerchantCtrl.clear();
    _merchantUuid = details.entry.merchantUuid;
    _linkedExpenseUuid = null;
    _linkedExpenseExternalRef = details.entry.externalRef;

    final sysAp = accounts
        .where((a) => a.code == SystemAccountCodes.accountsPayable)
        .firstOrNull;
    final apPosting = sysAp == null
        ? null
        : details.postings
            .where((p) => p.accountUuid == sysAp.uuid && p.creditMinor > 0)
            .firstOrNull;
    if (apPosting?.personUuid != null) {
      _payerPersonUuid = apPosting!.personUuid;
      _paymentAccountUuid = null;
    } else {
      _payerPersonUuid = self?.uuid;
      _paymentAccountUuid = details.postings
              .where((p) => p.creditMinor > 0)
              .firstOrNull
              ?.accountUuid ??
          liquid.firstOrNull?.uuid;
    }
    _lines
      ..clear()
      ..addAll(
        details.receiptItems.map(
          (i) => _WideReceiptLine(
            name: i.name,
            qty: i.qty,
            lineTotalMinor: i.lineTotalMinor,
            expenseAccountUuid: i.expenseAccountUuid,
            assignees: i.assigneePersonUuids.toSet(),
            components: i.components,
          ),
        ),
      );
    _error = null;
  }

  Future<void> _openLineDialog({
    required List<LedgerAccount> expenseAccounts,
    required List<Person> people,
    required CurrencySpec spec,
    _WideReceiptLine? existing,
    int? index,
  }) async {
    if (people.isEmpty) return;
    final next = await showDialog<_WideReceiptLine>(
      context: context,
      builder: (_) => _WideReceiptLineDialog(
        expenseAccounts: expenseAccounts,
        people: people,
        spec: spec,
        existing: existing,
      ),
    );
    if (next != null && mounted) {
      setState(() {
        if (index != null) {
          _lines[index] = next;
        } else {
          _lines.add(next);
        }
      });
    }
  }

  Future<void> _save({
    required List<Person> people,
    required String currencyCode,
  }) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_lines.isEmpty) throw StateError('Add at least one receipt item.');
      if (_payerPersonUuid == null) throw StateError('Select a payer.');
      final self = people.where((p) => p.isSelf).firstOrNull ?? people.first;
      final isSelf = _payerPersonUuid == self.uuid;
      if (isSelf && _paymentAccountUuid == null) {
        throw StateError('Select payment account.');
      }

      final drafts = _lines
          .map(
            (l) => ReceiptItemDraft(
              name: l.name,
              qty: l.qty,
              unitPriceMinor:
                  l.qty > 0 ? (l.lineTotalMinor / l.qty).round() : l.lineTotalMinor,
              lineTotalMinor: l.lineTotalMinor,
              expenseAccountUuid: l.expenseAccountUuid,
              assigneePersonUuids: l.assignees.toList(),
              components: l.components,
            ),
          )
          .toList();

      final ledger = ref.read(ledgerRepositoryProvider);
      final resolvedMerchantUuid = await resolveOrCreateReceiptMerchant(
        merchantRepo: ref.read(merchantRepositoryProvider),
        selectedMerchantUuid: _merchantUuid,
        newMerchantName: _merchantUuid == kAutoCreateMerchantSentinel
            ? _newMerchantCtrl.text
            : null,
        defaultExpenseAccountUuid: dominantReceiptExpenseAccountUuid(drafts),
        defaultPaymentAccountUuid: isSelf ? _paymentAccountUuid : null,
      );
      final toVoidAndRelink = <String>{
        if (!_creatingNew && _selectedEntryUuid != null) _selectedEntryUuid!,
        ?_linkedExpenseUuid,
      };
      for (final oldUuid in toVoidAndRelink) {
        await ledger.voidAndRepost(oldUuid);
      }
      final newUuid = await ledger.postReceipt(
        date: _date,
        payerPersonUuid: _payerPersonUuid!,
        paymentAccountUuid: isSelf ? _paymentAccountUuid : null,
        currencyCode: currencyCode,
        items: drafts,
        merchantUuid: resolvedMerchantUuid,
        memo: _memoCtrl.text.trim().isEmpty ? null : _memoCtrl.text.trim(),
        externalRef: _linkedExpenseExternalRef,
      );
      final stagedRepo = ref.read(stagedEventRepositoryProvider);
      for (final oldUuid in toVoidAndRelink) {
        await stagedRepo.relinkEntry(oldUuid, newUuid);
      }
      setState(() {
        _creatingNew = false;
        _selectedEntryUuid = newUuid;
        _merchantUuid = resolvedMerchantUuid;
        _newMerchantCtrl.clear();
        _linkedExpenseUuid = null;
        _linkedExpenseExternalRef = null;
        _loadedKey = null;
        _saving = false;
      });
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
    final receipts = ref
            .watch(
              activityFeedProvider(
                const ActivityFilter(kind: EntryKind.receipt),
              ),
            )
            .asData
            ?.value ??
        const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    final self = people.where((p) => p.isSelf).firstOrNull;
    final liquid = accounts
        .where(
          (a) =>
              !a.isSystem &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    final expenseAccounts = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.expense)
        .toList();
    final accById = {for (final a in accounts) a.uuid: a};
    final personById = {for (final p in people) p.uuid: p};

    if (!_creatingNew && _selectedEntryUuid == null && receipts.isNotEmpty) {
      _selectedEntryUuid = receipts.first.entry.uuid;
    }
    final activeReceipt = _creatingNew || _selectedEntryUuid == null
        ? null
        : receipts
            .where((r) => r.entry.uuid == _selectedEntryUuid)
            .firstOrNull;
    if (activeReceipt != null && _loadedKey != activeReceipt.entry.uuid) {
      _loadFromEntry(activeReceipt, people, accounts);
    }

    final ccy = accById[_paymentAccountUuid]?.currencyCode ??
        prefs.activeCurrencyCode;
    final spec = wideResolveCurrency(currencies, ccy);
    final isSelfPayer = self != null && _payerPersonUuid == self.uuid;

    final splitTotals = <String, int>{};
    var totalMinor = 0;
    for (final line in _lines) {
      totalMinor += line.lineTotalMinor;
      if (line.assignees.isEmpty || line.lineTotalMinor <= 0) continue;
      final sorted = line.assignees.toList()
        ..sort((a, b) {
          if (a == self?.uuid && b != self?.uuid) return -1;
          if (b == self?.uuid && a != self?.uuid) return 1;
          return a.compareTo(b);
        });
      final shares = Money.splitEvenly(line.lineTotalMinor, sorted.length);
      for (var i = 0; i < sorted.length; i++) {
        splitTotals[sorted[i]] = (splitTotals[sorted[i]] ?? 0) + shares[i];
      }
    }

    final nowDt = DateTime.now();
    final recentExpenses = (ref
                .watch(
                  activityFeedProvider(
                    ActivityFilter(
                      kind: EntryKind.expense,
                      startDate: formatIsoDate(
                        nowDt.subtract(const Duration(days: 30)),
                      ),
                      endDate: formatIsoDate(
                        nowDt.add(const Duration(days: 2)),
                      ),
                    ),
                  ),
                )
                .asData
                ?.value ??
            const <EntryWithDetails>[])
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null &&
              e.entry.uuid != _selectedEntryUuid,
        )
        .toList();
    final linkedExpense = _linkedExpenseUuid == null
        ? null
        : recentExpenses
            .where((e) => e.entry.uuid == _linkedExpenseUuid)
            .firstOrNull;
    final tol = totalMinor <= 0 ? 0 : (totalMinor * 2 ~/ 100).clamp(100, 500);
    final matchingExpenses = totalMinor <= 0
        ? const <EntryWithDetails>[]
        : recentExpenses
            .where((e) => (_expenseAmountMinor(e, accById) - totalMinor).abs() <= tol)
            .toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Text(
                'Transactions',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => showWideEntryDialog(
                      context,
                      ref,
                      initialMode: WideEntryMode.expense,
                    ),
                    icon: const Icon(Icons.shopping_bag_rounded, size: 18),
                    label: const Text('Expense'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _startNew(people, accounts),
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    label: const Text('New Split Receipt'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showWideEntryDialog(
                      context,
                      ref,
                      initialMode: WideEntryMode.payslip,
                    ),
                    icon: const Icon(Icons.payments_rounded, size: 18),
                    label: const Text('Payslip'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showWideEntryDialog(
                      context,
                      ref,
                      initialMode: WideEntryMode.transfer,
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Transfer'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => showWideEntryDialog(
                      context,
                      ref,
                      initialMode: WideEntryMode.opening,
                    ),
                    icon: const Icon(Icons.flag_rounded, size: 18),
                    label: const Text('Starting Bal.'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left: Receipts list
                SizedBox(
                  width: 320,
                  child: HyperGlassCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: receipts.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                'No split receipts posted yet.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: receipts.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, idx) {
                              final r = receipts[idx];
                              final rSpec = wideResolveCurrency(
                                currencies,
                                r.postings.firstOrNull?.currencyCode,
                              );
                              final selected =
                                  !_creatingNew &&
                                      _selectedEntryUuid == r.entry.uuid;
                              return ListTile(
                                selected: selected,
                                onTap: () => setState(() {
                                  _creatingNew = false;
                                  _selectedEntryUuid = r.entry.uuid;
                                  _loadedKey = null;
                                }),
                                title: Text(
                                  r.entry.memo ??
                                      r.merchantName ??
                                      'Split Receipt',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${r.entry.date} · ${r.receiptItems.length} item(s)',
                                ),
                                trailing: Text(
                                  wideFormatMinor(r.totalDebitMinor, rSpec),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
                const SizedBox(width: 18),

                // Right: Live Receipt Split Detail & Editor
                Expanded(
                  child: (!_creatingNew && activeReceipt == null)
                      ? HyperGlassCard(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.receipt_long_rounded, size: 42),
                                const SizedBox(height: 10),
                                const Text(
                                  'Select a receipt or create a new split receipt.',
                                ),
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: () => _startNew(people, accounts),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('New Split Receipt'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : HyperGlassCard(
                          padding: const EdgeInsets.all(20),
                          child: ListView(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _creatingNew
                                          ? 'New Split Receipt'
                                          : 'Edit Split Receipt',
                                      style:
                                          theme.textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  if (!_creatingNew &&
                                      _selectedEntryUuid != null)
                                    OutlinedButton.icon(
                                      onPressed: () => showWideEntryDetailDialog(
                                        context,
                                        ref,
                                        _selectedEntryUuid!,
                                      ),
                                      icon: const Icon(
                                        Icons.account_balance_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Postings'),
                                    ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      final picked =
                                          await widePickDate(context, _date);
                                      if (picked != null) {
                                        setState(() => _date = picked);
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.calendar_today_rounded,
                                      size: 15,
                                    ),
                                    label: Text(_date),
                                  ),
                                ],
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 10),
                                Text(
                                  _error!,
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                              if (isSelfPayer) ...[
                                if (linkedExpense != null) ...[
                                  const SizedBox(height: 10),
                                  HyperGlassCard(
                                    tintColor: const Color(0xFF10B981),
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.link_rounded,
                                          size: 18,
                                          color: Color(0xFF10B981),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Will replace expense: ${linkedExpense.entry.memo ?? linkedExpense.merchantName ?? 'Expense'} (${wideFormatMinor(_expenseAmountMinor(linkedExpense, accById), spec)})',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => setState(() {
                                            _linkedExpenseUuid = null;
                                            _linkedExpenseExternalRef = null;
                                          }),
                                          child: const Text('Unlink'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ] else if (matchingExpenses.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  HyperGlassCard(
                                    tintColor: const Color(0xFF10B981),
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Already logged? Link & replace expense',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF10B981),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        for (final exp
                                            in matchingExpenses.take(3))
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${exp.entry.memo ?? exp.merchantName ?? 'Expense'} · ${exp.entry.date} · ${wideFormatMinor(_expenseAmountMinor(exp, accById), spec)}',
                                                ),
                                              ),
                                              FilledButton.tonal(
                                                onPressed: () => setState(
                                                  () => _applyLinkedExpense(
                                                    exp,
                                                    accById,
                                                  ),
                                                ),
                                                child: const Text('Link'),
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _memoCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Title / Memo',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: DropdownButtonFormField<String?>(
                                      key: ValueKey(
                                        'wide_rec_merch_${_loadedKey}_$_linkedExpenseUuid',
                                      ),
                                      isExpanded: true,
                                      initialValue: _merchantUuid ==
                                              kAutoCreateMerchantSentinel
                                          ? kAutoCreateMerchantSentinel
                                          : (merchants.any(
                                              (m) => m.uuid == _merchantUuid,
                                            )
                                              ? _merchantUuid
                                              : null),
                                      decoration: const InputDecoration(
                                        labelText: 'Store / Biller',
                                      ),
                                      items: [
                                        const DropdownMenuItem<String?>(
                                          value: null,
                                          child: Text('None'),
                                        ),
                                        DropdownMenuItem<String?>(
                                          value: kAutoCreateMerchantSentinel,
                                          child: Text(
                                            _newMerchantCtrl.text
                                                    .trim()
                                                    .isNotEmpty
                                                ? '+ New: ${_newMerchantCtrl.text.trim()}'
                                                : '+ Create new store / biller...',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        for (final m in merchants)
                                          DropdownMenuItem<String?>(
                                            value: m.uuid,
                                            child: Text(
                                              m.name,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                      ],
                                      onChanged: (v) => setState(() {
                                        _merchantUuid = v;
                                        if (v == kAutoCreateMerchantSentinel &&
                                            _newMerchantCtrl.text
                                                .trim()
                                                .isEmpty &&
                                            _memoCtrl.text.trim().isNotEmpty) {
                                          _newMerchantCtrl.text =
                                              _memoCtrl.text.trim();
                                        }
                                      }),
                                    ),
                                  ),
                                ],
                              ),
                              if (_merchantUuid ==
                                  kAutoCreateMerchantSentinel) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _newMerchantCtrl,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'New Store / Biller Name',
                                    hintText: 'e.g. Cafe Luna',
                                    helperText:
                                        'Auto-created in Stores & Billers on save.',
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      key: ValueKey(
                                        'wide_rec_payer_${_loadedKey}_$_linkedExpenseUuid',
                                      ),
                                      isExpanded: true,
                                      initialValue: people.any(
                                        (p) => p.uuid == _payerPersonUuid,
                                      )
                                          ? _payerPersonUuid
                                          : null,
                                      decoration: const InputDecoration(
                                        labelText: 'Paid By',
                                      ),
                                      items: [
                                        for (final p in people)
                                          DropdownMenuItem(
                                            value: p.uuid,
                                            child: Text(
                                              p.isSelf ? 'Me' : p.name,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                      ],
                                      onChanged: (v) =>
                                          setState(() => _payerPersonUuid = v),
                                    ),
                                  ),
                                  if (isSelfPayer) ...[
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        key: ValueKey(
                                          'wide_rec_payacc_${_loadedKey}_$_linkedExpenseUuid',
                                        ),
                                        isExpanded: true,
                                        initialValue: liquid.any(
                                          (a) => a.uuid == _paymentAccountUuid,
                                        )
                                            ? _paymentAccountUuid
                                            : null,
                                        decoration: const InputDecoration(
                                          labelText: 'Paid From Account',
                                        ),
                                        items: [
                                          for (final a in liquid)
                                            DropdownMenuItem(
                                              value: a.uuid,
                                              child: Text(
                                                a.name,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                        ],
                                        onChanged: (v) => setState(
                                          () => _paymentAccountUuid = v,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  const Expanded(
                                    child: HyperSectionLabel('LINE ITEMS'),
                                  ),
                                  FilledButton.tonalIcon(
                                    onPressed: () => _openLineDialog(
                                      expenseAccounts: expenseAccounts,
                                      people: people,
                                      spec: spec,
                                    ),
                                    icon: const Icon(Icons.add_rounded, size: 16),
                                    label: const Text('Add Item'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              for (var i = 0; i < _lines.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: HyperGlassCard(
                                    borderRadius: HyperTokens.compactRadius,
                                    padding: const EdgeInsets.all(12),
                                    onTap: () => _openLineDialog(
                                      expenseAccounts: expenseAccounts,
                                      people: people,
                                      spec: spec,
                                      existing: _lines[i],
                                      index: i,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${_lines[i].name} · ${accById[_lines[i].expenseAccountUuid]?.name ?? 'Expense'}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              wideFormatMinor(
                                                _lines[i].lineTotalMinor,
                                                spec,
                                              ),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                size: 18,
                                              ),
                                              onPressed: () => setState(
                                                () => _lines.removeAt(i),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (_lines[i].components.isNotEmpty)
                                          Text(
                                            'Includes: ${_lines[i].components.join(' · ')}',
                                            style: theme.textTheme.labelSmall,
                                          ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            for (final p in people)
                                              FilterChip(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                label: Text(
                                                  p.isSelf ? 'Me' : p.name,
                                                ),
                                                selected: _lines[i]
                                                    .assignees
                                                    .contains(p.uuid),
                                                onSelected: (sel) =>
                                                    setState(() {
                                                  if (sel) {
                                                    _lines[i]
                                                        .assignees
                                                        .add(p.uuid);
                                                  } else if (_lines[i]
                                                          .assignees
                                                          .length >
                                                      1) {
                                                    _lines[i]
                                                        .assignees
                                                        .remove(p.uuid);
                                                  }
                                                }),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 12),
                              HyperGlassCard(
                                tintColor: const Color(0xFFF97316),
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text(
                                          'Live Per-Person Split Total',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          wideFormatMinor(totalMinor, spec),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (splitTotals.isNotEmpty) ...[
                                      const Divider(height: 14),
                                      for (final e in splitTotals.entries)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 2,
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                personById[e.key]?.isSelf ==
                                                        true
                                                    ? 'Me (Expense)'
                                                    : '${personById[e.key]?.name ?? 'Friend'} (${isSelfPayer ? 'AR' : 'Share'})',
                                              ),
                                              Text(
                                                wideFormatMinor(e.value, spec),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: [
                                                    FontFeature
                                                        .tabularFigures(),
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
                              const SizedBox(height: 16),
                              Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.icon(
                                  onPressed: _saving
                                      ? null
                                      : () => _save(
                                            people: people,
                                            currencyCode: spec.code,
                                          ),
                                  icon: const Icon(Icons.check_rounded),
                                  label: Text(
                                    _creatingNew
                                        ? 'Post Balanced Receipt'
                                        : 'Void & Repost Receipt',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WideReceiptLineDialog extends StatefulWidget {
  final List<LedgerAccount> expenseAccounts;
  final List<Person> people;
  final CurrencySpec spec;
  final _WideReceiptLine? existing;

  const _WideReceiptLineDialog({
    required this.expenseAccounts,
    required this.people,
    required this.spec,
    this.existing,
  });

  @override
  State<_WideReceiptLineDialog> createState() => _WideReceiptLineDialogState();
}

class _WideReceiptLineDialogState extends State<_WideReceiptLineDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _totalCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _compCtrl;
  String? _catUuid;
  late final Set<String> _assignees;
  late final Person _self;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _self = widget.people.where((p) => p.isSelf).firstOrNull ??
        widget.people.first;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _totalCtrl = TextEditingController(
      text: existing != null
          ? wideEditableMajor(existing.lineTotalMinor, widget.spec)
          : '',
    );
    _qtyCtrl = TextEditingController(
      text: existing != null ? existing.qty.toString() : '1',
    );
    _compCtrl = TextEditingController(
      text: existing?.components.join(', ') ?? '',
    );
    _catUuid = existing?.expenseAccountUuid ??
        widget.expenseAccounts.firstOrNull?.uuid;
    _assignees = existing != null
        ? Set<String>.from(existing.assignees)
        : <String>{_self.uuid};
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _totalCtrl.dispose();
    _qtyCtrl.dispose();
    _compCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _assignees.length == widget.people.length;
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Add Receipt Line' : 'Edit Receipt Line',
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Item Name'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _totalCtrl,
                      decoration: InputDecoration(
                        labelText: 'Line Total (${widget.spec.code})',
                        prefixText: '${widget.spec.symbol} ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _qtyCtrl,
                      decoration: const InputDecoration(labelText: 'Qty'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue:
                    widget.expenseAccounts.any((a) => a.uuid == _catUuid)
                        ? _catUuid
                        : null,
                decoration: const InputDecoration(
                  labelText: 'Expense Category Override',
                ),
                items: [
                  for (final a in widget.expenseAccounts)
                    DropdownMenuItem(value: a.uuid, child: Text(a.name)),
                ],
                onChanged: (v) => setState(() => _catUuid = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _compCtrl,
                decoration: const InputDecoration(
                  labelText: 'Bundle Components (comma-separated)',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(child: HyperSectionLabel('SPLIT ASSIGNEES')),
                  if (widget.people.length > 1)
                    TextButton(
                      onPressed: () => setState(() {
                        if (allSelected) {
                          _assignees
                            ..clear()
                            ..add(_self.uuid);
                        } else {
                          _assignees
                            ..clear()
                            ..addAll(widget.people.map((p) => p.uuid));
                        }
                      }),
                      child: Text(allSelected ? 'Only Me' : 'Select All'),
                    ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in widget.people)
                    FilterChip(
                      label: Text(p.isSelf ? 'Me' : p.name),
                      selected: _assignees.contains(p.uuid),
                      onSelected: (sel) => setState(() {
                        if (sel) {
                          _assignees.add(p.uuid);
                        } else if (_assignees.length > 1) {
                          _assignees.remove(p.uuid);
                        }
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            final minor = wideParseMinor(_totalCtrl.text, widget.spec);
            if (name.isEmpty ||
                minor == null ||
                minor <= 0 ||
                _catUuid == null ||
                _assignees.isEmpty) {
              return;
            }
            final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 1.0;
            final comps = _compCtrl.text
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList();
            final next = _WideReceiptLine(
              name: name,
              qty: qty > 0 ? qty : 1.0,
              lineTotalMinor: minor,
              expenseAccountUuid: _catUuid!,
              assignees: _assignees,
              components: comps,
            );
            Navigator.pop(context, next);
          },
          child: const Text('Save Line'),
        ),
      ],
    );
  }
}
