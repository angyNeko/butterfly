// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/money_format.dart';
import '../../../accounts/controllers/accounts_controller.dart';
import '../../../accounts/models/account_model.dart';
import '../../../finance/models/transaction_model.dart';
import '../../controllers/recurring_controller.dart';
import '../../models/recurring_rule_model.dart';
import 'add_edit_recurring_sheet.dart';

String _walletRouteLabel(RecurringRule rule, Map<String, Account> accountsMap) {
  final fromName = rule.accountId != null
      ? accountsMap[rule.accountId!]?.name
      : null;
  final toName = rule.toAccountId != null
      ? accountsMap[rule.toAccountId!]?.name
      : null;
  if (rule.type == TransactionType.transfer) {
    if (fromName != null && toName != null) return '$fromName → $toName';
    if (fromName != null) return '$fromName → …';
    return '';
  }
  if (rule.type == TransactionType.income) {
    return fromName != null ? '→ $fromName' : '';
  }
  return fromName ?? '';
}

/// Compact Home / Finance banner surfaced when one or more manual recurring
/// bills/income entries are due today or overdue, offering instant Log Now,
/// Log All (for multi-step payday routines), Edit, or Skip.
class DueRecurringBanner extends ConsumerWidget {
  final List<RecurringRule> dueRules;

