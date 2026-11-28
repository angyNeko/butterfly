import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/money_format.dart';
import '../../../finance/views/widgets/add_edit_transaction_sheet.dart';
import '../../../installments/controllers/installments_controller.dart';
import '../../../installments/models/installment_plan_model.dart';
import '../../../installments/views/widgets/add_edit_installment_dialog.dart';
import '../../../installments/views/widgets/pay_installment_dialog.dart';
import '../../../receipts/views/receipt_detail_view.dart';
import '../../controllers/accounts_controller.dart';
import '../../models/account_model.dart';
import 'add_edit_account_dialog.dart';

/// Opens the accounting-style Account Ledger, Split Bills, & Reconciliation
/// sheet for an [AccountBalance], showing Opening Balance, Balance Adjustments,
/// active Installment Plans, and all activity touching this wallet or card.
Future<void> showAccountLedgerSheet(
  BuildContext context, {
  required AccountBalance initialBalance,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) =>
        _AccountLedgerSheet(accountId: initialBalance.account.accountId),
  );
}

/// Accounting-style balance reconciliation dialog.
/// The user enters their actual real-world balance (or amount owed for a credit
/// card); the app compares it against the recorded balance and posts an
/// explicit `"Balance Adjustment"` line item for the exact difference.
Future<bool?> showReconcileBalanceDialog(
  BuildContext context, {
  required AccountBalance balance,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _ReconcileBalanceDialog(balance: balance),
  );
}

class _AccountLedgerSheet extends ConsumerWidget {
  final String accountId;

