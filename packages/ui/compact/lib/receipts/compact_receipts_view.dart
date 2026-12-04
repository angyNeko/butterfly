// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/entry_detail_sheet.dart';
import '../shared/ui_helpers.dart';

/// Compact Receipts Tab (Tab 2): lists all `EntryKind.receipt` entries with
/// item counts, split totals, and opens [CompactReceiptDetailScreen].
class CompactReceiptsView extends ConsumerWidget {
  const CompactReceiptsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final receipts = ref
            .watch(
              activityFeedProvider(
                const ActivityFilter(kind: EntryKind.receipt),
              ),
            )
            .asData
            ?.value ??
        const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final personById = {for (final p in people) p.uuid: p};
    final capabilities = ref.watch(platformCapabilitiesProvider);

    Future<void> triggerScan({required bool fromCamera}) async {
      final messenger = ScaffoldMessenger.of(context);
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
          fromCamera: fromCamera,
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
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CompactReceiptDetailScreen(prefilledOcr: parsed),
          ),
        );
      } catch (e) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Scan failed: $e')),
          );
      }
    }

    return HyperAmbientCanvas(
      child: CustomScrollView(
        slivers: [
          HyperSliverAppBar(
            title: 'Receipts',
            automaticallyImplyLeading: false,
            actions: [
              if (capabilities.supportsGeminiOcr)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.document_scanner_rounded, size: 20),
                    tooltip: 'Scan Receipt',
                    onPressed: () async {
                      final choice = await showModalBottomSheet<bool>(
                        context: context,
                        builder: (ctx) => SafeArea(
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
                      if (choice != null) {
                        await triggerScan(fromCamera: choice);
                      }
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.add_rounded, size: 22),
                  tooltip: 'New Split Receipt',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactReceiptDetailScreen(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              16,
              8,
              16,
              HyperTokens.floatingNavClearance,
            ),
            sliver: receipts.isEmpty
                ? SliverToBoxAdapter(
                    child: HyperGlassCard(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_rounded,
                            size: 40,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No Split Receipts Yet',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Split group meals or groceries item by item, tag who ordered what, and track who still owes you.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const CompactReceiptDetailScreen(),
                              ),
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('New Split Receipt'),
                          ),
                        ],
                      ),
                    ),
                  )
                : SliverList.separated(
                    itemCount: receipts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, idx) {
                      final r = receipts[idx];
                      final ccy =
                          r.postings.firstOrNull?.currencyCode ?? 'PHP';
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.entry.memo ??
                                            r.merchantName ??
                                            'Split Receipt',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        '${formatHumanDate(r.entry.date)} · ${r.receiptItems.length} item(s)',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatMinor(r.totalDebitMinor, spec),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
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
                                  for (final pid in assigneeIds)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        personById[pid]?.name ?? 'Friend',
                                        style: const TextStyle(fontSize: 11.5),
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
          ),
        ],
      ),
    );
  }
}

class _EditableReceiptLine {
  String name;
  double qty;
  int lineTotalMinor;
  String expenseAccountUuid;
  final Set<String> assigneePersonUuids;
  final List<String> components;

  _EditableReceiptLine({
    required this.name,
    this.qty = 1.0,
    required this.lineTotalMinor,
    required this.expenseAccountUuid,
    required Set<String> assignees,
    List<String> components = const [],
  })  : assigneePersonUuids = Set<String>.from(assignees),
        components = List<String>.from(components);
}

/// Interactive Receipt Creator & Detail/Editor supporting multi-person
/// assignee chips, bundle components, per-item expense category override,
/// live centavo-exact per-person split preview, and automatic balanced
/// posting (`postReceipt`) or `voidAndRepost` on edit!
class CompactReceiptDetailScreen extends ConsumerStatefulWidget {
  final String? existingEntryUuid;
  final OcrReceiptResult? prefilledOcr;
  final String? linkExpenseEntryUuid;
  const CompactReceiptDetailScreen({
    super.key,
    this.existingEntryUuid,
    this.prefilledOcr,
    this.linkExpenseEntryUuid,
  });

  @override
  ConsumerState<CompactReceiptDetailScreen> createState() =>
      _CompactReceiptDetailScreenState();
}

