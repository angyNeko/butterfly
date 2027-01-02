// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

/// Picks the best default Expense category for interest/service fees.
String? pickDefaultInterestExpenseUuid(List<LedgerAccount> expenseAccounts) {
  if (expenseAccounts.isEmpty) return null;
  const keywords = ['interest', 'fee', 'finance', 'bank', 'charge'];
  for (final kw in keywords) {
    final hit = expenseAccounts
        .where((a) => a.name.toLowerCase().contains(kw))
        .firstOrNull;
    if (hit != null) return hit.uuid;
  }
  return expenseAccounts.first.uuid;
}

/// Dedicated one-tap Credit Card / Credit Line payment sheet.
///
/// Posts a balanced double-entry payment via [LedgerRepository.postCardPayment]:
/// - `CR Asset Wallet` (`principal + interestFee`)
/// - `DR Credit Card / Line Liability` (`principal`) — restores remaining limit
///   strictly by principal
/// - `DR Interest / Bank Fees Expense` (`interestFee`, when `> 0`) — logs ONLY
///   interest/service fee as an expense in spending reports
///
/// If the user adjusts the Interest / Fee % on this transaction, offers an
/// enabled-by-default toggle to update the card's saved fixed rate as well.
Future<String?> showPayCreditCardSheet(
  BuildContext context,
  WidgetRef ref,
  AccountBalance cardBalance, {
  CreditCardStatementSummary? statementSummary,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PayCreditCardSheet(
      cardBalance: cardBalance,
      statementSummary: statementSummary,
    ),
  );
}

/// Dedicated "Draw to Wallet" sheet for credit lines like Maya Easy Credit.
///
/// Posts a Transfer (`DR Asset Wallet / CR Credit Line Liability`) for the
/// principal drawn so:
/// - Wallet cash rises by `principal`
/// - Principal owed rises by `principal`
/// - Remaining credit limit drops strictly by `principal` (`limit - principal`)
/// - Estimated interest/service fee is previewed without eating credit limit
/// - Adjusting Interest % updates the account's saved fixed rate when enabled.
Future<String?> showDrawCreditLineSheet(
  BuildContext context,
  WidgetRef ref,
  AccountBalance cardBalance,
) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _DrawCreditLineSheet(cardBalance: cardBalance),
  );
}

class _PayCreditCardSheet extends ConsumerStatefulWidget {
  final AccountBalance cardBalance;
  final CreditCardStatementSummary? statementSummary;

  const _PayCreditCardSheet({
    required this.cardBalance,
    this.statementSummary,
  });

  @override
  ConsumerState<_PayCreditCardSheet> createState() =>
      _PayCreditCardSheetState();
}

class _PayCreditCardSheetState extends ConsumerState<_PayCreditCardSheet> {
  final TextEditingController _principalCtrl = TextEditingController();
  final TextEditingController _ratePctCtrl = TextEditingController();
  final TextEditingController _feeCtrl = TextEditingController();
  final TextEditingController _memoCtrl = TextEditingController();
  late String _date = todayIsoDate();
  String? _fromWalletUuid;
  String? _interestExpenseUuid;
  CreditDueSettlementCandidate? _selectedDue;
  CreditPaymentAllocationMode _allocationMode =
      CreditPaymentAllocationMode.autoWaterfall;
  bool _prepayFutureInstallments = false;
  bool _splitRemainingDue = true;
  String? _remainingDueDate;
  bool _initialized = false;
  bool _rateOrFeeEdited = false;
  bool _updateCardDefaultRate = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _principalCtrl.dispose();
    _ratePctCtrl.dispose();
    _feeCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  void _recalcFeeFromRate(CurrencySpec spec) {
    final principal = parseMinorInput(_principalCtrl.text, spec) ?? 0;
    final bps = CreditCardCycleCalculator.parseInterestRateBps(
      _ratePctCtrl.text,
    );
    if (principal > 0 && bps != null && bps > 0) {
      final fee = CreditCardCycleCalculator.computeInterestMinor(
        principal,
        bps,
      );
      _feeCtrl.text = fee > 0 ? editableMajor(fee, spec) : '';
    } else {
      _feeCtrl.text = '';
    }
  }

