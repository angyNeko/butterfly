// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String _todayIso() {
  final now = DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

Future<T?> _showHyperSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: child,
    ),
  );
}

class _ColorSwatchRow extends StatelessWidget {
  final String selectedHex;
  final ValueChanged<String> onSelected;

  const _ColorSwatchRow({
    required this.selectedHex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final color in butterflyAccentPalette)
          () {
            final hex = colorToHex(color);
            final active = hex.toUpperCase() == selectedHex.toUpperCase();
            return GestureDetector(
              onTap: () => onSelected(hex),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active ? Colors.white : Colors.transparent,
                    width: 2.5,
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: color.withValues(alpha: 0.55),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
                child: active
                    ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                    : null,
              ),
            );
          }(),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Account Editor & Opening Balance
// ---------------------------------------------------------------------------

const Set<String> _systemOnlyGroupNames = {
  'Receivable',
  'Payable',
  'Equity',
  'Adjustments',
};

Future<void> showAccountEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  LedgerAccount? existing,
  Set<AccountNature>? allowedNatures,
}) async {
  final allGroups = ref.read(accountGroupsProvider).asData?.value ?? const [];
  final providers = ref.read(providersListProvider).asData?.value ?? const [];
  final currencies = ref.read(currenciesProvider).asData?.value ?? const [];
  if (allGroups.isEmpty) return;

  final effectiveNatures = allowedNatures ??
      (existing != null
          ? ((existing.nature == AccountNature.asset ||
                  existing.nature == AccountNature.liability)
              ? const {AccountNature.asset, AccountNature.liability}
              : const {AccountNature.expense, AccountNature.income})
          : null);

  final filteredGroups = effectiveNatures == null
      ? allGroups
      : allGroups
          .where(
            (g) =>
                effectiveNatures.contains(g.nature) &&
                (!_systemOnlyGroupNames.contains(g.name) ||
                    g.uuid == existing?.accountGroupUuid),
          )
          .toList(growable: false);
  final groups = filteredGroups.isNotEmpty ? filteredGroups : allGroups;

  await _showHyperSheet<void>(
    context,
    _AccountEditorSheet(
      existing: existing,
      allowedNatures: effectiveNatures,
      groups: groups,
      providers: providers,
      currencies: currencies,
      onSave: (draft) async {
        await ref.read(accountActionsProvider).saveAccount(draft, currencies);
      },
    ),
  );
}

class _AccountEditorSheet extends StatefulWidget {
  final LedgerAccount? existing;
  final Set<AccountNature>? allowedNatures;
  final List<AccountGroup> groups;
  final List<FinancialProvider> providers;
  final List<CurrencyRecord> currencies;
  final Future<void> Function(AccountDraft) onSave;

  const _AccountEditorSheet({
    required this.existing,
    this.allowedNatures,
    required this.groups,
    required this.providers,
    required this.currencies,
    required this.onSave,
  });

  @override
  State<_AccountEditorSheet> createState() => _AccountEditorSheetState();
}

