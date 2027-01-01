// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../payslips/payslip_sheets.dart';
import '../receipts/compact_receipts_view.dart';
import '../shared/ui_helpers.dart';
import 'convert_to_installment_sheet.dart';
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

enum _DuplicateLinkChoice { moveOnly, linkAndCancelDuplicate }

class _EntryDetailSheetState extends ConsumerState<_EntryDetailSheet> {
  final PageController _pageCtrl = PageController();
  late String _currentEntryUuid = widget.entryUuid;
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

  static int _entryOutflowMinor(
    EntryWithDetails details,
    Map<String, LedgerAccount> accById,
  ) {
    var outflow = 0;
    for (final p in details.postings) {
      final acc = accById[p.accountUuid];
      if (acc == null) continue;
      if ((acc.nature == AccountNature.asset ||
              acc.nature == AccountNature.liability) &&
          p.creditMinor > 0) {
        outflow += p.creditMinor;
      }
    }
    return outflow > 0 ? outflow : details.totalDebitMinor;
  }

  static int _dateDistanceDays(String isoA, String isoB) {
    final a = DateTime.tryParse(isoA);
    final b = DateTime.tryParse(isoB);
    if (a == null || b == null) return 999;
    return a.difference(b).inDays.abs();
  }

  Future<void> _linkToExistingReceipt({
    required EntryWithDetails details,
    required List<StagedEvent> linkedNotifications,
    required Map<String, LedgerAccount> accById,
    required List<CurrencyRecord> currencies,
    required CurrencySpec spec,
  }) async {
    final actions = ref.read(entryActionsProvider);
    final expAmt = _entryOutflowMinor(details, accById);

    final picked = await showModalBottomSheet<EntryWithDetails>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _ReceiptLinkPickerSheet(
        sourceDetails: details,
        sourceAmountMinor: expAmt,
        accById: accById,
        currencies: currencies,
        onCreateNew: () {
          Navigator.pop(ctx);
          final nav = Navigator.of(context);
          nav.pop();
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => CompactReceiptDetailScreen(
                linkExpenseEntryUuid: details.entry.uuid,
              ),
            ),
          );
        },
      ),
    );
    if (picked == null || !mounted) return;

    final receiptTitle =
        picked.entry.memo ?? picked.merchantName ?? 'Split Receipt';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Link to this Split Receipt?'),
        content: Text(
          linkedNotifications.isNotEmpty
              ? 'Moves ${linkedNotifications.length == 1 ? 'the captured notification' : 'all ${linkedNotifications.length} captured notifications'} onto "$receiptTitle" and cancels this duplicate ${formatMinor(expAmt, spec)} expense so your wallet & Daily Spending stay accurate.'
              : 'Cancels this duplicate ${formatMinor(expAmt, spec)} expense and opens "$receiptTitle" so your wallet & Daily Spending stay accurate.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Link & Merge'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await actions.mergeDuplicateEntryInto(
      duplicateEntryUuid: details.entry.uuid,
      targetEntryUuid: picked.entry.uuid,
    );
    if (!mounted) return;

    setState(() {
      _currentEntryUuid = picked.entry.uuid;
      _pageIndex = 0;
    });
    if (_pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(0);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Linked with "$receiptTitle"'),
      ),
    );
  }

  Future<void> _linkNotification({
    required EntryWithDetails details,
    required Map<String, LedgerAccount> accById,
    required Map<String, FinancialProvider> providerById,
    required List<CurrencyRecord> currencies,
    required CurrencySpec spec,
  }) async {
    final actions = ref.read(entryActionsProvider);
    final entryAmt = _entryOutflowMinor(details, accById);

    final selection = await showModalBottomSheet<
        ({StagedEvent event, EntryWithDetails? linkedEntry})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _NotificationLinkPickerSheet(
        targetDetails: details,
        targetAmountMinor: entryAmt,
        providerById: providerById,
        accById: accById,
        currencies: currencies,
        fallbackSpec: spec,
      ),
    );
    if (selection == null || !mounted) return;
    final picked = selection.event;
    var otherEntry = selection.linkedEntry;
    if (otherEntry == null && picked.linkedEntryUuid != null) {
      otherEntry = await actions.loadEntryDetails(picked.linkedEntryUuid!);
      if (!mounted) return;
    }

    final hasActiveOther = otherEntry != null &&
        otherEntry.entry.status == EntryStatus.posted &&
        otherEntry.entry.reversedEntryUuid == null &&
        otherEntry.entry.uuid != details.entry.uuid;

    if (hasActiveOther) {
      final activeOther = otherEntry;
      final otherAmt = _entryOutflowMinor(activeOther, accById);
      final otherCcy =
          activeOther.postings.firstOrNull?.currencyCode ?? spec.code;
      final otherSpec = resolveCurrencySpec(currencies, otherCcy);
      final otherTitle = activeOther.entry.memo ??
          activeOther.merchantName ??
          entryKindLabel(activeOther.entry.kind);

      final choice = await showDialog<_DuplicateLinkChoice>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: const Text('Link notification & cancel duplicate?'),
          content: Text(
            'This notification is currently linked to ${entryKindLabel(activeOther.entry.kind)} "$otherTitle" (${formatMinor(otherAmt, otherSpec)}).\n\nCancel that duplicate entry so your wallet & Daily Spending aren\'t double-counted?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.pop(dCtx, _DuplicateLinkChoice.moveOnly),
              child: const Text('Move Alert Only'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dCtx,
                _DuplicateLinkChoice.linkAndCancelDuplicate,
              ),
              child: const Text('Link & Cancel Duplicate'),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;

      if (choice == _DuplicateLinkChoice.linkAndCancelDuplicate) {
        await actions.mergeDuplicateEntryInto(
          duplicateEntryUuid: activeOther.entry.uuid,
          targetEntryUuid: details.entry.uuid,
        );
      } else {
        await actions.linkStagedEventToEntry(
          stagedEventUuid: picked.uuid,
          targetEntryUuid: details.entry.uuid,
        );
      }
    } else {
      await actions.linkStagedEventToEntry(
        stagedEventUuid: picked.uuid,
        targetEntryUuid: details.entry.uuid,
      );
    }

    if (!mounted) return;
    final hasReceipt = details.receiptItems.isNotEmpty ||
        details.entry.kind == EntryKind.receipt;
    final targetIdx = hasReceipt ? 1 : 0;
    setState(() => _pageIndex = targetIdx);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pageCtrl.hasClients) {
        _pageCtrl.animateToPage(
          targetIdx,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Notification linked to this transaction'),
      ),
    );
  }

  Future<void> _unlinkNotification(StagedEvent event) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Unlink this notification?'),
        content: const Text(
          'The notification will be moved back to Pending Alerts so you can link it elsewhere or ignore it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Keep Linked'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(entryActionsProvider).unlinkStagedEvent(event.uuid);
    if (!mounted) return;
    setState(() => _pageIndex = 0);
    if (_pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(0);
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
    final detailAsync = ref.watch(entryDetailsProvider(_currentEntryUuid));
    final linkedNotifications = ref
            .watch(stagedEventsForEntryProvider(_currentEntryUuid))
            .asData
            ?.value ??
        const <StagedEvent>[];
    final allStagedEvents =
        ref.watch(stagedEventsProvider(null)).asData?.value ??
            const <StagedEvent>[];
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final allPayslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final linkedPayslip = allPayslips
        .where((p) => p.linkedEntryUuid == _currentEntryUuid)
        .firstOrNull;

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
                          () {
                            if (!canModify) return const SizedBox.shrink();
                            LedgerAccount? mismatchedWallet;
                            String? postedCcy;
                            for (final p in details.postings) {
                              final acc = accById[p.accountUuid];
                              if (acc == null || acc.isSystem) continue;
                              if (acc.nature == AccountNature.asset ||
                                  acc.nature == AccountNature.liability) {
                                if (p.currencyCode.toUpperCase() !=
                                    acc.currencyCode.toUpperCase()) {
                                  mismatchedWallet = acc;
                                  postedCcy = p.currencyCode.toUpperCase();
                                  break;
                                }
                              }
                            }
                            if (mismatchedWallet == null || postedCcy == null) {
                              return const SizedBox.shrink();
                            }
                            final targetCcy =
                                mismatchedWallet.currencyCode.toUpperCase();
                            return Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFF59E0B)
                                        .withValues(alpha: 0.40),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.currency_exchange_rounded,
                                      size: 18,
                                      color: Color(0xFFF59E0B),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Posted in $postedCcy on a $targetCcy account (${mismatchedWallet.name}). Excluded from $targetCcy balances & reports — tap Edit & Replace to convert to $targetCcy.',
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }(),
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
                          onUnlinkNotification:
                              canModify ? _unlinkNotification : null,
                          onLinkAnotherNotification: canModify &&
                                  (capabilities.supportsNotificationCapture ||
                                      allStagedEvents.length >
                                          linkedNotifications.length)
                              ? () => _linkNotification(
                                    details: details,
                                    accById: accById,
                                    providerById: providerById,
                                    currencies: currencies,
                                    spec: spec,
                                  )
                              : null,
                        ),
                      _DetailTabKind.summary => _SummaryPage(
                          details: details,
                          accById: accById,
                          personById: personById,
                          tagById: tagById,
                          currencies: currencies,
                          spec: spec,
                          onLinkNotification: canModify &&
                                  entry.kind == EntryKind.expense &&
                                  (capabilities.supportsNotificationCapture ||
                                      allStagedEvents.isNotEmpty)
                              ? () => _linkNotification(
                                    details: details,
                                    accById: accById,
                                    providerById: providerById,
                                    currencies: currencies,
                                    spec: spec,
                                  )
                              : null,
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
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonalIcon(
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
                                        builder: (_) =>
                                            CompactReceiptDetailScreen(
                                          linkExpenseEntryUuid: entry.uuid,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  icon: const Icon(
                                    Icons.receipt_long_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Link Receipt'),
                                  onPressed: () => _linkToExistingReceipt(
                                    details: details,
                                    linkedNotifications: linkedNotifications,
                                    accById: accById,
                                    currencies: currencies,
                                    spec: spec,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ] else if (entry.kind == EntryKind.income) ...[
                          () {
                            if (linkedPayslip != null) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: FilledButton.tonalIcon(
                                  icon: Icon(
                                    linkedPayslip.isPending
                                        ? Icons.playlist_add_check_rounded
                                        : Icons.payments_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    linkedPayslip.isPending
                                        ? 'Add Payslip Breakdown'
                                        : 'View Payslip',
                                  ),
                                  onPressed: () {
                                    final nav = Navigator.of(context);
                                    nav.pop();
                                    if (linkedPayslip.isPending) {
                                      showPayslipEditorSheet(
                                        nav.context,
                                        ref,
                                        existing: linkedPayslip,
                                      );
                                    } else {
                                      showPayslipDetailSheet(
                                        nav.context,
                                        ref,
                                        payslip: linkedPayslip,
                                      );
                                    }
                                  },
                                ),
                              );
                            }

                            final depPosting = details.postings
                                .where((p) {
                                  final acc = accById[p.accountUuid];
                                  return p.debitMinor > 0 &&
                                      acc != null &&
                                      !acc.isSystem &&
                                      acc.nature == AccountNature.asset;
                                })
                                .firstOrNull;
                            if (depPosting == null) {
                              return const SizedBox.shrink();
                            }

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.tonalIcon(
                                      icon: const Icon(
                                        Icons.playlist_add_check_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Attach Payslip'),
                                      onPressed: () {
                                        final nav = Navigator.of(context);
                                        nav.pop();
                                        showPayslipEditorSheet(
                                          nav.context,
                                          ref,
                                          linkExistingEntryUuid: entry.uuid,
                                          prefillPaydayDate: entry.date,
                                          prefillDepositAccountUuid:
                                              depPosting.accountUuid,
                                          prefillNetPayMinor:
                                              depPosting.debitMinor,
                                          prefillCurrencyCode:
                                              depPosting.currencyCode,
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(
                                        Icons.hourglass_top_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Mark Pending'),
                                      onPressed: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        final latestEmp = allPayslips
                                            .where((p) => p.employerName != null)
                                            .firstOrNull
                                            ?.employerName;
                                        await ref
                                            .read(entryActionsProvider)
                                            .markIncomeAsPendingPayslip(
                                              paydayDate: entry.date,
                                              depositAccountUuid:
                                                  depPosting.accountUuid,
                                              netPayMinor:
                                                  depPosting.debitMinor,
                                              currencyCode:
                                                  depPosting.currencyCode,
                                              employerName: latestEmp,
                                              existingEntryUuid: entry.uuid,
                                            );
                                        if (!context.mounted) return;
                                        messenger.showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Added to Pending Payslips',
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }(),
                        ] else if (linkedNotifications.isEmpty &&
                            (capabilities.supportsNotificationCapture ||
                                allStagedEvents.isNotEmpty)) ...[
                          FilledButton.tonalIcon(
                            icon: const Icon(
                              Icons.notifications_active_rounded,
                              size: 18,
                            ),
                            label: const Text('Link Notification'),
                            onPressed: () => _linkNotification(
                              details: details,
                              accById: accById,
                              providerById: providerById,
                              currencies: currencies,
                              spec: spec,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (entry.kind == EntryKind.expense ||
                            entry.kind == EntryKind.transfer ||
                            entry.kind == EntryKind.refund ||
                            (entry.kind == EntryKind.income &&
                                !EntryActions.isMultiLineIncomeEntry(
                                  details,
                                  accById,
                                ))) ...[
                          () {
                            void openLogAgain() {
                              final mode = switch (entry.kind) {
                                EntryKind.income => ManualEntryMode.income,
                                EntryKind.transfer => ManualEntryMode.transfer,
                                EntryKind.refund => ManualEntryMode.refund,
                                _ => ManualEntryMode.expense,
                              };
                              final nav = Navigator.of(context);
                              nav.pop();
                              showEntryComposerSheet(
                                nav.context,
                                ref,
                                initialMode: mode,
                                initialDetails: details,
                                initialMemo: entry.memo,
                                initialDate: todayIsoDate(),
                              );
                            }

                            void openRecordRefund() {
                              final baseLabel =
                                  (entry.memo ?? details.merchantName ?? '')
                                      .trim();
                              final refundMemo = baseLabel.isEmpty
                                  ? 'Refund'
                                  : (baseLabel
                                          .toLowerCase()
                                          .startsWith('refund')
                                      ? baseLabel
                                      : 'Refund · $baseLabel');
                              final nav = Navigator.of(context);
                              nav.pop();
                              showEntryComposerSheet(
                                nav.context,
                                ref,
                                initialMode: ManualEntryMode.refund,
                                initialDetails: details,
                                initialMemo: refundMemo,
                                initialDate: todayIsoDate(),
                              );
                            }

                            if (entry.kind == EntryKind.expense) {
                              final liabCreditPosting = details.postings
                                  .where(
                                    (p) =>
                                        p.creditMinor > 0 &&
                                        accById[p.accountUuid]?.nature ==
                                            AccountNature.liability,
                                  )
                                  .firstOrNull;
                              final liabAccount = liabCreditPosting != null
                                  ? accById[liabCreditPosting.accountUuid]
                                  : null;
                              final expDebitPosting = details.postings
                                  .where(
                                    (p) =>
                                        p.debitMinor > 0 &&
                                        accById[p.accountUuid]?.nature ==
                                            AccountNature.expense,
                                  )
                                  .firstOrNull;

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.tonalIcon(
                                          icon: const Icon(
                                            Icons.repeat_rounded,
                                            size: 18,
                                          ),
                                          label: const Text('Log Again'),
                                          onPressed: openLogAgain,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: FilledButton.tonalIcon(
                                          style: FilledButton.styleFrom(
                                            foregroundColor:
                                                const Color(0xFF06B6D4),
                                            backgroundColor:
                                                const Color(0xFF06B6D4)
                                                    .withValues(alpha: 0.14),
                                          ),
                                          icon: const Icon(
                                            Icons.replay_rounded,
                                            size: 18,
                                          ),
                                          label: const Text('Record Refund'),
                                          onPressed: openRecordRefund,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (liabAccount != null &&
                                      liabCreditPosting!.creditMinor > 0) ...[
                                    const SizedBox(height: 8),
                                    FilledButton.tonalIcon(
                                      style: FilledButton.styleFrom(
                                        foregroundColor: ReportLensColors
                                            .cardAndLoanPayments,
                                        backgroundColor: ReportLensColors
                                            .cardAndLoanPayments
                                            .withValues(alpha: 0.14),
                                      ),
                                      icon: const Icon(
                                        Icons.calendar_month_rounded,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Convert to Installment',
                                      ),
                                      onPressed: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        final created =
                                            await showConvertToInstallmentSheet(
                                          context,
                                          details: details,
                                          liabilityAccount: liabAccount,
                                          principalMinor:
                                              liabCreditPosting.creditMinor,
                                          expenseCategoryAccountUuid:
                                              expDebitPosting?.accountUuid,
                                        );
                                        if (created == true &&
                                            context.mounted) {
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Installment plan created for ${liabAccount.name}.',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  ],
                                ],
                              );
                            }
                            return FilledButton.tonalIcon(
                              icon: const Icon(Icons.replay_rounded, size: 18),
                              label: const Text('Log Again (Today)'),
                              onPressed: openLogAgain,
                            );
                          }(),
                          const SizedBox(height: 10),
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
                                  final linkedDueCount = (ref
                                              .read(
                                                allScheduleOccurrencesProvider,
                                              )
                                              .asData
                                              ?.value ??
                                          const [])
                                      .where(
                                        (o) => o.linkedEntryUuid == entry.uuid,
                                      )
                                      .length;
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (dCtx) => AlertDialog(
                                      title: const Text(
                                        'Cancel this transaction?',
                                      ),
                                      content: Text(
                                        CreditReconciliationTheme
                                            .voidTransactionDialogBody(
                                          linkedDueCount: linkedDueCount,
                                        ),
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
                                        .read(entryActionsProvider)
                                        .voidEntry(entry.uuid);
                                    if (context.mounted) Navigator.pop(context);
                                  }
                                },
                              ),
                            ),
                            if (entry.kind == EntryKind.receipt &&
                                details.postings.any(
                                  (p) =>
                                      p.debitMinor > 0 &&
                                      accById[p.accountUuid]?.nature ==
                                          AccountNature.expense &&
                                      accById[p.accountUuid]?.taxTag ==
                                          TaxTag.none,
                                )) ...[
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: 'Record Refund',
                                style: IconButton.styleFrom(
                                  foregroundColor: const Color(0xFF06B6D4),
                                  backgroundColor: const Color(0xFF06B6D4)
                                      .withValues(alpha: 0.14),
                                ),
                                icon: const Icon(
                                  Icons.replay_rounded,
                                  size: 20,
                                ),
                                onPressed: () {
                                  final baseLabel =
                                      (entry.memo ?? details.merchantName ?? '')
                                          .trim();
                                  final refundMemo = baseLabel.isEmpty
                                      ? 'Refund'
                                      : (baseLabel
                                              .toLowerCase()
                                              .startsWith('refund')
                                          ? baseLabel
                                          : 'Refund · $baseLabel');
                                  final nav = Navigator.of(context);
                                  nav.pop();
                                  showEntryComposerSheet(
                                    nav.context,
                                    ref,
                                    initialMode: ManualEntryMode.refund,
                                    initialDetails: details,
                                    initialMemo: refundMemo,
                                    initialDate: todayIsoDate(),
                                  );
                                },
                              ),
                            ],
                            const SizedBox(width: 8),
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
                                    if (widget.onEditReceipt != null &&
                                        _currentEntryUuid == widget.entryUuid) {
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
                                        EntryActions.isMultiLineIncomeEntry(
                                          details,
                                          accById,
                                        )
                                            ? ManualEntryMode.payslip
                                            : ManualEntryMode.income,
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
  final ValueChanged<StagedEvent>? onUnlinkNotification;
  final VoidCallback? onLinkAnotherNotification;

  const _NotificationDetailPage({
    required this.details,
    required this.notifications,
    required this.accById,
    required this.personById,
    required this.tagById,
    required this.providerById,
    required this.currencies,
    required this.spec,
    this.onUnlinkNotification,
    this.onLinkAnotherNotification,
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
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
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
                        ),
                        if (onUnlinkNotification != null)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: theme.colorScheme.error,
                            ),
                            onPressed: () => onUnlinkNotification!(ev),
                            icon: const Icon(Icons.link_off_rounded, size: 15),
                            label: const Text('Unlink'),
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
        if (onLinkAnotherNotification != null) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onLinkAnotherNotification,
              icon: const Icon(Icons.add_link_rounded, size: 18),
              label: const Text('Link Another Notification'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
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
  final VoidCallback? onLinkNotification;

  const _SummaryPage({
    required this.details,
    required this.accById,
    required this.personById,
    required this.tagById,
    required this.currencies,
    required this.spec,
    this.onLinkNotification,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kindColor = entryDisplayColor(details, accById);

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
                    entryDisplayLabel(details, accById).toUpperCase(),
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
        if (onLinkNotification != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onLinkNotification,
            icon: const Icon(Icons.notifications_active_rounded, size: 17),
            label: const Text('Link Notification'),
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

    final expDebits = details.postings
        .where(
          (p) =>
              p.debitMinor > 0 &&
              accById[p.accountUuid]?.nature == AccountNature.expense,
        )
        .toList();
    final transferToPosting = details.entry.kind == EntryKind.transfer
        ? details.postings
            .where(
              (p) =>
                  p.debitMinor > 0 &&
                  (accById[p.accountUuid]?.nature == AccountNature.asset ||
                      accById[p.accountUuid]?.nature ==
                          AccountNature.liability),
            )
            .firstOrNull
        : null;

    final amountRows = <(String, String)>[];
    if (details.entry.kind == EntryKind.transfer &&
        transferToPosting != null &&
        expDebits.isNotEmpty) {
      final feeMinor = expDebits.fold<int>(0, (s, p) => s + p.debitMinor);
      final feeCats = expDebits
          .map((p) => accById[p.accountUuid]?.name)
          .whereType<String>()
          .toSet()
          .join(', ');
      amountRows.addAll([
        ('Transfer Amount', formatMinor(transferToPosting.debitMinor, spec)),
        (
          'Transaction Fee',
          feeCats.isNotEmpty
              ? '${formatMinor(feeMinor, spec)} ($feeCats)'
              : formatMinor(feeMinor, spec),
        ),
        ('Total Deducted', formatMinor(details.totalDebitMinor, spec)),
      ]);
    } else if (details.entry.kind == EntryKind.expense &&
        expDebits.length >= 2) {
      final feePostings = expDebits.skip(1).toList();
      final feeMinor = feePostings.fold<int>(0, (s, p) => s + p.debitMinor);
      final feeCats = feePostings
          .map((p) => accById[p.accountUuid]?.name)
          .whereType<String>()
          .toSet()
          .join(', ');
      amountRows.addAll([
        ('Amount', formatMinor(expDebits.first.debitMinor, spec)),
        (
          'Transaction Fee',
          feeCats.isNotEmpty
              ? '${formatMinor(feeMinor, spec)} ($feeCats)'
              : formatMinor(feeMinor, spec),
        ),
        ('Total Paid', formatMinor(details.totalDebitMinor, spec)),
      ]);
    } else {
      amountRows.add(('Amount', formatMinor(details.totalDebitMinor, spec)));
    }

    final rows = <(String, String)>[
      ...amountRows,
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

class _ReceiptLinkPickerSheet extends ConsumerWidget {
  final EntryWithDetails sourceDetails;
  final int sourceAmountMinor;
  final Map<String, LedgerAccount> accById;
  final List<CurrencyRecord> currencies;
  final VoidCallback onCreateNew;

  const _ReceiptLinkPickerSheet({
    required this.sourceDetails,
    required this.sourceAmountMinor,
    required this.accById,
    required this.currencies,
    required this.onCreateNew,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final receiptsAsync = ref.watch(
      activityFeedProvider(const ActivityFilter(kind: EntryKind.receipt)),
    );
    final allStaged =
        ref.watch(stagedEventsProvider(null)).asData?.value ?? const [];
    final linkedCountsByEntry = <String, int>{};
    for (final ev in allStaged) {
      final target = ev.linkedEntryUuid;
      if (target != null) {
        linkedCountsByEntry[target] = (linkedCountsByEntry[target] ?? 0) + 1;
      }
    }

    final receipts = (receiptsAsync.asData?.value ?? const <EntryWithDetails>[])
        .where(
          (r) =>
              r.entry.status == EntryStatus.posted &&
              r.entry.reversedEntryUuid == null &&
              r.entry.uuid != sourceDetails.entry.uuid,
        )
        .toList()
      ..sort((a, b) {
        final aDate = _EntryDetailSheetState._dateDistanceDays(
          a.entry.date,
          sourceDetails.entry.date,
        );
        final bDate = _EntryDetailSheetState._dateDistanceDays(
          b.entry.date,
          sourceDetails.entry.date,
        );
        final aDiff =
            (_EntryDetailSheetState._entryOutflowMinor(a, accById) -
                    sourceAmountMinor)
                .abs();
        final bDiff =
            (_EntryDetailSheetState._entryOutflowMinor(b, accById) -
                    sourceAmountMinor)
                .abs();
        final aClose = aDate <= 7 ? 0 : 1;
        final bClose = bDate <= 7 ? 0 : 1;
        if (aClose != bClose) return aClose.compareTo(bClose);
        final byAmt = aDiff.compareTo(bDiff);
        if (byAmt != 0) return byAmt;
        return aDate.compareTo(bDate);
      });

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.42,
      maxChildSize: 0.92,
      builder: (ctx, ctrl) => ListView(
        controller: ctrl,
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          const HyperSheetHandle(),
          Text(
            'Link to Existing Split Receipt',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose the split receipt that matches this expense. Any captured notifications will move onto the receipt and this duplicate expense will be cancelled.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          if (receiptsAsync.isLoading && receipts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (receipts.isEmpty)
            HyperGlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Icon(
                    Icons.receipt_long_rounded,
                    size: 36,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'No Split Receipts Yet',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Create a new split receipt to itemize this bill while keeping the notification attached.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: onCreateNew,
                    icon: const Icon(Icons.call_split_rounded, size: 18),
                    label: const Text('Create New Split Receipt'),
                  ),
                ],
              ),
            )
          else ...[
            for (final r in receipts) ...[
              Builder(
                builder: (_) {
                  final amt = _EntryDetailSheetState._entryOutflowMinor(
                    r,
                    accById,
                  );
                  final ccy = r.postings.firstOrNull?.currencyCode ?? 'PHP';
                  final rSpec = resolveCurrencySpec(currencies, ccy);
                  final notifCount = linkedCountsByEntry[r.entry.uuid] ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: HyperGlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: () => Navigator.pop(ctx, r),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: const Color(0xFFF97316)
                                .withValues(alpha: 0.16),
                            foregroundColor: const Color(0xFFF97316),
                            child: const Icon(
                              Icons.receipt_long_rounded,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.entry.memo ??
                                      r.merchantName ??
                                      'Split Receipt',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${formatHumanDate(r.entry.date)} · ${r.receiptItems.length} item(s)',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    if (notifCount > 0)
                                      _TinyTag(
                                        label: notifCount == 1
                                            ? '1 alert'
                                            : '$notifCount alerts',
                                        color: const Color(0xFF3B82F6),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formatMinor(amt, rSpec),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: onCreateNew,
              icon: const Icon(Icons.call_split_rounded, size: 18),
              label: const Text('Or Create a New Split Receipt'),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotificationLinkPickerSheet extends ConsumerWidget {
  final EntryWithDetails targetDetails;
  final int targetAmountMinor;
  final Map<String, FinancialProvider> providerById;
  final Map<String, LedgerAccount> accById;
  final List<CurrencyRecord> currencies;
  final CurrencySpec fallbackSpec;

  const _NotificationLinkPickerSheet({
    required this.targetDetails,
    required this.targetAmountMinor,
    required this.providerById,
    required this.accById,
    required this.currencies,
    required this.fallbackSpec,
  });

  String _formatTs(int epochMillis) {
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMillis);
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final mm = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${shortMonthNames[dt.month - 1]} ${dt.day} · $h12:$mm $ampm';
  }

  Widget _buildEventCard(
    BuildContext ctx,
    ThemeData theme,
    StagedEvent ev,
    Map<String, EntryWithDetails> linkedEntriesByUuid,
  ) {
    final provider = ev.resolvedProviderUuid == null
        ? null
        : providerById[ev.resolvedProviderUuid];
    final evSpec = resolveCurrencySpec(
      currencies,
      ev.parsedCurrency ?? fallbackSpec.code,
    );
    final linkedEntry = ev.linkedEntryUuid == null
        ? null
        : linkedEntriesByUuid[ev.linkedEntryUuid!];
    final hasActiveLinked = linkedEntry != null &&
        linkedEntry.entry.status == EntryStatus.posted &&
        linkedEntry.entry.reversedEntryUuid == null;
    final statusColor = switch (ev.status) {
      StagedEventStatus.pending => const Color(0xFFF59E0B),
      StagedEventStatus.confirmed => const Color(0xFF10B981),
      StagedEventStatus.ignored => theme.colorScheme.outline,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HyperGlassCard(
        padding: const EdgeInsets.all(12),
        onTap: () => Navigator.pop(
          ctx,
          (event: ev, linkedEntry: linkedEntry),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    provider?.name ??
                        (ev.rawTitle.trim().isNotEmpty
                            ? ev.rawTitle
                            : ev.androidPackage),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 8),
                if (ev.parsedAmountMinor != null)
                  Text(
                    formatMinor(ev.parsedAmountMinor!, evSpec),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              ev.rawBody,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _TinyTag(
                  label: ev.status.name.toUpperCase(),
                  color: statusColor,
                ),
                Text(
                  _formatTs(ev.receivedAt),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (hasActiveLinked)
                  _TinyTag(
                    label:
                        'Linked to ${entryKindLabel(linkedEntry.entry.kind)} · ${linkedEntry.entry.memo ?? linkedEntry.merchantName ?? 'Transaction'}',
                    color: const Color(0xFF3B82F6),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final eventsAsync = ref.watch(stagedEventsProvider(null));
    final allFeed = ref
            .watch(activityFeedProvider(const ActivityFilter()))
            .asData
            ?.value ??
        const <EntryWithDetails>[];
    final linkedEntriesByUuid = {
      for (final e in allFeed) e.entry.uuid: e,
    };

    final allEvents = (eventsAsync.asData?.value ?? const <StagedEvent>[])
        .where((e) => e.linkedEntryUuid != targetDetails.entry.uuid)
        .toList();
    final entryDate = DateTime.tryParse(targetDetails.entry.date);

    int sortEvents(StagedEvent a, StagedEvent b) {
      final aDiff = a.parsedAmountMinor == null
          ? 999999999
          : (a.parsedAmountMinor! - targetAmountMinor).abs();
      final bDiff = b.parsedAmountMinor == null
          ? 999999999
          : (b.parsedAmountMinor! - targetAmountMinor).abs();
      final aDays = entryDate == null
          ? 0
          : DateTime.fromMillisecondsSinceEpoch(a.receivedAt)
              .difference(entryDate)
              .inDays
              .abs();
      final bDays = entryDate == null
          ? 0
          : DateTime.fromMillisecondsSinceEpoch(b.receivedAt)
              .difference(entryDate)
              .inDays
              .abs();
      final aClose = aDays <= 7 ? 0 : 1;
      final bClose = bDays <= 7 ? 0 : 1;
      if (aClose != bClose) return aClose.compareTo(bClose);
      final byAmt = aDiff.compareTo(bDiff);
      if (byAmt != 0) return byAmt;
      return b.receivedAt.compareTo(a.receivedAt);
    }

    final pending = allEvents
        .where((e) => e.status == StagedEventStatus.pending)
        .toList()
      ..sort(sortEvents);
    final confirmed = allEvents
        .where((e) => e.status == StagedEventStatus.confirmed)
        .toList()
      ..sort(sortEvents);
    final ignored = allEvents
        .where((e) => e.status == StagedEventStatus.ignored)
        .toList()
      ..sort(sortEvents);

    final isEmpty = pending.isEmpty && confirmed.isEmpty && ignored.isEmpty;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (ctx, ctrl) => ListView(
        controller: ctrl,
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          const HyperSheetHandle(),
          Text(
            'Link Captured Notification',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Attach a captured bank or e-wallet alert to this transaction. If it was already logged as a separate expense, you can cancel the duplicate automatically.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          if (eventsAsync.isLoading && isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (isEmpty)
            HyperGlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 36,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'No Captured Notifications Available',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Scan your status bar from Home or Captured Alerts to import bank & e-wallet notifications.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            if (pending.isNotEmpty) ...[
              HyperSectionLabel('PENDING ALERTS (${pending.length})'),
              for (final ev in pending)
                _buildEventCard(ctx, theme, ev, linkedEntriesByUuid),
              const SizedBox(height: 8),
            ],
            if (confirmed.isNotEmpty) ...[
              HyperSectionLabel('LOGGED ALERTS (${confirmed.length})'),
              for (final ev in confirmed)
                _buildEventCard(ctx, theme, ev, linkedEntriesByUuid),
              const SizedBox(height: 8),
            ],
            if (ignored.isNotEmpty) ...[
              HyperSectionLabel('IGNORED ALERTS (${ignored.length})'),
              for (final ev in ignored.take(15))
                _buildEventCard(ctx, theme, ev, linkedEntriesByUuid),
            ],
          ],
        ],
      ),
    );
  }
}
