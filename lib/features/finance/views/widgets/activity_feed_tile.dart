// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/money_format.dart';
import '../../../receipts/views/receipt_detail_view.dart';
import '../../models/finance_summary.dart';
import 'add_edit_transaction_sheet.dart';

/// Opens the editor or receipt detail screen for a [FinanceFeedItem].
void openActivityFeedItem(BuildContext context, FinanceFeedItem item) {
  if (item.transaction != null) {
    showAddEditTransactionSheet(context, existing: item.transaction);
  } else if (item.receipt != null) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReceiptDetailView(receipt: item.receipt!),
      ),
    );
  }
}

/// Reusable activity list row for payments, transfers, income, receipts, and
/// ledger adjustments. Negative movements are styled in red and positive
/// movements in green.
class ActivityFeedTile extends StatelessWidget {
  final FinanceFeedItem item;
  final VoidCallback? onTap;
  final bool showDateInSubtitle;

  const ActivityFeedTile({
    super.key,
    required this.item,
    this.onTap,
    this.showDateInSubtitle = true,
  });

  static const Color positiveDark = Color(0xFF34D399);
  static const Color positiveLight = Color(0xFF15803D);
  static const Color negativeDark = Color(0xFFF87171);
  static const Color negativeLight = Color(0xFFDC2626);

  static Color amountColorFor(
    FinanceFeedItem item, {
    required Brightness brightness,
    required Color neutralColor,
  }) {
    final isDark = brightness == Brightness.dark;
    if (item.isNegative) {
      return isDark ? negativeDark : negativeLight;
    }
    if (item.isPositive) {
      return isDark ? positiveDark : positiveLight;
    }
    return neutralColor;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final positiveColor = isDark ? positiveDark : positiveLight;
    final negativeColor = isDark ? negativeDark : negativeLight;

    final Color iconColor;
    final IconData iconData;
    final String amountText;

    switch (item.kind) {
      case FinanceFeedKind.income:
        iconColor = positiveColor;
        iconData = item.category?.icon ?? Icons.arrow_downward_rounded;
        amountText = '+${formatMoney(item.amount, item.currency)}';
        break;
      case FinanceFeedKind.collection:
        iconColor = positiveColor;
        iconData = Icons.handshake_outlined;
        amountText = '+${formatMoney(item.amount, item.currency)}';
        break;
      case FinanceFeedKind.transfer:
        iconColor = theme.colorScheme.primary;
        iconData = Icons.swap_horiz_rounded;
        amountText = formatMoney(item.amount, item.currency);
        break;
      case FinanceFeedKind.adjustment:
        final isPos = item.amount >= 0;
        iconColor = isPos ? const Color(0xFFF59E0B) : negativeColor;
        iconData = item.title.toLowerCase().contains('opening')
            ? Icons.flag_outlined
            : Icons.tune_rounded;
        amountText =
            '${isPos ? "+" : "-"}${formatMoney(item.amount.abs(), item.currency)}';
        break;
      case FinanceFeedKind.receipt:
      case FinanceFeedKind.expense:
        iconColor = item.category?.color ?? negativeColor;
        iconData = item.category?.icon ?? Icons.receipt_long_outlined;
        amountText = '-${formatMoney(item.amount, item.currency)}';
        break;
    }

    final amountColor = amountColorFor(
      item,
      brightness: theme.brightness,
      neutralColor: theme.colorScheme.onSurface,
    );

    final subtitleText = showDateInSubtitle
        ? '${item.subtitle} · ${DateFormat.MMMd().format(item.date)}'
        : item.subtitle;

    return ListTile(
      onTap: onTap ?? () => openActivityFeedItem(context, item),
      leading: CircleAvatar(
        backgroundColor: iconColor.withValues(alpha: 0.15),
        foregroundColor: iconColor,
        child: Icon(iconData, size: 20),
      ),
      title: Text(
        item.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitleText,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        amountText,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: amountColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
