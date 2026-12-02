// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/money_format.dart';
import '../../../accounts/controllers/accounts_controller.dart';
import '../../../accounts/models/account_model.dart';
import '../../../finance/models/transaction_model.dart';
import '../../../notifications/controllers/notification_inbox_controller.dart';
import '../../../notifications/models/captured_notification.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../models/receipt_model.dart';
import '../../models/receipt_summary.dart';

/// Opens a sheet on [ReceiptDetailView] allowing the user to link/reconcile
/// this [receipt] with a Google Wallet, card, or e-wallet payment notification
/// (pending in Notification Inbox OR already confirmed in Finance), or unlink
/// an existing link.
Future<void> showReconcilePaymentSheet(
  BuildContext context, {
  required Receipt receipt,
  required double receiptTotal,
  required String currency,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ReconcilePaymentSheet(
      receipt: receipt,
      receiptTotal: receiptTotal,
      currency: currency,
    ),
  );
}

/// Opens a sheet from [NotificationInboxView] allowing the user to link a
/// pending payment notification [tx] to an existing unlinked receipt.
Future<bool?> showLinkReceiptToNotificationSheet(
  BuildContext context, {
  required FinanceTransaction tx,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _LinkReceiptToNotificationSheet(tx: tx),
  );
}

class _ReconcilePaymentSheet extends ConsumerStatefulWidget {
  final Receipt receipt;
  final double receiptTotal;
  final String currency;

  const _ReconcilePaymentSheet({
    required this.receipt,
    required this.receiptTotal,
    required this.currency,
  });

  @override
  ConsumerState<_ReconcilePaymentSheet> createState() =>
      _ReconcilePaymentSheetState();
}

