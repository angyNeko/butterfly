// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/money_format.dart';
import '../../accounts/controllers/accounts_controller.dart';
import '../../accounts/models/account_model.dart';
import '../../accounts/views/widgets/account_picker_sheet.dart';
import '../../categories/controllers/categories_controller.dart';
import '../../categories/models/category_model.dart';
import '../../categories/views/widgets/category_picker_sheet.dart';
import '../../finance/models/transaction_model.dart';
import '../../installments/services/installment_matcher.dart';
import '../../receipts/models/receipt_summary.dart';
import '../../receipts/views/widgets/reconcile_payment_sheet.dart';
import '../../receipts/views/widgets/scan_receipt_flow.dart';
import '../controllers/notification_inbox_controller.dart';
import '../models/captured_notification.dart';
import 'notification_settings_view.dart';

enum _ReceiptLinkChoice { existing, gallery, camera }

class NotificationInboxView extends ConsumerWidget {
  const NotificationInboxView({super.key});

  Future<void> _openEditAndConfirmSheet(
    BuildContext context,
    FinanceTransaction tx,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ConfirmNotificationSheet(tx: tx),
    );
  }

  Future<void> _splitOrScanReceipt(
    BuildContext context,
    WidgetRef ref,
    FinanceTransaction tx,
  ) async {
    final choice = await showModalBottomSheet<_ReceiptLinkChoice>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.link_rounded),
              title: const Text('Link to Existing Receipt'),
              subtitle: const Text(
                'Reconcile with a saved receipt so your card is only charged once',
              ),
              onTap: () => Navigator.pop(sheetCtx, _ReceiptLinkChoice.existing),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pick Receipt from Gallery'),
              subtitle: const Text(
                'Add a new receipt and link this payment automatically',
              ),
              onTap: () => Navigator.pop(sheetCtx, _ReceiptLinkChoice.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take Receipt Photo with Camera'),
              onTap: () => Navigator.pop(sheetCtx, _ReceiptLinkChoice.camera),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case _ReceiptLinkChoice.existing:
        await showLinkReceiptToNotificationSheet(context, tx: tx);
        break;
      case _ReceiptLinkChoice.gallery:
        await scanReceiptAndOpenDetail(
          context,
          ref,
          ImageSource.gallery,
          linkTransaction: tx,
        );
        break;
      case _ReceiptLinkChoice.camera:
        await scanReceiptAndOpenDetail(
          context,
          ref,
          ImageSource.camera,
          linkTransaction: tx,
        );
        break;
    }
  }

  Future<void> _confirmOrLinkPending(
    BuildContext context,
    WidgetRef ref,
    FinanceTransaction tx,
    ReceiptSummary? matchedReceipt,
    SettlementMatch? matchedSettlement,
  ) async {
    if (matchedReceipt != null) {
      final linkInstead = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          icon: Icon(
            Icons.link_rounded,
            color: Theme.of(dialogCtx).colorScheme.primary,
          ),
          title: const Text('Matches Saved Receipt'),
          content: Text(
            'This ${formatMoney(tx.amount, tx.currency)} payment matches '
            '"${matchedReceipt.receipt.store}" '
            '(${formatMoney(matchedReceipt.total, tx.currency)}). '
            'Link them so your card is only deducted once?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Log Separately'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogCtx, true),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Link to Receipt'),
            ),
          ],
        ),
      );
      if (linkInstead == null || !context.mounted) return;
      if (linkInstead) {
        await ref
            .read(notificationInboxControllerProvider.notifier)
            .linkTransactionToReceipt(
              tx: tx,
              receipt: matchedReceipt.receipt,
              adoptTransactionAccount: true,
            );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Linked "${tx.title}" to "${matchedReceipt.receipt.store}" receipt',
              ),
            ),
          );
        }
        return;
      }
    } else if (matchedSettlement != null) {
      final s = matchedSettlement.settlement;
      final isIncoming = s.amount > 0;
      final linkInstead = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          icon: Icon(
            Icons.link_rounded,
            color: Theme.of(dialogCtx).colorScheme.primary,
          ),
          title: const Text('Matches Split Payback'),
          content: Text(
            'This ${formatMoney(tx.amount, tx.currency)} notification matches '
            'your split settlement with ${matchedSettlement.personName} '
            '(${formatMoney(s.amount.abs(), tx.currency)}). '
            'Link them so your wallet is only ${isIncoming ? "credited" : "deducted"} once?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Log Separately'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogCtx, true),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Link to Payback'),
            ),
          ],
        ),
      );
      if (linkInstead == null || !context.mounted) return;
      if (linkInstead) {
        await ref
            .read(notificationInboxControllerProvider.notifier)
            .linkTransactionToSettlement(
              tx: tx,
              settlement: s,
              adoptTransactionAccount: true,
            );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Linked "${tx.title}" to ${matchedSettlement.personName}\'s split payback',
              ),
            ),
          );
        }
        return;
      }
    }

    await ref
        .read(notificationInboxControllerProvider.notifier)
        .confirmTransaction(tx);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Logged "${tx.title}"')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inboxAsync = ref.watch(notificationInboxControllerProvider);
    final categoriesMap =
        ref.watch(categoriesMapProvider).asData?.value ?? const {};
    final accountsMap =
        ref.watch(accountsMapProvider).asData?.value ?? const {};
    final receiptMatches =
        ref.watch(pendingNotificationReceiptMatchesProvider).asData?.value ??
        const {};
    final settlementMatches =
        ref.watch(pendingNotificationSettlementMatchesProvider).asData?.value ??
        const {};
    final installmentMatches =
        ref
            .watch(pendingNotificationInstallmentMatchesProvider)
            .asData
            ?.value ??
        const {};
    final personBalanceMatches =
        ref
            .watch(pendingNotificationPersonBalanceMatchesProvider)
            .asData
            ?.value ??
        const {};
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification Inbox'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_outlined),
            tooltip: 'Notification Capture Settings & Test Trigger',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NotificationSettingsView(),
                ),
              );
            },
          ),
        ],
      ),
      body: inboxAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading inbox: $err')),
        data: (pending) {
          Future<void> onRefreshInbox() async {
            final newlyCaptured = await ref
                .read(notificationInboxControllerProvider.notifier)
                .syncFromDeviceNotifications();
            await ref
                .read(notificationInboxControllerProvider.notifier)
                .refresh();
            if (context.mounted) {
              final messenger = ScaffoldMessenger.of(context);
              messenger.hideCurrentSnackBar();
              messenger.showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 2),
                  content: Text(
                    newlyCaptured > 0
                        ? 'Found $newlyCaptured new notification'
                              '${newlyCaptured == 1 ? '' : 's'} in status bar'
                        : 'No new notifications found in status bar',
                  ),
                ),
              );
            }
          }

          if (pending.isEmpty) {
            return RefreshIndicator(
              onRefresh: onRefreshInbox,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(32),
                children: [
                  const SizedBox(height: 80),
                  Icon(
                    Icons.notifications_none_outlined,
                    size: 64,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'No pending notifications',
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Captured Google Wallet, GCash, Maya, and bank alerts will appear here for one-tap review. Pull down to rescan your status bar.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const NotificationSettingsView(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('Setup & Test Trigger'),
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: onRefreshInbox,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: pending.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final tx = pending[index];
                final cat = tx.categoryId != null
                    ? categoriesMap[tx.categoryId!]
                    : null;
                final account = tx.accountId != null
                    ? accountsMap[tx.accountId!]
                    : null;
                final toAccount = tx.toAccountId != null
                    ? accountsMap[tx.toAccountId!]
                    : null;

                final matchedReceipt = receiptMatches[tx.txId];
                final matchedSettlement = settlementMatches[tx.txId];
                final matchedInstallment = installmentMatches[tx.txId];
                final matchedPersonBalance = personBalanceMatches[tx.txId];

                return _PendingNotificationCard(
                  tx: tx,
                  category: cat,
                  account: account,
                  toAccount: toAccount,
                  matchedReceipt: matchedReceipt,
                  onLinkMatchedReceipt: matchedReceipt == null
                      ? null
                      : () async {
                          await ref
                              .read(
                                notificationInboxControllerProvider.notifier,
                              )
                              .linkTransactionToReceipt(
                                tx: tx,
                                receipt: matchedReceipt.receipt,
                                adoptTransactionAccount: true,
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Linked "${tx.title}" to "${matchedReceipt.receipt.store}" receipt',
                                ),
                              ),
                            );
                          }
                        },
                  matchedSettlement: matchedSettlement,
                  onLinkMatchedSettlement: matchedSettlement == null
                      ? null
                      : () async {
                          await ref
                              .read(
                                notificationInboxControllerProvider.notifier,
                              )
                              .linkTransactionToSettlement(
                                tx: tx,
                                settlement: matchedSettlement.settlement,
                                adoptTransactionAccount: true,
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Linked "${tx.title}" to ${matchedSettlement.personName}\'s split payback',
                                ),
                              ),
                            );
                          }
                        },
                  matchedPersonBalance: matchedPersonBalance,
                  onSettleMatchedPerson: matchedPersonBalance == null
                      ? null
                      : () async {
                          await ref
                              .read(
                                notificationInboxControllerProvider.notifier,
                              )
                              .settlePersonFromNotification(
                                tx: tx,
                                person: matchedPersonBalance.person,
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Settled ${matchedPersonBalance.person.name}\'s balance (${formatMoney(matchedPersonBalance.owedAmount, matchedPersonBalance.currency)})',
                                ),
                              ),
                            );
                          }
                        },
                  matchedInstallment: matchedInstallment,
                  onApplyMatchedInstallment: matchedInstallment == null
                      ? null
                      : () async {
                          await ref
                              .read(
                                notificationInboxControllerProvider.notifier,
                              )
                              .applyNotificationToInstallmentMini(
                                tx: tx,
                                plan: matchedInstallment.plan,
                                mini: matchedInstallment.mini,
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Applied to ${matchedInstallment.plan.title} (${matchedInstallment.mini.index}/${matchedInstallment.plan.termMonths})',
                                ),
                              ),
                            );
                          }
                        },
                  onConfirm: () => _confirmOrLinkPending(
                    context,
                    ref,
                    tx,
                    matchedReceipt,
                    matchedSettlement,
                  ),
                  onEdit: () => _openEditAndConfirmSheet(context, tx),
                  onSplitReceipt: () => _splitOrScanReceipt(context, ref, tx),
                  onIgnore: () async {
                    await ref
                        .read(notificationInboxControllerProvider.notifier)
                        .ignoreTransaction(tx);
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _PendingNotificationCard extends StatelessWidget {
  final FinanceTransaction tx;
  final FinanceCategory? category;
  final Account? account;
  final Account? toAccount;
  final ReceiptSummary? matchedReceipt;
  final VoidCallback? onLinkMatchedReceipt;
  final SettlementMatch? matchedSettlement;
  final VoidCallback? onLinkMatchedSettlement;
  final PersonBalanceMatch? matchedPersonBalance;
  final VoidCallback? onSettleMatchedPerson;
  final MatchedInstallmentMini? matchedInstallment;
  final VoidCallback? onApplyMatchedInstallment;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  final VoidCallback onSplitReceipt;
  final VoidCallback onIgnore;

  const _PendingNotificationCard({
    required this.tx,
    required this.category,
    required this.account,
    this.toAccount,
    this.matchedReceipt,
    this.onLinkMatchedReceipt,
    this.matchedSettlement,
    this.onLinkMatchedSettlement,
    this.matchedPersonBalance,
    this.onSettleMatchedPerson,
    this.matchedInstallment,
    this.onApplyMatchedInstallment,
    required this.onConfirm,
    required this.onEdit,
    required this.onSplitReceipt,
    required this.onIgnore,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isIncome = tx.type == TransactionType.income;
    final isTransfer = tx.type == TransactionType.transfer;
    final amountColor = isTransfer
        ? theme.colorScheme.primary
        : (isIncome ? Colors.green.shade600 : theme.colorScheme.error);
    final sourceLabel = SupportedFinanceApp.displayNameForPackage(
      tx.notificationPackage,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor:
                      (category?.color ?? theme.colorScheme.primary).withValues(
                        alpha: 0.15,
                      ),
                  foregroundColor: category?.color ?? theme.colorScheme.primary,
                  child: Icon(
                    isTransfer
                        ? Icons.swap_horiz_rounded
                        : (category?.icon ??
                              (isIncome
                                  ? Icons.arrow_downward_rounded
                                  : Icons.notifications_active_outlined)),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$sourceLabel • ${DateFormat.MMMd().add_jm().format(tx.date)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${isTransfer ? "" : (isIncome ? "+" : "-")}${formatMoney(tx.amount, tx.currency)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: amountColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (tx.rawNotificationText != null &&
                tx.rawNotificationText!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  tx.rawNotificationText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (isTransfer) ...[
                  _InfoChip(
                    icon:
                        account?.icon ?? Icons.account_balance_wallet_outlined,
                    label: 'From: ${account?.name ?? "Select"}',
                    color: account?.color,
                  ),
                  _InfoChip(
                    icon: toAccount?.icon ?? Icons.arrow_forward_rounded,
                    label: 'To: ${toAccount?.name ?? "Select"}',
                    color: toAccount?.color,
                  ),
                ] else ...[
                  _InfoChip(
                    icon: category?.icon ?? Icons.label_outline,
                    label: category?.name ?? 'Uncategorized',
                    color: category?.color,
                  ),
                  _InfoChip(
                    icon:
                        account?.icon ?? Icons.account_balance_wallet_outlined,
                    label: account?.name ?? 'No wallet matched',
                    color: account?.color,
                  ),
                ],
              ],
            ),
            if (matchedReceipt != null && onLinkMatchedReceipt != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Matches receipt: ${matchedReceipt!.receipt.store} · '
                        '${formatMoney(matchedReceipt!.total, tx.currency)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: onLinkMatchedReceipt,
                      child: const Text('Link'),
                    ),
                  ],
                ),
              ),
            ] else if (matchedSettlement != null &&
                onLinkMatchedSettlement != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.handshake_outlined,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Matches split payback: ${matchedSettlement!.personName} · '
                        '${formatMoney(matchedSettlement!.settlement.amount.abs(), tx.currency)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: onLinkMatchedSettlement,
                      child: const Text('Link'),
                    ),
                  ],
                ),
              ),
            ] else if (matchedPersonBalance != null &&
                onSettleMatchedPerson != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.green.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 18,
                      color: Colors.green.shade700,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Matches ${matchedPersonBalance!.person.name} owed · '
                        '${formatMoney(matchedPersonBalance!.owedAmount, matchedPersonBalance!.currency)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: onSettleMatchedPerson,
                      child: const Text('Settle'),
                    ),
                  ],
                ),
              ),
            ] else if (matchedInstallment != null &&
                onApplyMatchedInstallment != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_month_outlined,
                      size: 18,
                      color: Colors.amber.shade800,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Matches ${matchedInstallment!.plan.title} '
                        '(${matchedInstallment!.mini.index}/${matchedInstallment!.plan.termMonths}) · '
                        '${formatMoney(matchedInstallment!.mini.remainingAmount, tx.currency)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: onApplyMatchedInstallment,
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onConfirm,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Confirm'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: onEdit, child: const Text('Edit')),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(Icons.receipt_long_outlined),
                  tooltip: 'Link / Add Receipt',
                  onPressed: onSplitReceipt,
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Ignore',
                  onPressed: onIgnore,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _InfoChip({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveColor = color ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: effectiveColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: effectiveColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfirmNotificationSheet extends ConsumerStatefulWidget {
  final FinanceTransaction tx;

  const _ConfirmNotificationSheet({required this.tx});

  @override
  ConsumerState<_ConfirmNotificationSheet> createState() =>
      _ConfirmNotificationSheetState();
}

class _ConfirmNotificationSheetState
    extends ConsumerState<_ConfirmNotificationSheet> {
  late TextEditingController _titleCtrl;
  late TextEditingController _amountCtrl;
  late TransactionType _type;
  String? _categoryId;
  String? _accountId;
  String? _toAccountId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.tx.title);
    _amountCtrl = TextEditingController(
      text: widget.tx.amount.toStringAsFixed(2),
    );
    _type = widget.tx.type;
    _categoryId = widget.tx.categoryId;
    _accountId = widget.tx.accountId;
    _toAccountId = widget.tx.toAccountId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0 || _saving) return;
    setState(() => _saving = true);
    try {
      final ctrl = ref.read(notificationInboxControllerProvider.notifier);
      if (_type == TransactionType.expense &&
          (widget.tx.linkedReceiptId == null ||
              widget.tx.linkedReceiptId!.isEmpty)) {
        final previewTx = FinanceTransaction(
          txId: widget.tx.txId,
          type: _type,
          amount: amount,
          currency: widget.tx.currency,
          accountId: _accountId,
          categoryId: _categoryId,
          title: _titleCtrl.text.trim().isNotEmpty
              ? _titleCtrl.text.trim()
              : widget.tx.title,
          merchant: widget.tx.merchant,
          date: widget.tx.date,
          source: widget.tx.source,
          status: widget.tx.status,
        );
        final candidates = await ctrl.findLinkableReceiptsForTransaction(
          previewTx,
        );
        if (candidates.exactMatches.isNotEmpty && mounted) {
          final best = candidates.exactMatches.first;
          final linkInstead = await showDialog<bool>(
            context: context,
            builder: (dialogCtx) => AlertDialog(
              icon: Icon(
                Icons.link_rounded,
                color: Theme.of(dialogCtx).colorScheme.primary,
              ),
              title: const Text('Matches Saved Receipt'),
              content: Text(
                'This ${formatMoney(amount, widget.tx.currency)} payment matches '
                '"${best.receipt.store}" (${formatMoney(best.total, widget.tx.currency)}). '
                'Link them so your card is only deducted once?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, false),
                  child: const Text('Log Separately'),
                ),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(dialogCtx, true),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Link to Receipt'),
                ),
              ],
            ),
          );
          if (linkInstead == null || !mounted) return;
          if (linkInstead) {
            widget.tx.title = _titleCtrl.text.trim().isNotEmpty
                ? _titleCtrl.text.trim()
                : widget.tx.title;
            widget.tx.amount = amount;
            widget.tx.accountId = _accountId;
            widget.tx.categoryId = _categoryId;
            await ctrl.linkTransactionToReceipt(
              tx: widget.tx,
              receipt: best.receipt,
              adoptTransactionAccount: true,
            );
            if (mounted) Navigator.pop(context);
            return;
          }
        }
      }

      await ctrl.confirmTransaction(
        widget.tx,
        title: _titleCtrl.text.trim(),
        amount: amount,
        type: _type,
        categoryId: _categoryId,
        updateCategory: true,
        accountId: _accountId,
        updateAccount: true,
        toAccountId: _toAccountId,
        updateToAccount: true,
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesMap =
        ref.watch(categoriesMapProvider).asData?.value ?? const {};
    final accountsMap =
        ref.watch(accountsMapProvider).asData?.value ?? const {};
    final category = _categoryId != null ? categoriesMap[_categoryId!] : null;
    final account = _accountId != null ? accountsMap[_accountId!] : null;
    final toAccount = _toAccountId != null ? accountsMap[_toAccountId!] : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              'Review & Confirm Payment',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            HyperSegmentedControl<TransactionType>(
              selected: _type,
              segments: const [
                HyperSegment(
                  value: TransactionType.expense,
                  label: 'Expense',
                  icon: Icons.arrow_upward_rounded,
                ),
                HyperSegment(
                  value: TransactionType.income,
                  label: 'Income',
                  icon: Icons.arrow_downward_rounded,
                ),
                HyperSegment(
                  value: TransactionType.transfer,
                  label: 'Transfer',
                  icon: Icons.swap_horiz_rounded,
                ),
              ],
              onChanged: (next) => setState(() => _type = next),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Merchant / Title (saved for future notifications)',
                prefixIcon: Icon(Icons.storefront_outlined),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Amount (${widget.tx.currency})',
                prefixIcon: const Icon(Icons.payments_outlined),
              ),
            ),
            const SizedBox(height: 8),
            if (_type != TransactionType.transfer)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  category?.icon ?? Icons.label_outline,
                  color: category?.color,
                ),
                title: Text(category?.name ?? 'Choose Category'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final selected = await showCategoryPickerSheet(
                    context,
                    filterType: _type == TransactionType.income
                        ? CategoryType.income
                        : CategoryType.expense,
                    selectedCategoryId: _categoryId,
                    allowClear: true,
                  );
                  if (selected != null) {
                    setState(
                      () => _categoryId = selected.isEmpty ? null : selected,
                    );
                  }
                },
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                account?.icon ?? Icons.account_balance_wallet_outlined,
                color: account?.color,
              ),
              title: Text(
                _type == TransactionType.transfer
                    ? 'From: ${account?.name ?? "Choose Source Wallet"}'
                    : (account?.name ?? 'Choose Wallet'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final selected = await showAccountPickerSheet(
                  context,
                  selectedAccountId: _accountId,
                  allowClear: true,
                );
                if (selected != null) {
                  setState(
                    () => _accountId = selected.isEmpty ? null : selected,
                  );
                }
              },
            ),
            if (_type == TransactionType.transfer)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  toAccount?.icon ?? Icons.account_balance_wallet_outlined,
                  color: toAccount?.color,
                ),
                title: Text(
                  'To: ${toAccount?.name ?? "Choose Destination Wallet / Card"}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final selected = await showAccountPickerSheet(
                    context,
                    selectedAccountId: _toAccountId,
                    excludeAccountId: _accountId,
                    allowClear: true,
                    title: 'Destination Wallet / Card',
                  );
                  if (selected != null) {
                    setState(
                      () => _toAccountId = selected.isEmpty ? null : selected,
                    );
                  }
                },
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(
                _type == TransactionType.transfer
                    ? 'Confirm Transfer'
                    : 'Confirm & Remember Merchant',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
