// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

import 'credit_reconciliation_theme.dart';
import 'hyper_glass.dart';

/// Selector rendered inside `Pay Card` (compact & wide) and `Alerts -> Pay Card`
/// so a single payment can settle a matching `Bills & Dues` occurrence (with
/// partial-payment split support) or stay as `"Balance payment only"`.
class CreditDueSettlementSelector extends StatelessWidget {
  final List<CreditDueSettlementCandidate> candidates;
  final CreditDueSettlementCandidate? selected;
  final bool isRevolvingCreditCard;
  final int paymentAmountMinor;
  final CurrencySpec spec;
  final bool splitRemaining;
  final String? remainingDueDate;
  final ValueChanged<CreditDueSettlementCandidate?> onSelected;
  final ValueChanged<bool> onSplitRemainingChanged;
  final VoidCallback? onPickRemainingDueDate;
  final bool showBalanceOnlyOption;

  const CreditDueSettlementSelector({
    super.key,
    required this.candidates,
    required this.selected,
    required this.isRevolvingCreditCard,
    required this.paymentAmountMinor,
    required this.spec,
    required this.splitRemaining,
    this.remainingDueDate,
    required this.onSelected,
    required this.onSplitRemainingChanged,
    this.onPickRemainingDueDate,
    this.showBalanceOnlyOption = true,
  });

