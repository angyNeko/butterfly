// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../receipts/compact_receipts_view.dart';
import '../shared/ui_helpers.dart';
import 'entry_composer_sheet.dart';

/// Shows a swipeable detail sheet for [entryUuid]:
/// - `Receipt Details` (when split receipt items exist)
/// - `Notification Detail` (when linked to a captured bank/wallet alert)
/// - `Summary` (for plain manual entries)
/// - `Money Flow` (full immutable double-entry Debit/Credit breakdown)
///
/// Includes Cancel (void), Split This Bill (for posted expenses), and
/// Edit & Replace (pre-filled with all existing transaction data).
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

enum _DetailTabKind { receipt, notification, summary, moneyFlow }

class _EntryDetailSheet extends ConsumerStatefulWidget {
  final String entryUuid;
  final VoidCallback? onEditReceipt;

  const _EntryDetailSheet({
    required this.entryUuid,
    this.onEditReceipt,
  });

  @override
  ConsumerState<_EntryDetailSheet> createState() => _EntryDetailSheetState();
}

class _EntryDetailSheetState extends ConsumerState<_EntryDetailSheet> {
  final PageController _pageCtrl = PageController();
  int _pageIndex = 0;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    if (_pageIndex == index) return;
    setState(() => _pageIndex = index);
    if (_pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        index,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  List<_DetailTabKind> _resolveTabs(
    EntryWithDetails details,
    List<StagedEvent> linkedNotifications,
  ) {
    final hasReceipt = details.receiptItems.isNotEmpty ||
        details.entry.kind == EntryKind.receipt;
    final hasNotification = linkedNotifications.isNotEmpty;
    if (hasReceipt && hasNotification) {
      return const [
        _DetailTabKind.receipt,
        _DetailTabKind.notification,
        _DetailTabKind.moneyFlow,
      ];
    }
    if (hasReceipt) {
      return const [_DetailTabKind.receipt, _DetailTabKind.moneyFlow];
    }
    if (hasNotification) {
      return const [_DetailTabKind.notification, _DetailTabKind.moneyFlow];
    }
    return const [_DetailTabKind.summary, _DetailTabKind.moneyFlow];
  }

  String _tabLabel(_DetailTabKind tab) => switch (tab) {
        _DetailTabKind.receipt => 'Receipt Details',
        _DetailTabKind.notification => 'Notification Detail',
        _DetailTabKind.summary => 'Summary',
        _DetailTabKind.moneyFlow => 'Money Flow',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detailAsync = ref.watch(entryDetailsProvider(widget.entryUuid));
    final linkedNotifications = ref
            .watch(stagedEventsForEntryProvider(widget.entryUuid))
            .asData
            ?.value ??
        const <StagedEvent>[];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];

    final accById = {for (final a in accounts) a.uuid: a};
    final personById = {for (final p in people) p.uuid: p};
    final tagById = {for (final t in tags) t.uuid: t};
    final providerById = {for (final p in providers) p.uuid: p};

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.48,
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

          final ccy =
              details.postings.firstOrNull?.currencyCode ?? 'PHP';
          final spec = resolveCurrencySpec(currencies, ccy);

          final tabs = _resolveTabs(details, linkedNotifications);
          final activeIndex = _pageIndex.clamp(0, tabs.length - 1);

          return Column(
            children: [
              // Top pinned header + swipeable pill switcher.
              // Wrapped in SingleChildScrollView(scrollCtrl) so dragging the
              // header expands or dismisses the DraggableScrollableSheet.
              SingleChildScrollView(
                controller: scrollCtrl,
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const HyperSheetHandle(),
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor:
                                    kindColor.withValues(alpha: 0.16),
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
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '${formatHumanDate(entry.date)} (${entry.date}) · ${entryKindLabel(entry.kind)}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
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
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  Icons.storefront_rounded,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    details.merchantName!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        children: [
                          for (var i = 0; i < tabs.length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            _DetailPagerChip(
                              label: _tabLabel(tabs[i]),
                              selected: activeIndex == i,
                              onTap: () => _goToPage(i),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Swipeable PageView for the detail views
              Expanded(
                child: PageView.builder(
                  controller: _pageCtrl,
                  itemCount: tabs.length,
                  onPageChanged: (idx) => setState(() => _pageIndex = idx),
                  itemBuilder: (_, idx) {
                    return switch (tabs[idx]) {
                      _DetailTabKind.receipt => _ReceiptDetailsPage(
                          details: details,
                          accById: accById,
                          personById: personById,
                          people: people,
                          currencies: currencies,
                          spec: spec,
                        ),
                      _DetailTabKind.notification => _NotificationDetailPage(
                          details: details,
                          notifications: linkedNotifications,
                          accById: accById,
                          personById: personById,
                          tagById: tagById,
                          providerById: providerById,
                          currencies: currencies,
                          spec: spec,
                        ),
                      _DetailTabKind.summary => _SummaryPage(
                          details: details,
                          accById: accById,
                          personById: personById,
                          tagById: tagById,
                          currencies: currencies,
                          spec: spec,
                        ),
                      _DetailTabKind.moneyFlow => _MoneyFlowPage(
                          details: details,
                          accById: accById,
                          personById: personById,
                          tagById: tagById,
                          currencies: currencies,
                          spec: spec,
                        ),
                    };
                  },
                ),
              ),

              // Pinned bottom actions bar
              if (canModify)
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: theme.colorScheme.outlineVariant
                              .withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (entry.kind == EntryKind.expense) ...[
                          FilledButton.tonalIcon(
                            icon: const Icon(
                              Icons.call_split_rounded,
                              size: 18,
                            ),
                            label: const Text('Split This Bill'),
                            onPressed: () {
                              final nav = Navigator.of(context);
                              nav.pop();
                              nav.push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CompactReceiptDetailScreen(
                                    linkExpenseEntryUuid: entry.uuid,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: theme.colorScheme.error,
                                ),
                                icon:
                                    const Icon(Icons.block_rounded, size: 18),
                                label: const Text('Cancel'),
                                onPressed: () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (dCtx) => AlertDialog(
                                      title: const Text(
                                        'Cancel this transaction?',
                                      ),
                                      content: const Text(
                                        'This undoes the amounts so your balances stay accurate while keeping your history intact.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dCtx, false),
                                          child: const Text('Keep'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(dCtx, true),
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
                                icon: const Icon(
                                  Icons.edit_note_rounded,
                                  size: 18,
                                ),
                                label: const Text('Edit & Replace'),
                                onPressed: () {
                                  final nav = Navigator.of(context);
                                  nav.pop();
                                  if (entry.kind == EntryKind.receipt) {
                                    if (widget.onEditReceipt != null) {
                                      widget.onEditReceipt!();
                                    } else {
                                      nav.push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              CompactReceiptDetailScreen(
                                            existingEntryUuid: entry.uuid,
                                          ),
                                        ),
                                      );
                                    }
                                  } else {
                                    final mode = switch (entry.kind) {
                                      EntryKind.income =>
                                        ManualEntryMode.payslip,
                                      EntryKind.transfer =>
                                        ManualEntryMode.transfer,
                                      EntryKind.refund =>
                                        ManualEntryMode.refund,
                                      EntryKind.opening =>
                                        ManualEntryMode.opening,
                                      _ => ManualEntryMode.expense,
                                    };
                                    showEntryComposerSheet(
                                      context,
                                      ref,
                                      initialMode: mode,
                                      replaceEntryUuid: entry.uuid,
                                      initialDetails: details,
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
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DetailPagerChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DetailPagerChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bgColor = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65);
    final fgColor = selected
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurfaceVariant;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: selected ? 14 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: fgColor,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: fgColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptDetailsPage extends StatelessWidget {
  final EntryWithDetails details;
  final Map<String, LedgerAccount> accById;
  final Map<String, Person> personById;
  final List<Person> people;
  final List<CurrencyRecord> currencies;
  final CurrencySpec spec;

  const _ReceiptDetailsPage({
    required this.details,
    required this.accById,
    required this.personById,
    required this.people,
    required this.currencies,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final self = people.where((p) => p.isSelf).firstOrNull;
    final splitMap = <String, int>{};
    var totalMinor = 0;

    for (final item in details.receiptItems) {
      totalMinor += item.lineTotalMinor;
      if (item.assigneePersonUuids.isEmpty || item.lineTotalMinor <= 0) {
        continue;
      }
      final sorted = List<String>.from(item.assigneePersonUuids)
        ..sort((a, b) {
          if (a == self?.uuid && b != self?.uuid) return -1;
          if (b == self?.uuid && a != self?.uuid) return 1;
          return a.compareTo(b);
        });
      final shares = Money.splitEvenly(item.lineTotalMinor, sorted.length);
      for (var i = 0; i < sorted.length; i++) {
        splitMap[sorted[i]] = (splitMap[sorted[i]] ?? 0) + shares[i];
      }
    }

    if (totalMinor == 0) {
      totalMinor = details.totalDebitMinor;
    }

    // Determine payer / paid-from info from credit posting.
    final creditPosting =
        details.postings.where((p) => p.creditMinor > 0).firstOrNull;
    final creditAcc =
        creditPosting == null ? null : accById[creditPosting.accountUuid];
    final paidByLabel = creditAcc?.code == SystemAccountCodes.accountsPayable &&
            creditPosting?.personUuid != null
        ? 'Paid by ${personById[creditPosting!.personUuid]?.name ?? 'Friend'}'
        : creditAcc != null
            ? 'Paid from ${creditAcc.name}'
            : null;
    final isSelfPayer = creditAcc?.code != SystemAccountCodes.accountsPayable;

    final sortedSplitEntries = splitMap.entries.toList()
      ..sort((a, b) {
        if (a.key == self?.uuid && b.key != self?.uuid) return -1;
        if (b.key == self?.uuid && a.key != self?.uuid) return 1;
        return b.value.compareTo(a.value);
      });

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
      children: [
        HyperGlassCard(
          tintColor: const Color(0xFFF97316),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'WHO OWES WHAT',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: const Color(0xFFF97316),
                    ),
                  ),
                  Text(
                    formatMinor(totalMinor, spec),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              if (paidByLabel != null) ...[
                const SizedBox(height: 2),
                Text(
                  paidByLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (sortedSplitEntries.isNotEmpty) ...[
                const Divider(height: 16),
                for (final e in sortedSplitEntries) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3.5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  personById[e.key]?.isSelf == true
                                      ? 'Me'
                                      : (personById[e.key]?.name ?? 'Friend'),
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              _TinyTag(
                                label: personById[e.key]?.isSelf == true
                                    ? 'My Spend'
                                    : (isSelfPayer ? 'Owes You' : 'Share'),
                                color: personById[e.key]?.isSelf == true
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEC4899),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          formatMinor(e.value, spec),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        HyperSectionLabel('RECEIPT ITEMS (${details.receiptItems.length})'),
        if (details.receiptItems.isEmpty)
          HyperGlassCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              'No itemized lines recorded on this receipt.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          HyperGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                for (var i = 0; i < details.receiptItems.length; i++) ...[
                  if (i > 0) const Divider(height: 18),
                  _ReceiptLineTile(
                    item: details.receiptItems[i],
                    accById: accById,
                    personById: personById,
                    spec: spec,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _ReceiptLineTile extends StatelessWidget {
  final ReceiptItem item;
  final Map<String, LedgerAccount> accById;
  final Map<String, Person> personById;
  final CurrencySpec spec;

  const _ReceiptLineTile({
    required this.item,
    required this.accById,
    required this.personById,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categoryName = accById[item.expenseAccountUuid]?.name;
    final assigneeCount = item.assigneePersonUuids.length;
    final perPersonMinor = assigneeCount > 1
        ? (item.lineTotalMinor / assigneeCount).round()
        : null;
    final qtyText = item.qty == item.qty.roundToDouble()
        ? item.qty.toInt().toString()
        : item.qty.toStringAsFixed(1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                item.qty != 1 ? '${item.name} ×$qtyText' : item.name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatMinor(item.lineTotalMinor, spec),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (perPersonMinor != null)
                  Text(
                    '${formatMinor(perPersonMinor, spec)} each',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],
        ),
        if (item.components.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            item.components.join(' · '),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 6),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            if (categoryName != null)
              _TinyTag(
                label: categoryName,
                color: const Color(0xFF6366F1),
              ),
            for (final pid in item.assigneePersonUuids)
              _TinyTag(
                label: personById[pid]?.isSelf == true
                    ? 'Me'
                    : (personById[pid]?.name ?? '?'),
                color: personById[pid]?.isSelf == true
                    ? const Color(0xFF10B981)
                    : const Color(0xFFEC4899),
              ),
          ],
        ),
      ],
    );
  }
}

class _NotificationDetailPage extends StatelessWidget {
  final EntryWithDetails details;
  final List<StagedEvent> notifications;
  final Map<String, LedgerAccount> accById;
  final Map<String, Person> personById;
  final Map<String, LedgerTag> tagById;
  final Map<String, FinancialProvider> providerById;
  final List<CurrencyRecord> currencies;
  final CurrencySpec spec;

  const _NotificationDetailPage({
    required this.details,
    required this.notifications,
    required this.accById,
    required this.personById,
    required this.tagById,
    required this.providerById,
    required this.currencies,
    required this.spec,
  });

  String _formatTimestamp(int epochMillis) {
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMillis);
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final mm = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${shortMonthNames[dt.month - 1]} ${dt.day}, ${dt.year} · $h12:$mm $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
      children: [
        HyperSectionLabel(
          notifications.length == 1
              ? 'CAPTURED NOTIFICATION'
              : 'CAPTURED NOTIFICATIONS (${notifications.length})',
        ),
        for (var i = 0; i < notifications.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Builder(
            builder: (_) {
              final ev = notifications[i];
              final provider = ev.resolvedProviderUuid == null
                  ? null
                  : providerById[ev.resolvedProviderUuid];
              final evSpec = resolveCurrencySpec(
                currencies,
                ev.parsedCurrency ?? spec.code,
              );
              return HyperGlassCard(
                tintColor: const Color(0xFF3B82F6),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: const Color(0xFF3B82F6)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.notifications_active_rounded,
                            size: 18,
                            color: Color(0xFF3B82F6),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                provider?.name ?? ev.androidPackage,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                _formatTimestamp(ev.receivedAt),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (ev.parsedAmountMinor != null)
                          Text(
                            formatMinor(ev.parsedAmountMinor!, evSpec),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _TinyTag(
                          label: ev.androidPackage,
                          color: const Color(0xFF3B82F6),
                        ),
                        _TinyTag(
                          label: ev.status.name.toUpperCase(),
                          color: const Color(0xFF10B981),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    if (ev.rawTitle.trim().isNotEmpty) ...[
                      Text(
                        ev.rawTitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    SelectableText(
                      ev.rawBody,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
        const SizedBox(height: 14),
        const HyperSectionLabel('TRANSACTION DETAILS'),
        _SummaryCard(
          details: details,
          accById: accById,
          personById: personById,
          tagById: tagById,
          spec: spec,
        ),
      ],
    );
  }
}

class _SummaryPage extends StatelessWidget {
  final EntryWithDetails details;
  final Map<String, LedgerAccount> accById;
  final Map<String, Person> personById;
  final Map<String, LedgerTag> tagById;
  final List<CurrencyRecord> currencies;
  final CurrencySpec spec;

  const _SummaryPage({
    required this.details,
    required this.accById,
    required this.personById,
    required this.tagById,
    required this.currencies,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kindColor = entryKindColor(details.entry.kind);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
      children: [
        HyperGlassCard(
          tintColor: kindColor,
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entryKindLabel(details.entry.kind).toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: kindColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatMinor(details.totalDebitMinor, spec),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Text(
                formatHumanDate(details.entry.date),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const HyperSectionLabel('TRANSACTION DETAILS'),
        _SummaryCard(
          details: details,
          accById: accById,
          personById: personById,
          tagById: tagById,
          spec: spec,
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final EntryWithDetails details;
  final Map<String, LedgerAccount> accById;
  final Map<String, Person> personById;
  final Map<String, LedgerTag> tagById;
  final CurrencySpec spec;

  const _SummaryCard({
    required this.details,
    required this.accById,
    required this.personById,
    required this.tagById,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categoryNames = <String>{};
    final accountNames = <String>{};
    final peopleNames = <String>{};
    final tagNames = <String>{};

    for (final p in details.postings) {
      final acc = accById[p.accountUuid];
      if (acc != null) {
        if (acc.nature == AccountNature.expense ||
            acc.nature == AccountNature.income) {
          categoryNames.add(acc.name);
        } else if (!acc.isSystem) {
          accountNames.add(acc.name);
        }
      }
      if (p.personUuid != null) {
        final person = personById[p.personUuid];
        if (person != null) {
          peopleNames.add(person.isSelf ? 'Me' : person.name);
        }
      }
      for (final tid in p.tagUuids) {
        final tag = tagById[tid];
        if (tag != null) tagNames.add(tag.name);
      }
    }

    final rows = <(String, String)>[
      ('Amount', formatMinor(details.totalDebitMinor, spec)),
      ('Date', '${formatHumanDate(details.entry.date)} (${details.entry.date})'),
      if (categoryNames.isNotEmpty) ('Category', categoryNames.join(', ')),
      if (accountNames.isNotEmpty) ('Account', accountNames.join(' → ')),
      if (details.merchantName != null) ('Merchant', details.merchantName!),
      if (peopleNames.isNotEmpty) ('People', peopleNames.join(', ')),
      if (details.entry.memo != null && details.entry.memo!.trim().isNotEmpty)
        ('Memo', details.entry.memo!),
    ];

    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    rows[i].$1,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    rows[i].$2,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (tagNames.isNotEmpty) ...[
            const Divider(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final name in tagNames)
                  _TinyTag(label: name, color: const Color(0xFF6366F1)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MoneyFlowPage extends StatelessWidget {
  final EntryWithDetails details;
  final Map<String, LedgerAccount> accById;
  final Map<String, Person> personById;
  final Map<String, LedgerTag> tagById;
  final List<CurrencyRecord> currencies;
  final CurrencySpec spec;

  const _MoneyFlowPage({
    required this.details,
    required this.accById,
    required this.personById,
    required this.tagById,
    required this.currencies,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalDr =
        details.postings.fold<int>(0, (s, p) => s + p.debitMinor);
    final totalCr =
        details.postings.fold<int>(0, (s, p) => s + p.creditMinor);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
      children: [
        const HyperSectionLabel('DOUBLE-ENTRY MONEY FLOW'),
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
                              accById[p.accountUuid]?.name ?? p.accountUuid,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (p.personUuid != null || p.tagUuids.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Wrap(
                                  spacing: 4,
                                  runSpacing: 4,
                                  children: [
                                    if (p.personUuid != null)
                                      _TinyTag(
                                        label: personById[p.personUuid]?.name ??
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
                            fontFeatures: const [FontFeature.tabularFigures()],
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
                            fontFeatures: const [FontFeature.tabularFigures()],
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
                        fontFeatures: const [FontFeature.tabularFigures()],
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
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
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