  const _AccountLedgerSheet({required this.accountId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balances = ref.watch(accountsControllerProvider).asData?.value ?? [];
    final balance = balances
        .where((b) => b.account.accountId == accountId)
        .firstOrNull;
    final ledgerAsync = ref.watch(accountLedgerProvider(accountId));
    final plansAsync = ref.watch(accountInstallmentsProvider(accountId));
    final plans = plansAsync.asData?.value ?? const <InstallmentPlan>[];
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (balance == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Account not found.'),
      );
    }

    final acc = balance.account;
    final isCardWithLimit = balance.availableCredit != null;
    final util = balance.utilizationFraction;
    final utilColor = util >= 0.85
        ? theme.colorScheme.error
        : (util >= 0.55 ? Colors.amber.shade700 : acc.color);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) => Column(
        children: [
          const HyperSheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: acc.color.withValues(alpha: 0.16),
                  foregroundColor: acc.color,
                  child: Icon(acc.icon, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        acc.name,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        acc.subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit Account',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () =>
                      showAddEditAccountDialog(context, existing: acc),
                ),
              ],
            ),
          ),

          Expanded(
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              children: [
                // Live Balance Card + Reconcile & Split Bill CTAs
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isCardWithLimit
                              ? 'Available Credit Limit'
                              : (acc.isCreditCard
                                    ? 'Current Balance Owed'
                                    : 'Recorded Balance'),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatMoney(
                            isCardWithLimit
                                ? balance.availableCredit!
                                : (acc.isCreditCard
                                      ? balance.amountOwed
                                      : balance.currentBalance),
                            acc.currency,
                          ),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (isCardWithLimit) ...[
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: util,
                              minHeight: 6,
                              backgroundColor:
                                  theme.colorScheme.surfaceContainerHighest,
                              color: utilColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  balance.interestExcludedFromLimit > 0.005
                                      ? 'Owed ${formatMoney(balance.amountOwed, acc.currency)} · ${formatMoney(balance.creditUsed, acc.currency)} on limit'
                                      : 'Owed ${formatMoney(balance.amountOwed, acc.currency)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: balance.amountOwed > 0
                                        ? utilColor
                                        : theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Limit ${formatMoney(balance.creditLimit!, acc.currency)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.tonalIcon(
                                onPressed: () async {
                                  final reconciled =
                                      await showReconcileBalanceDialog(
                                        context,
                                        balance: balance,
                                      );
                                  if (reconciled == true && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Balance adjustment posted to ledger',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.balance, size: 17),
                                label: const Text(
                                  'Reconcile',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            if (acc.isCreditCard) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () async {
                                    final created =
                                        await showAddInstallmentPlanSheet(
                                          context,
                                          account: acc,
                                        );
                                    if (created != null && context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Added "${created.title}" (${created.unpaidCount}/${created.termMonths} left)',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.calendar_month_outlined,
                                    size: 17,
                                  ),
                                  label: const Text(
                                    'Installment',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // Active / Completed Installments
                if (plans.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Installments',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${plans.where((p) => !p.isCompleted).length} active',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final plan in plans)
                    _InstallmentPlanCard(
                      plan: plan,
                      onEditPlan: () async {
                        final updated = await showAddInstallmentPlanSheet(
                          context,
                          account: acc,
                          existing: plan,
                        );
                        if (updated != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Updated "${updated.title}"'),
                            ),
                          );
                        }
                      },
                      onPayMini: (mini) async {
                        final paid = await showPayInstallmentMiniDialog(
                          context,
                          plan: plan,
                          mini: mini,
                        );
                        if (paid == true && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Paid ${plan.title} (${mini.index}/${plan.termMonths})',
                              ),
                            ),
                          );
                        }
                      },
                      onUnmarkMini: (mini) async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Unmark Mini as Paid?'),
                            content: Text(
                              'Set Mini ${mini.index}/${plan.termMonths} (${formatMoney(mini.amount, plan.currency)}) back to unpaid?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Unmark'),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await ref
                              .read(installmentsControllerProvider.notifier)
                              .unmarkMiniPaid(
                                plan: plan,
                                miniIndex: mini.index,
                              );
                        }
                      },
                      onDeletePlan: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('Delete "${plan.title}"?'),
                            content: const Text(
                              'Removes this installment schedule and its initial credit-limit hold. Any already-recorded wallet payments remain in your ledger.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Delete'),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await ref
                              .read(installmentsControllerProvider.notifier)
                              .deletePlan(plan);
                        }
                      },
                    ),
                  const SizedBox(height: 10),
                ],

                // Account Ledger Header
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Account Ledger',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Line Items',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),

                ledgerAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text('Error: $err')),
                  ),
                  data: (entries) {
                    if (entries.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 38,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No ledger entries yet',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tap Reconcile above to set your current balance as an opening or adjustment line item.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return Column(
                      children: [
                        for (
                          var index = 0;
                          index < entries.length;
                          index++
                        ) ...[
                          if (index > 0) const Divider(height: 1),
                          Builder(
                            builder: (context) {
                              final entry = entries[index];
                              final isPositive = entry.delta >= 0;
                              final positiveColor = isDark
                                  ? const Color(0xFF34D399)
                                  : Colors.green.shade700;
                              final negativeColor = isDark
                                  ? const Color(0xFFF87171)
                                  : const Color(0xFFDC2626);
                              final amountText =
                                  '${isPositive ? "+" : "-"}${formatMoney(entry.delta.abs(), entry.currency)}';
                              final badgeColor = entry.isOpeningBalance
                                  ? theme.colorScheme.primary
                                  : (entry.isAdjustment
                                        ? (isPositive
                                              ? Colors.amber.shade700
                                              : negativeColor)
                                        : (isPositive
                                              ? positiveColor
                                              : negativeColor));

                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: badgeColor.withValues(
                                    alpha: 0.14,
                                  ),
                                  foregroundColor: badgeColor,
                                  child: Icon(
                                    entry.isOpeningBalance
                                        ? Icons.flag_outlined
                                        : (entry.isAdjustment
                                              ? Icons.tune
                                              : (isPositive
                                                    ? Icons.arrow_downward
                                                    : Icons.arrow_upward)),
                                    size: 18,
                                  ),
                                ),
                                title: Text(
                                  entry.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${entry.subtitle} · ${DateFormat.MMMd().format(entry.date)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Text(
                                  amountText,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: isPositive
                                        ? positiveColor
                                        : negativeColor,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                onTap: () {
                                  if (entry.transaction != null) {
                                    showAddEditTransactionSheet(
                                      context,
                                      existing: entry.transaction,
                                    );
                                  } else if (entry.receipt != null) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ReceiptDetailView(
                                          receipt: entry.receipt!,
                                        ),
                                      ),
                                    );
                                  }
                                },
                              );
                            },
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InstallmentPlanCard extends StatefulWidget {
  final InstallmentPlan plan;
  final VoidCallback onEditPlan;
  final ValueChanged<InstallmentMini> onPayMini;
  final ValueChanged<InstallmentMini> onUnmarkMini;
  final VoidCallback onDeletePlan;

  const _InstallmentPlanCard({
    required this.plan,
    required this.onEditPlan,
    required this.onPayMini,
    required this.onUnmarkMini,
    required this.onDeletePlan,
  });

  @override
  State<_InstallmentPlanCard> createState() => _InstallmentPlanCardState();
}

class _InstallmentPlanCardState extends State<_InstallmentPlanCard> {
  bool _showAllMinis = false;

  Widget _buildMiniChip(
    BuildContext context,
    InstallmentMini mini, {
    required bool isNextBadge,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final plan = widget.plan;
    final paidColor = isDark ? Colors.green.shade300 : Colors.green.shade700;
    const partialColor = Color(0xFFF59E0B);

    final prefix = isNextBadge ? 'Next · ' : '';
    final labelText = mini.hasPartialPayment
        ? '$prefix${mini.index}/${plan.termMonths} · ${formatMoney(mini.remainingAmount, plan.currency)} left (${formatMoney(mini.paidAmount, plan.currency)} paid) · ${DateFormat.MMMd().format(mini.dueDate)}'
        : '$prefix${mini.index}/${plan.termMonths} · ${formatMoney(mini.amount, plan.currency)} · ${DateFormat.MMMd().format(mini.dueDate)}';

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () =>
          mini.paid ? widget.onUnmarkMini(mini) : widget.onPayMini(mini),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: mini.paid
              ? paidColor.withValues(alpha: 0.14)
              : (mini.hasPartialPayment
                    ? partialColor.withValues(alpha: 0.14)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.7,
                      )),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: mini.paid
                ? paidColor.withValues(alpha: 0.45)
                : (mini.hasPartialPayment
                      ? partialColor.withValues(alpha: 0.5)
                      : theme.colorScheme.outlineVariant),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              mini.paid
                  ? Icons.check_circle
                  : (mini.hasPartialPayment
                        ? Icons.timelapse_rounded
                        : Icons.radio_button_unchecked),
              size: 14,
              color: mini.paid
                  ? paidColor
                  : (mini.hasPartialPayment
                        ? partialColor
                        : theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                labelText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: mini.paid
                      ? paidColor
                      : (mini.hasPartialPayment
                            ? partialColor
                            : theme.colorScheme.onSurface),
                  decoration: mini.paid ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final plan = widget.plan;
    final progress = plan.totalAmount > 0.005
        ? (plan.paidAmount / plan.totalAmount)
        : (plan.termMonths > 0 ? (plan.paidCount / plan.termMonths) : 1.0);
    final nextMini = plan.nextUnpaidMini;
    final paidColor = isDark ? Colors.green.shade300 : Colors.green.shade700;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        plan.isCompleted
                            ? 'Completed · ${plan.termMonths}/${plan.termMonths} paid'
                            : '${plan.frequency == InstallmentFrequency.monthly ? '' : '${plan.frequency.shortLabel} · '}${plan.paidCount}/${plan.termMonths} paid · ${formatMoney(plan.remainingAmount, plan.currency)} left',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: plan.isCompleted
                              ? paidColor
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (plan.hasExcludedInterest && !plan.isCompleted) ...[
                        const SizedBox(height: 1),
                        Text(
                          'On limit: ${formatMoney(plan.remainingPrincipal, plan.currency)} · ${formatMoney(plan.unpaidInterestExcludedFromLimit, plan.currency)} interest',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (nextMini != null)
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => widget.onPayMini(nextMini),
                    child: Text(
                      'Pay ${nextMini.index}/${plan.termMonths}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  tooltip: 'Edit installment',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onEditPlan,
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  tooltip: 'Delete installment',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onDeletePlan,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                color: plan.isCompleted ? paidColor : theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            if (!_showAllMinis)
              Row(
                children: [
                  Expanded(
                    child: nextMini != null
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: _buildMiniChip(
                              context,
                              nextMini,
                              isNextBadge: true,
                            ),
                          )
                        : Text(
                            'All ${plan.termMonths} installments paid',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: paidColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                  if (plan.minis.length > 1)
                    TextButton(
                      onPressed: () => setState(() => _showAllMinis = true),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        'All ${plan.termMonths}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              )
            else ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final mini in plan.minis)
                    _buildMiniChip(context, mini, isNextBadge: false),
                ],
              ),
              if (plan.minis.length > 1)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => setState(() => _showAllMinis = false),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text(
                      'Next only',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReconcileBalanceDialog extends ConsumerStatefulWidget {
  final AccountBalance balance;

  const _ReconcileBalanceDialog({required this.balance});

  @override
  ConsumerState<_ReconcileBalanceDialog> createState() =>
      _ReconcileBalanceDialogState();
}

class _ReconcileBalanceDialogState
    extends ConsumerState<_ReconcileBalanceDialog> {
  late final TextEditingController _actualCtrl;
  final TextEditingController _notesCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final b = widget.balance;
    final initialValue = b.isCreditCard ? b.amountOwed : b.currentBalance;
    _actualCtrl = TextEditingController(text: initialValue.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _actualCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double? get _parsedInput =>
      double.tryParse(_actualCtrl.text.trim().replaceAll(',', ''));

  double? get _targetInternalBalance {
    final val = _parsedInput;
    if (val == null) return null;
    return widget.balance.isCreditCard ? -val.abs() : val;
  }

  double get _delta {
    final target = _targetInternalBalance;
    if (target == null) return 0.0;
    return target - widget.balance.currentBalance;
  }

  Future<void> _submit() async {
    final target = _targetInternalBalance;
    if (target == null) return;
    if (_delta.abs() < 0.005) {
      Navigator.pop(context, false);
      return;
    }

    setState(() => _saving = true);
    try {
      await ref
          .read(accountsControllerProvider.notifier)
          .reconcileAccountBalance(
            current: widget.balance,
            actualTargetBalance: target,
            notes: _notesCtrl.text,
          );
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = widget.balance.account;
    final isCard = acc.isCreditCard;
    final cur = acc.currency;
    final delta = _delta;
    final hasDiff = _parsedInput != null && delta.abs() >= 0.005;
    final isDark = theme.brightness == Brightness.dark;
    final deltaColor = delta >= 0
        ? (isDark ? Colors.green.shade300 : Colors.green.shade700)
        : theme.colorScheme.error;

    return AlertDialog(
      title: Text('Reconcile ${acc.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isCard
                  ? 'Enter your actual balance owed on this card. We will compare it with your recorded balance and add a Balance Adjustment line item.'
                  : 'Enter your actual current balance. We will compare it with your recorded balance and add a Balance Adjustment line item.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _actualCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: isCard
                    ? 'Actual Balance Owed ($cur)'
                    : 'Actual Balance ($cur)',
                hintText: '0.00',
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.6,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  _PreviewRow(
                    label: isCard ? 'Recorded Owed' : 'Recorded Balance',
                    value: formatMoney(
                      isCard
                          ? widget.balance.amountOwed
                          : widget.balance.currentBalance,
                      cur,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _PreviewRow(
                    label: isCard ? 'Actual Owed' : 'Actual Input',
                    value: _parsedInput != null
                        ? formatMoney(
                            isCard ? _parsedInput!.abs() : _parsedInput!,
                            cur,
                          )
                        : '—',
                  ),
                  const Divider(height: 14),
                  _PreviewRow(
                    label: 'Adjustment Entry',
                    value: hasDiff
                        ? '${delta >= 0 ? "+" : "-"}${formatMoney(delta.abs(), cur)}'
                        : 'Already balanced',
                    valueColor: hasDiff ? deltaColor : null,
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (Optional)',
                hintText: 'e.g. Cash count, Bank interest, Unlogged fee',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: (_saving || !hasDiff) ? null : _submit,
          child: const Text('Post Adjustment'),
        ),
      ],
    );
  }
}

class _PreviewRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  const _PreviewRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: valueColor ?? theme.colorScheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