  @override
  Widget build(BuildContext context) {
    if (candidates.isEmpty) return const SizedBox.shrink();
    final t = CreditReconciliationTheme.of(context);
    final hasPartial = selected != null &&
        !selected!.isStaticSchedule &&
        selected!.amountMinor > 0 &&
        paymentAmountMinor > 0 &&
        paymentAmountMinor < selected!.amountMinor;
    final remainingMinor =
        hasPartial ? (selected!.amountMinor - paymentAmountMinor) : 0;

    return Container(
      padding: t.cardPadding,
      decoration: BoxDecoration(
        color: t.settleSurface,
        borderRadius: BorderRadius.circular(t.cardRadius),
        border: Border.all(color: t.settleBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.event_available_rounded, size: 17, color: t.settleAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Settle Scheduled Due', style: t.titleStyle),
              ),
              if (isRevolvingCreditCard)
                Container(
                  padding: t.badgePadding,
                  decoration: BoxDecoration(
                    color: t.settleSelectedSurface,
                    borderRadius: BorderRadius.circular(t.badgeRadius),
                  ),
                  child: Text(
                    selected == null ? 'Card Balance' : 'Installment',
                    style: t.badgeStyle.copyWith(color: t.settleAccent),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isRevolvingCreditCard
                ? 'Defaults to balance payment only unless this matches a converted installment.'
                : 'Marks the linked due paid in the same entry so it is never double-logged.',
            style: t.subtitleStyle,
          ),
          if (showBalanceOnlyOption) ...[
            SizedBox(height: t.sectionGap),
            _DueOptionTile(
              title: 'Balance payment only',
              subtitle: 'Reduce owed balance without marking a scheduled due',
              amountLabel: null,
              selected: selected == null,
              showMatchBadge: false,
              onTap: () => onSelected(null),
            ),
          ] else
            SizedBox(height: t.sectionGap),
          for (final cand in candidates.take(4)) ...[
            SizedBox(height: t.itemGap),
            _DueOptionTile(
              title: cand.isStaticSchedule
                  ? cand.scheduleName
                  : '${cand.scheduleName} (#${cand.sequence})',
              subtitle: 'Due ${cand.dueDate}',
              amountLabel: cand.amountMinor > 0
                  ? CreditReconciliationTheme.formatMoney(cand.amountMinor, spec)
                  : null,
              selected: selected?.selectionKey == cand.selectionKey,
              showMatchBadge: cand.isCloseAmountMatch,
              onTap: () => onSelected(cand),
            ),
          ],
          if (hasPartial) ...[
            SizedBox(height: t.sectionGap),
            Divider(height: 1, color: t.dividerColor),
            SizedBox(height: t.itemGap),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Keep remaining ${CreditReconciliationTheme.formatMoney(remainingMinor, spec)} as unpaid due',
                        style: t.itemTitleStyle,
                      ),
                      Text(
                        splitRemaining
                            ? 'Splits ${remainingDueDate ?? selected!.dueDate} so Cash Forecast tracks the rest'
                            : 'Marks this entire due settled for the paid amount',
                        style: t.itemMetaStyle,
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: splitRemaining,
                  onChanged: onSplitRemainingChanged,
                ),
              ],
            ),
            if (splitRemaining && onPickRemainingDueDate != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: onPickRemainingDueDate,
                  icon: const Icon(Icons.calendar_today_rounded, size: 15),
                  label: Text(
                    'Remaining due: ${remainingDueDate ?? selected!.dueDate}',
                    style: t.actionLabelStyle,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DueOptionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? amountLabel;
  final bool selected;
  final bool showMatchBadge;
  final VoidCallback onTap;

  const _DueOptionTile({
    required this.title,
    required this.subtitle,
    required this.amountLabel,
    required this.selected,
    required this.showMatchBadge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = CreditReconciliationTheme.of(context);
    return Material(
      color: selected ? t.settleSelectedSurface : t.driftRowSurface,
      borderRadius: BorderRadius.circular(t.itemRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(t.itemRadius),
        onTap: onTap,
        child: Container(
          padding: t.itemPadding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(t.itemRadius),
            border: Border.all(
              color: selected ? t.settleSelectedBorder : t.driftRowBorder,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 18,
                color: selected ? t.settleAccent : t.mutedText,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: t.itemTitleStyle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (showMatchBadge) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: t.badgePadding,
                            decoration: BoxDecoration(
                              color: t.matchBadgeBackground,
                              borderRadius: BorderRadius.circular(t.badgeRadius),
                            ),
                            child: Text(
                              'Match',
                              style: t.badgeStyle.copyWith(
                                color: t.matchBadgeForeground,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: t.itemMetaStyle),
                  ],
                ),
              ),
              if (amountLabel != null) ...[
                const SizedBox(width: 8),
                Text(amountLabel!, style: t.amountStyle),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner shown at the top of `Bills & Dues -> Pay` when unlinked posted debt
/// payments already exist for the target liability account.
class ExistingDebtPaymentLinkBanner extends StatelessWidget {
  final List<UnlinkedPostedDebtPayment> unlinkedPayments;
  final int dueAmountMinor;
  final CurrencySpec spec;
  final bool busy;
  final ValueChanged<UnlinkedPostedDebtPayment> onLinkPayment;

  const ExistingDebtPaymentLinkBanner({
    super.key,
    required this.unlinkedPayments,
    required this.dueAmountMinor,
    required this.spec,
    this.busy = false,
    required this.onLinkPayment,
  });

  @override
  Widget build(BuildContext context) {
    if (unlinkedPayments.isEmpty) return const SizedBox.shrink();
    final t = CreditReconciliationTheme.of(context);

    return Container(
      padding: t.cardPadding,
      decoration: BoxDecoration(
        color: t.linkSurface,
        borderRadius: BorderRadius.circular(t.cardRadius),
        border: Border.all(color: t.linkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.link_rounded, size: 17, color: t.linkAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Already logged? Link existing payment',
                  style: t.titleStyle.copyWith(color: t.linkAccent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Avoids a duplicate entry — your wallet and liability balances stay unchanged.',
            style: t.subtitleStyle,
          ),
          SizedBox(height: t.sectionGap),
          for (final payment in unlinkedPayments.take(3)) ...[
            if (payment != unlinkedPayments.first) SizedBox(height: t.itemGap),
            _UnlinkedPaymentRow(
              payment: payment,
              dueAmountMinor: dueAmountMinor,
              spec: spec,
              busy: busy,
              onTap: () => onLinkPayment(payment),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnlinkedPaymentRow extends StatelessWidget {
  final UnlinkedPostedDebtPayment payment;
  final int dueAmountMinor;
  final CurrencySpec spec;
  final bool busy;
  final VoidCallback onTap;

  const _UnlinkedPaymentRow({
    required this.payment,
    required this.dueAmountMinor,
    required this.spec,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = CreditReconciliationTheme.of(context);
    final isPartial =
        dueAmountMinor > 0 && payment.totalOutflowMinor < dueAmountMinor;
    final subtitleParts = <String>[
      payment.date,
      payment.fromWalletName,
      if (payment.memo != null && payment.memo!.trim().isNotEmpty)
        payment.memo!.trim(),
    ];

    return Container(
      padding: t.itemPadding,
      decoration: BoxDecoration(
        color: t.driftRowSurface,
        borderRadius: BorderRadius.circular(t.itemRadius),
        border: Border.all(color: t.linkBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  CreditReconciliationTheme.formatMoney(
                    payment.totalOutflowMinor,
                    spec,
                  ),
                  style: t.amountStyle,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitleParts.join(' · '),
                  style: t.itemMetaStyle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonal(
            onPressed: busy ? null : onTap,
            child: Text(
              isPartial ? 'Link Partial' : 'Link & Mark Paid',
              style: t.actionLabelStyle,
            ),
          ),
        ],
      ),
    );
  }
}

/// Warning banner surfaced in `Cash Forecast` and `Bills & Dues` whenever
/// active installment schedules exceed their linked liability account's actual
/// ledger balance (or have no linked liability account).
///
/// Projected outflows are intentionally NOT silently capped so real loans with
/// missing opening principal stay visible until reconciled.
class CreditScheduleDriftBanner extends StatelessWidget {
  final List<CreditScheduleDriftItem> items;
  final CurrencySpec spec;
  final ValueChanged<CreditScheduleDriftItem> onReconcile;

  const CreditScheduleDriftBanner({
    super.key,
    required this.items,
    required this.spec,
    required this.onReconcile,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final t = CreditReconciliationTheme.of(context);
    final count = items.length;

    return HyperGlassCard(
      tintColor: t.driftAccent,
      padding: t.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.balance_rounded, size: 19, color: t.driftAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  count == 1
                      ? 'Schedule vs. balance mismatch (1 item)'
                      : 'Schedule vs. balance mismatch ($count items)',
                  style: t.titleStyle,
                ),
              ),
              Container(
                padding: t.badgePadding,
                decoration: BoxDecoration(
                  color: t.driftBadgeBackground,
                  borderRadius: BorderRadius.circular(t.badgeRadius),
                ),
                child: Text(
                  'Forecast un-capped',
                  style: t.badgeStyle.copyWith(color: t.driftBadgeForeground),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Active installment schedules stay projected as-is so real loans are never erased. Link paid dues or book missing opening principal below.',
            style: t.subtitleStyle,
          ),
          SizedBox(height: t.sectionGap),
          for (final item in items) ...[
            if (item != items.first) SizedBox(height: t.itemGap),
            _DriftItemRow(
              item: item,
              spec: spec,
              onReconcile: () => onReconcile(item),
            ),
          ],
        ],
      ),
    );
  }
}

class _DriftItemRow extends StatelessWidget {
  final CreditScheduleDriftItem item;
  final CurrencySpec spec;
  final VoidCallback onReconcile;

  const _DriftItemRow({
    required this.item,
    required this.spec,
    required this.onReconcile,
  });

  @override
  Widget build(BuildContext context) {
    final t = CreditReconciliationTheme.of(context);
    final detail = item.isUnlinkedSchedule
        ? 'Unlinked schedule · ${CreditReconciliationTheme.formatMoney(item.scheduledUnpaidPrincipalMinor, spec)} remaining'
        : 'Owed ${CreditReconciliationTheme.formatMoney(item.ledgerBalanceMinor, spec)} vs. '
            '${CreditReconciliationTheme.formatMoney(item.scheduledUnpaidPrincipalMinor, spec)} scheduled'
            '${item.unlinkedPayments.isNotEmpty ? ' · ${item.unlinkedPayments.length} unlinked payment(s)' : ''}';

    return Container(
      padding: t.itemPadding,
      decoration: BoxDecoration(
        color: t.driftRowSurface,
        borderRadius: BorderRadius.circular(t.itemRadius),
        border: Border.all(color: t.driftRowBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.liabilityAccountName, style: t.itemTitleStyle),
                const SizedBox(height: 2),
                Text(detail, style: t.itemMetaStyle),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: onReconcile,
            child: Text('Reconcile', style: t.actionLabelStyle),
          ),
        ],
      ),
    );
  }
}

/// Interactive reconciliation sheet allowing users to resolve a
/// [CreditScheduleDriftItem] by:
/// 1) Linking an unlinked installment schedule to its Loan/BNPL account (no
///    ledger entry posted),
/// 2) Linking already-posted unlinked debt payments to unpaid occurrences,
/// 3) Marking historical/stale unpaid occurrences paid (zero new ledger
///    entries), or
/// 4) Booking missing opening **principal only** via `postLoanOpeningBalance`.
Future<void> showCreditScheduleDriftReconcileDialog(
  BuildContext context, {
  required CreditScheduleDriftItem item,
  required CurrencySpec spec,
  required List<LedgerAccount> liabilityAccounts,
  Future<void> Function({
    required String scheduleUuid,
    required String liabilityAccountUuid,
  })? onLinkScheduleToLiability,
  required Future<void> Function(
    UnlinkedPostedDebtPayment payment,
    ScheduleOccurrence occurrence,
  ) onLinkUnlinkedPayment,
  required Future<void> Function(List<String> occurrenceUuids)
      onMarkPastOccurrencesPaid,
  required Future<void> Function({
    required String liabilityAccountUuid,
    required int unpaidPrincipalMinor,
    String? linkUnlinkedScheduleUuid,
  }) onBookMissingOpeningPrincipal,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CreditScheduleDriftReconcileSheet(
      item: item,
      spec: spec,
      liabilityAccounts: liabilityAccounts,
      onLinkScheduleToLiability: onLinkScheduleToLiability,
      onLinkUnlinkedPayment: onLinkUnlinkedPayment,
      onMarkPastOccurrencesPaid: onMarkPastOccurrencesPaid,
      onBookMissingOpeningPrincipal: onBookMissingOpeningPrincipal,
    ),
  );
}

class _CreditScheduleDriftReconcileSheet extends StatefulWidget {
  final CreditScheduleDriftItem item;
  final CurrencySpec spec;
  final List<LedgerAccount> liabilityAccounts;
  final Future<void> Function({
    required String scheduleUuid,
    required String liabilityAccountUuid,
  })? onLinkScheduleToLiability;
  final Future<void> Function(
    UnlinkedPostedDebtPayment payment,
    ScheduleOccurrence occurrence,
  ) onLinkUnlinkedPayment;
  final Future<void> Function(List<String> occurrenceUuids)
      onMarkPastOccurrencesPaid;
  final Future<void> Function({
    required String liabilityAccountUuid,
    required int unpaidPrincipalMinor,
    String? linkUnlinkedScheduleUuid,
  }) onBookMissingOpeningPrincipal;

  const _CreditScheduleDriftReconcileSheet({
    required this.item,
    required this.spec,
    required this.liabilityAccounts,
    this.onLinkScheduleToLiability,
    required this.onLinkUnlinkedPayment,
    required this.onMarkPastOccurrencesPaid,
    required this.onBookMissingOpeningPrincipal,
  });

  @override
  State<_CreditScheduleDriftReconcileSheet> createState() =>
      _CreditScheduleDriftReconcileSheetState();
}

class _CreditScheduleDriftReconcileSheetState
    extends State<_CreditScheduleDriftReconcileSheet> {
  final Set<String> _selectedOccUuids = {};
  late final TextEditingController _openingPrincipalCtrl;
  String? _selectedLiabilityUuid;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedLiabilityUuid = widget.item.liabilityAccountUuid ??
        widget.item.suggestedLiabilityAccountUuid ??
        widget.liabilityAccounts.firstOrNull?.uuid;
    final defaultPrincipalMinor = widget.item.isUnlinkedSchedule
        ? widget.item.scheduledUnpaidPrincipalMinor
        : widget.item.excessScheduledPrincipalMinor;
    _openingPrincipalCtrl = TextEditingController(
      text: _formatMajorForInput(defaultPrincipalMinor, widget.spec),
    );
  }

  @override
  void dispose() {
    _openingPrincipalCtrl.dispose();
    super.dispose();
  }

  static String _formatMajorForInput(int minor, CurrencySpec spec) {
    final factor = spec.minorUnitFactor;
    if (factor <= 1) return minor.toString();
    final decimals = factor == 100 ? 2 : (factor == 1000 ? 3 : 2);
    return (minor / factor).toStringAsFixed(decimals);
  }

  static int? _parseMajorToMinor(String raw, CurrencySpec spec) {
    final cleaned = raw.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || parsed <= 0) return null;
    return (parsed * spec.minorUnitFactor).round();
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Bad state: ', '');
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = CreditReconciliationTheme.of(context);
    final item = widget.item;
    final firstUnpaid = item.unpaidOccurrences.firstOrNull;
    final firstScheduleUuid = item.schedules.firstOrNull?.uuid;
    final missingPrincipalMinor = item.isUnlinkedSchedule
        ? item.scheduledUnpaidPrincipalMinor
        : item.excessScheduledPrincipalMinor;
    final selectedAccount = widget.liabilityAccounts
        .where((a) => a.uuid == _selectedLiabilityUuid)
        .firstOrNull;
    final canLinkOnly = item.isUnlinkedSchedule &&
        widget.onLinkScheduleToLiability != null &&
        firstScheduleUuid != null &&
        _selectedLiabilityUuid != null;
    final canBookOpening = _selectedLiabilityUuid != null &&
        missingPrincipalMinor > 0 &&
        !item.isRevolvingCreditCard &&
        (!item.isUnlinkedSchedule || item.ledgerBalanceMinor == 0);
    final allSelected = item.unpaidOccurrences.isNotEmpty &&
        _selectedOccUuids.length == item.unpaidOccurrences.length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        6,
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
              'Reconcile · ${item.liabilityAccountName}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              item.isUnlinkedSchedule
                  ? (item.suggestedLiabilityAccountName != null
                      ? 'Unlinked schedule (${CreditReconciliationTheme.formatMoney(item.scheduledUnpaidPrincipalMinor, widget.spec)} remaining) · '
                          '${item.suggestedLiabilityAccountName} ledger owed: '
                          '${CreditReconciliationTheme.formatMoney(item.ledgerBalanceMinor, widget.spec)}'
                      : 'This installment plan is not linked to a Loan/BNPL account yet (${CreditReconciliationTheme.formatMoney(item.scheduledUnpaidPrincipalMinor, widget.spec)} remaining).')
                  : 'Ledger owed: ${CreditReconciliationTheme.formatMoney(item.ledgerBalanceMinor, widget.spec)} · '
                      'Scheduled principal: ${CreditReconciliationTheme.formatMoney(item.scheduledUnpaidPrincipalMinor, widget.spec)}',
              style: t.subtitleStyle,
            ),
            if (canLinkOnly) ...[
              SizedBox(height: t.sectionGap + 4),
              Text('Link Schedule to Loan / BNPL Account', style: t.titleStyle),
              const SizedBox(height: 4),
              Text(
                'Links this schedule to your account without creating any ledger entry.',
                style: t.subtitleStyle,
              ),
              if (widget.liabilityAccounts.isNotEmpty) ...[
                SizedBox(height: t.itemGap),
                DropdownButtonFormField<String>(
                  initialValue: widget.liabilityAccounts
                          .any((a) => a.uuid == _selectedLiabilityUuid)
                      ? _selectedLiabilityUuid
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Loan / BNPL Liability Account',
                  ),
                  items: [
                    for (final acc in widget.liabilityAccounts)
                      DropdownMenuItem(value: acc.uuid, child: Text(acc.name)),
                  ],
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _selectedLiabilityUuid = v),
                ),
              ],
              SizedBox(height: t.itemGap),
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _runAction(
                          () => widget.onLinkScheduleToLiability!(
                            scheduleUuid: firstScheduleUuid,
                            liabilityAccountUuid: _selectedLiabilityUuid!,
                          ),
                        ),
                icon: const Icon(Icons.link_rounded, size: 18),
                label: Text(
                  selectedAccount != null
                      ? 'Link to ${selectedAccount.name} (No Ledger Entry)'
                      : 'Link Schedule to Account',
                  style: t.actionLabelStyle,
                ),
              ),
            ],
            if (item.unlinkedPayments.isNotEmpty && firstUnpaid != null) ...[
              SizedBox(height: t.sectionGap + 4),
              Text('Link Unlinked Debt Payments', style: t.titleStyle),
              SizedBox(height: t.itemGap),
              for (final payment in item.unlinkedPayments.take(5)) ...[
                _UnlinkedPaymentRow(
                  payment: payment,
                  dueAmountMinor: firstUnpaid.amountMinor,
                  spec: widget.spec,
                  busy: _busy,
                  onTap: () => _runAction(
                    () => widget.onLinkUnlinkedPayment(payment, firstUnpaid),
                  ),
                ),
                SizedBox(height: t.itemGap),
              ],
            ],
            if (canBookOpening) ...[
              SizedBox(height: t.sectionGap + 2),
              Text(
                item.isUnlinkedSchedule
                    ? 'Link Account & Book Opening Principal (Principal Only)'
                    : 'Book Missing Opening Principal (Principal Only)',
                style: t.titleStyle,
              ),
              const SizedBox(height: 4),
              Text(
                'Enter remaining principal only — exclude future interest or fees. Posts against Opening Balance Equity without affecting wallet cash or spending.',
                style: t.subtitleStyle,
              ),
              SizedBox(height: t.itemGap),
              TextField(
                controller: _openingPrincipalCtrl,
                enabled: !_busy,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Remaining Principal Only (${widget.spec.code})',
                  prefixText: '${widget.spec.symbol} ',
                ),
              ),
              SizedBox(height: t.itemGap),
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () {
                        final parsedMinor = _parseMajorToMinor(
                          _openingPrincipalCtrl.text,
                          widget.spec,
                        );
                        if (parsedMinor == null || parsedMinor <= 0) {
                          setState(
                            () => _error =
                                'Enter a valid principal amount greater than 0.',
                          );
                          return;
                        }
                        _runAction(
                          () => widget.onBookMissingOpeningPrincipal(
                            liabilityAccountUuid: _selectedLiabilityUuid!,
                            unpaidPrincipalMinor: parsedMinor,
                            linkUnlinkedScheduleUuid: item.isUnlinkedSchedule
                                ? firstScheduleUuid
                                : null,
                          ),
                        );
                      },
                icon: const Icon(Icons.account_balance_rounded, size: 18),
                label: Text(
                  'Book Opening Principal Only',
                  style: t.actionLabelStyle,
                ),
              ),
            ],
            if (item.unpaidOccurrences.isNotEmpty) ...[
              SizedBox(height: t.sectionGap + 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Mark Already-Paid Occurrences (${item.unpaidOccurrences.length})',
                      style: t.titleStyle,
                    ),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              if (allSelected) {
                                _selectedOccUuids.clear();
                              } else {
                                _selectedOccUuids.addAll(
                                  item.unpaidOccurrences.map((o) => o.uuid),
                                );
                              }
                            }),
                    child: Text(allSelected ? 'Clear' : 'Select All'),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Checks off past or stale dues without creating duplicate wallet deductions.',
                style: t.subtitleStyle,
              ),
              SizedBox(height: t.itemGap),
              for (final occ in item.unpaidOccurrences)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _selectedOccUuids.contains(occ.uuid),
                  onChanged: _busy
                      ? null
                      : (checked) => setState(() {
                            if (checked == true) {
                              _selectedOccUuids.add(occ.uuid);
                            } else {
                              _selectedOccUuids.remove(occ.uuid);
                            }
                          }),
                  title: Text(
                    occ.memo?.trim().isNotEmpty == true
                        ? occ.memo!
                        : 'Payment #${occ.sequence}',
                    style: t.itemTitleStyle,
                  ),
                  subtitle: Text('Due ${occ.dueDate}', style: t.itemMetaStyle),
                  secondary: Text(
                    CreditReconciliationTheme.formatMoney(
                      occ.amountMinor,
                      widget.spec,
                    ),
                    style: t.amountStyle,
                  ),
                ),
              if (_selectedOccUuids.isNotEmpty) ...[
                SizedBox(height: t.itemGap),
                FilledButton.tonalIcon(
                  onPressed: _busy
                      ? null
                      : () => _runAction(
                            () => widget.onMarkPastOccurrencesPaid(
                              _selectedOccUuids.toList(growable: false),
                            ),
                          ),
                  icon: const Icon(Icons.done_all_rounded, size: 18),
                  label: Text(
                    'Mark ${_selectedOccUuids.length} Paid (No Ledger Entry)',
                    style: t.actionLabelStyle,
                  ),
                ),
              ],
            ],
            if (_error != null) ...[
              SizedBox(height: t.itemGap),
              Text(
                _error!,
                style: t.subtitleStyle.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            SizedBox(height: t.sectionGap),
            OutlinedButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}