  void _recalcRateFromFee(CurrencySpec spec) {
    final principal = parseMinorInput(_principalCtrl.text, spec) ?? 0;
    final fee = parseMinorInput(_feeCtrl.text, spec) ?? 0;
    if (principal > 0 && fee > 0) {
      final bps = CreditCardCycleCalculator.impliedInterestRateBps(
        principalMinor: principal,
        feeMinor: fee,
      );
      _ratePctCtrl.text = bps != null && bps > 0
          ? CreditCardCycleCalculator.formatInterestRatePercent(bps)
          : '';
    } else if (_feeCtrl.text.trim().isEmpty || fee == 0) {
      _ratePctCtrl.text = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final groups = ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final schedules = ref.watch(schedulesProvider).asData?.value ?? const [];
    final occurrences =
        ref.watch(allScheduleOccurrencesProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    final liveCardBal = balances
            .where((b) => b.account.uuid == widget.cardBalance.account.uuid)
            .firstOrNull ??
        widget.cardBalance;
    final card = liveCardBal.account;
    final spec = resolveCurrencySpec(currencies, card.currencyCode);
    final cardCcy = card.currencyCode.toUpperCase();
    final groupById = {for (final g in groups) g.uuid: g};

    final matchingWallets = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              !b.account.archived &&
              b.account.nature == AccountNature.asset &&
              b.account.currencyCode.toUpperCase() == cardCcy,
        )
        .toList(growable: false);
    final allAssetWallets = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              !b.account.archived &&
              b.account.nature == AccountNature.asset,
        )
        .toList(growable: false);
    final wallets =
        matchingWallets.isNotEmpty ? matchingWallets : allAssetWallets;

    final expenseCategories = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.expense &&
              a.taxTag == TaxTag.none &&
              a.code != SystemAccountCodes.roundingVariance,
        )
        .toList(growable: false);

    final summary = widget.statementSummary;
    final stmtDueMinor = summary?.remainingStatementDueMinor ?? 0;
    final fullOwedMinor =
        liveCardBal.balanceMinor > 0 ? liveCardBal.balanceMinor : 0;

    if (!_initialized) {
      _initialized = true;
      final defaultMinor = stmtDueMinor > 0 ? stmtDueMinor : fullOwedMinor;
      if (defaultMinor > 0) {
        _principalCtrl.text = editableMajor(defaultMinor, spec);
      }
      if (card.interestRateBps != null && card.interestRateBps! > 0) {
        _ratePctCtrl.text = CreditCardCycleCalculator.formatInterestRatePercent(
          card.interestRateBps!,
        );
        if (defaultMinor > 0) {
          final fee = CreditCardCycleCalculator.computeInterestMinor(
            defaultMinor,
            card.interestRateBps!,
          );
          if (fee > 0) _feeCtrl.text = editableMajor(fee, spec);
        }
      }
      _memoCtrl.text = 'Payment to ${card.name}';
      final sameProvider = card.providerUuid == null
          ? null
          : wallets
              .where((w) => w.account.providerUuid == card.providerUuid)
              .firstOrNull;
      _fromWalletUuid =
          sameProvider?.account.uuid ?? wallets.firstOrNull?.account.uuid;
      _interestExpenseUuid = pickDefaultInterestExpenseUuid(expenseCategories);
    }

    if (!wallets.any((w) => w.account.uuid == _fromWalletUuid)) {
      _fromWalletUuid = wallets.firstOrNull?.account.uuid;
    }
    if (!expenseCategories.any((c) => c.uuid == _interestExpenseUuid)) {
      _interestExpenseUuid = pickDefaultInterestExpenseUuid(expenseCategories);
    }

    final selectedWallet =
        wallets.where((w) => w.account.uuid == _fromWalletUuid).firstOrNull;
    final principalMinor = parseMinorInput(_principalCtrl.text, spec) ?? 0;
    final feeMinor = parseMinorInput(_feeCtrl.text, spec) ?? 0;
    final totalOutflowMinor = principalMinor + feeMinor;