class _ReconcilePaymentSheetState
    extends ConsumerState<_ReconcilePaymentSheet> {
  late Future<ReceiptReconcileCandidates> _candidatesFuture;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _candidatesFuture = ref
        .read(notificationInboxControllerProvider.notifier)
        .findReconcilableTransactionsForReceipt(widget.receipt);
  }

  Future<void> _link(FinanceTransaction tx) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(notificationInboxControllerProvider.notifier)
          .linkTransactionToReceipt(
            tx: tx,
            receipt: widget.receipt,
            adoptTransactionAccount: true,
          );
      if (!mounted) return;
      Navigator.pop(context);
      final source = SupportedFinanceApp.displayNameForPackage(
        tx.notificationPackage,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reconciled with "${tx.title}" ($source)')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink(FinanceTransaction tx) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(notificationInboxControllerProvider.notifier)
          .unlinkTransactionFromReceipt(tx);
      if (!mounted) return;
      setState(_load);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Unlinked "${tx.title}" payment')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accountsMap =
        ref.watch(accountsMapProvider).asData?.value ?? const {};

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Text(
                'Reconcile Payment Notification',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Link a Google Wallet or card/wallet payment so the full '
                '${formatMoney(widget.receiptTotal, widget.currency)} receipt '
                'deducts from your card once — while your spend only counts '
                'your tagged items.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: FutureBuilder<ReceiptReconcileCandidates>(
                  future: _candidatesFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const SizedBox(
                        height: 140,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final data =
                        snapshot.data ?? const ReceiptReconcileCandidates();
                    final linked = data.currentlyLinked;

                    if (linked == null &&
                        data.exactMatches.isEmpty &&
                        data.otherRecent.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.notifications_none_rounded,
                              size: 42,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No unlinked payment notifications found',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'When a Google Wallet, card, or wallet notification '
                              'arrives within 14 days of this receipt, you can '
                              'reconcile it here.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView(
                      shrinkWrap: true,
                      children: [
                        if (linked != null) ...[
                          _SectionLabel('CURRENTLY LINKED'),
                          _TxCandidateTile(
                            tx: linked,
                            account: linked.accountId != null
                                ? accountsMap[linked.accountId!]
                                : null,
                            isLinked: true,
                            busy: _busy,
                            onAction: () => _unlink(linked),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (data.exactMatches.isNotEmpty) ...[
                          _SectionLabel('MATCHING NOTIFICATIONS'),
                          for (final tx in data.exactMatches)
                            _TxCandidateTile(
                              tx: tx,
                              account: tx.accountId != null
                                  ? accountsMap[tx.accountId!]
                                  : null,
                              isRecommended: true,
                              busy: _busy,
                              onAction: () => _link(tx),
                            ),
                          const SizedBox(height: 10),
                        ],
                        if (data.otherRecent.isNotEmpty) ...[
                          _SectionLabel('OTHER RECENT PAYMENTS (±14 DAYS)'),
                          for (final tx in data.otherRecent)
                            _TxCandidateTile(
                              tx: tx,
                              account: tx.accountId != null
                                  ? accountsMap[tx.accountId!]
                                  : null,
                              busy: _busy,
                              onAction: () => _link(tx),
                            ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkReceiptToNotificationSheet extends ConsumerStatefulWidget {
  final FinanceTransaction tx;

  const _LinkReceiptToNotificationSheet({required this.tx});

  @override
  ConsumerState<_LinkReceiptToNotificationSheet> createState() =>
      _LinkReceiptToNotificationSheetState();
}

class _LinkReceiptToNotificationSheetState
    extends ConsumerState<_LinkReceiptToNotificationSheet> {
  late Future<TransactionReceiptCandidates> _candidatesFuture;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _candidatesFuture = ref
        .read(notificationInboxControllerProvider.notifier)
        .findLinkableReceiptsForTransaction(widget.tx);
  }

  Future<void> _link(ReceiptSummary summary) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(notificationInboxControllerProvider.notifier)
          .linkTransactionToReceipt(
            tx: widget.tx,
            receipt: summary.receipt,
            adoptTransactionAccount: true,
          );
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Linked "${widget.tx.title}" to "${summary.receipt.store}" receipt',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final defaultCurrency = ref.watch(currencyProvider);
    final txCur = widget.tx.currency.trim().isEmpty
        ? defaultCurrency
        : widget.tx.currency;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Text(
                'Link to Existing Receipt',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Reconcile ${widget.tx.title} (${formatMoney(widget.tx.amount, txCur)}) '
                'with a saved receipt so your card is only charged once.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: FutureBuilder<TransactionReceiptCandidates>(
                  future: _candidatesFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const SizedBox(
                        height: 140,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final data =
                        snapshot.data ?? const TransactionReceiptCandidates();
                    if (data.exactMatches.isEmpty && data.otherRecent.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 42,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No unlinked receipts found',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Add the receipt first, or pick it from your gallery '
                              'directly from the notification.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView(
                      shrinkWrap: true,
                      children: [
                        if (data.exactMatches.isNotEmpty) ...[
                          _SectionLabel('MATCHING RECEIPTS'),
                          for (final s in data.exactMatches)
                            _ReceiptCandidateTile(
                              summary: s,
                              currency: (s.receipt.currency?.isNotEmpty == true)
                                  ? s.receipt.currency!
                                  : defaultCurrency,
                              isRecommended: true,
                              busy: _busy,
                              onTap: () => _link(s),
                            ),
                          const SizedBox(height: 10),
                        ],
                        if (data.otherRecent.isNotEmpty) ...[
                          _SectionLabel('OTHER RECENT RECEIPTS'),
                          for (final s in data.otherRecent)
                            _ReceiptCandidateTile(
                              summary: s,
                              currency: (s.receipt.currency?.isNotEmpty == true)
                                  ? s.receipt.currency!
                                  : defaultCurrency,
                              busy: _busy,
                              onTap: () => _link(s),
                            ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TxCandidateTile extends StatelessWidget {
  final FinanceTransaction tx;
  final Account? account;
  final bool isLinked;
  final bool isRecommended;
  final bool busy;
  final VoidCallback onAction;

  const _TxCandidateTile({
    required this.tx,
    required this.account,
    this.isLinked = false,
    this.isRecommended = false,
    required this.busy,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sourceLabel = tx.source == TransactionSource.notification
        ? SupportedFinanceApp.displayNameForPackage(tx.notificationPackage)
        : 'Manual expense';
    final statusBadge = isLinked
        ? 'Linked'
        : (tx.isPending ? 'Pending in Inbox' : 'Logged');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isLinked
              ? Colors.green.withValues(alpha: 0.5)
              : (isRecommended
                    ? theme.colorScheme.primary.withValues(alpha: 0.45)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.4)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: (account?.color ?? theme.colorScheme.primary)
                      .withValues(alpha: 0.16),
                  foregroundColor: account?.color ?? theme.colorScheme.primary,
                  child: Icon(
                    account?.icon ?? Icons.notifications_active_outlined,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '$sourceLabel • ${account?.name ?? 'No card matched'} • '
                        '${DateFormat.MMMd().add_jm().format(tx.date)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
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
                      formatMoney(tx.amount, tx.currency),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      statusBadge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isLinked
                            ? Colors.green.shade600
                            : (tx.isPending
                                  ? Colors.amber.shade700
                                  : theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (tx.rawNotificationText != null &&
                tx.rawNotificationText!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                tx.rawNotificationText!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: isLinked
                  ? OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: busy ? null : onAction,
                      icon: const Icon(Icons.link_off_rounded, size: 16),
                      label: const Text('Unlink'),
                    )
                  : FilledButton.icon(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: busy ? null : onAction,
                      icon: const Icon(Icons.link_rounded, size: 16),
                      label: const Text('Link Payment'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptCandidateTile extends StatelessWidget {
  final ReceiptSummary summary;
  final String currency;
  final bool isRecommended;
  final bool busy;
  final VoidCallback onTap;

  const _ReceiptCandidateTile({
    required this.summary,
    required this.currency,
    this.isRecommended = false,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isRecommended
              ? theme.colorScheme.primary.withValues(alpha: 0.45)
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.14),
          foregroundColor: theme.colorScheme.primary,
          child: const Icon(Icons.receipt_long_outlined, size: 20),
        ),
        title: Text(
          summary.receipt.store,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${DateFormat.yMMMd().format(summary.receipt.date)} • '
          '${summary.itemCount} ${summary.itemCount == 1 ? 'item' : 'items'}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatMoney(summary.total, currency),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.link_rounded, size: 18),
          ],
        ),
        onTap: busy ? null : onTap,
      ),
    );
  }
}