class _CompactReceiptDetailScreenState
    extends ConsumerState<CompactReceiptDetailScreen> {
  late String _date = todayIsoDate();
  final TextEditingController _memoCtrl = TextEditingController();
  String? _merchantUuid;
  String? _payerPersonUuid;
  String? _paymentAccountUuid;
  String? _linkedExpenseUuid;
  String? _linkedExpenseExternalRef;
  late OcrReceiptResult? _activeOcr = widget.prefilledOcr;
  final List<_EditableReceiptLine> _lines = [];
  bool _hydrated = false;
  bool _saving = false;
  bool _scanningOcr = false;
  String? _error;

  @override
  void dispose() {
    _memoCtrl.dispose();
    super.dispose();
  }

  static int _expenseAmountMinor(
    EntryWithDetails e,
    Map<String, LedgerAccount> accById,
  ) {
    var outflow = 0;
    for (final p in e.postings) {
      final acc = accById[p.accountUuid];
      if (acc == null) continue;
      if ((acc.nature == AccountNature.asset ||
              acc.nature == AccountNature.liability) &&
          p.creditMinor > 0) {
        outflow += p.creditMinor;
      }
    }
    return outflow > 0 ? outflow : e.totalDebitMinor;
  }

  static String? _expensePaymentAccountUuid(
    EntryWithDetails e,
    Map<String, LedgerAccount> accById,
  ) {
    for (final p in e.postings) {
      final acc = accById[p.accountUuid];
      if (acc == null) continue;
      if ((acc.nature == AccountNature.asset ||
              acc.nature == AccountNature.liability) &&
          p.creditMinor > 0) {
        return acc.uuid;
      }
    }
    return null;
  }

  static String? _expenseCategoryAccountUuid(
    EntryWithDetails e,
    Map<String, LedgerAccount> accById,
  ) {
    for (final p in e.postings) {
      final acc = accById[p.accountUuid];
      if (acc != null &&
          acc.nature == AccountNature.expense &&
          p.debitMinor > 0) {
        return acc.uuid;
      }
    }
    return null;
  }

  void _applyOcrLines(
    OcrReceiptResult ocr, {
    required Person self,
    required List<LedgerAccount> accounts,
    required bool overwriteHeader,
  }) {
    if (overwriteHeader) {
      if (ocr.dateIso != null && ocr.dateIso!.isNotEmpty) {
        _date = ocr.dateIso!;
      }
      if (ocr.storeName != null && ocr.storeName!.isNotEmpty) {
        _memoCtrl.text = ocr.storeName!;
      }
    } else if (_memoCtrl.text.trim().isEmpty &&
        ocr.storeName != null &&
        ocr.storeName!.isNotEmpty) {
      _memoCtrl.text = ocr.storeName!;
    }
    final expenses = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.expense)
        .toList();
    final hint = (ocr.categoryHint ?? '').toLowerCase();
    final matchedExp = expenses
            .where(
              (a) =>
                  hint.isNotEmpty &&
                  a.name.toLowerCase().contains(hint),
            )
            .firstOrNull ??
        expenses.firstOrNull;
    if (matchedExp != null) {
      _lines.clear();
      for (final item in ocr.items) {
        if (item.unitPriceMinor <= 0) continue;
        _lines.add(
          _EditableReceiptLine(
            name: item.name,
            qty: item.qty,
            lineTotalMinor: (item.unitPriceMinor * item.qty).round(),
            expenseAccountUuid: matchedExp.uuid,
            assignees: {self.uuid},
            components: item.components,
          ),
        );
      }
    }
  }

  void _applyLinkedExpense(
    EntryWithDetails expense, {
    required Map<String, LedgerAccount> accById,
    bool syncDate = true,
  }) {
    _linkedExpenseUuid = expense.entry.uuid;
    _linkedExpenseExternalRef = expense.entry.externalRef;
    if (syncDate) {
      _date = expense.entry.date;
    }
    final payUuid = _expensePaymentAccountUuid(expense, accById);
    if (payUuid != null) {
      _paymentAccountUuid = payUuid;
    }
    if (_merchantUuid == null && expense.entry.merchantUuid != null) {
      _merchantUuid = expense.entry.merchantUuid;
    }
    if (_memoCtrl.text.trim().isEmpty &&
        (expense.entry.memo?.trim().isNotEmpty ?? false)) {
      _memoCtrl.text = expense.entry.memo!.trim();
    }
  }

  void _hydrate({
    required List<Person> people,
    required List<LedgerAccount> accounts,
    EntryWithDetails? existing,
    EntryWithDetails? initialLinkedExpense,
  }) {
    if (_hydrated || people.isEmpty || accounts.isEmpty) return;
    if (widget.existingEntryUuid != null && existing == null) return;
    if (widget.linkExpenseEntryUuid != null && initialLinkedExpense == null) {
      return;
    }
    _hydrated = true;

    final self = people.where((p) => p.isSelf).firstOrNull ?? people.first;
    final accById = {for (final a in accounts) a.uuid: a};
    final liquid = accounts
        .where(
          (a) =>
              !a.isSystem &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    final expenses = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.expense)
        .toList();

    if (existing != null) {
      _date = existing.entry.date;
      _memoCtrl.text = existing.entry.memo ?? '';
      _merchantUuid = existing.entry.merchantUuid;
      _linkedExpenseExternalRef = existing.entry.externalRef;

      final sysAp = accounts
          .where((a) => a.code == SystemAccountCodes.accountsPayable)
          .firstOrNull;
      final apPosting = sysAp == null
          ? null
          : existing.postings
              .where((p) => p.accountUuid == sysAp.uuid && p.creditMinor > 0)
              .firstOrNull;
      if (apPosting?.personUuid != null) {
        _payerPersonUuid = apPosting!.personUuid;
      } else {
        _payerPersonUuid = self.uuid;
        final payPosting = existing.postings
            .where((p) => p.creditMinor > 0)
            .firstOrNull;
        _paymentAccountUuid =
            payPosting?.accountUuid ?? liquid.firstOrNull?.uuid;
      }

      for (final item in existing.receiptItems) {
        _lines.add(
          _EditableReceiptLine(
            name: item.name,
            qty: item.qty,
            lineTotalMinor: item.lineTotalMinor,
            expenseAccountUuid: item.expenseAccountUuid,
            assignees: item.assigneePersonUuids.toSet(),
            components: item.components,
          ),
        );
      }
    } else {
      _payerPersonUuid = self.uuid;
      _paymentAccountUuid = liquid.firstOrNull?.uuid;

      if (initialLinkedExpense != null) {
        _applyLinkedExpense(
          initialLinkedExpense,
          accById: accById,
          syncDate: true,
        );
        if (_activeOcr == null) {
          final amt = _expenseAmountMinor(initialLinkedExpense, accById);
          final catUuid =
              _expenseCategoryAccountUuid(initialLinkedExpense, accById) ??
                  expenses.firstOrNull?.uuid;
          if (amt > 0 && catUuid != null) {
            _lines.add(
              _EditableReceiptLine(
                name: initialLinkedExpense.entry.memo?.trim().isNotEmpty == true
                    ? initialLinkedExpense.entry.memo!.trim()
                    : (initialLinkedExpense.merchantName ?? 'Shared Bill'),
                qty: 1.0,
                lineTotalMinor: amt,
                expenseAccountUuid: catUuid,
                assignees: {self.uuid},
              ),
            );
          }
        }
      }

      final ocr = _activeOcr;
      if (ocr != null) {
        _applyOcrLines(
          ocr,
          self: self,
          accounts: accounts,
          overwriteHeader: initialLinkedExpense == null,
        );
      }
    }
  }

  Future<void> _scanIntoCurrentSplit({
    required Person self,
    required List<LedgerAccount> accounts,
    required bool fromCamera,
  }) async {
    if (_scanningOcr) return;
    setState(() {
      _scanningOcr = true;
      _error = null;
    });
    try {
      final ocr = ref.read(ocrBridgeProvider);
      final parsed = await ocr.scanReceipt(fromCamera: fromCamera);
      if (parsed != null && mounted) {
        setState(() {
          _activeOcr = parsed;
          _applyOcrLines(
            parsed,
            self: self,
            accounts: accounts,
            overwriteHeader: _linkedExpenseUuid == null,
          );
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _scanningOcr = false);
    }
  }

  Future<void> _pickExpenseToLink({
    required List<EntryWithDetails> recentExpenses,
    required Map<String, LedgerAccount> accById,
    required List<CurrencyRecord> currencies,
  }) async {
    final picked = await showModalBottomSheet<EntryWithDetails>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            const HyperSheetHandle(),
            Text(
              'Link & Replace Existing Expense',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose an expense already logged so this split receipt replaces it instead of double-counting your wallet & daily spend.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            for (final exp in recentExpenses) ...[
              Builder(
                builder: (_) {
                  final amt = _expenseAmountMinor(exp, accById);
                  final payUuid = _expensePaymentAccountUuid(exp, accById);
                  final payName = payUuid == null ? null : accById[payUuid]?.name;
                  final ccy = exp.postings.firstOrNull?.currencyCode ?? 'PHP';
                  final eSpec = resolveCurrencySpec(currencies, ccy);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: HyperGlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      onTap: () => Navigator.pop(ctx, exp),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  exp.entry.memo ??
                                      exp.merchantName ??
                                      'Expense',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  [
                                    formatHumanDate(exp.entry.date),
                                    ?payName,
                                  ].join(' · '),
                                  style: Theme.of(ctx)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        color: Theme.of(ctx)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            formatMinor(amt, eSpec),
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
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _applyLinkedExpense(picked, accById: accById, syncDate: true);
      });
    }
  }

  Map<String, int> _computePerPersonSplit(String selfUuid) {
    final totals = <String, int>{};
    for (final line in _lines) {
      if (line.assigneePersonUuids.isEmpty || line.lineTotalMinor <= 0) continue;
      final sorted = line.assigneePersonUuids.toList()
        ..sort((a, b) {
          if (a == selfUuid && b != selfUuid) return -1;
          if (b == selfUuid && a != selfUuid) return 1;
          return a.compareTo(b);
        });
      final shares = Money.splitEvenly(line.lineTotalMinor, sorted.length);
      for (var i = 0; i < sorted.length; i++) {
        totals[sorted[i]] = (totals[sorted[i]] ?? 0) + shares[i];
      }
    }
    return totals;
  }

  Future<void> _addOrEditLine({
    required List<LedgerAccount> expenseAccounts,
    required List<Person> people,
    required CurrencySpec spec,
    _EditableReceiptLine? existingLine,
    int? existingIndex,
  }) async {
    if (people.isEmpty) return;
    final result = await showModalBottomSheet<_EditableReceiptLine>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReceiptLineItemSheet(
        expenseAccounts: expenseAccounts,
        people: people,
        spec: spec,
        existingLine: existingLine,
      ),
    );
    if (result != null && mounted) {
      setState(() {
        if (existingIndex != null) {
          _lines[existingIndex] = result;
        } else {
          _lines.add(result);
        }
      });
    }
  }

  Future<void> _saveReceipt({
    required List<Person> people,
    required List<LedgerAccount> accounts,
    required String currencyCode,
  }) async {
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      if (_lines.isEmpty) {
        throw StateError('Add at least one receipt item.');
      }
      if (_payerPersonUuid == null) {
        throw StateError('Select who paid the receipt.');
      }
      final self = people.where((p) => p.isSelf).firstOrNull ?? people.first;
      final isSelfPayer = _payerPersonUuid == self.uuid;
      if (isSelfPayer && _paymentAccountUuid == null) {
        throw StateError('Select the payment account you used.');
      }

      final drafts = _lines
          .map(
            (l) => ReceiptItemDraft(
              name: l.name,
              qty: l.qty,
              unitPriceMinor:
                  l.qty > 0 ? (l.lineTotalMinor / l.qty).round() : l.lineTotalMinor,
              lineTotalMinor: l.lineTotalMinor,
              expenseAccountUuid: l.expenseAccountUuid,
              assigneePersonUuids: l.assigneePersonUuids.toList(),
              components: l.components,
            ),
          )
          .toList();

      final ledger = ref.read(ledgerRepositoryProvider);
      final memo = _memoCtrl.text.trim().isEmpty ? null : _memoCtrl.text.trim();
      final replaceUuid = widget.existingEntryUuid ?? _linkedExpenseUuid;

      if (replaceUuid != null) {
        // Void old receipt or linked full-amount expense before posting the
        // split replacement so wallet & Daily Spend are never double-counted.
        await ledger.voidAndRepost(replaceUuid);
      }
      final newEntryUuid = await ledger.postReceipt(
        date: _date,
        payerPersonUuid: _payerPersonUuid!,
        paymentAccountUuid: isSelfPayer ? _paymentAccountUuid : null,
        currencyCode: currencyCode,
        items: drafts,
        merchantUuid: _merchantUuid,
        memo: memo,
        externalRef: _linkedExpenseExternalRef,
      );
      if (replaceUuid != null) {
        await ref.read(stagedEventRepositoryProvider).relinkEntry(
              replaceUuid,
              newEntryUuid,
            );
      }
      final ocr = _activeOcr;
      if (ocr != null &&
          ocr.attachmentRelativePath != null &&
          ocr.attachmentSha256 != null) {
        await ref.read(attachmentRepositoryProvider).upsert(
              Attachment(
                uuid: newUuidV7(),
                entryUuid: newEntryUuid,
                mimeType: ocr.attachmentMimeType ?? 'image/jpeg',
                relativePath: ocr.attachmentRelativePath!,
                sha256: ocr.attachmentSha256!,
                sync: SyncMeta(
                  updatedAt: DateTime.now().millisecondsSinceEpoch,
                ),
              ),
            );
      }
      if (mounted) Navigator.pop(context, newEntryUuid);
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Bad state: ', '');
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final existing = widget.existingEntryUuid == null
        ? null
        : ref
            .watch(entryDetailsProvider(widget.existingEntryUuid!))
            .asData
            ?.value;
    final initialLinkedExpense = widget.linkExpenseEntryUuid == null
        ? null
        : ref
            .watch(entryDetailsProvider(widget.linkExpenseEntryUuid!))
            .asData
            ?.value;

    _hydrate(
      people: people,
      accounts: accounts,
      existing: existing,
      initialLinkedExpense: initialLinkedExpense,
    );

    final capabilities = ref.watch(platformCapabilitiesProvider);
    final self = people.where((p) => p.isSelf).firstOrNull;
    final liquid = accounts
        .where(
          (a) =>
              !a.isSystem &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    final expenseAccounts = accounts
        .where(
          (a) => !a.isSystem && a.nature == AccountNature.expense,
        )
        .toList();
    final accById = {for (final a in accounts) a.uuid: a};
    final personById = {for (final p in people) p.uuid: p};

    final activeCcy = accById[_paymentAccountUuid]?.currencyCode ??
        prefs.activeCurrencyCode;
    final spec = resolveCurrencySpec(currencies, activeCcy);
    final isSelfPayer = self != null && _payerPersonUuid == self.uuid;

    final totalMinor = _lines.fold<int>(0, (s, l) => s + l.lineTotalMinor);
    final splitMap =
        self == null ? const <String, int>{} : _computePerPersonSplit(self.uuid);

    // Watch recent posted expenses (last 14 days) so creating a Split Receipt
    // can link & replace an already-logged full expense (e.g. from a bank alert).
    final nowDt = DateTime.now();
    final windowStart =
        formatIsoDate(nowDt.subtract(const Duration(days: 14)));
    final windowEnd = formatIsoDate(nowDt.add(const Duration(days: 2)));
    final recentExpenses = widget.existingEntryUuid != null
        ? const <EntryWithDetails>[]
        : (ref
                    .watch(
                      activityFeedProvider(
                        ActivityFilter(
                          kind: EntryKind.expense,
                          startDate: windowStart,
                          endDate: windowEnd,
                        ),
                      ),
                    )
                    .asData
                    ?.value ??
                const <EntryWithDetails>[])
            .where(
              (e) =>
                  e.entry.status == EntryStatus.posted &&
                  e.entry.reversedEntryUuid == null,
            )
            .toList();

    final linkedExpenseDetails = _linkedExpenseUuid == null
        ? null
        : (initialLinkedExpense?.entry.uuid == _linkedExpenseUuid
                ? initialLinkedExpense
                : recentExpenses
                    .where((e) => e.entry.uuid == _linkedExpenseUuid)
                    .firstOrNull) ??
            ref
                .watch(entryDetailsProvider(_linkedExpenseUuid!))
                .asData
                ?.value;

    final toleranceMinor = totalMinor <= 0
        ? 0
        : (totalMinor * 2 ~/ 100).clamp(100, 500);
    final matchingExpenses = totalMinor <= 0
        ? const <EntryWithDetails>[]
        : recentExpenses.where((e) {
            final amt = _expenseAmountMinor(e, accById);
            return (amt - totalMinor).abs() <= toleranceMinor;
          }).toList();

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: widget.existingEntryUuid == null
                  ? (_linkedExpenseUuid != null
                      ? 'Split Existing Expense'
                      : 'New Split Receipt')
                  : 'Receipt Detail',
              actions: [
                if (widget.existingEntryUuid == null &&
                    capabilities.supportsGeminiOcr &&
                    self != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PopupMenuButton<bool>(
                      tooltip: 'Scan Receipt with AI',
                      enabled: !_scanningOcr,
                      icon: _scanningOcr
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.document_scanner_rounded),
                      onSelected: (fromCamera) => _scanIntoCurrentSplit(
                        self: self,
                        accounts: accounts,
                        fromCamera: fromCamera,
                      ),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: true,
                          child: ListTile(
                            dense: true,
                            leading: Icon(Icons.camera_alt_rounded),
                            title: Text('Scan with Camera'),
                          ),
                        ),
                        PopupMenuItem(
                          value: false,
                          child: ListTile(
                            dense: true,
                            leading: Icon(Icons.photo_library_rounded),
                            title: Text('Import from Gallery'),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (widget.existingEntryUuid != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: HyperGlassIconButton(
                      icon: const Icon(Icons.account_balance_rounded, size: 20),
                      tooltip: 'View Breakdown',
                      onPressed: () => showEntryDetailSheet(
                        context,
                        ref,
                        widget.existingEntryUuid!,
                      ),
                    ),
                  ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              sliver: SliverList.list(
                children: [
                  if (_activeOcr?.modelDisplayName != null) ...[
                    HyperGlassCard(
                      tintColor: const Color(0xFF8B5CF6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 18,
                            color: Color(0xFF8B5CF6),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Scanned with ${_activeOcr!.modelDisplayName}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Two-way linking banner: replace an already-logged Expense
                  // so only your personal share counts toward Daily Spending.
                  if (widget.existingEntryUuid == null && isSelfPayer) ...[
                    if (linkedExpenseDetails != null) ...[
                      Builder(
                        builder: (_) {
                          final amt = _expenseAmountMinor(
                            linkedExpenseDetails,
                            accById,
                          );
                          final payUuid = _expensePaymentAccountUuid(
                            linkedExpenseDetails,
                            accById,
                          );
                          final payName =
                              payUuid == null ? null : accById[payUuid]?.name;
                          return HyperGlassCard(
                            tintColor: const Color(0xFF10B981),
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.link_rounded,
                                      size: 18,
                                      color: Color(0xFF10B981),
                                    ),
                                    const SizedBox(width: 6),
                                    const Expanded(
                                      child: Text(
                                        'Will replace existing expense',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF10B981),
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () => setState(() {
                                        _linkedExpenseUuid = null;
                                        _linkedExpenseExternalRef = null;
                                      }),
                                      child: const Text('Unlink'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${linkedExpenseDetails.entry.memo ?? linkedExpenseDetails.merchantName ?? 'Expense'} · ${formatMinor(amt, spec)}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  [
                                    formatHumanDate(
                                      linkedExpenseDetails.entry.date,
                                    ),
                                    ?payName,
                                    'Prevents double-counting your wallet & daily spend',
                                  ].join(' · '),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                    ] else if (matchingExpenses.isNotEmpty) ...[
                      HyperGlassCard(
                        tintColor: const Color(0xFF10B981),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.link_rounded,
                                  size: 16,
                                  color: Color(0xFF10B981),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Already logged? Link & replace expense',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF10B981),
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            for (final exp in matchingExpenses.take(3)) ...[
                              Builder(
                                builder: (_) {
                                  final amt = _expenseAmountMinor(exp, accById);
                                  final payUuid = _expensePaymentAccountUuid(
                                    exp,
                                    accById,
                                  );
                                  final payName = payUuid == null
                                      ? null
                                      : accById[payUuid]?.name;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                exp.entry.memo ??
                                                    exp.merchantName ??
                                                    'Expense',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              Text(
                                                [
                                                  formatHumanDate(
                                                    exp.entry.date,
                                                  ),
                                                  formatMinor(amt, spec),
                                                  ?payName,
                                                ].join(' · '),
                                                style: theme
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        FilledButton.tonal(
                                          style: FilledButton.styleFrom(
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                          onPressed: () => setState(() {
                                            _applyLinkedExpense(
                                              exp,
                                              accById: accById,
                                              syncDate: true,
                                            );
                                          }),
                                          child: const Text('Link'),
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
                      const SizedBox(height: 12),
                    ] else if (recentExpenses.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => _pickExpenseToLink(
                            recentExpenses: recentExpenses,
                            accById: accById,
                            currencies: currencies,
                          ),
                          icon: const Icon(Icons.link_rounded, size: 17),
                          label: const Text('Link to an existing expense…'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                  if (_error != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  HyperGlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _memoCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Receipt Title / Memo',
                                  hintText: 'e.g. Samgyup Dinner',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final picked =
                                    await pickIsoDate(context, _date);
                                if (picked != null) {
                                  setState(() => _date = picked);
                                }
                              },
                              icon: const Icon(
                                Icons.calendar_today_rounded,
                                size: 15,
                              ),
                              label: Text(_date),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          key: ValueKey(
                            'receipt_merchant_${_hydrated}_$_linkedExpenseUuid',
                          ),
                          isExpanded: true,
                          initialValue: _merchantUuid,
                          decoration: const InputDecoration(
                            labelText: 'Merchant (optional)',
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('None'),
                            ),
                            for (final m in merchants)
                              DropdownMenuItem<String?>(
                                value: m.uuid,
                                child: Text(
                                  m.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => _merchantUuid = v),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          key: ValueKey(
                            'receipt_payer_${_hydrated}_$_linkedExpenseUuid',
                          ),
                          isExpanded: true,
                          initialValue:
                              people.any((p) => p.uuid == _payerPersonUuid)
                                  ? _payerPersonUuid
                                  : null,
                          decoration: const InputDecoration(
                            labelText: 'Paid By (Payer)',
                          ),
                          items: [
                            for (final p in people)
                              DropdownMenuItem(
                                value: p.uuid,
                                child: Text(
                                  p.isSelf ? 'Me' : p.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _payerPersonUuid = v),
                        ),
                        if (isSelfPayer) ...[
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            key: ValueKey(
                              'receipt_payacc_${_hydrated}_$_linkedExpenseUuid',
                            ),
                            isExpanded: true,
                            initialValue: liquid
                                    .any((a) => a.uuid == _paymentAccountUuid)
                                ? _paymentAccountUuid
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Paid From Account',
                            ),
                            items: [
                              for (final a in liquid)
                                DropdownMenuItem(
                                  value: a.uuid,
                                  child: Text(
                                    '${a.name} (${a.currencyCode})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _paymentAccountUuid = v),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Expanded(child: HyperSectionLabel('RECEIPT ITEMS')),
                      FilledButton.tonalIcon(
                        onPressed: () => _addOrEditLine(
                          expenseAccounts: expenseAccounts,
                          people: people,
                          spec: spec,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add Item'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_lines.isEmpty)
                    HyperGlassCard(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'Tap "Add Item" to add dishes or items and assign who splits each line.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    for (var i = 0; i < _lines.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: HyperGlassCard(
                          padding: const EdgeInsets.all(14),
                          onTap: () => _addOrEditLine(
                            expenseAccounts: expenseAccounts,
                            people: people,
                            spec: spec,
                            existingLine: _lines[i],
                            existingIndex: i,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _lines[i].name,
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    formatMinor(_lines[i].lineTotalMinor, spec),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, size: 18),
                                    onPressed: () =>
                                        setState(() => _lines.removeAt(i)),
                                  ),
                                ],
                              ),
                              Text(
                                accById[_lines[i].expenseAccountUuid]?.name ??
                                    'Expense',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (_lines[i].components.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Includes: ${_lines[i].components.join(' · ')}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontStyle: FontStyle.italic,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final p in people)
                                    FilterChip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        p.isSelf ? 'Me' : p.name,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      selected: _lines[i]
                                          .assigneePersonUuids
                                          .contains(p.uuid),
                                      onSelected: (sel) => setState(() {
                                        if (sel) {
                                          _lines[i]
                                              .assigneePersonUuids
                                              .add(p.uuid);
                                        } else if (_lines[i]
                                                .assigneePersonUuids
                                                .length >
                                            1) {
                                          _lines[i]
                                              .assigneePersonUuids
                                              .remove(p.uuid);
                                        }
                                      }),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  const SizedBox(height: 12),
                  const HyperSectionLabel('WHO OWES WHAT'),
                  HyperGlassCard(
                    tintColor: const Color(0xFFF97316),
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Receipt Total',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              formatMinor(totalMinor, spec),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (splitMap.isNotEmpty) ...[
                          const Divider(height: 16),
                          for (final e in splitMap.entries)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    personById[e.key]?.isSelf == true
                                        ? 'Me (My Share)'
                                        : '${personById[e.key]?.name ?? 'Friend'} (${isSelfPayer ? 'Owes Me' : 'Share'})',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    formatMinor(e.value, spec),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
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
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _saveReceipt(
                              people: people,
                              accounts: accounts,
                              currencyCode: spec.code,
                            ),
                    icon: const Icon(Icons.check_rounded),
                    label: Text(
                      widget.existingEntryUuid != null
                          ? 'Save Changes'
                          : _linkedExpenseUuid != null
                              ? 'Save & Replace Expense'
                              : 'Save Split Receipt',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptLineItemSheet extends StatefulWidget {
  final List<LedgerAccount> expenseAccounts;
  final List<Person> people;
  final CurrencySpec spec;
  final _EditableReceiptLine? existingLine;

  const _ReceiptLineItemSheet({
    required this.expenseAccounts,
    required this.people,
    required this.spec,
    this.existingLine,
  });

  @override
  State<_ReceiptLineItemSheet> createState() => _ReceiptLineItemSheetState();
}

class _ReceiptLineItemSheetState extends State<_ReceiptLineItemSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _totalCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _compCtrl;
  String? _catUuid;
  late final Set<String> _assignees;
  late final Person _self;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingLine;
    _self = widget.people.where((p) => p.isSelf).firstOrNull ??
        widget.people.first;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _totalCtrl = TextEditingController(
      text: existing != null
          ? editableMajor(existing.lineTotalMinor, widget.spec)
          : '',
    );
    _qtyCtrl = TextEditingController(
      text: existing != null ? existing.qty.toString() : '1',
    );
    _compCtrl = TextEditingController(
      text: existing?.components.join(', ') ?? '',
    );
    _catUuid = existing?.expenseAccountUuid ??
        widget.expenseAccounts.firstOrNull?.uuid;
    _assignees = existing != null
        ? Set<String>.from(existing.assigneePersonUuids)
        : <String>{_self.uuid};
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _totalCtrl.dispose();
    _qtyCtrl.dispose();
    _compCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _assignees.length == widget.people.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        4,
        18,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              widget.existingLine == null
                  ? 'Add Receipt Item'
                  : 'Edit Receipt Item',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Item Name',
                hintText: 'e.g. Unli Pork Set, Iced Latte',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _totalCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Line Total (${widget.spec.code})',
                      prefixText: '${widget.spec.symbol} ',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _qtyCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Qty'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue:
                  widget.expenseAccounts.any((a) => a.uuid == _catUuid)
                      ? _catUuid
                      : null,
              decoration: const InputDecoration(
                labelText: 'Expense Category Override',
              ),
              items: [
                for (final a in widget.expenseAccounts)
                  DropdownMenuItem(
                    value: a.uuid,
                    child: Text(a.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _catUuid = v),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _compCtrl,
              decoration: const InputDecoration(
                labelText: 'Bundle Components (optional, comma-separated)',
                hintText: 'e.g. Steamed Rice, Iced Tea',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: HyperSectionLabel('SPLIT ASSIGNEES')),
                if (widget.people.length > 1)
                  TextButton(
                    onPressed: () => setState(() {
                      if (allSelected) {
                        _assignees
                          ..clear()
                          ..add(_self.uuid);
                      } else {
                        _assignees
                          ..clear()
                          ..addAll(widget.people.map((p) => p.uuid));
                      }
                    }),
                    child: Text(allSelected ? 'Only Me' : 'Select All'),
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final p in widget.people)
                  FilterChip(
                    label: Text(p.isSelf ? 'Me' : p.name),
                    selected: _assignees.contains(p.uuid),
                    onSelected: (sel) => setState(() {
                      if (sel) {
                        _assignees.add(p.uuid);
                      } else if (_assignees.length > 1) {
                        _assignees.remove(p.uuid);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () {
                final name = _nameCtrl.text.trim();
                final minor = parseMinorInput(_totalCtrl.text, widget.spec);
                if (name.isEmpty ||
                    minor == null ||
                    minor <= 0 ||
                    _catUuid == null ||
                    _assignees.isEmpty) {
                  return;
                }
                final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 1.0;
                final comps = _compCtrl.text
                    .split(',')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList();
                final next = _EditableReceiptLine(
                  name: name,
                  qty: qty > 0 ? qty : 1.0,
                  lineTotalMinor: minor,
                  expenseAccountUuid: _catUuid!,
                  assignees: _assignees,
                  components: comps,
                );
                Navigator.pop(context, next);
              },
              child: const Text('Save Line Item'),
            ),
          ],
        ),
      ),
    );
  }
}