    final parsedRateBps = CreditCardCycleCalculator.parseInterestRateBps(
      _ratePctCtrl.text,
    );
    final normalizedNewBps =
        (parsedRateBps != null && parsedRateBps > 0) ? parsedRateBps : null;
    final rateChangedFromCard =
        _rateOrFeeEdited && normalizedNewBps != card.interestRateBps;

    final newOwedMinor = liveCardBal.balanceMinor - principalMinor;
    final limitMinor = card.creditLimitMinor;
    final currentAvailMinor = liveCardBal.availableCreditMinor;
    final newAvailMinor =
        limitMinor != null ? (limitMinor - newOwedMinor) : null;
    final newStmtDueMinor = stmtDueMinor > 0
        ? (stmtDueMinor - principalMinor).clamp(0, stmtDueMinor)
        : 0;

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
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pay ${card.name}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        liveCardBal.balanceMinor < 0
                            ? 'Overpaid credit ${formatMinor(-liveCardBal.balanceMinor, spec)}'
                            : 'Principal owed ${formatMinor(liveCardBal.balanceMinor, spec)}'
                                '${currentAvailMinor != null ? ' · ${formatMinor(currentAvailMinor, spec)} left' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await pickIsoDate(context, _date);
                    if (picked != null) setState(() => _date = picked);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 15),
                  label: Text(_date),
                ),
              ],
            ),
            if (stmtDueMinor > 0 || fullOwedMinor > 0) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (stmtDueMinor > 0)
                    ActionChip(
                      avatar: const Icon(Icons.receipt_long_rounded, size: 15),
                      label: Text(
                        'Statement Due (${formatMinor(stmtDueMinor, spec)})',
                      ),
                      onPressed: () => setState(() {
                        _principalCtrl.text = editableMajor(stmtDueMinor, spec);
                        _recalcFeeFromRate(spec);
                        _error = null;
                      }),
                    ),
                  if (fullOwedMinor > 0 && fullOwedMinor != stmtDueMinor)
                    ActionChip(
                      avatar: const Icon(Icons.done_all_rounded, size: 15),
                      label: Text(
                        'Full Principal (${formatMinor(fullOwedMinor, spec)})',
                      ),
                      onPressed: () => setState(() {
                        _principalCtrl.text =
                            editableMajor(fullOwedMinor, spec);
                        _recalcFeeFromRate(spec);
                        _error = null;
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _principalCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {
                _recalcFeeFromRate(spec);
                _error = null;
              }),
              decoration: InputDecoration(
                labelText: 'Principal Paid (${spec.code})',
                prefixText: '${spec.symbol} ',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ratePctCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {
                      _rateOrFeeEdited = true;
                      _recalcFeeFromRate(spec);
                      _error = null;
                    }),
                    decoration: const InputDecoration(
                      labelText: 'Interest / Fee %',
                      hintText: 'e.g. 5',
                      suffixText: '%',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _feeCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {
                      _rateOrFeeEdited = true;
                      _recalcRateFromFee(spec);
                      _error = null;
                    }),
                    decoration: InputDecoration(
                      labelText: 'Fee (${spec.symbol})',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
              ],
            ),
            if (rateChangedFromCard) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _updateCardDefaultRate,
                  onChanged: (v) =>
                      setState(() => _updateCardDefaultRate = v),
                  title: Text(
                    normalizedNewBps != null
                        ? 'Update default rate on ${card.name} to ${CreditCardCycleCalculator.formatInterestRatePercent(normalizedNewBps)}%'
                        : 'Clear default rate on ${card.name}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ],
            if (feeMinor > 0) ...[
              const SizedBox(height: 12),
              if (expenseCategories.isEmpty)
                Text(
                  'Add an expense category (e.g. Bank Fees / Interest) to log the interest portion.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                )
              else
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: expenseCategories
                          .any((c) => c.uuid == _interestExpenseUuid)
                      ? _interestExpenseUuid
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Interest / Fee Expense Category',
                  ),
                  items: [
                    for (final c in expenseCategories)
                      DropdownMenuItem(
                        value: c.uuid,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _interestExpenseUuid = v),
                ),
            ],
            const SizedBox(height: 12),
            if (wallets.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Add at least one Cash, E-Wallet, or Bank account first to pay this card.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              )
            else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue:
                    wallets.any((w) => w.account.uuid == _fromWalletUuid)
                        ? _fromWalletUuid
                        : null,
                decoration: const InputDecoration(
                  labelText: 'Pay From Wallet / Bank',
                ),
                items: [
                  for (final w in wallets)
                    DropdownMenuItem(
                      value: w.account.uuid,
                      child: Text(
                        '${w.account.name} (${formatMinor(w.balanceMinor, resolveCurrencySpec(currencies, w.account.currencyCode))})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _fromWalletUuid = v),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _memoCtrl,
              decoration: const InputDecoration(
                labelText: 'Note',
                hintText: 'e.g. Maya Easy Credit Payment',
              ),
            ),
            () {
              final facilitySummary =
                  ref.watch(creditFacilitySummaryProvider(card.uuid));
              final allocations =
                  ref.watch(occurrenceAllocationsProvider).asData?.value ??
                      const <OccurrenceAllocation>[];
              final waterfallPlan =
                  (facilitySummary != null && totalOutflowMinor > 0)
                      ? CreditPaymentAllocator.planWaterfall(
                          paymentMinor: totalOutflowMinor,
                          summary: facilitySummary,
                          schedules: schedules,
                          occurrences: occurrences,
                          existingAllocations: allocations,
                          prepayFutureInstallments: _prepayFutureInstallments,
                          today: parseIsoDate(_date),
                        )
                      : null;
              final duesResult =
                  CreditPaymentReconciler.findCandidateDuesForLiability(
                liability: card,
                allAccounts: accounts,
                groupById: groupById,
                schedules: schedules,
                occurrences: occurrences,
                existingAllocations: allocations,
                paymentAmountMinor: totalOutflowMinor,
              );
              final hasScheduledDues = duesResult.candidates.isNotEmpty ||
                  (facilitySummary?.installmentPlans.isNotEmpty ?? false);
              if (!hasScheduledDues) return const SizedBox.shrink();
              final effectiveSelected = _selectedDue != null
                  ? duesResult.candidates
                      .where(
                        (c) => c.selectionKey == _selectedDue?.selectionKey,
                      )
                      .firstOrNull
                  : duesResult.defaultSelected ??
                      duesResult.candidates.firstOrNull;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  CreditPaymentAllocationModeBar(
                    value: _allocationMode,
                    hasScheduledDues: hasScheduledDues,
                    onChanged: (mode) => setState(() {
                      _allocationMode = mode;
                      if (mode == CreditPaymentAllocationMode.pickSpecificDue &&
                          _selectedDue == null) {
                        _selectedDue = effectiveSelected;
                        _remainingDueDate = effectiveSelected?.dueDate;
                      }
                    }),
                  ),
                  if (_allocationMode ==
                          CreditPaymentAllocationMode.autoWaterfall &&
                      waterfallPlan != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: CreditWaterfallPreviewCard(
                        plan: waterfallPlan,
                        prepayFutureInstallments: _prepayFutureInstallments,
                        onPrepayFutureChanged: (v) => setState(
                          () => _prepayFutureInstallments = v,
                        ),
                        formatAmount: (m) => formatMinor(m, spec),
                      ),
                    ),
                  if (_allocationMode ==
                          CreditPaymentAllocationMode.pickSpecificDue &&
                      duesResult.candidates.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: CreditDueSettlementSelector(
                        candidates: duesResult.candidates,
                        selected: effectiveSelected,
                        isRevolvingCreditCard: duesResult.isRevolvingCreditCard,
                        paymentAmountMinor: totalOutflowMinor,
                        spec: spec,
                        splitRemaining: _splitRemainingDue,
                        remainingDueDate: _remainingDueDate,
                        showBalanceOnlyOption: false,
                        onSelected: (cand) => setState(() {
                          _selectedDue = cand;
                          _remainingDueDate = cand?.dueDate;
                        }),
                        onSplitRemainingChanged: (v) =>
                            setState(() => _splitRemainingDue = v),
                        onPickRemainingDueDate: effectiveSelected == null
                            ? null
                            : () async {
                                final base = parseIsoDate(
                                      _remainingDueDate ??
                                          effectiveSelected.dueDate,
                                    ) ??
                                    DateTime.now();
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: base,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2040),
                                );
                                if (picked != null && mounted) {
                                  setState(
                                    () => _remainingDueDate =
                                        formatIsoDate(picked),
                                  );
                                }
                              },
                      ),
                    ),
                ],
              );
            }(),
            if (principalMinor > 0 && selectedWallet != null) ...[
              const SizedBox(height: 14),
              HyperGlassCard(
                tintColor: const Color(0xFF10B981),
                borderRadius: 16,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'AFTER THIS PAYMENT',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: const Color(0xFF10B981),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _PreviewDeltaRow(
                      label: selectedWallet.account.name,
                      before: formatMinor(selectedWallet.balanceMinor, spec),
                      after: formatMinor(
                        selectedWallet.balanceMinor - totalOutflowMinor,
                        spec,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _PreviewDeltaRow(
                      label: '${card.name} principal',
                      before: liveCardBal.balanceMinor < 0
                          ? 'Credit ${formatMinor(-liveCardBal.balanceMinor, spec)}'
                          : formatMinor(liveCardBal.balanceMinor, spec),
                      after: newOwedMinor < 0
                          ? 'Credit ${formatMinor(-newOwedMinor, spec)}'
                          : formatMinor(newOwedMinor, spec),
                      afterColor: const Color(0xFF10B981),
                    ),
                    if (currentAvailMinor != null && newAvailMinor != null) ...[
                      const SizedBox(height: 4),
                      _PreviewDeltaRow(
                        label: 'Remaining credit',
                        before: formatMinor(currentAvailMinor, spec),
                        after: formatMinor(newAvailMinor, spec),
                        afterColor: const Color(0xFF10B981),
                      ),
                    ],
                    if (feeMinor > 0) ...[
                      const SizedBox(height: 4),
                      _PreviewDeltaRow(
                        label: 'Interest / fee expense',
                        before: formatMinor(0, spec),
                        after: '+${formatMinor(feeMinor, spec)}',
                        afterColor: const Color(0xFFF59E0B),
                      ),
                    ],
                    if (stmtDueMinor > 0) ...[
                      const SizedBox(height: 4),
                      _PreviewDeltaRow(
                        label: 'Statement due',
                        before: formatMinor(stmtDueMinor, spec),
                        after: newStmtDueMinor == 0
                            ? 'Paid in full'
                            : formatMinor(newStmtDueMinor, spec),
                        afterColor: newStmtDueMinor == 0
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF59E0B),
                      ),
                    ],
                  ],
                ),
              ),
            ],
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
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving || wallets.isEmpty
                  ? null
                  : () async {
                      setState(() {
                        _saving = true;
                        _error = null;
                      });
                      final existingAllocs = ref
                              .read(occurrenceAllocationsProvider)
                              .asData
                              ?.value ??
                          const <OccurrenceAllocation>[];
                      final duesResult = CreditPaymentReconciler
                          .findCandidateDuesForLiability(
                        liability: card,
                        allAccounts: accounts,
                        groupById: groupById,
                        schedules: schedules,
                        occurrences: occurrences,
                        existingAllocations: existingAllocs,
                        paymentAmountMinor: totalOutflowMinor,
                      );
                      final resolvedDue = _allocationMode ==
                              CreditPaymentAllocationMode.pickSpecificDue
                          ? (_selectedDue != null
                              ? duesResult.candidates
                                  .where(
                                    (c) =>
                                        c.selectionKey ==
                                        _selectedDue?.selectionKey,
                                  )
                                  .firstOrNull
                              : duesResult.defaultSelected ??
                                  duesResult.candidates.firstOrNull)
                          : null;
                      final facilitySummary =
                          ref.read(creditFacilitySummaryProvider(card.uuid));
                      final waterfallPlan = (_allocationMode ==
                                  CreditPaymentAllocationMode.autoWaterfall &&
                              facilitySummary != null &&
                              totalOutflowMinor > 0)
                          ? CreditPaymentAllocator.planWaterfall(
                              paymentMinor: totalOutflowMinor,
                              summary: facilitySummary,
                              schedules: schedules,
                              occurrences: occurrences,
                              existingAllocations: existingAllocs,
                              prepayFutureInstallments:
                                  _prepayFutureInstallments,
                              today: parseIsoDate(_date),
                            )
                          : null;
                      final useWaterfall = waterfallPlan != null &&
                          waterfallPlan.occurrenceAllocations.isNotEmpty;
                      final result = await ref
                          .read(creditCardActionsProvider)
                          .payCard(
                            card: card,
                            spec: spec,
                            date: _date,
                            fromWalletUuid: _fromWalletUuid,
                            principalText: _principalCtrl.text,
                            feeText: _feeCtrl.text,
                            interestExpenseAccountUuid: _interestExpenseUuid,
                            memoText: _memoCtrl.text,
                            updateCardDefaultRate:
                                rateChangedFromCard && _updateCardDefaultRate,
                            newInterestRateBps: normalizedNewBps,
                            waterfallPlan: useWaterfall ? waterfallPlan : null,
                            dueSettlement: useWaterfall || resolvedDue == null
                                ? null
                                : CreditDueSettlementSelection(
                                    scheduleUuid: resolvedDue.scheduleUuid,
                                    occurrenceUuid: resolvedDue.occurrenceUuid,
                                    dueDate: resolvedDue.dueDate,
                                    splitRemaining: _splitRemainingDue,
                                    remainingDueDate: _remainingDueDate,
                                  ),
                          );
                      if (!context.mounted) return;
                      if (result.isSuccess) {
                        Navigator.of(context).pop(result.entryUuid);
                      } else {
                        setState(() {
                          _error = result.error;
                          _saving = false;
                        });
                      }
                    },
              icon: const Icon(Icons.payments_rounded, size: 18),
              label: Text(
                totalOutflowMinor > 0
                    ? (feeMinor > 0
                        ? 'Pay ${formatMinor(totalOutflowMinor, spec)} (${formatMinor(principalMinor, spec)} + ${formatMinor(feeMinor, spec)} fee)'
                        : 'Pay ${formatMinor(totalOutflowMinor, spec)}')
                    : 'Record Card Payment',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawCreditLineSheet extends ConsumerStatefulWidget {
  final AccountBalance cardBalance;

  const _DrawCreditLineSheet({required this.cardBalance});

  @override
  ConsumerState<_DrawCreditLineSheet> createState() =>
      _DrawCreditLineSheetState();
}

class _DrawCreditLineSheetState extends ConsumerState<_DrawCreditLineSheet> {
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _ratePctCtrl = TextEditingController();
  final TextEditingController _memoCtrl = TextEditingController();
  late String _date = todayIsoDate();
  String? _toWalletUuid;
  bool _initialized = false;
  bool _rateEdited = false;
  bool _updateCardDefaultRate = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _ratePctCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    final liveCardBal = balances
            .where((b) => b.account.uuid == widget.cardBalance.account.uuid)
            .firstOrNull ??
        widget.cardBalance;
    final card = liveCardBal.account;
    final spec = resolveCurrencySpec(currencies, card.currencyCode);
    final cardCcy = card.currencyCode.toUpperCase();

    final matchingWallets = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              !b.account.archived &&
              b.account.nature == AccountNature.asset &&
              b.account.currencyCode.toUpperCase() == cardCcy,
        )
        .toList(growable: false);
    final allAssetWallets = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              !b.account.archived &&
              b.account.nature == AccountNature.asset,
        )
        .toList(growable: false);
    final wallets =
        matchingWallets.isNotEmpty ? matchingWallets : allAssetWallets;

    if (!_initialized) {
      _initialized = true;
      if (card.interestRateBps != null && card.interestRateBps! > 0) {
        _ratePctCtrl.text = CreditCardCycleCalculator.formatInterestRatePercent(
          card.interestRateBps!,
        );
      }
      _memoCtrl.text = 'Draw from ${card.name}';
      final sameProvider = card.providerUuid == null
          ? null
          : wallets
              .where((w) => w.account.providerUuid == card.providerUuid)
              .firstOrNull;
      _toWalletUuid =
          sameProvider?.account.uuid ?? wallets.firstOrNull?.account.uuid;
    }

    if (!wallets.any((w) => w.account.uuid == _toWalletUuid)) {
      _toWalletUuid = wallets.firstOrNull?.account.uuid;
    }

    final selectedWallet =
        wallets.where((w) => w.account.uuid == _toWalletUuid).firstOrNull;
    final drawMinor = parseMinorInput(_amountCtrl.text, spec) ?? 0;
    final parsedRateBps = CreditCardCycleCalculator.parseInterestRateBps(
      _ratePctCtrl.text,
    );
    final normalizedNewBps =
        (parsedRateBps != null && parsedRateBps > 0) ? parsedRateBps : null;
    final rateChangedFromCard =
        _rateEdited && normalizedNewBps != card.interestRateBps;

    final estFeeMinor = (drawMinor > 0 && normalizedNewBps != null)
        ? CreditCardCycleCalculator.computeInterestMinor(
            drawMinor,
            normalizedNewBps,
          )
        : 0;
    final estTotalPayoffMinor = drawMinor + estFeeMinor;

    final newOwedMinor = liveCardBal.balanceMinor + drawMinor;
    final limitMinor = card.creditLimitMinor;
    final currentAvailMinor = liveCardBal.availableCreditMinor;
    final newAvailMinor =
        limitMinor != null ? (limitMinor - newOwedMinor) : null;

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
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Draw from ${card.name}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        currentAvailMinor != null
                            ? 'Available ${formatMinor(currentAvailMinor, spec)} · Owed ${formatMinor(liveCardBal.balanceMinor, spec)}'
                            : 'Principal owed ${formatMinor(liveCardBal.balanceMinor, spec)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await pickIsoDate(context, _date);
                    if (picked != null) setState(() => _date = picked);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 15),
                  label: Text(_date),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Transfers principal into your wallet. Remaining credit reflects principal only — interest is logged as an expense when you repay.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (currentAvailMinor != null && currentAvailMinor > 0) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: const Icon(Icons.account_balance_wallet_rounded, size: 15),
                  label: Text(
                    'Max Available (${formatMinor(currentAvailMinor, spec)})',
                  ),
                  onPressed: () => setState(() {
                    _amountCtrl.text = editableMajor(currentAvailMinor, spec);
                    _error = null;
                  }),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() => _error = null),
                    decoration: InputDecoration(
                      labelText: 'Draw Principal (${spec.code})',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _ratePctCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {
                      _rateEdited = true;
                      _error = null;
                    }),
                    decoration: const InputDecoration(
                      labelText: 'Interest %',
                      hintText: 'e.g. 5',
                      suffixText: '%',
                    ),
                  ),
                ),
              ],
            ),
            if (rateChangedFromCard) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _updateCardDefaultRate,
                  onChanged: (v) =>
                      setState(() => _updateCardDefaultRate = v),
                  title: Text(
                    normalizedNewBps != null
                        ? 'Update default rate on ${card.name} to ${CreditCardCycleCalculator.formatInterestRatePercent(normalizedNewBps)}%'
                        : 'Clear default rate on ${card.name}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (wallets.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Add at least one Cash, E-Wallet, or Bank account first to receive this draw.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              )
            else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue:
                    wallets.any((w) => w.account.uuid == _toWalletUuid)
                        ? _toWalletUuid
                        : null,
                decoration: const InputDecoration(
                  labelText: 'Deposit Into Wallet / Bank',
                ),
                items: [
                  for (final w in wallets)
                    DropdownMenuItem(
                      value: w.account.uuid,
                      child: Text(
                        '${w.account.name} (${formatMinor(w.balanceMinor, resolveCurrencySpec(currencies, w.account.currencyCode))})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _toWalletUuid = v),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _memoCtrl,
              decoration: const InputDecoration(
                labelText: 'Note',
                hintText: 'e.g. Transfer to Maya Wallet',
              ),
            ),
            if (drawMinor > 0 && selectedWallet != null) ...[
              const SizedBox(height: 14),
              HyperGlassCard(
                tintColor: const Color(0xFF0EA5E9),
                borderRadius: 16,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'AFTER THIS DRAW',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: const Color(0xFF0EA5E9),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _PreviewDeltaRow(
                      label: selectedWallet.account.name,
                      before: formatMinor(selectedWallet.balanceMinor, spec),
                      after: formatMinor(
                        selectedWallet.balanceMinor + drawMinor,
                        spec,
                      ),
                      afterColor: const Color(0xFF10B981),
                    ),
                    const SizedBox(height: 4),
                    _PreviewDeltaRow(
                      label: '${card.name} principal',
                      before: formatMinor(liveCardBal.balanceMinor, spec),
                      after: formatMinor(newOwedMinor, spec),
                      afterColor: const Color(0xFFF59E0B),
                    ),
                    if (currentAvailMinor != null && newAvailMinor != null) ...[
                      const SizedBox(height: 4),
                      _PreviewDeltaRow(
                        label: 'Remaining credit',
                        before: formatMinor(currentAvailMinor, spec),
                        after: formatMinor(newAvailMinor, spec),
                        afterColor: newAvailMinor < 0
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF0EA5E9),
                      ),
                    ],
                    if (estFeeMinor > 0) ...[
                      const Divider(height: 14),
                      _PreviewDeltaRow(
                        label:
                            'Est. fee (${CreditCardCycleCalculator.formatInterestRatePercent(normalizedNewBps!)}%)',
                        before: 'Principal ${formatMinor(drawMinor, spec)}',
                        after:
                            'Pay ${formatMinor(estTotalPayoffMinor, spec)}',
                        afterColor: const Color(0xFFF59E0B),
                      ),
                    ],
                  ],
                ),
              ),
            ],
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
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving || wallets.isEmpty
                  ? null
                  : () async {
                      setState(() {
                        _saving = true;
                        _error = null;
                      });
                      final result = await ref
                          .read(creditCardActionsProvider)
                          .drawToWallet(
                            card: card,
                            spec: spec,
                            date: _date,
                            toWalletUuid: _toWalletUuid,
                            amountText: _amountCtrl.text,
                            memoText: _memoCtrl.text,
                            updateCardDefaultRate:
                                rateChangedFromCard && _updateCardDefaultRate,
                            newInterestRateBps: normalizedNewBps,
                          );
                      if (!context.mounted) return;
                      if (result.isSuccess) {
                        Navigator.of(context).pop(result.entryUuid);
                      } else {
                        setState(() {
                          _error = result.error;
                          _saving = false;
                        });
                      }
                    },
              icon: const Icon(Icons.call_received_rounded, size: 18),
              label: Text(
                drawMinor > 0
                    ? 'Draw ${formatMinor(drawMinor, spec)} to Wallet'
                    : 'Draw to Wallet',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewDeltaRow extends StatelessWidget {
  final String label;
  final String before;
  final String after;
  final Color? afterColor;

  const _PreviewDeltaRow({
    required this.label,
    required this.before,
    required this.after,
    this.afterColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          before,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Icon(Icons.arrow_forward_rounded, size: 13),
        ),
        Text(
          after,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: afterColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
