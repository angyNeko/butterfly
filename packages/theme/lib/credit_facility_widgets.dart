// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

import 'report_lens_theme.dart';

/// Themed 3-section Credit / BNPL facility summary card:
/// 1. **Current Usage** (straight swipes since cutoff)
/// 2. **Installment Line Items** (itemized plans with paid/remaining progress)
/// 3. **Due Summary** (`Past Due` + `Current Month Due`)
class CreditFacilitySummaryCard extends StatelessWidget {
  final CreditFacilitySummary summary;
  final String Function(int minor) formatAmount;

  const CreditFacilitySummaryCard({
    super.key,
    required this.summary,
    required this.formatAmount,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_rounded,
                size: 16,
                color: ReportLensColors.cardAndLoanPayments,
              ),
              const SizedBox(width: 8),
              Text(
                'Due Summary',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                formatAmount(summary.currentDueMinor),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: ReportLensColors.cardAndLoanPayments,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _MetricRow(
            label: 'Past Due',
            value: formatAmount(summary.pastDueMinor),
            highlight: summary.pastDueMinor > 0,
          ),
          _MetricRow(
            label: 'Current-Cycle Installments',
            value: formatAmount(summary.currentCycleInstallmentsDueMinor),
          ),
          _MetricRow(
            label: 'Billed Revolving Usage',
            value: formatAmount(summary.unpaidBilledRevolvingMinor),
          ),
          _MetricRow(
            label: 'Current Usage (Unbilled)',
            value: formatAmount(summary.currentUsageMinor),
          ),
          if (summary.installmentPlans.isNotEmpty) ...[
            const Divider(height: 18),
            Text(
              'Installment Line Items (${summary.installmentPlans.length})',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            for (final plan in summary.installmentPlans)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plan.schedule.name,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${plan.unpaidOccurrenceCount} due · next ${plan.nextDueDate ?? '—'}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatAmount(plan.remainingMinor),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Themed preview of [CreditPaymentAllocator.planWaterfall] with an opt-in
/// **Prepay future installment** toggle.
class CreditWaterfallPreviewCard extends StatelessWidget {
  final CreditWaterfallPlan plan;
  final bool prepayFutureInstallments;
  final ValueChanged<bool> onPrepayFutureChanged;
  final String Function(int minor) formatAmount;

  const CreditWaterfallPreviewCard({
    super.key,
    required this.plan,
    required this.prepayFutureInstallments,
    required this.onPrepayFutureChanged,
    required this.formatAmount,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Payment Allocation Preview',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          for (final item in plan.occurrenceAllocations)
            _MetricRow(
              label:
                  '${item.scheduleName} (#${item.occurrence.sequence}${item.isOverdue ? ' · Overdue' : item.isFuturePrepay ? ' · Prepay' : ''})',
              value: formatAmount(item.totalMinor),
            ),
          if (plan.billedRevolvingAppliedMinor > 0)
            _MetricRow(
              label: 'Billed Revolving Balance',
              value: formatAmount(plan.billedRevolvingAppliedMinor),
            ),
          if (plan.unbilledUsageOverflowMinor > 0)
            _MetricRow(
              label: 'Unbilled Usage (Overflow)',
              value: formatAmount(plan.unbilledUsageOverflowMinor),
            ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Prepay future installment'),
            value: prepayFutureInstallments,
            onChanged: onPrepayFutureChanged,
          ),
        ],
      ),
    );
  }
}

/// Origination mode for creating a new installment plan in Bills & Dues.
enum InstallmentOriginationMode {
  newPurchaseAccrual,
  preExistingLoan,
  scheduleOnly,
}

/// Themed mode selector for installment origination (Option A Accrual).
class InstallmentOriginationModeSelector extends StatelessWidget {
  final InstallmentOriginationMode value;
  final ValueChanged<InstallmentOriginationMode> onChanged;

  const InstallmentOriginationModeSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    const items = [
      (
        mode: InstallmentOriginationMode.newPurchaseAccrual,
        title: 'New Purchase (Accrual)',
        subtitle:
            'Posts Expense & Liability once; auto-excluded from Daily Limit.',
      ),
      (
        mode: InstallmentOriginationMode.preExistingLoan,
        title: 'Pre-Existing / Migrated Loan',
        subtitle: 'Books remaining principal to Opening Equity (no expense).',
      ),
      (
        mode: InstallmentOriginationMode.scheduleOnly,
        title: 'Schedule Only (Already Logged)',
        subtitle: 'Tracks due dates without posting a new ledger entry.',
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ledger Posting Mode',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in items)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onChanged(item.mode),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      value == item.mode
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 18,
                      color: value == item.mode
                          ? cs.primary
                          : cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            item.subtitle,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Explicit allocation mode for Pay Card / Pay Credit / Pay Loan sheets.
enum CreditPaymentAllocationMode {
  autoWaterfall,
  pickSpecificDue,
  balanceOnly,
}

/// Themed 3-way allocation mode bar so Auto Waterfall and manual due picking
/// never contradict each other on screen.
class CreditPaymentAllocationModeBar extends StatelessWidget {
  final CreditPaymentAllocationMode value;
  final ValueChanged<CreditPaymentAllocationMode> onChanged;
  final bool hasScheduledDues;

  const CreditPaymentAllocationModeBar({
    super.key,
    required this.value,
    required this.onChanged,
    this.hasScheduledDues = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Allocation Mode',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        SegmentedButton<CreditPaymentAllocationMode>(
          showSelectedIcon: false,
          segments: [
            if (hasScheduledDues)
              const ButtonSegment(
                value: CreditPaymentAllocationMode.autoWaterfall,
                label: Text('Auto Waterfall'),
              ),
            if (hasScheduledDues)
              const ButtonSegment(
                value: CreditPaymentAllocationMode.pickSpecificDue,
                label: Text('Pick Due'),
              ),
            const ButtonSegment(
              value: CreditPaymentAllocationMode.balanceOnly,
              label: Text('Balance Only'),
            ),
          ],
          selected: {
            hasScheduledDues ? value : CreditPaymentAllocationMode.balanceOnly,
          },
          onSelectionChanged: (set) {
            if (set.isNotEmpty) onChanged(set.first);
          },
        ),
      ],
    );
  }
}

/// Subtype-aware primary payment button label (`Pay Card` / `Pay Credit` / `Pay Loan`).
String creditPrimaryPayLabel(LedgerAccount account) {
  return switch (account.effectiveSubtype) {
    AccountSubtype.creditCard => 'Pay Card',
    AccountSubtype.creditLine => 'Pay Credit',
    AccountSubtype.installmentLoan => 'Pay Loan',
    _ => 'Pay Card',
  };
}

class _MetricRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _MetricRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: highlight ? cs.error : cs.onSurfaceVariant,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              color: highlight ? cs.error : cs.onSurface,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Callback invoked when the user submits a credit limit adjustment.
/// Returns `null` on success, or a user-facing error message on failure.
typedef AdjustCreditLimitSubmitCallback = Future<String?> Function({
  required int newLimitMinor,
  required CreditLimitChangeKind kind,
  required String effectiveDate,
  String? expiresOn,
  String? notes,
});

/// Themed Credit Limit Adjustment sheet/dialog body (`credit_limit_history`).
///
/// Supports Permanent Increase, Temporary Increase (with optional expiry date),
/// and Decrease. Displays live delta, utilization %, and remaining credit
/// previews, plus past limit history below. Zero ledger entries are posted.
class AdjustCreditLimitSheet extends StatefulWidget {
  final String accountName;
  final CurrencySpec currencySpec;
  final int? currentLimitMinor;
  final int currentBalanceMinor;
  final String initialEffectiveDate;
  final List<CreditLimitHistoryEntry> history;
  final String Function(int minor) formatAmount;
  final AdjustCreditLimitSubmitCallback onSubmit;
  final VoidCallback? onClose;

  const AdjustCreditLimitSheet({
    super.key,
    required this.accountName,
    required this.currencySpec,
    required this.currentLimitMinor,
    required this.currentBalanceMinor,
    required this.initialEffectiveDate,
    required this.history,
    required this.formatAmount,
    required this.onSubmit,
    this.onClose,
  });

  @override
  State<AdjustCreditLimitSheet> createState() => _AdjustCreditLimitSheetState();
}

class _AdjustCreditLimitSheetState extends State<AdjustCreditLimitSheet> {
  late final TextEditingController _limitCtrl;
  late final TextEditingController _notesCtrl;
  late CreditLimitChangeKind _kind;
  late String _effectiveDate;
  String? _expiresOn;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final cur = widget.currentLimitMinor;
    _limitCtrl = TextEditingController(
      text: cur != null && cur > 0
          ? (cur / widget.currencySpec.minorUnitFactor).toStringAsFixed(
              widget.currencySpec.minorUnitFactor == 1 ? 0 : 2,
            )
          : '',
    );
    _notesCtrl = TextEditingController();
    _kind = CreditLimitChangeKind.increase;
    _effectiveDate = widget.initialEffectiveDate;
  }

  @override
  void dispose() {
    _limitCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int? _parseLimitMinor() {
    final cleaned = _limitCtrl.text
        .trim()
        .replaceAll(',', '')
        .replaceAll(widget.currencySpec.symbol, '');
    if (cleaned.isEmpty) return null;
    return Money.tryParse(cleaned, widget.currencySpec)?.minor;
  }

  void _onLimitChanged(String _) {
    final parsed = _parseLimitMinor();
    final cur = widget.currentLimitMinor;
    if (parsed != null &&
        cur != null &&
        _kind != CreditLimitChangeKind.temporary) {
      final inferred = parsed < cur
          ? CreditLimitChangeKind.decrease
          : CreditLimitChangeKind.increase;
      if (inferred != _kind) {
        _kind = inferred;
      }
    }
    setState(() => _error = null);
  }

  Future<void> _pickDate({required bool isExpiry}) async {
    final currentIso = isExpiry ? (_expiresOn ?? _effectiveDate) : _effectiveDate;
    final initial = parseIsoDate(currentIso) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      final iso = formatIsoDate(picked);
      if (isExpiry) {
        _expiresOn = iso;
      } else {
        _effectiveDate = iso;
      }
      _error = null;
    });
  }

  Future<void> _handleSave() async {
    final parsed = _parseLimitMinor();
    if (parsed == null || parsed <= 0) {
      setState(() => _error = 'Enter a new credit limit greater than zero.');
      return;
    }
    if (widget.currentLimitMinor != null &&
        parsed == widget.currentLimitMinor) {
      setState(
        () => _error = 'New credit limit must differ from the current limit.',
      );
      return;
    }
    if (_kind == CreditLimitChangeKind.temporary &&
        _expiresOn != null &&
        _expiresOn!.compareTo(_effectiveDate) < 0) {
      setState(
        () => _error = 'Expiry date must be on or after the effective date.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await widget.onSubmit(
      newLimitMinor: parsed,
      kind: _kind,
      effectiveDate: _effectiveDate,
      expiresOn: _kind == CreditLimitChangeKind.temporary ? _expiresOn : null,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
    } else {
      widget.onClose?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final parsed = _parseLimitMinor();
    final curLimit = widget.currentLimitMinor;
    final hasValidPreview = parsed != null && parsed > 0;
    final deltaMinor =
        hasValidPreview ? (parsed - (curLimit ?? 0)) : null;
    final remainingMinor =
        hasValidPreview ? (parsed - widget.currentBalanceMinor) : null;
    final utilPct = hasValidPreview && parsed > 0
        ? (widget.currentBalanceMinor * 100.0 / parsed).clamp(0.0, 999.9)
        : null;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 20, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Adjust Credit Limit',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      widget.accountName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (widget.onClose != null)
                IconButton(
                  onPressed: _saving ? null : widget.onClose,
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Close',
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MetricRow(
                  label: 'Current Limit',
                  value: curLimit != null && curLimit > 0
                      ? widget.formatAmount(curLimit)
                      : 'Not set',
                ),
                _MetricRow(
                  label: 'Current Balance',
                  value: widget.formatAmount(widget.currentBalanceMinor),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _limitCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _onLimitChanged,
            decoration: InputDecoration(
              labelText: 'New Credit Limit',
              prefixText: '${widget.currencySpec.symbol} ',
              isDense: true,
            ),
          ),
          if (hasValidPreview && deltaMinor != null && remainingMinor != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: cs.primary.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Live Limit Preview',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: cs.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: (deltaMinor >= 0
                                  ? cs.primary
                                  : cs.error)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${deltaMinor >= 0 ? '+' : '-'}${widget.formatAmount(deltaMinor.abs())}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: deltaMinor >= 0 ? cs.primary : cs.error,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _MetricRow(
                    label: 'Updated Utilization',
                    value: '${utilPct!.toStringAsFixed(1)}%',
                    highlight: utilPct > 80.0,
                  ),
                  _MetricRow(
                    label: 'Updated Remaining Credit',
                    value: widget.formatAmount(remainingMinor),
                    highlight: remainingMinor < 0,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Adjustment Type',
            style: theme.textTheme.labelMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          SegmentedButton<CreditLimitChangeKind>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment<CreditLimitChangeKind>(
                value: CreditLimitChangeKind.increase,
                label: Text('Increase', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              ButtonSegment<CreditLimitChangeKind>(
                value: CreditLimitChangeKind.temporary,
                label: Text('Temporary', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              ButtonSegment<CreditLimitChangeKind>(
                value: CreditLimitChangeKind.decrease,
                label: Text('Decrease', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (sel) {
              setState(() {
                _kind = sel.first;
                _error = null;
              });
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : () => _pickDate(isExpiry: false),
                  icon: const Icon(Icons.event_rounded, size: 16),
                  label: Text(
                    'Effective: $_effectiveDate',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          if (_kind == CreditLimitChangeKind.temporary) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : () => _pickDate(isExpiry: true),
                    icon: const Icon(Icons.event_busy_rounded, size: 16),
                    label: Text(
                      _expiresOn == null
                          ? 'Expires On (optional)'
                          : 'Expires: $_expiresOn',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (_expiresOn != null) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() => _expiresOn = null),
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    tooltip: 'Clear expiry date',
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _notesCtrl,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              hintText: 'e.g., Bank auto-CLI, Requested via app',
              isDense: true,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.errorContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
              ),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _saving ? null : _handleSave,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded, size: 18),
            label: Text(_saving ? 'Saving...' : 'Save Limit Adjustment'),
          ),
          const SizedBox(height: 14),
          Divider(
            height: 1,
            color: cs.outlineVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 10),
          Text(
            'Limit History (${widget.history.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          if (widget.history.isEmpty)
            Text(
              'No limit adjustments recorded yet. Saving updates your limit without posting any ledger entry.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            )
          else
            for (final item in widget.history)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            item.effectiveDate,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.kind.displayLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${item.deltaMinor >= 0 ? '+' : '-'}${widget.formatAmount(item.deltaMinor.abs())}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: item.deltaMinor >= 0
                                  ? cs.primary
                                  : cs.error,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${item.previousLimitMinor != null ? widget.formatAmount(item.previousLimitMinor!) : 'None'} -> ${widget.formatAmount(item.newLimitMinor)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (item.expiresOn != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Expires: ${item.expiresOn}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (item.notes != null && item.notes!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.notes!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
