// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/compact_ledger_view.dart';
import '../ledger/entry_detail_sheet.dart';
import '../manage/compact_notifications_screen.dart';
import '../receipts/compact_receipts_view.dart';
import '../shared/ui_helpers.dart';

enum _IntakeSection { receipts, recent, alerts }

enum _RecentFilter { all, expenses, income, transfers }

/// Opens the camera/gallery picker and launches receipt OCR scanning, then
/// navigates to [CompactReceiptDetailScreen] prefilled with the parsed items.
Future<void> showReceiptScanSourceSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final choice = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const HyperSheetHandle(),
          ListTile(
            leading: const Icon(Icons.camera_alt_rounded),
            title: const Text('Take Photo'),
            onTap: () => Navigator.pop(ctx, true),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded),
            title: const Text('Choose from Gallery'),
            onTap: () => Navigator.pop(ctx, false),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final ocr = ref.read(ocrBridgeProvider);
    final status = await ocr.checkEngineStatus();
    if (!status.canScan) {
      final hint = status.aiCore == AiCoreAvailability.downloadable
          ? 'Download On-Device AI Core or add a Gemini API key in Manage → Settings → AI Engine.'
          : 'Enable On-Device AI Core or add a Gemini API key in Manage → Settings → AI Engine.';
      messenger.showSnackBar(SnackBar(content: Text(hint)));
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Scanning receipt...'),
          duration: Duration(seconds: 20),
        ),
      );
    final parsed = await ocr.scanReceipt(
      fromCamera: choice,
      onProgress: (msg) {
        if (!context.mounted) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(msg),
              duration: const Duration(seconds: 20),
            ),
          );
      },
    );
    messenger.hideCurrentSnackBar();
    if (parsed == null || !context.mounted) return;
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => CompactReceiptDetailScreen(prefilledOcr: parsed),
      ),
    );
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Scan failed: $e')));
  }
}

/// Compact Transactions Tab (Tab 2):
/// Focused feed of **Split Receipts**, **Recent** activity, and **Captured
/// Alerts** (on `auto` flavor). New transactions are added via the page-aware
/// floating action button.
class CompactTransactionsView extends ConsumerStatefulWidget {
  const CompactTransactionsView({super.key});

  @override
  ConsumerState<CompactTransactionsView> createState() =>
      _CompactTransactionsViewState();
}

