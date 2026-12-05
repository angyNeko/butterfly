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

Future<void> showAccountEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  LedgerAccount? existing,
}) async {
  final groups = ref.read(accountGroupsProvider).asData?.value ?? const [];
  final providers = ref.read(providersListProvider).asData?.value ?? const [];
  final currencies = ref.read(currenciesProvider).asData?.value ?? const [];
  if (groups.isEmpty) return;

  await _showHyperSheet<void>(
    context,
    _AccountEditorSheet(
      existing: existing,
      groups: groups,
      providers: providers,
      currencies: currencies,
      onSave: (account) async {
        await ref.read(accountRepositoryProvider).upsert(account);
      },
    ),
  );
}

class _AccountEditorSheet extends StatefulWidget {
  final LedgerAccount? existing;
  final List<AccountGroup> groups;
  final List<FinancialProvider> providers;
  final List<CurrencyRecord> currencies;
  final Future<void> Function(LedgerAccount) onSave;

  const _AccountEditorSheet({
    required this.existing,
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
  late final TextEditingController _lastFourCtrl;
  late final TextEditingController _keywordsCtrl;

  late String _groupUuid;
  String? _providerUuid;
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
    _lastFourCtrl = TextEditingController(text: e?.lastFourDigits ?? '');
    _keywordsCtrl = TextEditingController(
      text: e?.matchKeywords.join(', ') ?? '',
    );
    _groupUuid = e?.accountGroupUuid ?? widget.groups.first.uuid;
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
      final currencySpec = widget.currencies
              .where((c) => c.code == _currencyCode)
              .firstOrNull
              ?.toSpec() ??
          CurrencySpec.php;

      final limitText = _creditLimitCtrl.text.trim();
      final creditLimitMinor = limitText.isEmpty
          ? null
          : Money.tryParse(limitText, currencySpec)?.minor;

      final keywords = _keywordsCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);

      final existing = widget.existing;
      final account = LedgerAccount(
        uuid: existing?.uuid ?? newUuidV7(),
        parentUuid: existing?.parentUuid,
        providerUuid: _providerUuid,
        accountGroupUuid: _selectedGroup.uuid,
        currencyCode: _currencyCode,
        code: _codeCtrl.text.trim().isEmpty ? null : _codeCtrl.text.trim(),
        name: _nameCtrl.text.trim(),
        nature: _selectedGroup.nature,
        taxTag: _taxTag,
        creditLimitMinor: creditLimitMinor,
        statementDay: int.tryParse(_statementDayCtrl.text.trim()),
        dueDay: int.tryParse(_dueDayCtrl.text.trim()),
        iconKey: existing?.iconKey,
        colorHex: _colorHex,
        lastFourDigits:
            _lastFourCtrl.text.trim().isEmpty ? null : _lastFourCtrl.text.trim(),
        matchKeywords: keywords,
        showOnHome: _showOnHome,
        sortOrder: existing?.sortOrder ?? 100,
        isSystem: existing?.isSystem ?? false,
        archived: existing?.archived ?? false,
      );
      await widget.onSave(account);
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
              widget.existing == null ? 'New Account' : 'Edit Account',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Account Name'),
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _groupUuid,
              decoration: const InputDecoration(labelText: 'Account Group'),
              items: [
                for (final g in widget.groups)
                  DropdownMenuItem(
                    value: g.uuid,
                    child: Text('${g.name} (${g.nature.dbValue})'),
                  ),
              ],
              onChanged: widget.existing?.isSystem == true
                  ? null
                  : (v) {
                      if (v != null) setState(() => _groupUuid = v);
                    },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _currencyCode,
                    decoration: const InputDecoration(labelText: 'Currency'),
                    items: [
                      for (final c in widget.currencies)
                        DropdownMenuItem(
                          value: c.code,
                          child: Text('${c.code} (${c.symbol})'),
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
                    initialValue: _providerUuid,
                    decoration: const InputDecoration(labelText: 'Provider'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final p in widget.providers)
                        DropdownMenuItem<String?>(
                          value: p.uuid,
                          child: Text(p.name),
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
                  final parsed = Money.tryParse(amountCtrl.text, spec);
                  if (parsed == null || parsed.minor == 0) {
                    setState(() => error = 'Enter a non-zero amount');
                    return;
                  }
                  await ref.read(ledgerRepositoryProvider).postOpeningBalance(
                        accountUuid: account.uuid,
                        amountMinor: parsed.minor,
                        currencyCode: account.currencyCode,
                        date: dateCtrl.text.trim().isEmpty
                            ? _todayIso()
                            : dateCtrl.text.trim(),
                      );
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Posted opening balance ${parsed.format(spec)} for ${account.name}',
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
  late String _dateIso = _todayIso();
  BalanceReconciliationReason _reason =
      BalanceReconciliationReason.unloggedItems;
  String? _counterAccountUuid;
  bool? _lastIsInflow;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _actualCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  String? _defaultCounterFor({
    required BalanceReconciliationReason reason,
    required bool isInflow,
    required List<LedgerAccount> incomeAccounts,
  }) {
    if (reason == BalanceReconciliationReason.startingBalance) return null;
    if (reason == BalanceReconciliationReason.interest && isInflow) {
      final interestAcc = incomeAccounts
          .where((a) => a.name.toLowerCase().contains('interest'))
          .firstOrNull;
      if (interestAcc != null) return interestAcc.uuid;
      final otherIncome = incomeAccounts
          .where((a) => a.name.toLowerCase().contains('other'))
          .firstOrNull;
      if (otherIncome != null) return otherIncome.uuid;
      return incomeAccounts.firstOrNull?.uuid;
    }
    return null;
  }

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

  Future<void> _submit(
    LedgerAccount account,
    CurrencySpec spec,
    int currentBalanceMinor,
    String? resolvedCounterUuid,
  ) async {
    if (_saving) return;
    final parsed = Money.tryParse(_actualCtrl.text, spec);
    if (parsed == null) {
      setState(() => _error = 'Enter a valid amount (0 is allowed)');
      return;
    }
    final deltaMinor = parsed.minor - currentBalanceMinor;
    if (deltaMinor == 0) {
      setState(() => _error = 'Balance already matches — no adjustment needed');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(ledgerRepositoryProvider).reconcileAccountBalance(
            accountUuid: account.uuid,
            targetBalanceMinor: parsed.minor,
            currencyCode: account.currencyCode,
            date: _dateIso,
            reason: _reason,
            counterAccountUuid:
                _reason == BalanceReconciliationReason.startingBalance
                    ? null
                    : resolvedCounterUuid,
            memo: _memoCtrl.text.trim().isEmpty ? null : _memoCtrl.text.trim(),
          );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Reconciled ${account.name} to ${parsed.format(spec)} (${Money(deltaMinor, spec.code).format(spec, showSign: true)})',
          ),
        ),
      );
    } on LedgerException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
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
    final spec = currencies
            .where((c) => c.code == account.currencyCode)
            .firstOrNull
            ?.toSpec() ??
        CurrencySpec.php;

    final parsedActual = Money.tryParse(_actualCtrl.text, spec);
    final deltaMinor =
        parsedActual == null ? null : parsedActual.minor - bal.balanceMinor;
    final isInflow = (!isLiability && (deltaMinor ?? 0) >= 0) ||
        (isLiability && (deltaMinor ?? 0) < 0);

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
    }
    final selectedCounter =
        categoryChoices.any((a) => a.uuid == _counterAccountUuid)
            ? _counterAccountUuid
            : null;

    final interestTitle = !isLiability
        ? ((deltaMinor == null || deltaMinor >= 0)
            ? 'Bank / Wallet Interest'
            : 'Interest / Bank Fee')
        : ((deltaMinor != null && deltaMinor < 0)
            ? 'Interest / Fee Reversal'
            : 'Interest / Finance Charge');
    final interestSubtitle = !isLiability && (deltaMinor == null || deltaMinor >= 0)
        ? 'Interest earned from your bank or e-wallet'
        : 'Interest, withholding tax, or finance charge';

    String? deltaExplanation;
    Color? deltaColor;
    if (deltaMinor != null) {
      if (deltaMinor == 0) {
        deltaExplanation = 'Balances match — no adjustment needed.';
        deltaColor = const Color(0xFF10B981);
      } else {
        final absFormatted = Money(deltaMinor.abs(), spec.code).format(spec);
        if (isLiability) {
          deltaExplanation = deltaMinor > 0
              ? 'Increases amount owed by $absFormatted'
              : 'Reduces amount owed by $absFormatted';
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

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HyperSheetHandle(),
          Text(
            'Reconcile Balance',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${account.name} (${account.currencyCode}) · ${isLiability ? 'Liability' : 'Wallet / Bank'}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          HyperGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isLiability
                        ? 'Current Ledger Owed'
                        : 'Current Ledger Balance',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  Money(bal.balanceMinor, spec.code).format(spec),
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
              labelText: isLiability
                  ? 'Actual Balance Owed (${spec.symbol})'
                  : 'Actual Balance (${spec.symbol})',
              hintText: (bal.balanceMinor / spec.minorUnitFactor)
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
                        : Icons.balance_rounded,
                    color: deltaColor,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          deltaMinor == 0
                              ? 'Matched'
                              : 'Variance ${Money(deltaMinor, spec.code).format(spec, showSign: true)}',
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
                'Enter the actual balance shown in your bank or wallet app to preview the variance.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'REASON FOR VARIANCE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 8),
          _ReconcileReasonTile(
            icon: Icons.flag_rounded,
            title: 'Incorrect Starting Balance',
            subtitle:
                'Adjusts Opening Balance Equity (excluded from spending & income)',
            selected: _reason == BalanceReconciliationReason.startingBalance,
            onTap: () => setState(() {
              _reason = BalanceReconciliationReason.startingBalance;
              _counterAccountUuid = null;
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
              _counterAccountUuid = _defaultCounterFor(
                reason: BalanceReconciliationReason.interest,
                isInflow: isInflow,
                incomeAccounts: incomeAccounts,
              );
            }),
          ),
          const SizedBox(height: 8),
          _ReconcileReasonTile(
            icon: Icons.receipt_long_rounded,
            title: 'Unlogged Items',
            subtitle: 'Unrecorded purchases, deposits, or small items',
            selected: _reason == BalanceReconciliationReason.unloggedItems,
            onTap: () => setState(() {
              _reason = BalanceReconciliationReason.unloggedItems;
              _counterAccountUuid = null;
            }),
          ),
          if (_reason != BalanceReconciliationReason.startingBalance) ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<String?>(
              key: ValueKey('reconcile_${_reason.name}_$isInflow'),
              isExpanded: true,
              initialValue: selectedCounter,
              decoration: InputDecoration(
                labelText: isInflow
                    ? 'Income / Adjustment Category'
                    : 'Expense / Adjustment Category',
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    isInflow
                        ? 'Balance Adjustment (exclude from income)'
                        : 'Balance Adjustment (exclude from spending)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final cat in categoryChoices)
                  DropdownMenuItem<String?>(
                    value: cat.uuid,
                    child: Text(cat.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _counterAccountUuid = v),
            ),
            if (selectedCounter == null) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Booked to Rounding & Truth Variance — excluded from Daily Spend Gauge and Category Spending charts.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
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
                BalanceReconciliationReason.startingBalance =>
                  'e.g. Corrected initial wallet balance',
                BalanceReconciliationReason.interest =>
                  'e.g. Monthly savings interest',
                BalanceReconciliationReason.unloggedItems =>
                  'e.g. Unlogged snacks or transfer fee',
              },
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving || deltaMinor == null || deltaMinor == 0
                ? null
                : () => _submit(account, spec, bal.balanceMinor, selectedCounter),
            icon: const Icon(Icons.balance_rounded, size: 18),
            label: Text(_saving ? 'Posting...' : 'Post Reconciliation'),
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
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                await ref.read(providerRepositoryProvider).upsert(
                      FinancialProvider(
                        uuid: existing?.uuid ?? newUuidV7(),
                        name: name,
                        iconKey: existing?.iconKey,
                        colorHex: colorHex,
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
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
              final pkg = pkgCtrl.text.trim();
              if (pkg.isEmpty) return;
              await ref.read(providerRepositoryProvider).upsertPackage(
                    ProviderPackage(
                      uuid: existing?.uuid ?? newUuidV7(),
                      providerUuid: provider.uuid,
                      androidPackage: pkg,
                      priority: int.tryParse(prioCtrl.text.trim()) ?? 100,
                    ),
                  );
              await ref
                  .read(notificationCaptureBridgeProvider)
                  .syncMonitoredPackagesFromDb();
              if (context.mounted) Navigator.pop(context);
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
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                await ref.read(merchantRepositoryProvider).upsert(
                      Merchant(
                        uuid: existing?.uuid ?? newUuidV7(),
                        name: name,
                        defaultExpenseAccountUuid: defaultExpenseUuid,
                        defaultTagUuid: defaultTagUuid,
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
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
              final raw = patternCtrl.text.trim();
              if (raw.isEmpty) return;
              await ref.read(merchantRepositoryProvider).upsertAlias(
                    MerchantAlias(
                      uuid: newUuidV7(),
                      merchantUuid: merchant.uuid,
                      rawPattern: raw,
                      defaultAccountUuid: merchant.defaultExpenseAccountUuid,
                    ),
                  );
              if (context.mounted) Navigator.pop(context);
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
            const SizedBox(height: 14),
            _ColorSwatchRow(
              selectedHex: colorHex,
              onSelected: (hex) => setState(() => colorHex = hex),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                await ref.read(personRepositoryProvider).upsert(
                      Person(
                        uuid: existing?.uuid ?? newUuidV7(),
                        name: name,
                        isSelf: existing?.isSelf ?? false,
                        avatarColor: colorHex,
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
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
              final label = labelCtrl.text.trim();
              if (label.isEmpty) return;
              await ref.read(personRepositoryProvider).upsertContact(
                    PersonContact(
                      uuid: newUuidV7(),
                      personUuid: person.uuid,
                      label: label,
                      phone: phoneCtrl.text.trim().isEmpty
                          ? null
                          : phoneCtrl.text.trim(),
                      email: emailCtrl.text.trim().isEmpty
                          ? null
                          : emailCtrl.text.trim(),
                      isPrimary: true,
                    ),
                  );
              if (context.mounted) Navigator.pop(context);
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
                final num = accountNumCtrl.text.trim();
                if (num.isEmpty) return;
                await ref.read(personRepositoryProvider).upsertChannel(
                      PersonChannel(
                        uuid: newUuidV7(),
                        personUuid: person.uuid,
                        providerUuid: providerUuid,
                        accountNumber: num,
                        accountName: accountNameCtrl.text.trim().isEmpty
                            ? null
                            : accountNameCtrl.text.trim(),
                        senderAlias: senderAliasCtrl.text.trim().isEmpty
                            ? null
                            : senderAliasCtrl.text.trim(),
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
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
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                await ref.read(ledgerTagRepositoryProvider).upsert(
                      LedgerTag(
                        uuid: existing?.uuid ?? newUuidV7(),
                        name: name,
                        colorHex: colorHex,
                        excludeFromDailyGauge: excludeFromDaily,
                        isTaxDeductible: taxDeductible,
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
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
              final code = codeCtrl.text.trim().toUpperCase();
              final symbol = symbolCtrl.text.trim();
              if (code.length < 3 || symbol.isEmpty) return;
              await ref.read(currencyRepositoryProvider).upsert(
                    CurrencyRecord(
                      uuid: existing?.uuid ?? newUuidV7(),
                      code: code,
                      symbol: symbol,
                      minorUnitFactor:
                          int.tryParse(factorCtrl.text.trim()) ?? 100,
                      isDefault: existing?.isDefault ?? false,
                    ),
                  );
              if (context.mounted) Navigator.pop(context);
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
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                await ref.read(scheduleCadenceRepositoryProvider).upsert(
                      ScheduleCadence(
                        uuid: existing?.uuid ?? newUuidV7(),
                        name: name,
                        intervalUnit: unit,
                        intervalCount:
                            int.tryParse(countCtrl.text.trim()) ?? 1,
                        dayOfMonthSpec: specCtrl.text.trim().isEmpty
                            ? null
                            : specCtrl.text.trim(),
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Cadence'),
            ),
          ],
        ),
      ),
    ),
  );
}