  const DueRecurringBanner({super.key, required this.dueRules});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (dueRules.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final accountsMap =
        ref.watch(accountsMapProvider).asData?.value ?? const {};
    final first = dueRules.first;
    final route = _walletRouteLabel(first, accountsMap);
    final accent = first.type == TransactionType.income
        ? theme.colorScheme.secondary
        : (first.type == TransactionType.transfer
              ? theme.colorScheme.primary
              : const Color(0xFFF59E0B));

    final effectiveDueAmount = first.hasPartialPayment
        ? first.remainingThisCycle
        : first.amount;
    final subtitleParts = <String>[
      first.hasPartialPayment
          ? '${formatMoney(effectiveDueAmount, first.currency)} left (${formatMoney(first.paidThisCycle, first.currency)} paid)'
          : formatMoney(first.amount, first.currency),
      if (route.isNotEmpty) route,
      'Due ${DateFormat.MMMd().format(first.nextDueDate)}',
    ];

    return HyperGlassCard(
      borderRadius: 22,
      tintColor: accent,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => showAddEditRecurringSheet(context, existing: first),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: accent.withValues(alpha: 0.18),
                  foregroundColor: accent,
                  child: Icon(
                    first.type == TransactionType.transfer
                        ? Icons.swap_horiz_rounded
                        : (first.type == TransactionType.income
                              ? Icons.arrow_downward_rounded
                              : Icons.event_repeat_rounded),
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dueRules.length == 1
                            ? 'Recurring Due: ${first.title}'
                            : '${dueRules.length} Due · ${first.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitleParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    await ref
                        .read(recurringControllerProvider.notifier)
                        .logRuleNow(first);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Logged ${first.title} (${formatMoney(effectiveDueAmount, first.currency)})',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: Text(
                    first.hasPartialPayment ? 'Pay Left' : 'Log Now',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  HapticFeedback.selectionClick();
                  await ref
                      .read(recurringControllerProvider.notifier)
                      .skipNextOccurrence(first);
                },
                child: const Text('Skip'),
              ),
            ],
          ),
          if (dueRules.length > 1) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(vertical: 4),
              ),
              onPressed: () async {
                HapticFeedback.mediumImpact();
                final count = await ref
                    .read(recurringControllerProvider.notifier)
                    .logRulesBatch(dueRules);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Logged all $count due recurring entries'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.done_all_rounded, size: 17),
              label: Text(
                'Log all ${dueRules.length} due entries',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Recurring Bills & Income management card shown on `FinanceView`.
class RecurringSectionCard extends ConsumerWidget {
  final List<RecurringRule> rules;

  const RecurringSectionCard({super.key, required this.rules});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accountsMap =
        ref.watch(accountsMapProvider).asData?.value ?? const {};

    if (rules.isEmpty) {
      return HyperGlassCard(
        borderRadius: 22,
        padding: const EdgeInsets.all(16),
        onTap: () => showAddEditRecurringSheet(context),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: theme.colorScheme.secondary.withValues(
                alpha: 0.14,
              ),
              foregroundColor: theme.colorScheme.secondary,
              child: const Icon(Icons.event_repeat_rounded, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add Recurring Bills & Income',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Schedule payroll, loans, transfers, subscriptions, or bills with 1-tap Log Now, Advance pay, or auto-log.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.add_circle_outline_rounded, size: 22),
          ],
        ),
      );
    }

    final today = RecurringRule.dateOnly(DateTime.now());

    return HyperGlassCard(
      borderRadius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rules.length; i++) ...[
            if (i > 0)
              Divider(
                height: 16,
                color: HyperTokens.glassBorder(theme.brightness),
              ),
            _RecurringRuleRow(
              rule: rules[i],
              today: today,
              walletRoute: _walletRouteLabel(rules[i], accountsMap),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecurringRuleRow extends ConsumerWidget {
  final RecurringRule rule;
  final DateTime today;
  final String walletRoute;

  const _RecurringRuleRow({
    required this.rule,
    required this.today,
    required this.walletRoute,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDue = rule.isDueOnOrBefore(today);
    final daysUntil = rule.daysUntilDue(today);

    final color = !rule.active
        ? theme.colorScheme.onSurfaceVariant
        : rule.type == TransactionType.income
        ? theme.colorScheme.secondary
        : (isDue ? const Color(0xFFF59E0B) : theme.colorScheme.primary);

    final dueLabel = !rule.active
        ? 'Paused'
        : daysUntil < 0
        ? 'Overdue ${daysUntil.abs()}d'
        : daysUntil == 0
        ? 'Due today'
        : 'Due ${DateFormat.MMMd().format(rule.nextDueDate)}';

    final amountPrefix = rule.type == TransactionType.income
        ? '+'
        : (rule.type == TransactionType.transfer ? '' : '-');

    final iconData = rule.type == TransactionType.transfer
        ? Icons.swap_horiz_rounded
        : (rule.type == TransactionType.income
              ? Icons.arrow_downward_rounded
              : (rule.autoLog
                    ? Icons.autorenew_rounded
                    : Icons.event_repeat_rounded));

    final metaParts = <String>[
      dueLabel,
      rule.frequency.label,
      if (walletRoute.isNotEmpty) walletRoute,
      if (rule.autoLog) 'Auto',
    ];

    final canAdvance = rule.active && rule.type == TransactionType.expense;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => showAddEditRecurringSheet(context, existing: rule),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: color.withValues(alpha: 0.14),
                  foregroundColor: color,
                  child: Icon(iconData, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rule.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: rule.active
                              ? null
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        metaParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isDue && rule.active
                              ? const Color(0xFFF59E0B)
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: isDue && rule.active
                              ? FontWeight.w700
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$amountPrefix${formatMoney(rule.hasPartialPayment ? rule.remainingThisCycle : rule.amount, rule.currency)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: rule.type == TransactionType.income
                            ? theme.colorScheme.secondary
                            : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (rule.active)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          alignment: WrapAlignment.end,
                          children: [
                            if (canAdvance)
                              InkWell(
                                borderRadius: BorderRadius.circular(
                                  HyperTokens.pillRadius,
                                ),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  showPartialRecurringPaySheet(
                                    context,
                                    rule: rule,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.secondary
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(
                                      HyperTokens.pillRadius,
                                    ),
                                  ),
                                  child: Text(
                                    'Advance',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.secondary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ),
                              ),
                            InkWell(
                              borderRadius: BorderRadius.circular(
                                HyperTokens.pillRadius,
                              ),
                              onTap: () async {
                                HapticFeedback.lightImpact();
                                if (daysUntil > 10) {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text(
                                        'Log ${DateFormat.MMMd().format(rule.nextDueDate)} cycle early?',
                                      ),
                                      content: Text(
                                        '"${rule.title}" is not due for $daysUntil days. '
                                        'Logging now will advance the next due date to '
                                        '${DateFormat.MMMd().format(RecurringRule.advanceDueDate(rule.nextDueDate, rule.frequency))}.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Log Early'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm != true || !context.mounted) {
                                    return;
                                  }
                                }
                                await ref
                                    .read(recurringControllerProvider.notifier)
                                    .logRuleNow(rule);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Logged ${rule.title} · next due ${DateFormat.MMMd().format(RecurringRule.advanceDueDate(rule.nextDueDate, rule.frequency))}',
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      (isDue
                                              ? const Color(0xFFF59E0B)
                                              : theme.colorScheme.primary)
                                          .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(
                                    HyperTokens.pillRadius,
                                  ),
                                ),
                                child: Text(
                                  rule.hasPartialPayment
                                      ? 'Pay Left'
                                      : 'Log Now',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isDue
                                        ? const Color(0xFFF59E0B)
                                        : theme.colorScheme.primary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (rule.hasPartialPayment) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 46),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${formatMoney(rule.paidThisCycle, rule.currency)} paid · ${formatMoney(rule.remainingThisCycle, rule.currency)} left of ${formatMoney(rule.amount, rule.currency)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.secondary,
                              fontWeight: FontWeight.w700,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${(rule.cycleProgress * 100).round()}%',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.secondary,
                            fontWeight: FontWeight.w800,
                            fontSize: 10.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: rule.cycleProgress,
                        minHeight: 4,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        color: theme.colorScheme.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet to record a partial / advance payment toward a recurring bill
/// (such as paying part of a Lazada bill early without paying the full month).
Future<void> showPartialRecurringPaySheet(
  BuildContext context, {
  required RecurringRule rule,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _PartialRecurringPaySheet(rule: rule),
  );
}

class _PartialRecurringPaySheet extends ConsumerStatefulWidget {
  final RecurringRule rule;

  const _PartialRecurringPaySheet({required this.rule});

  @override
  ConsumerState<_PartialRecurringPaySheet> createState() =>
      _PartialRecurringPaySheetState();
}

class _PartialRecurringPaySheetState
    extends ConsumerState<_PartialRecurringPaySheet> {
  late final TextEditingController _amountCtrl;
  final TextEditingController _notesCtrl = TextEditingController();
  String? _selectedWalletId;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final half = (widget.rule.remainingThisCycle / 2);
    _amountCtrl = TextEditingController(
      text: half >= 1 ? half.toStringAsFixed(2) : '',
    );
    _selectedWalletId = widget.rule.accountId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double? get _parsedAmount =>
      double.tryParse(_amountCtrl.text.trim().replaceAll(',', ''));

  void _setAmount(double val) {
    HapticFeedback.selectionClick();
    setState(() {
      _errorText = null;
      _amountCtrl.text = val.toStringAsFixed(2);
    });
  }

  Future<void> _submit() async {
    final amount = _parsedAmount;
    if (amount == null || amount <= 0.005) {
      setState(() => _errorText = 'Enter an advance amount greater than 0');
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      final res = await ref
          .read(recurringControllerProvider.notifier)
          .logPartialPayment(
            widget.rule,
            amountPaid: amount,
            accountId: _selectedWalletId,
            notes: _notesCtrl.text,
          );
      HapticFeedback.lightImpact();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.cycleCompleted
                  ? 'Completed ${widget.rule.title} · next due ${DateFormat.MMMd().format(res.updatedRule.nextDueDate)}'
                  : 'Paid ${formatMoney(amount, widget.rule.currency)} advance · ${formatMoney(res.updatedRule.remainingThisCycle, widget.rule.currency)} left',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rule = widget.rule;
    final cur = rule.currency;
    final balances =
        ref.watch(accountsControllerProvider).asData?.value ??
        const <AccountBalance>[];
    final payingWallets = balances.where((b) => !b.isCreditCard).toList();
    final hasValidSelected = payingWallets.any(
      (b) => b.account.accountId == _selectedWalletId,
    );
    final dropdownValue = hasValidSelected
        ? _selectedWalletId
        : (payingWallets.isNotEmpty
              ? payingWallets.first.account.accountId
              : null);

    final typed = _parsedAmount ?? 0.0;
    final projectedPaid = rule.paidThisCycle + typed;
    final projectedLeft = (rule.amount - projectedPaid).clamp(0.0, rule.amount);
    final willComplete = typed > 0.005 && projectedPaid >= rule.amount - 0.005;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Text(
                'Advance / Partial Pay',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${rule.title} · Due ${DateFormat.MMMd().format(rule.nextDueDate)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),

              // Current cycle status strip
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.6,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Remaining This Cycle',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            formatMoney(rule.remainingThisCycle, cur),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Paid: ${formatMoney(rule.paidThisCycle, cur)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.secondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Cycle: ${formatMoney(rule.amount, cur)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Quick partial presets
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: Text(
                      '25% (${formatMoney(rule.remainingThisCycle * 0.25, cur)})',
                    ),
                    onPressed: () => _setAmount(rule.remainingThisCycle * 0.25),
                  ),
                  ActionChip(
                    label: Text(
                      '50% (${formatMoney(rule.remainingThisCycle * 0.50, cur)})',
                    ),
                    onPressed: () => _setAmount(rule.remainingThisCycle * 0.50),
                  ),
                  ActionChip(
                    label: Text(
                      'Full Left (${formatMoney(rule.remainingThisCycle, cur)})',
                    ),
                    onPressed: () => _setAmount(rule.remainingThisCycle),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _amountCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() => _errorText = null),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                decoration: InputDecoration(
                  labelText: 'Advance Amount ($cur)',
                  prefixText: '$cur ',
                  errorText: _errorText,
                ),
              ),
              const SizedBox(height: 12),

              if (payingWallets.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: dropdownValue,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Pay From Wallet',
                    isDense: true,
                  ),
                  items: [
                    for (final b in payingWallets)
                      DropdownMenuItem<String?>(
                        value: b.account.accountId,
                        child: Text(
                          '${b.account.name} (${formatMoney(b.currentBalance, b.account.currency)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (val) => setState(() => _selectedWalletId = val),
                ),

              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Note (Optional)',
                  hintText: 'e.g. Advance payment via Maya',
                ),
              ),

              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color:
                      (willComplete
                              ? theme.colorScheme.secondary
                              : theme.colorScheme.primary)
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      willComplete
                          ? Icons.check_circle_outline_rounded
                          : Icons.timelapse_rounded,
                      size: 18,
                      color: willComplete
                          ? theme.colorScheme.secondary
                          : theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        willComplete
                            ? 'Completes this cycle and advances due date to ${DateFormat.MMMd().format(RecurringRule.advanceDueDate(rule.nextDueDate, rule.frequency))}.'
                            : 'After paying: ${formatMoney(projectedLeft, cur)} left due ${DateFormat.MMMd().format(rule.nextDueDate)} (keeps current cycle open).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: Text(
                  willComplete
                      ? 'Complete Bill Payment'
                      : 'Record Advance Payment',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