class _CompactTransactionsViewState
    extends ConsumerState<CompactTransactionsView> {
  _IntakeSection _section = _IntakeSection.receipts;
  bool _splitOnly = false;
  _RecentFilter _recentFilter = _RecentFilter.all;
  bool _scanningAlerts = false;

  bool _isSplitReceipt(EntryWithDetails r, Map<String, Person> personById) {
    for (final item in r.receiptItems) {
      for (final id in item.assigneePersonUuids) {
        if (personById[id]?.isSelf == false) return true;
      }
    }
    for (final p in r.postings) {
      final id = p.personUuid;
      if (id != null && personById[id]?.isSelf == false) return true;
    }
    return false;
  }

  Future<void> _scanStatusBar() async {
    if (_scanningAlerts) return;
    setState(() => _scanningAlerts = true);
    try {
      final bridge = ref.read(notificationCaptureBridgeProvider);
      final found = await bridge.scanStatusBarNow();
      if (!mounted) return;
      final msg = found > 0
          ? 'Found $found new notification(s)'
          : 'No new notifications found in status bar';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _scanningAlerts = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final personById = {for (final p in people) p.uuid: p};

    final receipts = ref
            .watch(
              activityFeedProvider(
                const ActivityFilter(kind: EntryKind.receipt),
              ),
            )
            .asData
            ?.value ??
        const [];
    final recentFeed = ref
            .watch(activityFeedProvider(const ActivityFilter()))
            .asData
            ?.value ??
        const [];
    final pendingAlerts = ref
            .watch(stagedEventsProvider(StagedEventStatus.pending))
            .asData
            ?.value ??
        const [];

    final effectiveSection = (!capabilities.supportsNotificationCapture &&
            _section == _IntakeSection.alerts)
        ? _IntakeSection.receipts
        : _section;

    return HyperAmbientCanvas(
      child: CustomScrollView(
        slivers: [
          HyperSliverAppBar(
            title: 'Transactions',
            automaticallyImplyLeading: false,
            actions: [
              if (capabilities.supportsGeminiOcr)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.document_scanner_rounded, size: 20),
                    tooltip: 'Scan Receipt',
                    onPressed: () => showReceiptScanSourceSheet(context, ref),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.search_rounded, size: 20),
                  tooltip: 'Search All Activities',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactActivitiesScreen(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              16,
              4,
              16,
              HyperTokens.floatingNavClearance,
            ),
            sliver: SliverList.list(
              children: [
                HyperSegmentedControl<_IntakeSection>(
                  selected: effectiveSection,
                  onChanged: (v) => setState(() => _section = v),
                  segments: [
                    const HyperSegment(
                      value: _IntakeSection.receipts,
                      label: 'Receipts',
                    ),
                    const HyperSegment(
                      value: _IntakeSection.recent,
                      label: 'Recent',
                    ),
                    if (capabilities.supportsNotificationCapture)
                      HyperSegment(
                        value: _IntakeSection.alerts,
                        label: pendingAlerts.isNotEmpty
                            ? 'Alerts (${pendingAlerts.length})'
                            : 'Alerts',
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                switch (effectiveSection) {
                  _IntakeSection.receipts => _buildReceiptsList(
                      context,
                      theme,
                      receipts,
                      currencies,
                      personById,
                    ),
                  _IntakeSection.recent => _buildRecentList(
                      context,
                      theme,
                      recentFeed,
                      currencies,
                    ),
                  _IntakeSection.alerts => _buildAlertsList(
                      context,
                      theme,
                      pendingAlerts,
                      currencies,
                    ),
                },
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReceiptsList(
    BuildContext context,
    ThemeData theme,
    List<EntryWithDetails> receipts,
    List<CurrencyRecord> currencies,
    Map<String, Person> personById,
  ) {
    if (receipts.isEmpty) {
      return HyperGlassCard(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_rounded,
              size: 38,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 10),
            Text(
              'No Receipts Yet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Scan or itemize receipts, or split group meals item by item to track who owes what.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CompactReceiptDetailScreen(),
                ),
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Receipt'),
            ),
          ],
        ),
      );
    }

    final splitReceipts = receipts
        .where((r) => _isSplitReceipt(r, personById))
        .toList(growable: false);
    final visibleReceipts = _splitOnly ? splitReceipts : receipts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text('All (${receipts.length})'),
              selected: !_splitOnly,
              visualDensity: VisualDensity.compact,
              onSelected: (sel) {
                if (sel) setState(() => _splitOnly = false);
              },
            ),
            ChoiceChip(
              label: Text('Split only (${splitReceipts.length})'),
              selected: _splitOnly,
              visualDensity: VisualDensity.compact,
              onSelected: (sel) {
                if (sel) setState(() => _splitOnly = true);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (visibleReceipts.isEmpty)
          HyperGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  'No split receipts found.',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: () => setState(() => _splitOnly = false),
                  child: const Text('Show all receipts'),
                ),
              ],
            ),
          )
        else
          for (var idx = 0; idx < visibleReceipts.length; idx++) ...[
            if (idx > 0) const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final r = visibleReceipts[idx];
              final ccy = r.postings.firstOrNull?.currencyCode ?? 'PHP';
              final spec = resolveCurrencySpec(currencies, ccy);
              final assigneeIds = <String>{};
              for (final item in r.receiptItems) {
                assigneeIds.addAll(item.assigneePersonUuids);
              }
              return HyperGlassCard(
                padding: const EdgeInsets.all(14),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CompactReceiptDetailScreen(
                      existingEntryUuid: r.entry.uuid,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: const Color(0xFFF97316)
                              .withValues(alpha: 0.16),
                          foregroundColor: const Color(0xFFF97316),
                          child: const Icon(Icons.receipt_long_rounded),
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
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${formatHumanDate(r.entry.date)} · ${r.receiptItems.length} item${r.receiptItems.length == 1 ? '' : 's'}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          formatMinor(r.totalDebitMinor, spec),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    if (assigneeIds.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final id in assigneeIds)
                            if (personById[id] != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  personById[id]!.name,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildRecentList(
    BuildContext context,
    ThemeData theme,
    List<EntryWithDetails> recentFeed,
    List<CurrencyRecord> currencies,
  ) {
    final allPosted = recentFeed
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null,
        )
        .toList();

    if (allPosted.isEmpty) {
      return HyperGlassCard(
        padding: const EdgeInsets.all(20),
        child: Text(
          'No transactions logged yet. Tap any option above to record one.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final posted = allPosted
        .where((e) => switch (_recentFilter) {
              _RecentFilter.all => true,
              _RecentFilter.expenses =>
                e.entry.kind == EntryKind.expense ||
                    e.entry.kind == EntryKind.receipt,
              _RecentFilter.income => e.entry.kind == EntryKind.income,
              _RecentFilter.transfers => e.entry.kind == EntryKind.transfer,
            })
        .take(15)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final entry in const [
              (_RecentFilter.all, 'All'),
              (_RecentFilter.expenses, 'Expenses'),
              (_RecentFilter.income, 'Income'),
              (_RecentFilter.transfers, 'Transfers'),
            ])
              ChoiceChip(
                label: Text(entry.$2),
                selected: _recentFilter == entry.$1,
                visualDensity: VisualDensity.compact,
                onSelected: (sel) {
                  if (sel) setState(() => _recentFilter = entry.$1);
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (posted.isEmpty)
          HyperGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  'No matching transactions.',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: () =>
                      setState(() => _recentFilter = _RecentFilter.all),
                  child: const Text('Show all'),
                ),
              ],
            ),
          )
        else
          HyperGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < posted.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  CompactActivityTile(
                    details: posted[i],
                    currencies: currencies,
                    onTap: () => showEntryDetailSheet(
                      context,
                      ref,
                      posted[i].entry.uuid,
                      onEditReceipt: posted[i].entry.kind == EntryKind.receipt
                          ? () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CompactReceiptDetailScreen(
                                    existingEntryUuid: posted[i].entry.uuid,
                                  ),
                                ),
                              )
                          : null,
                    ),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  title: Text(
                    'Open Full Activities & Search',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactActivitiesScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildAlertsList(
    BuildContext context,
    ThemeData theme,
    List<StagedEvent> pendingAlerts,
    List<CurrencyRecord> currencies,
  ) {
    final bridge = ref.read(notificationCaptureBridgeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _scanningAlerts ? null : _scanStatusBar,
                icon: _scanningAlerts
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.radar_rounded, size: 18),
                label: const Text('Scan Status Bar'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CompactNotificationsScreen(),
                ),
              ),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Setup'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (pendingAlerts.isEmpty)
          HyperGlassCard(
            padding: const EdgeInsets.all(20),
            child: Text(
              'No pending alerts right now. Tap Scan Status Bar to check for bank & e-wallet alerts.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          HyperGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < pendingAlerts.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Builder(
                    builder: (context) {
                      final ev = pendingAlerts[i];
                      final ccy = ev.parsedCurrency ?? 'PHP';
                      final spec = resolveCurrencySpec(currencies, ccy);
                      final amt = ev.parsedAmountMinor != null
                          ? Money(ev.parsedAmountMinor!, spec.code).format(spec)
                          : '—';
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    ev.rawTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  amt,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              ev.rawBody,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () =>
                                      bridge.ignoreStagedEvent(ev.uuid),
                                  child: const Text('Ignore'),
                                ),
                                const SizedBox(width: 6),
                                FilledButton.tonal(
                                  onPressed: () => showStagedEventConfirmSheet(
                                    context,
                                    ref,
                                    ev,
                                  ),
                                  child: const Text('Confirm'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
