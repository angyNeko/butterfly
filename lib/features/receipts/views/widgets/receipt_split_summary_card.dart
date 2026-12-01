// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/avatar_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../models/receipt_detail_state.dart';

/// Collapsible per-person split breakdown card with one-tap "Copy Split" action.
class ReceiptSplitSummaryCard extends StatefulWidget {
  final ReceiptDetailState detail;
  final String currency;
  final bool? isExpanded;
  final ValueChanged<bool>? onExpandedChanged;

  const ReceiptSplitSummaryCard({
    super.key,
    required this.detail,
    required this.currency,
    this.isExpanded,
    this.onExpandedChanged,
  });

  @override
  State<ReceiptSplitSummaryCard> createState() =>
      _ReceiptSplitSummaryCardState();
}

class _ReceiptSplitSummaryCardState extends State<ReceiptSplitSummaryCard> {
  bool _internalExpanded = false;

  bool get _expanded => widget.isExpanded ?? _internalExpanded;

  void _toggleExpanded() {
    final next = !_expanded;
    if (widget.onExpandedChanged != null) {
      widget.onExpandedChanged!(next);
    } else {
      setState(() => _internalExpanded = next);
    }
  }

  Future<void> _copySplit() async {
    final text = widget.detail.buildReceiptSplitText(widget.currency);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied receipt split summary')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final splits = widget.detail.personSplits;
    if (splits.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            InkWell(
              onTap: _toggleExpanded,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.pie_chart_outline,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Split Summary · ${splits.length} ${splits.length == 1 ? "person" : "people"}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Copy Receipt Split',
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      onPressed: _copySplit,
                    ),
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ),
            if (_expanded) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  children: [
                    for (final s in splits)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: s.isSelf
                                  ? theme.colorScheme.primary
                                  : avatarColorForName(s.name),
                              child: s.isSelf
                                  ? const Icon(
                                      Icons.person,
                                      size: 14,
                                      color: Colors.white,
                                    )
                                  : Text(
                                      s.name.isNotEmpty
                                          ? s.name[0].toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      s.name,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (s.isPayer) ...[
                                    const SizedBox(width: 6),
                                    _TinyPill(
                                      label: 'Paid',
                                      color: theme.colorScheme.primary,
                                    ),
                                  ],
                                  if (s.allSettled) ...[
                                    const SizedBox(width: 6),
                                    _TinyPill(
                                      label: 'Settled',
                                      color: isDark
                                          ? Colors.green.shade300
                                          : Colors.green.shade700,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Text(
                              '${s.itemCount} ${s.itemCount == 1 ? "item" : "items"}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              formatMoney(s.totalShare, widget.currency),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (widget.detail.untaggedCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            Icon(
                              Icons.label_off_outlined,
                              size: 16,
                              color: isDark
                                  ? Colors.amber.shade300
                                  : Colors.amber.shade800,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Untagged (${widget.detail.untaggedCount})',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.amber.shade300
                                      : Colors.amber.shade800,
                                ),
                              ),
                            ),
                            Text(
                              formatMoney(
                                widget.detail.untaggedTotal,
                                widget.currency,
                              ),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.amber.shade300
                                    : Colors.amber.shade800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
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

class _TinyPill extends StatelessWidget {
  final String label;
  final Color color;

  const _TinyPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