class _AccountEditorSheetState extends State<_AccountEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _creditLimitCtrl;
  late final TextEditingController _statementDayCtrl;
  late final TextEditingController _dueDayCtrl;
  late final TextEditingController _interestRateCtrl;
  late final TextEditingController _lastFourCtrl;
  late final TextEditingController _keywordsCtrl;

  late String _groupUuid;
  String? _providerUuid;
  AccountSubtype? _accountSubtype;
  CreditRepaymentMode? _repaymentMode;
  late String _currencyCode;
  late TaxTag _taxTag;
  late bool _showOnHome;
  late String _colorHex;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _codeCtrl = TextEditingController(text: e?.code ?? '');
    _creditLimitCtrl = TextEditingController(
      text: e?.creditLimitMinor != null
          ? (e!.creditLimitMinor! / 100).toStringAsFixed(2)
          : '',
    );
    _statementDayCtrl = TextEditingController(
      text: e?.statementDay?.toString() ?? '',
    );
    _dueDayCtrl = TextEditingController(text: e?.dueDay?.toString() ?? '');
    _interestRateCtrl = TextEditingController(
      text: e?.interestRateBps != null
          ? CreditCardCycleCalculator.formatInterestRatePercent(
              e!.interestRateBps!,
            )
          : '',
    );
    _lastFourCtrl = TextEditingController(text: e?.lastFourDigits ?? '');
    _keywordsCtrl = TextEditingController(
      text: e?.matchKeywords.join(', ') ?? '',
    );
    _groupUuid = e?.accountGroupUuid ?? widget.groups.first.uuid;
    _accountSubtype = e?.accountSubtype;
    _repaymentMode = e?.nature == AccountNature.liability
        ? (e?.effectiveSubtype == AccountSubtype.creditCard
            ? CreditRepaymentMode.statementRevolving
            : e?.effectiveSubtype == AccountSubtype.installmentLoan
                ? CreditRepaymentMode.scheduleOnly
                : CreditRepaymentMode.hybrid)
        : null;
    _providerUuid = e?.providerUuid;
    _currencyCode = e?.currencyCode ??
        (widget.currencies.isNotEmpty ? widget.currencies.first.code : 'PHP');
    _taxTag = e?.taxTag ?? TaxTag.none;
    _showOnHome = e?.showOnHome ?? true;
    _colorHex = e?.colorHex ?? '#2563EB';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _creditLimitCtrl.dispose();
    _statementDayCtrl.dispose();
    _dueDayCtrl.dispose();
    _interestRateCtrl.dispose();
    _lastFourCtrl.dispose();
    _keywordsCtrl.dispose();
    super.dispose();
  }

  AccountGroup get _selectedGroup => widget.groups.firstWhere(
        (g) => g.uuid == _groupUuid,
        orElse: () => widget.groups.first,
      );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        AccountDraft(
          existing: widget.existing,
          group: _selectedGroup,
          accountSubtype: _accountSubtype,
          repaymentMode: _selectedGroup.nature == AccountNature.liability
              ? _repaymentMode
              : null,
          providerUuid: _providerUuid,
          currencyCode: _currencyCode,
          taxTag: _taxTag,
          showOnHome: _showOnHome,
          colorHex: _colorHex,
          name: _nameCtrl.text,
          code: _codeCtrl.text,
          creditLimit: _creditLimitCtrl.text,
          statementDay: _statementDayCtrl.text,
          dueDay: _dueDayCtrl.text,
          interestRate: _interestRateCtrl.text,
          lastFour: _lastFourCtrl.text,
          keywords: _keywordsCtrl.text,
        ),
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLiability = _selectedGroup.nature == AccountNature.liability;
    final isWalletOrLiability = _selectedGroup.nature == AccountNature.asset ||
        _selectedGroup.nature == AccountNature.liability;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              () {
                final natures = widget.allowedNatures;
                final isNew = widget.existing == null;
                if (natures != null &&
                    natures.every(
                      (n) =>
                          n == AccountNature.asset ||
                          n == AccountNature.liability,
                    )) {
                  return isNew ? 'New Wallet / Card' : 'Edit Wallet / Card';
                }
                if (natures != null &&
                    natures.every(
                      (n) =>
                          n == AccountNature.expense ||
                          n == AccountNature.income,
                    )) {
                  return isNew ? 'New Category' : 'Edit Category';
                }
                return isNew ? 'New Account' : 'Edit Account';
              }(),
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Align(
              alignment: Alignment.centerLeft,
              child: HyperRequiredLegend(),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nameCtrl,
              decoration: hyperInputDecoration(
                context,
                label: 'Account Name',
                required: true,
              ),
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _groupUuid,
              decoration: hyperInputDecoration(
                context,
                label: 'Account Group',
                required: true,
              ),
              items: [
                for (final g in widget.groups)
                  DropdownMenuItem(
                    value: g.uuid,
                    child: Text(
                      '${g.name} (${g.nature.dbValue})',
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
              ],
              onChanged: widget.existing?.isSystem == true
                  ? null
                  : (v) {
                      if (v != null) setState(() => _groupUuid = v);
                    },
            ),
            if (_selectedGroup.nature == AccountNature.asset ||
                _selectedGroup.nature == AccountNature.liability) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<AccountSubtype>(
                isExpanded: true,
                initialValue: _accountSubtype != null &&
                        ((_selectedGroup.nature == AccountNature.asset &&
                                _accountSubtype!.isLiquidCash) ||
                            (_selectedGroup.nature == AccountNature.liability &&
                                _accountSubtype!.isLiability))
                    ? _accountSubtype
                    : AccountSubtype.defaultForNature(_selectedGroup.nature),
                decoration: hyperInputDecoration(
                  context,
                  label: 'Account Subtype (Engine Behavior)',
                ),
                items: [
                  for (final s in _selectedGroup.nature == AccountNature.asset
                      ? const [
                          AccountSubtype.cash,
                          AccountSubtype.bank,
                          AccountSubtype.eWallet,
                        ]
                      : const [
                          AccountSubtype.creditCard,
                          AccountSubtype.creditLine,
                          AccountSubtype.installmentLoan,
                        ])
                    DropdownMenuItem(
                      value: s,
                      child: Text(
                        s.displayLabel,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _accountSubtype = v),
              ),
            ],
            if (_selectedGroup.nature == AccountNature.liability) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<CreditRepaymentMode>(
                isExpanded: true,
                initialValue: _repaymentMode ?? CreditRepaymentMode.hybrid,
                decoration: hyperInputDecoration(
                  context,
                  label: 'Repayment Mode',
                ),
                items: [
                  for (final m in CreditRepaymentMode.values)
                    DropdownMenuItem(
                      value: m,
                      child: Text(
                        m.displayLabel,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _repaymentMode = v),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _currencyCode,
                    decoration: hyperInputDecoration(
                      context,
                      label: 'Currency',
                      required: true,
                    ),
                    items: [
                      for (final c in widget.currencies)
                        DropdownMenuItem(
                          value: c.code,
                          child: Text(
                            '${c.code} (${c.symbol})',
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _currencyCode = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _providerUuid,
                    decoration: const InputDecoration(labelText: 'Provider'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          'None',
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                      for (final p in widget.providers)
                        DropdownMenuItem<String?>(
                          value: p.uuid,
                          child: Text(
                            p.name,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _providerUuid = v),
                  ),
                ),
              ],
            ),
            if (isLiability) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _creditLimitCtrl,
                decoration: const InputDecoration(
                  labelText: 'Credit Limit (optional)',
                  hintText: 'e.g. 50000.00',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _statementDayCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Statement Day',
                        hintText: '1-31',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _dueDayCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Due Day',
                        hintText: '1-31',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _interestRateCtrl,
                decoration: const InputDecoration(
                  labelText: 'Default Interest / Fee % (optional)',
                  hintText: 'e.g. 5 or 6.99 (for Maya Easy Credit / loans)',
                  suffixText: '%',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
              ),
            ],
            if (isWalletOrLiability) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _lastFourCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Last 4 Digits',
                        hintText: '4321',
                      ),
                      maxLength: 4,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _keywordsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Match Keywords',
                        hintText: 'Landers, Maya Black',
                      ),
                    ),
                  ),
                ],
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show on Home Dashboard'),
                value: _showOnHome,
                onChanged: (v) => setState(() => _showOnHome = v),
              ),
            ],
            if (_selectedGroup.nature == AccountNature.income ||
                _selectedGroup.nature == AccountNature.expense) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<TaxTag>(
                initialValue: _taxTag,
                decoration: const InputDecoration(labelText: 'PH Tax Tag'),
                items: [
                  for (final tag in TaxTag.values)
                    DropdownMenuItem(value: tag, child: Text(tag.dbValue)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _taxTag = v);
                },
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _codeCtrl,
              enabled: widget.existing?.isSystem != true,
              decoration: const InputDecoration(
                labelText: 'Account Code (optional)',
                hintText: 'e.g. 1010',
              ),
            ),
            const SizedBox(height: 14),
            _ColorSwatchRow(
              selectedHex: _colorHex,
              onSelected: (hex) => setState(() => _colorHex = hex),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: Text(widget.existing == null ? 'Create Account' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showOpeningBalanceSheet(
  BuildContext context,
  WidgetRef ref,
  LedgerAccount account,
) async {
  final currencies = ref.read(currenciesProvider).asData?.value ?? const [];
  final spec = currencies
          .where((c) => c.code == account.currencyCode)
          .firstOrNull
          ?.toSpec() ??
      CurrencySpec.php;
  final amountCtrl = TextEditingController();
  final dateCtrl = TextEditingController(text: _todayIso());

  await _showHyperSheet<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) {
        String? error;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Text(
                'Post Opening Balance',
                style: Theme.of(ctx)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${account.name} (${account.currencyCode}) · Double-entry against Opening Balance Equity',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: amountCtrl,
                decoration: InputDecoration(
                  labelText: account.nature == AccountNature.liability
                      ? 'Current Balance Owed (${spec.symbol})'
                      : 'Opening Balance (${spec.symbol})',
                  hintText: '10000.00',
                  errorText: error,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dateCtrl,
                decoration: const InputDecoration(
                  labelText: 'Date (YYYY-MM-DD)',
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () async {
                  final result =
                      await ref.read(accountActionsProvider).postOpeningBalance(
                            account: account,
                            spec: spec,
                            amountText: amountCtrl.text,
                            dateText: dateCtrl.text,
                          );
                  final posted = result.posted;
                  if (posted == null) {
                    setState(() => error = result.error);
                    return;
                  }
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Posted opening balance ${posted.format(spec)} for ${account.name}',
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Post Opening Entry'),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> showReconcileBalanceSheet(
  BuildContext context,
  WidgetRef ref,
  AccountBalance balance,
) async {
  await _showHyperSheet<void>(
    context,
    _ReconcileBalanceSheet(accountUuid: balance.account.uuid),
  );
}

class _ReconcileBalanceSheet extends ConsumerStatefulWidget {
  final String accountUuid;

  const _ReconcileBalanceSheet({required this.accountUuid});

  @override
  ConsumerState<_ReconcileBalanceSheet> createState() =>
      _ReconcileBalanceSheetState();
}

class _ReconcileBalanceSheetState
    extends ConsumerState<_ReconcileBalanceSheet> {
  final _actualCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();
  final Map<String, TextEditingController> _legCtrls = {};
  final Set<String> _selectedLegIds = {};
  late String _dateIso = _todayIso();
  bool _useAvailableCreditInput = false;
  BalanceReconciliationReason _reason =
      BalanceReconciliationReason.unloggedItems;
  bool _reasonPickedManually = false;
  bool _categorizeInCharts = false;
  String? _counterAccountUuid;
  bool? _lastIsInflow;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _actualCtrl.dispose();
    _memoCtrl.dispose();
    for (final c in _legCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _legCtrlFor(String accountUuid) {
    return _legCtrls.putIfAbsent(accountUuid, () => TextEditingController());
  }

  void _toggleLegAccount(
    String accountUuid,
    int? absDeltaMinor,
    CurrencySpec spec,
  ) {
    setState(() {
      _error = null;
      if (_selectedLegIds.contains(accountUuid)) {
        _selectedLegIds.remove(accountUuid);
        _legCtrls[accountUuid]?.clear();
      } else {
        _selectedLegIds.add(accountUuid);
        if (_selectedLegIds.length == 1 &&
            absDeltaMinor != null &&
            absDeltaMinor > 0) {
          _legCtrlFor(accountUuid).text =
              (absDeltaMinor / spec.minorUnitFactor)
                  .toStringAsFixed(spec.decimalDigits);
        }
      }
    });
  }

  void _fillRemainingForLeg(
    String accountUuid,
    int absDeltaMinor,
    CurrencySpec spec,
  ) {
    final remaining = AccountActions.remainingForLeg(
      accountUuid: accountUuid,
      selectedIds: _selectedLegIds,
      amountTextFor: (id) => _legCtrlFor(id).text,
      absDeltaMinor: absDeltaMinor,
      spec: spec,
    );
    setState(() {
      _error = null;
      _legCtrlFor(accountUuid).text = remaining > 0
          ? (remaining / spec.minorUnitFactor)
              .toStringAsFixed(spec.decimalDigits)
          : '';
    });
  }

  String? _defaultCounterFor({
    required BalanceReconciliationReason reason,
    required bool isInflow,
    required List<LedgerAccount> incomeAccounts,
  }) =>
      AccountActions.defaultCounterFor(
        reason: reason,
        isInflow: isInflow,
        incomeAccounts: incomeAccounts,
      );

  Future<void> _pickDate() async {
    final parts = _dateIso.split('-');
    final initial = parts.length == 3
        ? DateTime(
            int.tryParse(parts[0]) ?? DateTime.now().year,
            int.tryParse(parts[1]) ?? DateTime.now().month,
            int.tryParse(parts[2]) ?? DateTime.now().day,
          )
        : DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked != null && mounted) {
      final y = picked.year.toString().padLeft(4, '0');
      final m = picked.month.toString().padLeft(2, '0');
      final d = picked.day.toString().padLeft(2, '0');
      setState(() => _dateIso = '$y-$m-$d');
    }
  }

  Future<void> _submit({
    required LedgerAccount account,
    required CurrencySpec spec,
    required int currentBalanceMinor,
    required int? targetBalanceMinor,
    required String? resolvedCounterUuid,
  }) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final outcome = await ref.read(accountActionsProvider).reconcile(
          account: account,
          spec: spec,
          currentBalanceMinor: currentBalanceMinor,
          targetBalanceMinor: targetBalanceMinor,
          dateIso: _dateIso,
          reason: _reason,
          resolvedCounterUuid: resolvedCounterUuid,
          selectedLegIds: _selectedLegIds,
          legAmountTextFor: (id) => _legCtrlFor(id).text,
          memo: _memoCtrl.text,
        );
    if (!mounted) return;
    final error = outcome.error;
    if (error != null) {
      setState(() {
        _error = error;
        _saving = false;
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Updated ${account.name} to ${Money(targetBalanceMinor!, spec.code).format(spec)}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final allAccounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    final bal =
        balances.where((b) => b.account.uuid == widget.accountUuid).firstOrNull;
    if (bal == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Account not found.'),
      );
    }

    final account = bal.account;
    final isLiability = account.nature == AccountNature.liability;
    final hasCreditLimit =
        account.isCreditCard && (account.creditLimitMinor ?? 0) > 0;
    final spec = currencies
            .where((c) => c.code == account.currencyCode)
            .firstOrNull
            ?.toSpec() ??
        CurrencySpec.php;

    final parsedInput = Money.tryParse(_actualCtrl.text, spec);
    final targetBalanceMinor = parsedInput == null
        ? null
        : (_useAvailableCreditInput && hasCreditLimit
            ? account.creditLimitMinor! - parsedInput.minor
            : parsedInput.minor);
    final deltaMinor = targetBalanceMinor == null
        ? null
        : targetBalanceMinor - bal.balanceMinor;
    final isInflow = (!isLiability && (deltaMinor ?? 0) >= 0) ||
        (isLiability && (deltaMinor ?? 0) < 0);

    // Smart default for liabilities: balance decrease defaults to "Paid from
    // wallet(s)/bank(s)"; initial setup / balance increase defaults to
    // "Starting Balance" (SYS_OPENING_EQUITY, never SYS_ROUNDING).
    if (!_reasonPickedManually && isLiability) {
      _reason = (deltaMinor ?? 0) < 0
          ? BalanceReconciliationReason.transfer
          : BalanceReconciliationReason.startingBalance;
    }

    final walletAssetAccounts = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              !b.account.archived &&
              b.account.nature == AccountNature.asset &&
              b.account.currencyCode.toUpperCase() ==
                  account.currencyCode.toUpperCase() &&
              b.account.uuid != account.uuid,
        )
        .toList(growable: false);

    final expenseAccounts = allAccounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.expense &&
              a.taxTag == TaxTag.none &&
              a.uuid != account.uuid,
        )
        .toList(growable: false);
    final incomeAccounts = allAccounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.income &&
              a.uuid != account.uuid,
        )
        .toList(growable: false);

    final categoryChoices = isInflow ? incomeAccounts : expenseAccounts;
    if (_lastIsInflow != isInflow) {
      _lastIsInflow = isInflow;
      if (_counterAccountUuid != null &&
          !categoryChoices.any((a) => a.uuid == _counterAccountUuid)) {
        _counterAccountUuid = _defaultCounterFor(
          reason: _reason,
          isInflow: isInflow,
          incomeAccounts: incomeAccounts,
        );
      }
      if (_reason == BalanceReconciliationReason.interest && isInflow) {
        _categorizeInCharts = true;
        _counterAccountUuid ??= _defaultCounterFor(
          reason: _reason,
          isInflow: true,
          incomeAccounts: incomeAccounts,
        );
      }
    }

    final selectedCounter =
        categoryChoices.any((a) => a.uuid == _counterAccountUuid)
            ? _counterAccountUuid
            : null;
    final effectiveCounterUuid =
        _categorizeInCharts ? selectedCounter : null;

    final showTransferOption =
        walletAssetAccounts.isNotEmpty && (!isLiability || (deltaMinor ?? -1) < 0);

    final transferTitle = isLiability
        ? 'Paid this card from wallet(s) / bank(s)'
        : (isInflow
            ? 'Moved money from another wallet / bank'
            : 'Moved money to another wallet / bank');
    final transferSubtitle = isLiability
        ? 'Automatically logs transfers from your Maya/bank & updates card limit'
        : 'Logs a transfer between wallets so both balances stay accurate';

    final interestTitle = !isLiability
        ? ((deltaMinor == null || deltaMinor >= 0)
            ? 'Bank / Wallet Interest'
            : 'Bank Fee / Charge')
        : ((deltaMinor != null && deltaMinor < 0)
            ? 'Cashback / Fee Reversal'
            : 'Interest / Finance Charge');
    final interestSubtitle = !isLiability && (deltaMinor == null || deltaMinor >= 0)
        ? 'Interest earned from your bank or e-wallet'
        : 'Interest, withholding tax, or finance charge';

    String? deltaHeadline;
    String? deltaExplanation;
    Color? deltaColor;
    if (deltaMinor != null) {
      if (deltaMinor == 0) {
        deltaHeadline = 'Matched';
        deltaExplanation = 'Your app already matches this amount.';
        deltaColor = const Color(0xFF10B981);
      } else {
        final absFormatted = Money(deltaMinor.abs(), spec.code).format(spec);
        deltaHeadline =
            'Difference ${Money(deltaMinor, spec.code).format(spec, showSign: true)}';
        if (isLiability) {
          deltaExplanation = deltaMinor > 0
              ? 'Increases owed by $absFormatted'
              : 'Reduces owed by $absFormatted';
          if (hasCreditLimit && targetBalanceMinor != null) {
            final newAvail = account.creditLimitMinor! - targetBalanceMinor;
            deltaExplanation =
                '$deltaExplanation · New avail: ${Money(newAvail, spec.code).format(spec)}';
          }
          deltaColor = deltaMinor > 0
              ? const Color(0xFFEF4444)
              : const Color(0xFF10B981);
        } else {
          deltaExplanation = deltaMinor > 0
              ? 'Adds $absFormatted to ${account.name}'
              : 'Deducts $absFormatted from ${account.name}';
          deltaColor = deltaMinor > 0
              ? const Color(0xFF10B981)
              : const Color(0xFFEF4444);
        }
      }
    }

    final absDelta = deltaMinor?.abs();
    final currentLegSum = _selectedLegIds.fold<int>(
      0,
      (sum, id) {
        if (_selectedLegIds.length == 1 && absDelta != null) {
          final typed = Money.tryParse(_legCtrlFor(id).text, spec)?.minor;
          return sum + ((typed != null && typed > 0) ? typed : absDelta);
        }
        return sum + (Money.tryParse(_legCtrlFor(id).text, spec)?.minor ?? 0);
      },
    );

    final currentDisplayLabel = _useAvailableCreditInput && hasCreditLimit
        ? 'App Available Credit'
        : (isLiability ? 'App Shows Owed' : 'App Shows Balance');
    final currentDisplayAmount = _useAvailableCreditInput && hasCreditLimit
        ? (bal.availableCreditMinor ??
            (account.creditLimitMinor! - bal.balanceMinor))
        : bal.balanceMinor;

    // Plain-English automation summary
    String? automationSummary;
    if (deltaMinor != null && deltaMinor != 0) {
      final absFmt = Money(deltaMinor.abs(), spec.code).format(spec);
      switch (_reason) {
        case BalanceReconciliationReason.transfer:
          if (_selectedLegIds.isEmpty) {
            automationSummary =
                'Pick the wallet(s) or bank(s) below to automatically log the transfer.';
          } else {
            final names = walletAssetAccounts
                .where((b) => _selectedLegIds.contains(b.account.uuid))
                .map((b) => b.account.name)
                .join(' + ');
            automationSummary = isLiability
                ? 'Will automatically log $absFmt from $names → ${account.name} and update your available credit.'
                : (isInflow
                    ? 'Will automatically log $absFmt from $names → ${account.name}.'
                    : 'Will automatically log $absFmt from ${account.name} → $names.');
          }
        case BalanceReconciliationReason.startingBalance:
          automationSummary =
              'Will update ${account.name} to ${Money(targetBalanceMinor!, spec.code).format(spec)} as a starting balance fix (spending charts untouched).';
        case BalanceReconciliationReason.interest:
          automationSummary = _categorizeInCharts && effectiveCounterUuid != null
              ? 'Will adjust ${account.name} by $absFmt and record it under ${categoryChoices.firstWhere((a) => a.uuid == effectiveCounterUuid).name}.'
              : 'Will adjust ${account.name} by $absFmt without affecting your daily spending charts.';
        case BalanceReconciliationReason.unloggedItems:
          automationSummary = _categorizeInCharts && effectiveCounterUuid != null
              ? 'Will adjust ${account.name} by $absFmt and count it under ${categoryChoices.firstWhere((a) => a.uuid == effectiveCounterUuid).name}.'
              : 'Will snap ${account.name} to ${Money(targetBalanceMinor!, spec.code).format(spec)} without affecting your daily spending charts.';
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HyperSheetHandle(),
          Text(
            'Match Actual Balance',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${account.name} (${account.currencyCode}) · Tell us what your bank/wallet app shows and we’ll handle the entries automatically.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          if (hasCreditLimit) ...[
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: false,
                  icon: Icon(Icons.receipt_long_rounded, size: 16),
                  label: Text('Balance Owed'),
                ),
                ButtonSegment<bool>(
                  value: true,
                  icon: Icon(Icons.credit_score_rounded, size: 16),
                  label: Text('Available Limit Left'),
                ),
              ],
              selected: {_useAvailableCreditInput},
              onSelectionChanged: (sel) {
                setState(() {
                  _useAvailableCreditInput = sel.first;
                  _actualCtrl.clear();
                  _error = null;
                });
              },
            ),
            const SizedBox(height: 12),
          ],
          HyperGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    currentDisplayLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  Money(currentDisplayAmount, spec.code).format(spec),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _actualCtrl,
            autofocus: true,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: _useAvailableCreditInput && hasCreditLimit
                  ? 'Actual Available Limit (${spec.symbol})'
                  : (isLiability
                      ? 'Actual Balance Owed (${spec.symbol})'
                      : 'Actual Balance (${spec.symbol})'),
              hintText: (currentDisplayAmount / spec.minorUnitFactor)
                  .toStringAsFixed(spec.decimalDigits),
              errorText: _error,
            ),
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
          ),
          const SizedBox(height: 12),
          if (deltaMinor != null)
            HyperGlassCard(
              tintColor: deltaColor,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    deltaMinor == 0
                        ? Icons.check_circle_rounded
                        : Icons.auto_fix_high_rounded,
                    color: deltaColor,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          deltaHeadline!,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: deltaColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (deltaExplanation != null)
                          Text(
                            deltaExplanation,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                hasCreditLimit && _useAvailableCreditInput
                    ? 'Enter your remaining credit limit from your bank app — we’ll calculate the balance owed automatically.'
                    : 'Enter the exact amount shown in your bank or wallet app.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'WHAT HAPPENED?',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8),
          if (showTransferOption) ...[
            _ReconcileReasonTile(
              icon: Icons.swap_horiz_rounded,
              title: transferTitle,
              subtitle: transferSubtitle,
              selected: _reason == BalanceReconciliationReason.transfer,
              onTap: () => setState(() {
                _reason = BalanceReconciliationReason.transfer;
                _reasonPickedManually = true;
                _error = null;
              }),
            ),
            const SizedBox(height: 8),
          ],
          _ReconcileReasonTile(
            icon: Icons.receipt_long_rounded,
            title: 'Unlogged spending or deposits',
            subtitle: 'Snap balance to match without hunting down old items',
            selected: _reason == BalanceReconciliationReason.unloggedItems,
            onTap: () => setState(() {
              _reason = BalanceReconciliationReason.unloggedItems;
              _reasonPickedManually = true;
              _categorizeInCharts = false;
              _counterAccountUuid = null;
              _error = null;
            }),
          ),
          const SizedBox(height: 8),
          _ReconcileReasonTile(
            icon: Icons.percent_rounded,
            title: interestTitle,
            subtitle: interestSubtitle,
            selected: _reason == BalanceReconciliationReason.interest,
            onTap: () => setState(() {
              _reason = BalanceReconciliationReason.interest;
              _reasonPickedManually = true;
              _categorizeInCharts = isInflow;
              _counterAccountUuid = _defaultCounterFor(
                reason: BalanceReconciliationReason.interest,
                isInflow: isInflow,
                incomeAccounts: incomeAccounts,
              );
              _error = null;
            }),
          ),
          const SizedBox(height: 8),
          _ReconcileReasonTile(
            icon: Icons.flag_rounded,
            title: 'Wrong starting balance',
            subtitle: 'Fixes your initial balance (never affects spending charts)',
            selected: _reason == BalanceReconciliationReason.startingBalance,
            onTap: () => setState(() {
              _reason = BalanceReconciliationReason.startingBalance;
              _reasonPickedManually = true;
              _counterAccountUuid = null;
              _error = null;
            }),
          ),

          if (_reason == BalanceReconciliationReason.transfer &&
              showTransferOption) ...[
            const SizedBox(height: 14),
            HyperGlassCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isLiability
                              ? 'Select wallet(s) / bank(s) used to pay:'
                              : 'Select the other wallet / bank:',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (absDelta != null &&
                          absDelta > 0 &&
                          _selectedLegIds.isNotEmpty)
                        Text(
                          '${Money(currentLegSum, spec.code).format(spec)} / ${Money(absDelta, spec.code).format(spec)}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: currentLegSum == absDelta
                                ? const Color(0xFF10B981)
                                : const Color(0xFFF59E0B),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final w in walletAssetAccounts)
                        FilterChip(
                          selected: _selectedLegIds.contains(w.account.uuid),
                          label: Text(
                            '${w.account.name} (${Money(w.balanceMinor, spec.code).format(spec)})',
                          ),
                          onSelected: (_) => _toggleLegAccount(
                            w.account.uuid,
                            absDelta,
                            spec,
                          ),
                        ),
                    ],
                  ),
                  if (_selectedLegIds.length >= 2) ...[
                    const SizedBox(height: 12),
                    for (final w in walletAssetAccounts.where(
                      (b) => _selectedLegIds.contains(b.account.uuid),
                    )) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _legCtrlFor(w.account.uuid),
                                onChanged: (_) =>
                                    setState(() => _error = null),
                                decoration: InputDecoration(
                                  isDense: true,
                                  labelText:
                                      'Amount from ${w.account.name} (${spec.symbol})',
                                ),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                              ),
                            ),
                            if (absDelta != null && absDelta > 0) ...[
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => _fillRemainingForLeg(
                                  w.account.uuid,
                                  absDelta,
                                  spec,
                                ),
                                child: const Text('Fill rest'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],

          if (_reason == BalanceReconciliationReason.unloggedItems ||
              _reason == BalanceReconciliationReason.interest) ...[
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(
                isInflow
                    ? 'Count in my income charts'
                    : 'Count in my spending charts',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                _categorizeInCharts
                    ? 'Pick a category below'
                    : 'Off (recommended) — adjusts balance without skewing charts',
                style: theme.textTheme.labelSmall,
              ),
              value: _categorizeInCharts,
              onChanged: (v) => setState(() {
                _categorizeInCharts = v;
                if (v && _counterAccountUuid == null) {
                  _counterAccountUuid = _defaultCounterFor(
                        reason: _reason,
                        isInflow: isInflow,
                        incomeAccounts: incomeAccounts,
                      ) ??
                      categoryChoices.firstOrNull?.uuid;
                }
              }),
            ),
            if (_categorizeInCharts && categoryChoices.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                key: ValueKey('reconcile_${_reason.name}_$isInflow'),
                isExpanded: true,
                initialValue: selectedCounter ?? categoryChoices.first.uuid,
                decoration: InputDecoration(
                  labelText: isInflow ? 'Income Category' : 'Expense Category',
                ),
                items: [
                  for (final cat in categoryChoices)
                    DropdownMenuItem<String?>(
                      value: cat.uuid,
                      child: Text(cat.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _counterAccountUuid = v),
              ),
            ],
          ],

          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(_dateIso),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _memoCtrl,
            decoration: InputDecoration(
              labelText: 'Note (optional)',
              hintText: switch (_reason) {
                BalanceReconciliationReason.transfer =>
                  'e.g. Maya Direct CC payment',
                BalanceReconciliationReason.startingBalance =>
                  'e.g. Corrected initial wallet balance',
                BalanceReconciliationReason.interest =>
                  'e.g. Monthly savings interest',
                BalanceReconciliationReason.unloggedItems =>
                  'e.g. Unlogged snacks or transfer fee',
              },
            ),
          ),
          if (automationSummary != null) ...[
            const SizedBox(height: 14),
            HyperGlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      automationSummary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _saving || deltaMinor == null || deltaMinor == 0
                ? null
                : () => _submit(
                      account: account,
                      spec: spec,
                      currentBalanceMinor: bal.balanceMinor,
                      targetBalanceMinor: targetBalanceMinor,
                      resolvedCounterUuid: effectiveCounterUuid ??
                          (_categorizeInCharts
                              ? categoryChoices.firstOrNull?.uuid
                              : null),
                    ),
            icon: const Icon(Icons.balance_rounded, size: 18),
            label: Text(
              _saving
                  ? 'Updating...'
                  : (_reason == BalanceReconciliationReason.transfer
                      ? 'Auto-Log & Reconcile'
                      : 'Match Balance'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReconcileReasonTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _ReconcileReasonTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected
              ? primary.withValues(alpha: 0.12)
              : theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.35),
          border: Border.all(
            color: selected
                ? primary
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: selected
                  ? primary.withValues(alpha: 0.18)
                  : theme.colorScheme.onSurface.withValues(alpha: 0.08),
              foregroundColor:
                  selected ? primary : theme.colorScheme.onSurfaceVariant,
              child: Icon(icon, size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 20,
              color: selected ? primary : theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Provider & Package Routing Editors
// ---------------------------------------------------------------------------

Future<void> showProviderEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  FinancialProvider? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  var colorHex = existing?.colorHex ?? '#00B14F';

  await _showHyperSheet<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              existing == null ? 'New Provider' : 'Edit Provider',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Institution / Platform Name',
                hintText: 'e.g. Maya, GoTyme Bank',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 14),
            _ColorSwatchRow(
              selectedHex: colorHex,
              onSelected: (hex) => setState(() => colorHex = hex),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final saved =
                    await ref.read(masterDataActionsProvider).saveProvider(
                          existing: existing,
                          name: nameCtrl.text,
                          colorHex: colorHex,
                        );
                if (saved && ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(existing == null ? 'Add Provider' : 'Save'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showProviderPackageEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  required FinancialProvider provider,
  ProviderPackage? existing,
}) async {
  final pkgCtrl = TextEditingController(text: existing?.androidPackage ?? '');
  final prioCtrl = TextEditingController(
    text: (existing?.priority ?? 100).toString(),
  );

  await _showHyperSheet<void>(
    context,
    Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HyperSheetHandle(),
          Text(
            'Android Package Route (${provider.name})',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: pkgCtrl,
            decoration: const InputDecoration(
              labelText: 'Android Package Name',
              hintText: 'com.paymaya',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: prioCtrl,
            decoration: const InputDecoration(
              labelText: 'Dedupe Priority',
              helperText: 'Native bank apps: 100 â€¢ Google Wallet mirror: 10',
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () async {
              final saved =
                  await ref.read(masterDataActionsProvider).saveProviderPackage(
                        provider: provider,
                        existing: existing,
                        androidPackage: pkgCtrl.text,
                        priorityText: prioCtrl.text,
                      );
              if (saved && context.mounted) Navigator.pop(context);
            },
            child: const Text('Save Package Route'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Merchant & Alias Editors
// ---------------------------------------------------------------------------

Future<void> showMerchantEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  Merchant? existing,
}) async {
  final accounts = (ref.read(accountsProvider).asData?.value ?? const [])
      .where((a) => a.nature == AccountNature.expense && !a.isSystem)
      .toList();
  final tags = ref.read(ledgerTagsProvider).asData?.value ?? const [];

  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  String? defaultExpenseUuid = existing?.defaultExpenseAccountUuid;
  String? defaultTagUuid = existing?.defaultTagUuid;

  await _showHyperSheet<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              existing == null ? 'New Merchant' : 'Edit Merchant',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Merchant / Biller / Employer Name',
                hintText: 'e.g. 7-Eleven, Meralco',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: defaultExpenseUuid,
              decoration: const InputDecoration(
                labelText: 'Default Expense Account',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('None'),
                ),
                for (final a in accounts)
                  DropdownMenuItem<String?>(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => defaultExpenseUuid = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: defaultTagUuid,
              decoration: const InputDecoration(labelText: 'Default Tag'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('None'),
                ),
                for (final t in tags)
                  DropdownMenuItem<String?>(value: t.uuid, child: Text(t.name)),
              ],
              onChanged: (v) => setState(() => defaultTagUuid = v),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final saved =
                    await ref.read(masterDataActionsProvider).saveMerchant(
                          existing: existing,
                          name: nameCtrl.text,
                          defaultExpenseAccountUuid: defaultExpenseUuid,
                          defaultTagUuid: defaultTagUuid,
                        );
                if (saved && ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(existing == null ? 'Add Merchant' : 'Save'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showMerchantAliasEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  required Merchant merchant,
}) async {
  final patternCtrl = TextEditingController();
  await _showHyperSheet<void>(
    context,
    Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HyperSheetHandle(),
          Text(
            'Add Alias for ${merchant.name}',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: patternCtrl,
            decoration: const InputDecoration(
              labelText: 'Raw OCR / Notification Pattern',
              hintText: 'e.g. SEVEN ELEVEN BGC',
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () async {
              final saved = await ref
                  .read(masterDataActionsProvider)
                  .saveMerchantAlias(
                    merchant: merchant,
                    rawPattern: patternCtrl.text,
                  );
              if (saved && context.mounted) Navigator.pop(context);
            },
            child: const Text('Save Alias'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// People, Contacts & Payment Channels Editors
// ---------------------------------------------------------------------------

Future<void> showPersonEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  Person? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  var colorHex = existing?.avatarColor ?? '#EC4899';
  final accounts = ref.read(accountsProvider).asData?.value ?? const [];
  final receivingWallets = accounts
      .where(
        (a) => !a.isSystem && !a.archived && a.nature == AccountNature.asset,
      )
      .toList(growable: false);
  String? defaultWalletUuid = existing?.defaultCollectionAccountUuid;
  if (defaultWalletUuid != null &&
      !receivingWallets.any((w) => w.uuid == defaultWalletUuid)) {
    defaultWalletUuid = null;
  }
  final isSelf = existing?.isSelf ?? false;

  await _showHyperSheet<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              existing == null ? 'New Person' : 'Edit Person',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Betty',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            if (!isSelf && receivingWallets.isNotEmpty) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                initialValue: defaultWalletUuid,
                decoration: const InputDecoration(
                  labelText: 'Default Receiving Wallet (Collections)',
                  helperText:
                      'Pre-selected when sharing Collection Receipts & recording payments',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None (choose when sharing)'),
                  ),
                  for (final w in receivingWallets)
                    DropdownMenuItem<String?>(
                      value: w.uuid,
                      child: Text(w.hasQrImage ? '${w.name} (QR)' : w.name),
                    ),
                ],
                onChanged: (v) => setState(() => defaultWalletUuid = v),
              ),
            ],
            const SizedBox(height: 14),
            _ColorSwatchRow(
              selectedHex: colorHex,
              onSelected: (hex) => setState(() => colorHex = hex),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final saved =
                    await ref.read(masterDataActionsProvider).savePerson(
                          existing: existing,
                          name: nameCtrl.text,
                          avatarColor: colorHex,
                          defaultCollectionAccountUuid: defaultWalletUuid,
                        );
                if (saved && ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(existing == null ? 'Add Person' : 'Save'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showPersonContactEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  required Person person,
}) async {
  final labelCtrl = TextEditingController(text: 'Mobile');
  final phoneCtrl = TextEditingController();
  final emailCtrl = TextEditingController();

  await _showHyperSheet<void>(
    context,
    Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HyperSheetHandle(),
          Text(
            'Add Contact (${person.name})',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: labelCtrl,
            decoration: const InputDecoration(labelText: 'Label'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: phoneCtrl,
            decoration: const InputDecoration(
              labelText: 'Phone',
              hintText: '+639171234567',
            ),
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: emailCtrl,
            decoration: const InputDecoration(labelText: 'Email (optional)'),
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () async {
              final saved = await ref
                  .read(masterDataActionsProvider)
                  .savePersonContact(
                    person: person,
                    label: labelCtrl.text,
                    phone: phoneCtrl.text,
                    email: emailCtrl.text,
                  );
              if (saved && context.mounted) Navigator.pop(context);
            },
            child: const Text('Save Contact'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showPersonChannelEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  required Person person,
}) async {
  final providers = ref.read(providersListProvider).asData?.value ?? const [];
  if (providers.isEmpty) return;

  var providerUuid = providers.first.uuid;
  final accountNumCtrl = TextEditingController();
  final accountNameCtrl = TextEditingController(text: person.name);
  final senderAliasCtrl = TextEditingController();

  await _showHyperSheet<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              'Add Payment Channel (${person.name})',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: providerUuid,
              decoration: const InputDecoration(labelText: 'Provider'),
              items: [
                for (final p in providers)
                  DropdownMenuItem(value: p.uuid, child: Text(p.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => providerUuid = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: accountNumCtrl,
              decoration: const InputDecoration(
                labelText: 'Account / Mobile Number',
                hintText: '09171234567',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: accountNameCtrl,
              decoration: const InputDecoration(labelText: 'Account Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: senderAliasCtrl,
              decoration: const InputDecoration(
                labelText: 'InstaPay / Notification Sender Alias',
                hintText: 'e.g. BETTY M.',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final saved = await ref
                    .read(masterDataActionsProvider)
                    .savePersonChannel(
                      person: person,
                      providerUuid: providerUuid,
                      accountNumber: accountNumCtrl.text,
                      accountName: accountNameCtrl.text,
                      senderAlias: senderAliasCtrl.text,
                    );
                if (saved && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Payment Channel'),
            ),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Ledger Tag, Currency, and Cadence Editors
// ---------------------------------------------------------------------------

Future<void> showLedgerTagEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  LedgerTag? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  var excludeFromDaily = existing?.excludeFromDailyGauge ?? false;
  var taxDeductible = existing?.isTaxDeductible ?? false;
  var colorHex = existing?.colorHex ?? '#6366F1';

  await _showHyperSheet<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              existing == null ? 'New Ledger Tag' : 'Edit Ledger Tag',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Tag Name'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Exclude from Daily Spend Gauge'),
              value: excludeFromDaily,
              onChanged: (v) => setState(() => excludeFromDaily = v),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tax Deductible'),
              value: taxDeductible,
              onChanged: (v) => setState(() => taxDeductible = v),
            ),
            const SizedBox(height: 10),
            _ColorSwatchRow(
              selectedHex: colorHex,
              onSelected: (hex) => setState(() => colorHex = hex),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final saved =
                    await ref.read(masterDataActionsProvider).saveLedgerTag(
                          existing: existing,
                          name: nameCtrl.text,
                          colorHex: colorHex,
                          excludeFromDailyGauge: excludeFromDaily,
                          isTaxDeductible: taxDeductible,
                        );
                if (saved && ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(existing == null ? 'Add Tag' : 'Save'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showCurrencyEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  CurrencyRecord? existing,
}) async {
  final codeCtrl = TextEditingController(text: existing?.code ?? '');
  final symbolCtrl = TextEditingController(text: existing?.symbol ?? '');
  final factorCtrl = TextEditingController(
    text: (existing?.minorUnitFactor ?? 100).toString(),
  );

  await _showHyperSheet<void>(
    context,
    Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HyperSheetHandle(),
          Text(
            existing == null ? 'Add Currency' : 'Edit Currency',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: codeCtrl,
                  enabled: existing == null,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'ISO Code',
                    hintText: 'JPY',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: symbolCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Symbol',
                    hintText: 'Â¥',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: factorCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Minor Unit Factor',
              helperText: '100 for PHP/USD, 1 for JPY',
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () async {
              final saved =
                  await ref.read(masterDataActionsProvider).saveCurrency(
                        existing: existing,
                        code: codeCtrl.text,
                        symbol: symbolCtrl.text,
                        minorUnitFactorText: factorCtrl.text,
                      );
              if (saved && context.mounted) Navigator.pop(context);
            },
            child: const Text('Save Currency'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showCadenceEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  ScheduleCadence? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  var unit = existing?.intervalUnit ?? CadenceIntervalUnit.month;
  final countCtrl = TextEditingController(
    text: (existing?.intervalCount ?? 1).toString(),
  );
  final specCtrl = TextEditingController(text: existing?.dayOfMonthSpec ?? '');

  await _showHyperSheet<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              existing == null ? 'New Schedule Cadence' : 'Edit Cadence',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Cadence Name',
                hintText: 'e.g. Quarterly',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<CadenceIntervalUnit>(
                    initialValue: unit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: [
                      for (final u in CadenceIntervalUnit.values)
                        DropdownMenuItem(value: u, child: Text(u.dbValue)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => unit = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: countCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Every N'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: specCtrl,
              decoration: const InputDecoration(
                labelText: 'Days of Month Spec (optional)',
                hintText: 'e.g. 15,30',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final saved = await ref
                    .read(masterDataActionsProvider)
                    .saveScheduleCadence(
                      existing: existing,
                      name: nameCtrl.text,
                      intervalUnit: unit,
                      intervalCountText: countCtrl.text,
                      dayOfMonthSpec: specCtrl.text,
                    );
                if (saved && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Cadence'),
            ),
          ],
        ),
      ),
    ),
  );
}
