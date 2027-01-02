// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String _todayIso() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
}

Future<T?> _showWideDialog<T>(BuildContext context, Widget child) {
  return showDialog<T>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 720),
        child: child,
      ),
    ),
  );
}

class _WideColorSwatches extends StatelessWidget {
  final String selectedHex;
  final ValueChanged<String> onSelected;

  const _WideColorSwatches({
    required this.selectedHex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final c in butterflyAccentPalette)
          () {
            final hex = colorToHex(c);
            final active = hex.toUpperCase() == selectedHex.toUpperCase();
            return InkWell(
              onTap: () => onSelected(hex),
              customBorder: const CircleBorder(),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active ? Colors.white : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: active
                    ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                    : null,
              ),
            );
          }(),
      ],
    );
  }
}

const Set<String> _wideSystemOnlyGroupNames = {
  'Receivable',
  'Payable',
  'Equity',
  'Adjustments',
};

Future<void> showWideAccountDialog(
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
                (!_wideSystemOnlyGroupNames.contains(g.name) ||
                    g.uuid == existing?.accountGroupUuid),
          )
          .toList(growable: false);
  final groups = filteredGroups.isNotEmpty ? filteredGroups : allGroups;

  await _showWideDialog<void>(
    context,
    _WideAccountDialogBody(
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

class _WideAccountDialogBody extends StatefulWidget {
  final LedgerAccount? existing;
  final Set<AccountNature>? allowedNatures;
  final List<AccountGroup> groups;
  final List<FinancialProvider> providers;
  final List<CurrencyRecord> currencies;
  final Future<void> Function(AccountDraft) onSave;

  const _WideAccountDialogBody({
    required this.existing,
    this.allowedNatures,
    required this.groups,
    required this.providers,
    required this.currencies,
    required this.onSave,
  });

  @override
  State<_WideAccountDialogBody> createState() => _WideAccountDialogBodyState();
}

class _WideAccountDialogBodyState extends State<_WideAccountDialogBody> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _limitCtrl;
  late final TextEditingController _stmtCtrl;
  late final TextEditingController _dueCtrl;
  late final TextEditingController _interestCtrl;
  late final TextEditingController _last4Ctrl;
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
    _limitCtrl = TextEditingController(
      text: e?.creditLimitMinor != null
          ? (e!.creditLimitMinor! / 100).toStringAsFixed(2)
          : '',
    );
    _stmtCtrl = TextEditingController(text: e?.statementDay?.toString() ?? '');
    _dueCtrl = TextEditingController(text: e?.dueDay?.toString() ?? '');
    _interestCtrl = TextEditingController(
      text: e?.interestRateBps != null
          ? CreditCardCycleCalculator.formatInterestRatePercent(
              e!.interestRateBps!,
            )
          : '',
    );
    _last4Ctrl = TextEditingController(text: e?.lastFourDigits ?? '');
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
    _limitCtrl.dispose();
    _stmtCtrl.dispose();
    _dueCtrl.dispose();
    _interestCtrl.dispose();
    _last4Ctrl.dispose();
    _keywordsCtrl.dispose();
    super.dispose();
  }

  AccountGroup get _group => widget.groups.firstWhere(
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
          group: _group,
          accountSubtype: _accountSubtype,
          repaymentMode: _group.nature == AccountNature.liability
              ? _repaymentMode
              : null,
          providerUuid: _providerUuid,
          currencyCode: _currencyCode,
          taxTag: _taxTag,
          showOnHome: _showOnHome,
          colorHex: _colorHex,
          name: _nameCtrl.text,
          code: _codeCtrl.text,
          creditLimit: _limitCtrl.text,
          statementDay: _stmtCtrl.text,
          dueDay: _dueCtrl.text,
          interestRate: _interestCtrl.text,
          lastFour: _last4Ctrl.text,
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
    final isLiability = _group.nature == AccountNature.liability;
    final isWalletOrLiability = _group.nature == AccountNature.asset ||
        _group.nature == AccountNature.liability;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Account Name'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _groupUuid,
                    decoration: const InputDecoration(labelText: 'Group'),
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
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _currencyCode,
                    decoration: const InputDecoration(labelText: 'Currency'),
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
              ],
            ),
            if (_group.nature == AccountNature.asset ||
                _group.nature == AccountNature.liability) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<AccountSubtype>(
                      isExpanded: true,
                      initialValue: _accountSubtype != null &&
                              ((_group.nature == AccountNature.asset &&
                                      _accountSubtype!.isLiquidCash) ||
                                  (_group.nature == AccountNature.liability &&
                                      _accountSubtype!.isLiability))
                          ? _accountSubtype
                          : AccountSubtype.defaultForNature(_group.nature),
                      decoration: const InputDecoration(
                        labelText: 'Account Subtype',
                      ),
                      items: [
                        for (final s in _group.nature == AccountNature.asset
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
                  ),
                  if (_group.nature == AccountNature.liability) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<CreditRepaymentMode>(
                        isExpanded: true,
                        initialValue:
                            _repaymentMode ?? CreditRepaymentMode.hybrid,
                        decoration: const InputDecoration(
                          labelText: 'Repayment Mode',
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
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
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
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _codeCtrl,
                    enabled: widget.existing?.isSystem != true,
                    decoration: const InputDecoration(
                      labelText: 'Code (optional)',
                    ),
                  ),
                ),
              ],
            ),
            if (isLiability) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _limitCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Credit Limit',
                        hintText: '50000.00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _stmtCtrl,
                      decoration: const InputDecoration(labelText: 'Stmt Day'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _dueCtrl,
                      decoration: const InputDecoration(labelText: 'Due Day'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _interestCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Interest %',
                        hintText: '5',
                        suffixText: '%',
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (isWalletOrLiability) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _last4Ctrl,
                      maxLength: 4,
                      decoration: const InputDecoration(labelText: 'Last 4'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _keywordsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Match Keywords (comma-separated)',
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
            if (_group.nature == AccountNature.income ||
                _group.nature == AccountNature.expense) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<TaxTag>(
                initialValue: _taxTag,
                decoration: const InputDecoration(labelText: 'PH Tax Tag'),
                items: [
                  for (final t in TaxTag.values)
                    DropdownMenuItem(value: t, child: Text(t.dbValue)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _taxTag = v);
                },
              ),
            ],
            const SizedBox(height: 14),
            _WideColorSwatches(
              selectedHex: _colorHex,
              onSelected: (hex) => setState(() => _colorHex = hex),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _saving ? null : _submit,
                  child: Text(widget.existing == null ? 'Create' : 'Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showWideOpeningBalanceDialog(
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

  await _showWideDialog<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) {
        String? error;
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Opening Balance — ${account.name}',
                style: Theme.of(ctx)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: amountCtrl,
                decoration: InputDecoration(
                  labelText: 'Amount (${spec.symbol})',
                  errorText: error,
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
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () async {
                      final result = await ref
                          .read(accountActionsProvider)
                          .postOpeningBalance(
                            account: account,
                            spec: spec,
                            amountText: amountCtrl.text,
                            dateText: dateCtrl.text,
                          );
                      if (result.posted == null) {
                        setState(() => error = result.error);
                        return;
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Post Opening Entry'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> showWideReconcileBalanceDialog(
  BuildContext context,
  WidgetRef ref,
  AccountBalance balance,
) async {
  await _showWideDialog<void>(
    context,
    _WideReconcileBalanceDialogBody(accountUuid: balance.account.uuid),
  );
}

class _WideReconcileBalanceDialogBody extends ConsumerStatefulWidget {
  final String accountUuid;

  const _WideReconcileBalanceDialogBody({required this.accountUuid});

  @override
  ConsumerState<_WideReconcileBalanceDialogBody> createState() =>
      _WideReconcileBalanceDialogBodyState();
}

class _WideReconcileBalanceDialogBodyState
    extends ConsumerState<_WideReconcileBalanceDialogBody> {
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
    final initial = DateTime.tryParse(_dateIso) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateIso =
            '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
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
        ? 'App Available Limit'
        : (isLiability ? 'App Shows Owed' : 'App Shows Balance');
    final currentDisplayAmount = _useAvailableCreditInput && hasCreditLimit
        ? (bal.availableCreditMinor ??
            (account.creditLimitMinor! - bal.balanceMinor))
        : bal.balanceMinor;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Match Actual Balance — ${account.name}',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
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
          Row(
            children: [
              Text(
                '$currentDisplayLabel: '
                '${Money(currentDisplayAmount, spec.code).format(spec)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              if (deltaMinor != null)
                Text(
                  deltaMinor == 0
                      ? 'Matched'
                      : 'Difference: ${Money(deltaMinor, spec.code).format(spec, showSign: true)}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: deltaMinor == 0 || isInflow
                        ? const Color(0xFF10B981)
                        : const Color(0xFFF59E0B),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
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
          const SizedBox(height: 16),
          Text(
            'What happened?',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<BalanceReconciliationReason>(
            segments: [
              if (showTransferOption)
                ButtonSegment(
                  value: BalanceReconciliationReason.transfer,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: Text(isLiability ? 'Paid Card' : 'Transfer'),
                ),
              const ButtonSegment(
                value: BalanceReconciliationReason.unloggedItems,
                icon: Icon(Icons.receipt_long_rounded, size: 16),
                label: Text('Unlogged'),
              ),
              const ButtonSegment(
                value: BalanceReconciliationReason.interest,
                icon: Icon(Icons.percent_rounded, size: 16),
                label: Text('Interest'),
              ),
              const ButtonSegment(
                value: BalanceReconciliationReason.startingBalance,
                icon: Icon(Icons.flag_rounded, size: 16),
                label: Text('Starting Bal.'),
              ),
            ],
            selected: {_reason},
            onSelectionChanged: (sel) => setState(() {
              _reason = sel.first;
              _reasonPickedManually = true;
              if (_reason == BalanceReconciliationReason.interest && isInflow) {
                _categorizeInCharts = true;
                _counterAccountUuid = _defaultCounterFor(
                  reason: _reason,
                  isInflow: true,
                  incomeAccounts: incomeAccounts,
                );
              } else {
                _categorizeInCharts = false;
                _counterAccountUuid = null;
              }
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
                    ))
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
              ),
            ),
          ],
          if (_reason == BalanceReconciliationReason.unloggedItems ||
              _reason == BalanceReconciliationReason.interest) ...[
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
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
                key: ValueKey('wide_reconcile_${_reason.name}_$isInflow'),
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
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(_dateIso),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _memoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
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
        ],
      ),
    );
  }
}
Future<void> showWideProviderDialog(
  BuildContext context,
  WidgetRef ref, {
  FinancialProvider? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  var colorHex = existing?.colorHex ?? '#00B14F';

  await _showWideDialog<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              existing == null ? 'New Provider' : 'Edit Provider',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Provider Name'),
            ),
            const SizedBox(height: 14),
            _WideColorSwatches(
              selectedHex: colorHex,
              onSelected: (hex) => setState(() => colorHex = hex),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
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
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showWideProviderPackageDialog(
  BuildContext context,
  WidgetRef ref, {
  required FinancialProvider provider,
}) async {
  final pkgCtrl = TextEditingController();
  final prioCtrl = TextEditingController(text: '100');

  await _showWideDialog<void>(
    context,
    Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Add Android Package (${provider.name})',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: pkgCtrl,
            decoration: const InputDecoration(
              labelText: 'Android Package',
              hintText: 'com.paymaya',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: prioCtrl,
            decoration: const InputDecoration(labelText: 'Priority'),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () async {
                  final saved = await ref
                      .read(masterDataActionsProvider)
                      .saveProviderPackage(
                        provider: provider,
                        androidPackage: pkgCtrl.text,
                        priorityText: prioCtrl.text,
                      );
                  if (saved && context.mounted) Navigator.pop(context);
                },
                child: const Text('Add Route'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> showWideMerchantDialog(
  BuildContext context,
  WidgetRef ref, {
  Merchant? existing,
}) async {
  final accounts = (ref.read(accountsProvider).asData?.value ?? const [])
      .where((a) => a.nature == AccountNature.expense && !a.isSystem)
      .toList();
  final tags = ref.read(ledgerTagsProvider).asData?.value ?? const [];
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  String? expUuid = existing?.defaultExpenseAccountUuid;
  String? tagUuid = existing?.defaultTagUuid;

  await _showWideDialog<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              existing == null ? 'New Merchant' : 'Edit Merchant',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Merchant Name'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: expUuid,
              decoration: const InputDecoration(labelText: 'Default Expense'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('None')),
                for (final a in accounts)
                  DropdownMenuItem<String?>(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => expUuid = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: tagUuid,
              decoration: const InputDecoration(labelText: 'Default Tag'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('None')),
                for (final t in tags)
                  DropdownMenuItem<String?>(value: t.uuid, child: Text(t.name)),
              ],
              onChanged: (v) => setState(() => tagUuid = v),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () async {
                    final saved =
                        await ref.read(masterDataActionsProvider).saveMerchant(
                              existing: existing,
                              name: nameCtrl.text,
                              defaultExpenseAccountUuid: expUuid,
                              defaultTagUuid: tagUuid,
                            );
                    if (saved && ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showWideMerchantAliasDialog(
  BuildContext context,
  WidgetRef ref, {
  required Merchant merchant,
}) async {
  final patternCtrl = TextEditingController();
  await _showWideDialog<void>(
    context,
    Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Add Alias (${merchant.name})',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: patternCtrl,
            decoration: const InputDecoration(
              labelText: 'Raw Pattern',
              hintText: 'SEVEN ELEVEN BGC',
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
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
                child: const Text('Add Alias'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> showWidePersonDialog(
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

  await _showWideDialog<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              existing == null ? 'New Person' : 'Edit Person',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            if (!isSelf && receivingWallets.isNotEmpty) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                initialValue: defaultWalletUuid,
                decoration: const InputDecoration(
                  labelText: 'Default Receiving Wallet (Collections)',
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
            _WideColorSwatches(
              selectedHex: colorHex,
              onSelected: (hex) => setState(() => colorHex = hex),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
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
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showWidePersonContactDialog(
  BuildContext context,
  WidgetRef ref, {
  required Person person,
}) async {
  final labelCtrl = TextEditingController(text: 'Mobile');
  final phoneCtrl = TextEditingController();
  final emailCtrl = TextEditingController();

  await _showWideDialog<void>(
    context,
    Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
            decoration: const InputDecoration(labelText: 'Phone'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: emailCtrl,
            decoration: const InputDecoration(labelText: 'Email (optional)'),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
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
        ],
      ),
    ),
  );
}

Future<void> showWidePersonChannelDialog(
  BuildContext context,
  WidgetRef ref, {
  required Person person,
}) async {
  final providers = ref.read(providersListProvider).asData?.value ?? const [];
  if (providers.isEmpty) return;

  var providerUuid = providers.first.uuid;
  final numCtrl = TextEditingController();
  final nameCtrl = TextEditingController(text: person.name);
  final aliasCtrl = TextEditingController();

  await _showWideDialog<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
              controller: numCtrl,
              decoration: const InputDecoration(labelText: 'Account Number'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Account Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: aliasCtrl,
              decoration: const InputDecoration(labelText: 'Sender Alias'),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () async {
                    final saved = await ref
                        .read(masterDataActionsProvider)
                        .savePersonChannel(
                          person: person,
                          providerUuid: providerUuid,
                          accountNumber: numCtrl.text,
                          accountName: nameCtrl.text,
                          senderAlias: aliasCtrl.text,
                        );
                    if (saved && ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Channel'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showWideTagDialog(
  BuildContext context,
  WidgetRef ref, {
  LedgerTag? existing,
}) async {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  var excludeDaily = existing?.excludeFromDailyGauge ?? false;
  var taxDeductible = existing?.isTaxDeductible ?? false;
  var colorHex = existing?.colorHex ?? '#6366F1';

  await _showWideDialog<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Exclude from Daily Spend Gauge'),
              value: excludeDaily,
              onChanged: (v) => setState(() => excludeDaily = v),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tax Deductible'),
              value: taxDeductible,
              onChanged: (v) => setState(() => taxDeductible = v),
            ),
            const SizedBox(height: 8),
            _WideColorSwatches(
              selectedHex: colorHex,
              onSelected: (hex) => setState(() => colorHex = hex),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: () async {
                    final saved =
                        await ref.read(masterDataActionsProvider).saveLedgerTag(
                              existing: existing,
                              name: nameCtrl.text,
                              colorHex: colorHex,
                              excludeFromDailyGauge: excludeDaily,
                              isTaxDeductible: taxDeductible,
                            );
                    if (saved && ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showWideCurrencyDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final codeCtrl = TextEditingController();
  final symbolCtrl = TextEditingController();
  final factorCtrl = TextEditingController(text: '100');

  await _showWideDialog<void>(
    context,
    Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Add Currency',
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
                  decoration: const InputDecoration(labelText: 'Code (e.g. JPY)'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: symbolCtrl,
                  decoration: const InputDecoration(labelText: 'Symbol (e.g. ¥)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: factorCtrl,
            decoration: const InputDecoration(labelText: 'Minor Unit Factor'),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () async {
                  final saved =
                      await ref.read(masterDataActionsProvider).saveCurrency(
                            code: codeCtrl.text,
                            symbol: symbolCtrl.text,
                            minorUnitFactorText: factorCtrl.text,
                          );
                  if (saved && context.mounted) Navigator.pop(context);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> showWideCadenceDialog(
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

  await _showWideDialog<void>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              existing == null ? 'New Cadence' : 'Edit Cadence',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Cadence Name'),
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
                    decoration: const InputDecoration(labelText: 'Every N'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: specCtrl,
              decoration: const InputDecoration(
                labelText: 'Day of Month Spec (e.g. 15,30)',
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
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
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
