// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';
import 'entry_composer_sheet.dart';

/// Shows full immutable double-entry Debit/Credit breakdown for [entryUuid]
/// with "Void Entry" and "Void & Repost" actions.
Future<void> showEntryDetailSheet(
  BuildContext context,
  WidgetRef ref,
  String entryUuid, {
  VoidCallback? onEditReceipt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EntryDetailSheet(
      entryUuid: entryUuid,
      onEditReceipt: onEditReceipt,
    ),
  );
}

class _EntryDetailSheet extends ConsumerWidget {
  final String entryUuid;
  final VoidCallback? onEditReceipt;

  const _EntryDetailSheet({
    required this.entryUuid,
    this.onEditReceipt,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final detailAsync = ref.watch(entryDetailsProvider(entryUuid));
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    final accById = {for (final a in accounts) a.uuid: a};
    final personById = {for (final p in people) p.uuid: p};
    final tagById = {for (final t in tags) t.uuid: t};

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (ctx, scrollCtrl) => detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (details) {
          if (details == null) {
            return const Center(child: Text('Entry not found.'));
          }
          final entry = details.entry;
          final kindColor = entryKindColor(entry.kind);
          final isVoid = entry.status == EntryStatus.voided;
          final isReversal = entry.reversedEntryUuid != null;
          final canModify =
              entry.status == EntryStatus.posted && !isReversal;

          final totalDr =
              details.postings.fold<int>(0, (s, p) => s + p.debitMinor);
          final totalCr =
              details.postings.fold<int>(0, (s, p) => s + p.creditMinor);
          final ccy =
              details.postings.firstOrNull?.currencyCode ?? 'PHP';
          final spec = resolveCurrencySpec(currencies, ccy);

          return ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
            children: [
              const HyperSheetHandle(),
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: kindColor.withValues(alpha: 0.16),
                    foregroundColor: kindColor,
                    child: Icon(entryKindIcon(entry.kind)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.memo ??
                              details.merchantName ??
                              entryKindLabel(entry.kind),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${formatHumanDate(entry.date)} (${entry.date}) · ${entryKindLabel(entry.kind)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (isVoid
                              ? theme.colorScheme.error
                              : isReversal
                                  ? Colors.amber
                                  : const Color(0xFF10B981))
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      isVoid
                          ? 'CANCELLED'
                          : isReversal
                              ? 'REVERSED'
                              : 'SAVED',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              if (details.merchantName != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.storefront_rounded,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      details.merchantName!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              const HyperSectionLabel('MONEY FLOW'),
              HyperGlassCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Text(
                            'Account / Category',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'In (+)',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Out (-)',
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 14),
                    for (final p in details.postings) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    accById[p.accountUuid]?.name ??
                                        p.accountUuid,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (p.personUuid != null ||
                                      p.tagUuids.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Wrap(
                                        spacing: 4,
                                        runSpacing: 4,
                                        children: [
                                          if (p.personUuid != null)
                                            _TinyTag(
                                              label: personById[p.personUuid]
                                                      ?.name ??
                                                  'Person',
                                              color: const Color(0xFFEC4899),
                                            ),
                                          for (final tid in p.tagUuids)
                                            _TinyTag(
                                              label: tagById[tid]?.name ?? 'Tag',
                                              color: const Color(0xFF6366F1),
                                            ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                p.debitMinor > 0
                                    ? formatMinor(
                                        p.debitMinor,
                                        resolveCurrencySpec(
                                          currencies,
                                          p.currencyCode,
                                        ),
                                      )
                                    : '—',
                                textAlign: TextAlign.end,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: p.debitMinor > 0
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                p.creditMinor > 0
                                    ? formatMinor(
                                        p.creditMinor,
                                        resolveCurrencySpec(
                                          currencies,
                                          p.currencyCode,
                                        ),
                                      )
                                    : '—',
                                textAlign: TextAlign.end,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: p.creditMinor > 0
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 14),
                    Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Text(
                            totalDr == totalCr ? 'Total (Balanced)' : 'Mismatch',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            formatMinor(totalDr, spec),
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            formatMinor(totalCr, spec),
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (details.receiptItems.isNotEmpty) ...[
                const SizedBox(height: 16),
                const HyperSectionLabel('RECEIPT LINE ITEMS'),
                HyperGlassCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      for (var i = 0; i < details.receiptItems.length; i++) ...[
                        if (i > 0) const Divider(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    details.receiptItems[i].name,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (details.receiptItems[i].components.isNotEmpty)
                                    Text(
                                      details.receiptItems[i].components
                                          .join(' · '),
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Split: ${details.receiptItems[i].assigneePersonUuids.map((id) => personById[id]?.name ?? '?').join(', ')}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              formatMinor(
                                details.receiptItems[i].lineTotalMinor,
                                spec,
                              ),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (canModify) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.colorScheme.error,
                        ),
                        icon: const Icon(Icons.block_rounded, size: 18),
                        label: const Text('Cancel'),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (dCtx) => AlertDialog(
                              title: const Text('Cancel this transaction?'),
                              content: const Text(
                                'This undoes the amounts so your balances stay accurate while keeping your history intact.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, false),
                                  child: const Text('Keep'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: const Text('Cancel It'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await ref
                                .read(ledgerRepositoryProvider)
                                .voidAndRepost(entry.uuid);
                            if (context.mounted) Navigator.pop(context);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: const Text('Edit & Replace'),
                        onPressed: () {
                          Navigator.pop(context);
                          if (entry.kind == EntryKind.receipt &&
                              onEditReceipt != null) {
                            onEditReceipt!();
                          } else {
                            final mode = switch (entry.kind) {
                              EntryKind.income => ManualEntryMode.payslip,
                              EntryKind.transfer => ManualEntryMode.transfer,
                              EntryKind.refund => ManualEntryMode.refund,
                              EntryKind.opening => ManualEntryMode.opening,
                              _ => ManualEntryMode.expense,
                            };
                            showEntryComposerSheet(
                              context,
                              ref,
                              initialMode: mode,
                              replaceEntryUuid: entry.uuid,
                              initialMemo: entry.memo,
                              initialDate: entry.date,
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TinyTag extends StatelessWidget {
  final String label;
  final Color color;
  const _TinyTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
