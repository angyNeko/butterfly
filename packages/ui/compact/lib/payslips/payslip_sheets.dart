// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/entry_detail_sheet.dart';
import '../shared/scanner_status_dialog.dart';
import '../shared/ui_helpers.dart';

/// Stage 1 sheet: log a salary deposit on payday BEFORE the official payslip
/// arrives (or link an already-logged bank deposit income entry).
Future<String?> showQuickSalaryDepositSheet(
  BuildContext context,
  WidgetRef ref,
) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => const _QuickSalaryDepositSheet(),
  );
}

/// Picks a payslip photo/screenshot from Camera or Gallery, scans it through
/// Butterfly's AI OCR waterfall, and opens [showPayslipEditorSheet] pre-filled
/// with every extracted line item and employer YTD figure.
Future<String?> scanAndOpenPayslipEditor(
  BuildContext context,
  WidgetRef ref,
) async {
  final result = await _pickAndScanPayslip(context, ref);
  if (result == null || !context.mounted) return null;
  return showPayslipEditorSheet(context, ref, prefillOcr: result);
}

Future<OcrPayslipResult?> _pickAndScanPayslip(
  BuildContext context,
  WidgetRef ref,
) async {
  final ocr = ref.read(ocrBridgeProvider);
  if (!await ensureScannerReady(context, ocr)) return null;
  if (!context.mounted) return null;

  final source = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              'Scan Payslip',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose a screenshot or take a photo of your payslip. Butterfly will extract earnings, deductions, allowances, and YTD totals.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => Navigator.pop(ctx, false),
                    icon: const Icon(Icons.photo_library_rounded),
                    label: const Text('Gallery / Screenshot'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.camera_alt_rounded),
                    label: const Text('Camera'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (source == null || !context.mounted) return null;

  try {
    return await runWithScannerStatusDialog<OcrPayslipResult>(
      context,
      title: 'Scanning Payslip',
      initialStatus: 'Preparing payslip scan...',
      task: (onProgress) => ocr.scanPayslip(
        fromCamera: source,
        onProgress: onProgress,
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(formatScannerError(e))),
        );
    }
    return null;
  }
}

/// Stage 2 (or direct full entry) sheet: add/complete/edit a full itemized
/// payslip with support for compiled statutory deductions and sub-splitting
/// lumped lines (e.g. Transportation + Meal allowance or SSS/PHIC/HDMF).
///
/// When [linkExistingEntryUuid] is supplied (e.g. from an Income entry's
/// "Attach Payslip" shortcut), reconciles directly against that existing
/// deposit entry in one step without creating a duplicate posting.
Future<String?> showPayslipEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  PayslipRecord? existing,
  String? linkExistingEntryUuid,
  List<String> initialMergePendingPayslipUuids = const [],
  String? prefillPaydayDate,
  String? prefillDepositAccountUuid,
  int? prefillNetPayMinor,
  String? prefillCurrencyCode,
  OcrPayslipResult? prefillOcr,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _PayslipEditorSheet(
      existing: existing,
      linkExistingEntryUuid: linkExistingEntryUuid,
      initialMergePendingPayslipUuids: initialMergePendingPayslipUuids,
      prefillPaydayDate: prefillPaydayDate,
      prefillDepositAccountUuid: prefillDepositAccountUuid,
      prefillNetPayMinor: prefillNetPayMinor,
      prefillCurrencyCode: prefillCurrencyCode,
      prefillOcr: prefillOcr,
    ),
  );
}

/// Read-only detail sheet showing the full itemized payslip breakdown,
/// sub-splits, delay badge, employer YTD footer, and Edit / View Entry / Delete.
Future<void> showPayslipDetailSheet(
  BuildContext context,
  WidgetRef ref, {
  required PayslipRecord payslip,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _PayslipDetailSheet(payslip: payslip),
  );
}

// ===========================================================================
// Stage 1: Quick Salary Deposit (No Payslip Yet) / Link Existing Deposit
// ===========================================================================

enum _ProvisionalSource { newDeposit, linkExisting }

class _QuickSalaryDepositSheet extends ConsumerStatefulWidget {
  const _QuickSalaryDepositSheet();

  @override
  ConsumerState<_QuickSalaryDepositSheet> createState() =>
      _QuickSalaryDepositSheetState();
}

class _QuickSalaryDepositSheetState
    extends ConsumerState<_QuickSalaryDepositSheet> {
  _ProvisionalSource _source = _ProvisionalSource.newDeposit;
  late String _paydayDate = formatIsoDate(DateTime.now());
  String? _depositAccountUuid;
  String? _selectedExistingEntryUuid;
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _periodCtrl = TextEditingController();
  final TextEditingController _employerCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  bool _initialized = false;
  bool _affectWalletBalance = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _periodCtrl.text = PayslipCalculator.suggestPeriodLabel(_paydayDate);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _periodCtrl.dispose();
    _employerCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _hydrateDefaults(
    List<LedgerAccount> assetAccounts,
    List<PayslipRecord> payslips,
    PayrollProfile? profile,
  ) {
    if (_initialized) return;
    _initialized = true;
    if (profile != null) {
      if (profile.depositAccountUuid != null &&
          assetAccounts.any((a) => a.uuid == profile.depositAccountUuid)) {
        _depositAccountUuid = profile.depositAccountUuid;
      }
      if (profile.employerName.isNotEmpty && _employerCtrl.text.isEmpty) {
        _employerCtrl.text = profile.employerName;
      }
    }
    final latest = payslips.firstOrNull;
    if (latest != null) {
      if (_depositAccountUuid == null &&
          assetAccounts.any((a) => a.uuid == latest.depositAccountUuid)) {
        _depositAccountUuid = latest.depositAccountUuid;
      }
      if (latest.employerName != null && _employerCtrl.text.isEmpty) {
        _employerCtrl.text = latest.employerName!;
      }
    }
    _depositAccountUuid ??= assetAccounts.firstOrNull?.uuid;
  }

  Future<void> _submit(CurrencySpec spec) async {
    final depositUuid = _depositAccountUuid;
    if (depositUuid == null) {
      setState(() => _error = 'Select a deposit bank or wallet.');
      return;
    }
    final netMinor = parseMinorInput(_amountCtrl.text, spec);
    if (netMinor == null || netMinor <= 0) {
      setState(() => _error = 'Enter the net salary amount deposited.');
      return;
    }
    if (_source == _ProvisionalSource.linkExisting &&
        (_selectedExistingEntryUuid == null ||
            _selectedExistingEntryUuid!.isEmpty)) {
      setState(() => _error = 'Select an existing deposit entry to link.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(payslipRepositoryProvider);
      final id = await repo.recordProvisionalSalary(
        paydayDate: _paydayDate,
        depositAccountUuid: depositUuid,
        netPayMinor: netMinor,
        currencyCode: spec.code,
        periodLabel: _periodCtrl.text,
        employerName: _employerCtrl.text,
        existingEntryUuid: _source == _ProvisionalSource.linkExisting
            ? _selectedExistingEntryUuid
            : null,
        notes: _notesCtrl.text,
        affectWalletBalance: _affectWalletBalance,
      );
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final payslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final profile = ref.watch(defaultPayrollProfileProvider);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    final assetAccounts = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.asset)
        .toList();
    _hydrateDefaults(assetAccounts, payslips, profile);

    final selectedDeposit = assetAccounts
        .where((a) => a.uuid == _depositAccountUuid)
        .firstOrNull;
    final spec = resolveCurrencySpec(
      currencies,
      selectedDeposit?.currencyCode ?? prefs.activeCurrencyCode,
    );

    // Recent unlinked income entries (last 60 days) for "Link Existing Deposit".
    final now = DateTime.now();
    final recentIncome = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(
                  kind: EntryKind.income,
                  startDate: formatIsoDate(now.subtract(const Duration(days: 60))),
                  endDate: formatIsoDate(now.add(const Duration(days: 1))),
                  limit: 40,
                ),
              ),
            )
            .asData
            ?.value ??
        const [];
    final linkedEntryIds = {
      for (final p in payslips)
        if (p.linkedEntryUuid != null) p.linkedEntryUuid!,
    };
    final assetById = {for (final a in assetAccounts) a.uuid: a};
    final candidateEntries = recentIncome.where((e) {
      if (e.entry.status != EntryStatus.posted ||
          e.entry.reversedEntryUuid != null) {
        return false;
      }
      if (linkedEntryIds.contains(e.entry.uuid)) return false;
      return e.postings.any(
        (p) => p.debitMinor > 0 && assetById.containsKey(p.accountUuid),
      );
    }).toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.90,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HyperSheetHandle(),
                Text(
                  'Log Salary (No Payslip Yet)',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Record your take-home pay now so your wallet balance is up to date. Attach the itemized payslip whenever HR sends it later.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                HyperSegmentedControl<_ProvisionalSource>(
                  selected: _source,
                  onChanged: (v) => setState(() {
                    _source = v;
                    _error = null;
                  }),
                  segments: const [
                    HyperSegment(
                      value: _ProvisionalSource.newDeposit,
                      label: 'New Deposit',
                    ),
                    HyperSegment(
                      value: _ProvisionalSource.linkExisting,
                      label: 'Link Existing',
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_source == _ProvisionalSource.linkExisting) ...[
                  if (candidateEntries.isEmpty)
                    HyperGlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'No unlinked recent income deposits found in the last 60 days. Switch to "New Deposit" to log it directly.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else ...[
                    const HyperSectionLabel('PICK EXISTING SALARY DEPOSIT'),
                    const SizedBox(height: 6),
                    HyperGlassCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          for (var i = 0; i < candidateEntries.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            Builder(
                              builder: (_) {
                                final item = candidateEntries[i];
                                final depPosting = item.postings.firstWhere(
                                  (p) =>
                                      p.debitMinor > 0 &&
                                      assetById.containsKey(p.accountUuid),
                                );
                                final acc = assetById[depPosting.accountUuid]!;
                                final entrySpec = resolveCurrencySpec(
                                  currencies,
                                  depPosting.currencyCode,
                                );
                                final isSelected =
                                    _selectedExistingEntryUuid ==
                                        item.entry.uuid;
                                return ListTile(
                                  dense: true,
                                  selected: isSelected,
                                  leading: Icon(
                                    isSelected
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: isSelected
                                        ? const Color(0xFF10B981)
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                  title: Text(
                                    item.entry.memo ?? acc.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${formatHumanDate(item.entry.date)} · ${acc.name}',
                                  ),
                                  trailing: Text(
                                    formatMinor(
                                      depPosting.debitMinor,
                                      entrySpec,
                                    ),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF10B981),
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  onTap: () => setState(() {
                                    _selectedExistingEntryUuid =
                                        item.entry.uuid;
                                    _paydayDate = item.entry.date;
                                    _depositAccountUuid = acc.uuid;
                                    _amountCtrl.text = editableMajor(
                                      depPosting.debitMinor,
                                      entrySpec,
                                    );
                                    _periodCtrl.text =
                                        PayslipCalculator.suggestPeriodLabel(
                                      item.entry.date,
                                    );
                                  }),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ],
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _source == _ProvisionalSource.linkExisting
                            ? null
                            : () async {
                                final picked = await pickIsoDate(
                                  context,
                                  _paydayDate,
                                );
                                if (picked != null && mounted) {
                                  setState(() {
                                    _paydayDate = picked;
                                    _periodCtrl.text =
                                        PayslipCalculator.suggestPeriodLabel(
                                      picked,
                                    );
                                  });
                                }
                              },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Payday Date',
                            prefixIcon: Icon(Icons.event_rounded, size: 18),
                          ),
                          child: Text(formatHumanDate(_paydayDate)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _amountCtrl,
                        enabled: _source == _ProvisionalSource.newDeposit,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Net Received (${spec.symbol})',
                          hintText: '17832.68',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue:
                      assetAccounts.any((a) => a.uuid == _depositAccountUuid)
                          ? _depositAccountUuid
                          : null,
                  decoration: const InputDecoration(
                    labelText: 'Deposit Bank / Wallet',
                  ),
                  items: [
                    for (final a in assetAccounts)
                      DropdownMenuItem(
                        value: a.uuid,
                        child: Text(a.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: _source == _ProvisionalSource.linkExisting
                      ? null
                      : (v) => setState(() => _depositAccountUuid = v),
                ),
                if (_source == _ProvisionalSource.newDeposit) ...[
                  const SizedBox(height: 6),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Already in my wallet',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      !_affectWalletBalance
                          ? 'Logs income on this date without changing your wallet balance.'
                          : 'Adds net pay to the selected bank/wallet balance.',
                      style: theme.textTheme.bodySmall,
                    ),
                    value: !_affectWalletBalance,
                    onChanged: (alreadyInWallet) => setState(
                      () => _affectWalletBalance = !alreadyInWallet,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _periodCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Pay Period',
                          hintText: 'Nov 2nd Half 2026',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _employerCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Employer (optional)',
                          hintText: 'Company name',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    hintText: 'Waiting for HR email PDF',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _saving ? null : () => _submit(spec),
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.schedule_send_rounded, size: 18),
                  label: Text(
                    _source == _ProvisionalSource.linkExisting
                        ? 'Link as Pending Payslip'
                        : 'Save Salary (Pending Payslip)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Stage 2: Full Itemized Payslip Editor (with Sub-Splits & Compiled Statutory)
// ===========================================================================

class _EditableSubSplit {
  final String id;
  final TextEditingController labelCtrl;
  final TextEditingController amountCtrl;
  String? accountUuid;

  _EditableSubSplit({
    required this.id,
    required String label,
    required String amountText,
    this.accountUuid,
  })  : labelCtrl = TextEditingController(text: label),
        amountCtrl = TextEditingController(text: amountText);

  void dispose() {
    labelCtrl.dispose();
    amountCtrl.dispose();
  }
}

class _EditablePayslipLine {
  final String id;
  final PayslipLineCategory category;
  final TextEditingController labelCtrl;
  final TextEditingController amountCtrl;
  String? accountUuid;
  bool isLumped;
  final List<_EditableSubSplit> subSplits;

  _EditablePayslipLine({
    required this.id,
    required this.category,
    required String label,
    required String amountText,
    this.accountUuid,
    this.isLumped = false,
    List<_EditableSubSplit>? subSplits,
  })  : labelCtrl = TextEditingController(text: label),
        amountCtrl = TextEditingController(text: amountText),
        subSplits = subSplits ?? <_EditableSubSplit>[];

  void dispose() {
    labelCtrl.dispose();
    amountCtrl.dispose();
    for (final s in subSplits) {
      s.dispose();
    }
  }
}

class _PayslipEditorSheet extends ConsumerStatefulWidget {
  final PayslipRecord? existing;
  final String? linkExistingEntryUuid;
  final List<String> initialMergePendingPayslipUuids;
  final String? prefillPaydayDate;
  final String? prefillDepositAccountUuid;
  final int? prefillNetPayMinor;
  final String? prefillCurrencyCode;
  final OcrPayslipResult? prefillOcr;

  const _PayslipEditorSheet({
    this.existing,
    this.linkExistingEntryUuid,
    this.initialMergePendingPayslipUuids = const [],
    this.prefillPaydayDate,
    this.prefillDepositAccountUuid,
    this.prefillNetPayMinor,
    this.prefillCurrencyCode,
    this.prefillOcr,
  });

  @override
  ConsumerState<_PayslipEditorSheet> createState() =>
      _PayslipEditorSheetState();
}

class _PayslipEditorSheetState extends ConsumerState<_PayslipEditorSheet> {
  late String _paydayDate;
  late String _receivedDate;
  String? _depositAccountUuid;
  final TextEditingController _periodCtrl = TextEditingController();
  final TextEditingController _employerCtrl = TextEditingController();
  final TextEditingController _empGrossYtdCtrl = TextEditingController();
  final TextEditingController _empTaxYtdCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  final List<_EditablePayslipLine> _lines = [];
  bool _hydrated = false;
  bool _affectWalletBalance = true;
  bool _showEmployerYtd = false;
  bool _allowNetUpdateOnPending = false;
  bool? _applyProfileUpdate;
  int? _scannedTargetNetMinor;
  String? _ocrBannerMessage;
  bool _saving = false;
  String? _error;

  /// Additional pending payslips and/or standalone income deposit entries
  /// selected to be merged into this single payslip (for split-deposit paydays
  /// such as salary + separate bonus deposit on one payslip).
  final Set<String> _mergePendingPayslipUuids = {};
  final Set<String> _extraEntryUuids = {};

  bool get _hasPrimaryDeposit =>
      widget.existing?.isPending == true ||
      (widget.linkExistingEntryUuid != null &&
          widget.prefillNetPayMinor != null);
  bool get _isCompletingPending =>
      _hasPrimaryDeposit ||
      _mergePendingPayslipUuids.isNotEmpty ||
      _extraEntryUuids.isNotEmpty;
  bool get _isEditingCompleted => widget.existing?.isCompleted == true;
  int? get _targetDepositNetMinor => widget.existing?.isPending == true
      ? widget.existing!.netPayMinor
      : (widget.prefillNetPayMinor ?? _scannedTargetNetMinor);

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final today = formatIsoDate(DateTime.now());
    _paydayDate = ex?.paydayDate ?? widget.prefillPaydayDate ?? today;
    _receivedDate = ex?.payslipReceivedDate ?? today;
    _depositAccountUuid =
        ex?.depositAccountUuid ?? widget.prefillDepositAccountUuid;
    _periodCtrl.text =
        ex?.periodLabel ?? PayslipCalculator.suggestPeriodLabel(_paydayDate);
    _employerCtrl.text = ex?.employerName ?? '';
    _notesCtrl.text = ex?.notes ?? '';
    for (final id in widget.initialMergePendingPayslipUuids) {
      if (id.isNotEmpty && id != ex?.uuid) {
        _mergePendingPayslipUuids.add(id);
      }
    }
    final linkedUuid = ex?.linkedEntryUuid;
    if (linkedUuid != null && linkedUuid.isNotEmpty) {
      _detectInitialAffectWalletBalance(linkedUuid);
    }
  }

  Future<void> _detectInitialAffectWalletBalance(String entryUuid) async {
    try {
      final details = await ref
          .read(entryActionsProvider)
          .loadEntryDetails(entryUuid);
      if (!mounted || details == null) return;
      final accounts = ref.read(accountsProvider).asData?.value ?? const [];
      final openingEquityUuid = accounts
          .where((a) => a.code == SystemAccountCodes.openingBalanceEquity)
          .firstOrNull
          ?.uuid;
      if (openingEquityUuid == null) return;
      final debitsOpeningEquity = details.postings.any(
        (p) => p.accountUuid == openingEquityUuid && p.debitMinor > 0,
      );
      if (debitsOpeningEquity && _affectWalletBalance) {
        setState(() => _affectWalletBalance = false);
      }
    } catch (_) {
      // Ignore lookup failures when hydrating optional toggle.
    }
  }

  @override
  void dispose() {
    _periodCtrl.dispose();
    _employerCtrl.dispose();
    _empGrossYtdCtrl.dispose();
    _empTaxYtdCtrl.dispose();
    _notesCtrl.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  ({
    String? grossSalary,
    String? allowances,
    String? withholdingTax,
    String? compiledStatutory,
    String? sss,
    String? philhealth,
    String? pagibig,
    String? otherDed,
  }) _resolveAccounts(List<LedgerAccount> accounts) {
    final incomes = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.income)
        .toList();
    final expenses = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.expense)
        .toList();
    final gross = incomes
            .where((a) => a.taxTag == TaxTag.taxableIncome)
            .firstOrNull ??
        incomes.firstOrNull;
    final allow = incomes
            .where((a) => a.taxTag == TaxTag.nonTaxableIncome)
            .firstOrNull ??
        gross;
    final wtax = expenses
            .where((a) => a.taxTag == TaxTag.withholdingTax)
            .firstOrNull ??
        expenses.firstOrNull;
    final compiled = expenses.where((a) => a.code == '5915').firstOrNull ??
        expenses.where((a) => a.taxTag == TaxTag.statutory).firstOrNull ??
        expenses.firstOrNull;
    final sss = expenses
        .where(
          (a) =>
              a.code == '5910' || a.name.toLowerCase().contains('sss'),
        )
        .firstOrNull;
    final phic = expenses
        .where(
          (a) =>
              a.code == '5920' || a.name.toLowerCase().contains('philhealth'),
        )
        .firstOrNull;
    final hdmf = expenses
        .where(
          (a) =>
              a.code == '5930' ||
              a.name.toLowerCase().contains('pag-ibig') ||
              a.name.toLowerCase().contains('hdmf'),
        )
        .firstOrNull;
    final other = expenses
            .where(
              (a) =>
                  a.taxTag == TaxTag.none &&
                  a.name.toLowerCase().contains('other'),
            )
            .firstOrNull ??
        expenses.where((a) => a.taxTag == TaxTag.none).firstOrNull ??
        wtax;

    return (
      grossSalary: gross?.uuid,
      allowances: allow?.uuid,
      withholdingTax: wtax?.uuid,
      compiledStatutory: compiled?.uuid,
      sss: sss?.uuid,
      philhealth: phic?.uuid,
      pagibig: hdmf?.uuid,
      otherDed: other?.uuid,
    );
  }

  void _hydrateOnce(
    List<LedgerAccount> accounts,
    List<PayslipRecord> allPayslips,
    PayrollProfile? profile,
    CurrencySpec spec,
  ) {
    if (_hydrated) return;
    _hydrated = true;

    final assets = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.asset)
        .toList();
    final latestCompleted = allPayslips.where((p) => p.isCompleted).firstOrNull;

    _depositAccountUuid ??= profile?.depositAccountUuid ??
        latestCompleted?.depositAccountUuid ??
        assets.firstOrNull?.uuid;
    if (_employerCtrl.text.isEmpty) {
      if (profile != null && profile.employerName.isNotEmpty) {
        _employerCtrl.text = profile.employerName;
      } else if (latestCompleted?.employerName != null) {
        _employerCtrl.text = latestCompleted!.employerName!;
      }
    }

    if (widget.prefillOcr != null) {
      _applyOcrResult(
        widget.prefillOcr!,
        accounts: accounts,
        profile: profile,
        spec: spec,
        inSetState: false,
      );
      return;
    }

    final ex = widget.existing;
    if (ex != null && ex.lines.isNotEmpty) {
      _loadFromLines(ex.lines, spec);
      if (ex.employerGrossYtdMinor != null) {
        _empGrossYtdCtrl.text = editableMajor(ex.employerGrossYtdMinor!, spec);
        _showEmployerYtd = true;
      }
      if (ex.employerTaxWithheldYtdMinor != null) {
        _empTaxYtdCtrl.text =
            editableMajor(ex.employerTaxWithheldYtdMinor!, spec);
        _showEmployerYtd = true;
      }
      return;
    }

    final resolved = _resolveAccounts(accounts);
    if (profile != null) {
      final profileLines = PayslipCalculator.buildLinesFromProfile(
        profile: profile,
        paydayDate: _paydayDate,
        grossSalaryAccountUuid: resolved.grossSalary,
        allowancesAccountUuid: resolved.allowances,
        withholdingTaxAccountUuid: resolved.withholdingTax,
        compiledStatutoryAccountUuid: resolved.compiledStatutory,
        sssAccountUuid: resolved.sss,
        philHealthAccountUuid: resolved.philhealth,
        pagIbigAccountUuid: resolved.pagibig,
      );
      _loadFromLines(profileLines, spec, emptyZero: true);
      return;
    }

    final template = PayslipCalculator.defaultPhTemplate(
      grossSalaryAccountUuid: resolved.grossSalary,
      allowancesAccountUuid: resolved.allowances,
      withholdingTaxAccountUuid: resolved.withholdingTax,
      compiledStatutoryAccountUuid: resolved.compiledStatutory,
    );
    _loadFromLines(template, spec, emptyZero: true);
  }

  void _applyProfileTemplate({
    required PayrollProfile profile,
    required List<LedgerAccount> accounts,
    required CurrencySpec spec,
    String? overridePaydayDate,
  }) {
    final resolved = _resolveAccounts(accounts);
    final effectiveDate = overridePaydayDate ?? _paydayDate;
    final profileLines = PayslipCalculator.buildLinesFromProfile(
      profile: profile,
      paydayDate: effectiveDate,
      grossSalaryAccountUuid: resolved.grossSalary,
      allowancesAccountUuid: resolved.allowances,
      withholdingTaxAccountUuid: resolved.withholdingTax,
      compiledStatutoryAccountUuid: resolved.compiledStatutory,
      sssAccountUuid: resolved.sss,
      philHealthAccountUuid: resolved.philhealth,
      pagIbigAccountUuid: resolved.pagibig,
    );
    setState(() {
      if (_employerCtrl.text.trim().isEmpty) {
        _employerCtrl.text = profile.employerName;
      }
      _loadFromLines(profileLines, spec, emptyZero: true);
    });
  }

  void _applyOcrResult(
    OcrPayslipResult ocr, {
    required List<LedgerAccount> accounts,
    required PayrollProfile? profile,
    required CurrencySpec spec,
    bool inSetState = true,
  }) {
    final resolved = _resolveAccounts(accounts);

    // Derive monthly basic pay for PH statutory un-compile from scanned Basic
    // Pay line first, falling back to saved profile.
    final scannedBasic = ocr.lines
        .where(
          (l) =>
              l.category == PayslipLineCategory.earningTaxable &&
              l.amountMinor > 0 &&
              l.label.toLowerCase().contains('basic'),
        )
        .firstOrNull;
    final monthlyBasicMinor = scannedBasic != null
        ? scannedBasic.amountMinor * 2
        : (profile?.monthlyBasicPayMinor ?? 0);
    final effectiveDate =
        (!_isCompletingPending && ocr.paydayDate != null)
            ? ocr.paydayDate!
            : _paydayDate;
    final cutoffHalf = PayslipCalculator.detectCutoffHalf(
      effectiveDate,
      firstPaydayDay: profile?.firstPaydayDay ?? 10,
      secondPaydayDay: profile?.secondPaydayDay ?? 25,
    );

    final mappedLines = ocr.lines.map((line) {
      final accUuid = switch (line.category) {
        PayslipLineCategory.earningTaxable => resolved.grossSalary,
        PayslipLineCategory.earningNonTaxable => resolved.allowances,
        PayslipLineCategory.deductionTax => resolved.withholdingTax,
        PayslipLineCategory.deductionStatutory => resolved.compiledStatutory,
        PayslipLineCategory.deductionOther => resolved.otherDed,
      };
      var splits = line.subSplits;
      var isLumped = line.isLumped;

      if (splits.isEmpty &&
          line.category == PayslipLineCategory.deductionStatutory &&
          (profile?.autoUncompileStatutory ?? true) &&
          monthlyBasicMinor > 0) {
        splits = PayslipCalculator.buildStatutorySubSplits(
          compiledAmountMinor: line.amountMinor,
          monthlyBasicMinor: monthlyBasicMinor,
          schedule: profile?.statutorySchedule ??
              StatutorySchedule.secondCutoffOnly,
          cutoffHalf: cutoffHalf,
          sssAccountUuid: resolved.sss,
          philHealthAccountUuid: resolved.philhealth,
          pagIbigAccountUuid: resolved.pagibig,
          fallbackAccountUuid: resolved.compiledStatutory,
        );
        if (splits.isNotEmpty) isLumped = true;
      } else if (splits.isEmpty &&
          profile != null &&
          profile.transpoMealSplitMode != TranspoMealSplitMode.none &&
          line.category == PayslipLineCategory.earningNonTaxable &&
          line.label.toLowerCase().contains('transpo')) {
        splits = PayslipCalculator.applyTranspoMealSplit(
          line.amountMinor,
          profile,
          primaryAccountUuid: accUuid,
          secondaryAccountUuid: accUuid,
        );
        if (splits.isNotEmpty) isLumped = true;
      }

      return line.copyWith(
        accountUuid: accUuid,
        isLumped: isLumped,
        subSplits: splits,
      );
    }).toList(growable: false);

    void apply() {
      if (!_isCompletingPending && ocr.paydayDate != null) {
        _paydayDate = ocr.paydayDate!;
      }
      if (ocr.periodLabel != null &&
          ocr.periodLabel!.isNotEmpty &&
          !_isCompletingPending) {
        _periodCtrl.text = ocr.periodLabel!;
      }
      if (ocr.employerName != null && ocr.employerName!.isNotEmpty) {
        _employerCtrl.text = ocr.employerName!;
      }
      if (ocr.employerGrossYtdMinor != null) {
        _empGrossYtdCtrl.text = editableMajor(ocr.employerGrossYtdMinor!, spec);
        _showEmployerYtd = true;
      }
      if (ocr.employerTaxWithheldYtdMinor != null) {
        _empTaxYtdCtrl.text =
            editableMajor(ocr.employerTaxWithheldYtdMinor!, spec);
        _showEmployerYtd = true;
      }
      if (ocr.netPayMinor != null && ocr.netPayMinor! > 0) {
        _scannedTargetNetMinor = ocr.netPayMinor;
      }
      _ocrBannerMessage = ocr.warnings.isNotEmpty
          ? '${ocr.modelUsed}: ${ocr.warnings.first}'
          : 'Scanned with ${ocr.modelUsed} (${mappedLines.length} lines extracted)';
      if (mappedLines.isNotEmpty) {
        _loadFromLines(mappedLines, spec);
      }
    }

    if (inSetState) {
      setState(apply);
    } else {
      apply();
    }
  }

  int _currentMonthlyBasicMinor(CurrencySpec spec, PayrollProfile? profile) {
    for (final l in _lines) {
      if (l.category == PayslipLineCategory.earningTaxable &&
          l.labelCtrl.text.toLowerCase().contains('basic')) {
        final minor = parseMinorInput(l.amountCtrl.text, spec) ?? 0;
        if (minor > 0) return minor * 2;
      }
    }
    return profile?.monthlyBasicPayMinor ?? 0;
  }

  void _autoSolveLine(
    _EditablePayslipLine row, {
    required int solvedMinor,
    required CurrencySpec spec,
    required PayrollProfile? profile,
  }) {
    setState(() {
      row.amountCtrl.text = editableMajor(solvedMinor, spec);
      // If this is a lumped Transpo + Meal allowance line and a split rule is
      // configured, automatically refresh its sub-splits too.
      if (profile != null &&
          profile.transpoMealSplitMode != TranspoMealSplitMode.none &&
          row.category == PayslipLineCategory.earningNonTaxable &&
          (row.isLumped ||
              row.labelCtrl.text.toLowerCase().contains('transpo'))) {
        final newSplits = PayslipCalculator.applyTranspoMealSplit(
          solvedMinor,
          profile,
          primaryAccountUuid: row.accountUuid,
          secondaryAccountUuid: row.accountUuid,
        );
        if (newSplits.isNotEmpty) {
          for (final s in row.subSplits) {
            s.dispose();
          }
          row.subSplits
            ..clear()
            ..addAll(
              newSplits.map(
                (s) => _EditableSubSplit(
                  id: s.id,
                  label: s.label,
                  amountText: editableMajor(s.amountMinor, spec),
                  accountUuid: s.accountUuid ?? row.accountUuid,
                ),
              ),
            );
          row.isLumped = true;
        }
      }
    });
  }

  int? _pickPrimaryAutoSolveIndex({
    required List<PayslipLineItem> domainLines,
    required int targetNetMinor,
    required PayrollProfile? profile,
  }) {
    final cutoffHalf = PayslipCalculator.detectCutoffHalf(
      _paydayDate,
      firstPaydayDay: profile?.firstPaydayDay ?? 10,
      secondPaydayDay: profile?.secondPaydayDay ?? 25,
    );

    bool canSolve(int idx) =>
        PayslipCalculator.computeAutoSolveLineAmount(
          lines: domainLines,
          targetIndex: idx,
          targetNetMinor: targetNetMinor,
        ) !=
        null;

    // 1st cutoff: prioritize Transportation allowance (lumped variable line).
    // 2nd cutoff: prioritize Overtime pay if currently 0 (or variable), else Transportation.
    final preferredOrder = cutoffHalf == 1
        ? ['transpo', 'overtime']
        : ['overtime', 'transpo'];
    for (final keyword in preferredOrder) {
      for (var i = 0; i < domainLines.length; i++) {
        if (domainLines[i].category.isEarning &&
            domainLines[i].label.toLowerCase().contains(keyword) &&
            canSolve(i)) {
          return i;
        }
      }
    }
    for (var i = 0; i < domainLines.length; i++) {
      if (domainLines[i].category.isEarning &&
          domainLines[i].amountMinor == 0 &&
          canSolve(i)) {
        return i;
      }
    }
    return null;
  }

  void _loadFromLines(
    List<PayslipLineItem> source,
    CurrencySpec spec, {
    bool emptyZero = false,
  }) {
    for (final l in _lines) {
      l.dispose();
    }
    _lines.clear();
    for (final item in source) {
      _lines.add(
        _EditablePayslipLine(
          id: item.id.isEmpty ? newUuidV7() : item.id,
          category: item.category,
          label: item.label,
          amountText: (emptyZero && item.amountMinor == 0)
              ? ''
              : editableMajor(item.amountMinor, spec),
          accountUuid: item.accountUuid,
          isLumped: item.isLumped,
          subSplits: item.subSplits
              .map(
                (s) => _EditableSubSplit(
                  id: s.id.isEmpty ? newUuidV7() : s.id,
                  label: s.label,
                  amountText: (emptyZero && s.amountMinor == 0)
                      ? ''
                      : editableMajor(s.amountMinor, spec),
                  accountUuid: s.accountUuid,
                ),
              )
              .toList(),
        ),
      );
    }
  }

  List<PayslipLineItem> _buildDomainLines(CurrencySpec spec) {
    return _lines.map((row) {
      final amount = parseMinorInput(row.amountCtrl.text, spec) ?? 0;
      final splits = row.subSplits
          .map(
            (s) => PayslipSubSplit(
              id: s.id,
              label: s.labelCtrl.text.trim(),
              amountMinor: parseMinorInput(s.amountCtrl.text, spec) ?? 0,
              accountUuid: s.accountUuid,
            ),
          )
          .toList(growable: false);
      return PayslipLineItem(
        id: row.id,
        label: row.labelCtrl.text.trim(),
        category: row.category,
        amountMinor: amount,
        accountUuid: row.accountUuid,
        isLumped: row.isLumped || splits.isNotEmpty,
        subSplits: splits,
      );
    }).toList(growable: false);
  }

  void _addLine({
    required PayslipLineCategory category,
    required String label,
    required String? accountUuid,
    bool isLumped = false,
  }) {
    setState(() {
      _lines.add(
        _EditablePayslipLine(
          id: newUuidV7(),
          category: category,
          label: label,
          amountText: '',
          accountUuid: accountUuid,
          isLumped: isLumped,
        ),
      );
    });
  }

  void _enableAllowanceTranspoMealSplit(
    _EditablePayslipLine line,
    CurrencySpec spec,
    PayrollProfile? profile,
  ) {
    final parentMinor = parseMinorInput(line.amountCtrl.text, spec) ?? 0;
    final computed = (profile != null &&
            profile.transpoMealSplitMode != TranspoMealSplitMode.none &&
            parentMinor > 0)
        ? PayslipCalculator.applyTranspoMealSplit(
            parentMinor,
            profile,
            primaryAccountUuid: line.accountUuid,
            secondaryAccountUuid: line.accountUuid,
          )
        : const <PayslipSubSplit>[];
    setState(() {
      line.isLumped = true;
      if (line.subSplits.isEmpty) {
        if (computed.isNotEmpty) {
          line.subSplits.addAll(
            computed.map(
              (s) => _EditableSubSplit(
                id: s.id,
                label: s.label,
                amountText: editableMajor(s.amountMinor, spec),
                accountUuid: s.accountUuid ?? line.accountUuid,
              ),
            ),
          );
        } else {
          line.subSplits.addAll([
            _EditableSubSplit(
              id: newUuidV7(),
              label: profile?.transpoMealPrimaryLabel ??
                  'Transportation Allowance',
              amountText: '',
              accountUuid: line.accountUuid,
            ),
            _EditableSubSplit(
              id: newUuidV7(),
              label: profile?.transpoMealSecondaryLabel ?? 'Meal Allowance',
              amountText: '',
              accountUuid: line.accountUuid,
            ),
          ]);
        }
      }
    });
  }

  void _enableStatutoryAgencySplit(
    _EditablePayslipLine line,
    List<LedgerAccount> accounts,
    CurrencySpec spec,
    PayrollProfile? profile,
  ) {
    final resolved = _resolveAccounts(accounts);
    final parentMinor = parseMinorInput(line.amountCtrl.text, spec) ?? 0;
    final monthlyBasic = _currentMonthlyBasicMinor(spec, profile);
    final cutoffHalf = PayslipCalculator.detectCutoffHalf(
      _paydayDate,
      firstPaydayDay: profile?.firstPaydayDay ?? 10,
      secondPaydayDay: profile?.secondPaydayDay ?? 25,
    );
    final autoSplits = (parentMinor > 0 && monthlyBasic > 0)
        ? PayslipCalculator.buildStatutorySubSplits(
            compiledAmountMinor: parentMinor,
            monthlyBasicMinor: monthlyBasic,
            schedule: profile?.statutorySchedule ??
                StatutorySchedule.secondCutoffOnly,
            cutoffHalf: cutoffHalf,
            sssAccountUuid: resolved.sss,
            philHealthAccountUuid: resolved.philhealth,
            pagIbigAccountUuid: resolved.pagibig,
            fallbackAccountUuid: line.accountUuid,
          )
        : const <PayslipSubSplit>[];

    setState(() {
      line.isLumped = true;
      if (line.subSplits.isEmpty) {
        if (autoSplits.isNotEmpty) {
          line.subSplits.addAll(
            autoSplits.map(
              (s) => _EditableSubSplit(
                id: s.id,
                label: s.label,
                amountText: editableMajor(s.amountMinor, spec),
                accountUuid: s.accountUuid ?? line.accountUuid,
              ),
            ),
          );
        } else {
          line.subSplits.addAll([
            _EditableSubSplit(
              id: newUuidV7(),
              label: 'SSS Contribution',
              amountText: '',
              accountUuid: resolved.sss ?? line.accountUuid,
            ),
            _EditableSubSplit(
              id: newUuidV7(),
              label: 'PhilHealth Contribution',
              amountText: '',
              accountUuid: resolved.philhealth ?? line.accountUuid,
            ),
            _EditableSubSplit(
              id: newUuidV7(),
              label: 'Pag-IBIG Contribution',
              amountText: '',
              accountUuid: resolved.pagibig ?? line.accountUuid,
            ),
          ]);
        }
      }
    });
  }

  void _enableCustomSubSplit(_EditablePayslipLine line) {
    setState(() {
      line.isLumped = true;
      if (line.subSplits.isEmpty) {
        line.subSplits.addAll([
          _EditableSubSplit(
            id: newUuidV7(),
            label: '${line.labelCtrl.text.trim()} (Part 1)',
            amountText: '',
            accountUuid: line.accountUuid,
          ),
          _EditableSubSplit(
            id: newUuidV7(),
            label: 'Part 2',
            amountText: '',
            accountUuid: line.accountUuid,
          ),
        ]);
      } else {
        line.subSplits.add(
          _EditableSubSplit(
            id: newUuidV7(),
            label: 'Part ${line.subSplits.length + 1}',
            amountText: '',
            accountUuid: line.accountUuid,
          ),
        );
      }
    });
  }

  void _fillRemainingOnSplit(
    _EditablePayslipLine line,
    _EditableSubSplit target,
    CurrencySpec spec,
  ) {
    final parentMinor = parseMinorInput(line.amountCtrl.text, spec) ?? 0;
    var others = 0;
    for (final s in line.subSplits) {
      if (identical(s, target)) continue;
      others += parseMinorInput(s.amountCtrl.text, spec) ?? 0;
    }
    final rem = parentMinor - others;
    if (rem >= 0) {
      setState(() {
        target.amountCtrl.text = editableMajor(rem, spec);
      });
    }
  }

  Future<void> _submit(
    CurrencySpec spec, {
    PayrollProfileChangeSuggestion? profileChange,
    required bool shouldUpdateProfile,
    int? expectedDepositNetMinor,
  }) async {
    final depositUuid = _depositAccountUuid;
    if (depositUuid == null) {
      setState(() => _error = 'Select a deposit bank or wallet.');
      return;
    }

    final domainLines = _buildDomainLines(spec)
        .where((l) => l.amountMinor != 0)
        .toList();
    if (domainLines.isEmpty) {
      setState(() => _error = 'Enter at least one earning amount.');
      return;
    }

    for (final line in domainLines) {
      if (line.label.isEmpty) {
        setState(() => _error = 'Each filled line needs a label.');
        return;
      }
      if (line.hasSubSplits && !line.isSubSplitBalanced) {
        setState(
          () => _error =
              '"${line.label}" sub-splits must equal ${formatMinor(line.amountMinor, spec)} (off by ${formatMinor(line.subSplitVarianceMinor, spec, showSign: true)}).',
        );
        return;
      }
    }

    final totals = PayslipCalculator.summarizeLines(domainLines);
    if (totals.computedNetMinor <= 0) {
      setState(() => _error = 'Computed net pay must be greater than zero.');
      return;
    }

    final expectedNet = expectedDepositNetMinor ?? _targetDepositNetMinor;
    if (_isCompletingPending && expectedNet != null) {
      if (totals.computedNetMinor != expectedNet && !_allowNetUpdateOnPending) {
        final diff = totals.computedNetMinor - expectedNet;
        setState(
          () => _error =
              'Computed net (${formatMinor(totals.computedNetMinor, spec)}) differs from deposited ${formatMinor(expectedNet, spec)} by ${formatMinor(diff, spec, showSign: true)}. Fix the lines or toggle "Update deposit amount".',
        );
        return;
      }
    }

    final empGrossYtd = _empGrossYtdCtrl.text.trim().isEmpty
        ? null
        : parseMinorInput(_empGrossYtdCtrl.text, spec);
    final empTaxYtd = _empTaxYtdCtrl.text.trim().isEmpty
        ? null
        : parseMinorInput(_empTaxYtdCtrl.text, spec);

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(payslipRepositoryProvider);
      final id = await repo.saveCompletedPayslip(
        payslipUuid: widget.existing?.uuid,
        paydayDate: _paydayDate,
        payslipReceivedDate: _receivedDate,
        depositAccountUuid: depositUuid,
        netPayMinor: totals.computedNetMinor,
        currencyCode: spec.code,
        lines: domainLines,
        periodLabel: _periodCtrl.text,
        employerName: _employerCtrl.text,
        employerGrossYtdMinor: empGrossYtd,
        employerTaxWithheldYtdMinor: empTaxYtd,
        notes: _notesCtrl.text,
        existingEntryUuid: widget.linkExistingEntryUuid,
        mergePendingPayslipUuids: _mergePendingPayslipUuids.toList(),
        additionalExistingEntryUuids: _extraEntryUuids.toList(),
        affectWalletBalance: _affectWalletBalance,
      );
      if (shouldUpdateProfile && profileChange != null) {
        final cur = profileChange.currentProfile;
        var nextAllowances = List<PayrollAllowanceTemplate>.from(cur.allowances);
        for (final upd in profileChange.updatedAllowances) {
          final idx = nextAllowances.indexWhere((a) => a.id == upd.id);
          if (idx >= 0) nextAllowances[idx] = upd;
        }
        final updatedProfile = cur.copyWith(
          basicPayPerCutoffMinor:
              profileChange.newBasicPayPerCutoffMinor ?? cur.basicPayPerCutoffMinor,
          standardWithholdingTaxMinor:
              profileChange.newWithholdingTaxMinor ?? cur.standardWithholdingTaxMinor,
          allowances: nextAllowances,
        );
        await repo.saveProfile(
          updatedProfile,
          recordHistoryIfChanged: true,
          effectiveDate: _paydayDate,
          historyNotes:
              'Auto-updated from ${_periodCtrl.text.trim().isEmpty ? _paydayDate : _periodCtrl.text.trim()} payslip',
        );
      }
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final allPayslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final profile = ref.watch(defaultPayrollProfileProvider);
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    final assetAccounts = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.asset)
        .toList();
    final incomeAccounts = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.income)
        .toList();
    final expenseAccounts = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.expense)
        .toList();

    final selectedDeposit = assetAccounts
        .where((a) => a.uuid == _depositAccountUuid)
        .firstOrNull;
    final spec = resolveCurrencySpec(
      currencies,
      widget.existing?.currencyCode ??
          widget.prefillCurrencyCode ??
          widget.prefillOcr?.currencyCode ??
          selectedDeposit?.currencyCode ??
          prefs.activeCurrencyCode,
    );

    _hydrateOnce(accounts, allPayslips, profile, spec);

    final resolved = _resolveAccounts(accounts);
    final domainLines = _buildDomainLines(spec);
    final totals = PayslipCalculator.summarizeLines(domainLines);

    final latestCompleted = allPayslips
        .where((p) => p.isCompleted && p.uuid != widget.existing?.uuid)
        .firstOrNull;

    final taxableRows = _lines
        .where((l) => l.category == PayslipLineCategory.earningTaxable)
        .toList();
    final allowanceRows = _lines
        .where((l) => l.category == PayslipLineCategory.earningNonTaxable)
        .toList();
    final deductionRows = _lines.where((l) => l.category.isDeduction).toList();

    // Candidate additional deposits (other pending payslips + unlinked recent
    // income entries) that can be combined into this single payslip.
    final nowDt = DateTime.now();
    final recentIncome = !_isEditingCompleted
        ? (ref
                .watch(
                  activityFeedProvider(
                    ActivityFilter(
                      kind: EntryKind.income,
                      startDate: formatIsoDate(
                        nowDt.subtract(const Duration(days: 60)),
                      ),
                      endDate: formatIsoDate(
                        nowDt.add(const Duration(days: 1)),
                      ),
                      limit: 40,
                    ),
                  ),
                )
                .asData
                ?.value ??
            const <EntryWithDetails>[])
        : const <EntryWithDetails>[];
    final linkedEntryIds = {
      for (final p in allPayslips)
        if (p.linkedEntryUuid != null) p.linkedEntryUuid!,
      if (widget.linkExistingEntryUuid != null) widget.linkExistingEntryUuid!,
    };
    final assetById = {for (final a in assetAccounts) a.uuid: a};
    final otherPendingPayslips = !_isEditingCompleted
        ? allPayslips
            .where(
              (p) =>
                  p.isPending &&
                  p.uuid != widget.existing?.uuid &&
                  p.currencyCode.toUpperCase() == spec.code.toUpperCase(),
            )
            .toList()
        : const <PayslipRecord>[];
    final unlinkedDeposits =
        <({EntryWithDetails details, int amountMinor, String accountName})>[];
    if (!_isEditingCompleted) {
      for (final e in recentIncome) {
        if (e.entry.status != EntryStatus.posted ||
            e.entry.reversedEntryUuid != null ||
            linkedEntryIds.contains(e.entry.uuid)) {
          continue;
        }
        final dep = e.postings
            .where(
              (p) =>
                  p.debitMinor > 0 &&
                  assetById.containsKey(p.accountUuid) &&
                  p.currencyCode.toUpperCase() == spec.code.toUpperCase(),
            )
            .firstOrNull;
        if (dep == null) continue;
        unlinkedDeposits.add((
          details: e,
          amountMinor: dep.debitMinor,
          accountName: assetById[dep.accountUuid]?.name ?? 'Wallet',
        ));
      }
    }

    var combinedDepositNet = widget.existing?.isPending == true
        ? widget.existing!.netPayMinor
        : (widget.prefillNetPayMinor ?? 0);
    var combinedDepositCount = _hasPrimaryDeposit ? 1 : 0;
    for (final p in otherPendingPayslips) {
      if (_mergePendingPayslipUuids.contains(p.uuid)) {
        combinedDepositNet += p.netPayMinor;
        combinedDepositCount++;
      }
    }
    for (final d in unlinkedDeposits) {
      if (_extraEntryUuids.contains(d.details.entry.uuid)) {
        combinedDepositNet += d.amountMinor;
        combinedDepositCount++;
      }
    }

    final int? pendingNet = combinedDepositCount > 0
        ? combinedDepositNet
        : _scannedTargetNetMinor;
    final pendingDiff =
        pendingNet == null ? 0 : totals.computedNetMinor - pendingNet;
    final primarySolveIdx = (pendingNet != null && pendingDiff != 0)
        ? _pickPrimaryAutoSolveIndex(
            domainLines: domainLines,
            targetNetMinor: pendingNet,
            profile: profile,
          )
        : null;
    final primarySolveAmt = primarySolveIdx == null
        ? null
        : PayslipCalculator.computeAutoSolveLineAmount(
            lines: domainLines,
            targetIndex: primarySolveIdx,
            targetNetMinor: pendingNet!,
          );
    final profileChange = profile == null
        ? null
        : PayslipCalculator.detectProfileChanges(
            profile: profile,
            lines: domainLines,
            paydayDate: _paydayDate,
          );
    final shouldUpdateProfile =
        _applyProfileUpdate ?? (profileChange?.recommendAutoApply ?? false);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.94,
          ),
          child: Column(
            children: [
              const HyperSheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isCompletingPending
                                ? 'Attach Payslip Breakdown'
                                : (_isEditingCompleted
                                    ? 'Edit Payslip'
                                    : 'New Full Payslip'),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          if (_isCompletingPending && pendingNet != null)
                            Text(
                              combinedDepositCount > 1
                                  ? 'Reconciles $combinedDepositCount deposits totaling ${formatMinor(pendingNet, spec)}'
                                  : 'Reconciles against deposited ${formatMinor(pendingNet, spec)} on ${formatHumanDate(_paydayDate)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: const Color(0xFFF59E0B),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (capabilities.supportsGeminiOcr)
                      IconButton(
                        tooltip: 'AI Scan Payslip',
                        icon: const Icon(
                          Icons.document_scanner_rounded,
                          color: Color(0xFF8B5CF6),
                        ),
                        onPressed: () async {
                          final scanned =
                              await _pickAndScanPayslip(context, ref);
                          if (scanned != null && mounted) {
                            _applyOcrResult(
                              scanned,
                              accounts: accounts,
                              profile: profile,
                              spec: spec,
                            );
                          }
                        },
                      ),
                    if (latestCompleted != null)
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            final cloned =
                                PayslipCalculator.cloneLinesForNewPayslip(
                              latestCompleted.lines,
                            );
                            _loadFromLines(cloned, spec);
                            if (_employerCtrl.text.isEmpty &&
                                latestCompleted.employerName != null) {
                              _employerCtrl.text =
                                  latestCompleted.employerName!;
                            }
                          });
                        },
                        icon: const Icon(Icons.copy_all_rounded, size: 16),
                        label: const Text('Copy Prev'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_ocrBannerMessage != null) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF8B5CF6)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF8B5CF6)
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.auto_awesome_rounded,
                                size: 16,
                                color: Color(0xFF8B5CF6),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _ocrBannerMessage!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: const Color(0xFF8B5CF6),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (!_isEditingCompleted &&
                          (otherPendingPayslips.isNotEmpty ||
                              unlinkedDeposits.isNotEmpty)) ...[
                        _CombineDepositsCard(
                          primaryLabel: _hasPrimaryDeposit
                              ? '${formatHumanDate(_paydayDate)} · ${formatMinor(widget.existing?.netPayMinor ?? widget.prefillNetPayMinor ?? 0, spec)}'
                              : null,
                          otherPendingPayslips: otherPendingPayslips,
                          unlinkedDeposits: unlinkedDeposits,
                          selectedPendingUuids: _mergePendingPayslipUuids,
                          selectedEntryUuids: _extraEntryUuids,
                          spec: spec,
                          accountNameFor: (uuid) =>
                              assetById[uuid]?.name ?? 'Wallet',
                          onTogglePending: (uuid, selected) => setState(() {
                            if (selected) {
                              _mergePendingPayslipUuids.add(uuid);
                            } else {
                              _mergePendingPayslipUuids.remove(uuid);
                            }
                          }),
                          onToggleEntry: (uuid, selected) => setState(() {
                            if (selected) {
                              _extraEntryUuids.add(uuid);
                            } else {
                              _extraEntryUuids.remove(uuid);
                            }
                          }),
                        ),
                        const SizedBox(height: 12),
                      ],
                      // Dates row: Payday Date vs Payslip Received Date
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                final picked = await pickIsoDate(
                                  context,
                                  _paydayDate,
                                );
                                if (picked != null && mounted) {
                                  setState(() {
                                    _paydayDate = picked;
                                    if (!_isEditingCompleted &&
                                        !_isCompletingPending) {
                                      _periodCtrl.text =
                                          PayslipCalculator.suggestPeriodLabel(
                                        picked,
                                      );
                                    }
                                  });
                                }
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Payday Date',
                                  prefixIcon: Icon(
                                    Icons.calendar_today_rounded,
                                    size: 16,
                                  ),
                                  isDense: true,
                                ),
                                child: Text(formatHumanDate(_paydayDate)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                final picked = await pickIsoDate(
                                  context,
                                  _receivedDate,
                                );
                                if (picked != null && mounted) {
                                  setState(() => _receivedDate = picked);
                                }
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Payslip Rec\'d',
                                  prefixIcon: Icon(
                                    Icons.mark_email_read_rounded,
                                    size: 16,
                                  ),
                                  isDense: true,
                                ),
                                child: Text(formatHumanDate(_receivedDate)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: assetAccounts
                                .any((a) => a.uuid == _depositAccountUuid)
                            ? _depositAccountUuid
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Deposit Bank / Wallet',
                          isDense: true,
                        ),
                        items: [
                          for (final a in assetAccounts)
                            DropdownMenuItem(
                              value: a.uuid,
                              child: Text(
                                a.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) =>
                            setState(() => _depositAccountUuid = v),
                      ),
                      if (!_isCompletingPending &&
                          widget.linkExistingEntryUuid == null) ...[
                        const SizedBox(height: 6),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            'Already in my wallet',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            !_affectWalletBalance
                                ? 'Records income, taxes & payslip history without changing your wallet balance.'
                                : 'Adds net pay to the selected bank/wallet balance.',
                            style: theme.textTheme.bodySmall,
                          ),
                          value: !_affectWalletBalance,
                          onChanged: (alreadyInWallet) => setState(
                            () => _affectWalletBalance = !alreadyInWallet,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _periodCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Pay Period',
                                hintText: 'Nov 2nd Half 2026',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _employerCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Employer',
                                hintText: 'Company name',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (profile != null) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ActionChip(
                              avatar: const Icon(
                                Icons.flash_on_rounded,
                                size: 15,
                              ),
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                'Fill ${profile.firstPaydayDay}th Cutoff',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onPressed: () {
                                final dt =
                                    DateTime.tryParse(_paydayDate) ?? DateTime.now();
                                final fakeFirst =
                                    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${profile.firstPaydayDay.clamp(1, 28).toString().padLeft(2, '0')}';
                                _applyProfileTemplate(
                                  profile: profile,
                                  accounts: accounts,
                                  spec: spec,
                                  overridePaydayDate: fakeFirst,
                                );
                              },
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.flash_on_rounded,
                                size: 15,
                              ),
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                'Fill ${profile.secondPaydayDay}th Cutoff',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onPressed: () {
                                final dt =
                                    DateTime.tryParse(_paydayDate) ?? DateTime.now();
                                final fakeSecond =
                                    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${profile.secondPaydayDay.clamp(1, 28).toString().padLeft(2, '0')}';
                                _applyProfileTemplate(
                                  profile: profile,
                                  accounts: accounts,
                                  spec: spec,
                                  overridePaydayDate: fakeSecond,
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),

                      // SECTION 1: Basic Pay & Other Compensation
                      _buildSectionHeader(
                        theme: theme,
                        title: 'BASIC PAY & COMPENSATION',
                        totalMinor: totals.taxableEarningsMinor,
                        spec: spec,
                        accent: const Color(0xFF10B981),
                      ),
                      const SizedBox(height: 6),
                      for (final row in taxableRows)
                        _buildLineCard(
                          theme: theme,
                          row: row,
                          spec: spec,
                          accountOptions: incomeAccounts,
                          allAccounts: accounts,
                          profile: profile,
                          domainLines: domainLines,
                          targetNetMinor: pendingNet,
                        ),
                      _QuickPresetChips(
                        presets: const [
                          'Basic pay',
                          'Overtime pay',
                          'Bonus / 13th Month',
                          'Vacation leave pay',
                          'Differential pay',
                          'Payroll adjustments',
                        ],
                        onPick: (label) => _addLine(
                          category: PayslipLineCategory.earningTaxable,
                          label: label,
                          accountUuid: resolved.grossSalary,
                        ),
                        onCustom: () => _addLine(
                          category: PayslipLineCategory.earningTaxable,
                          label: '',
                          accountUuid: resolved.grossSalary,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // SECTION 2: Allowances / Others
                      _buildSectionHeader(
                        theme: theme,
                        title: 'ALLOWANCES / OTHERS',
                        totalMinor: totals.nonTaxableEarningsMinor,
                        spec: spec,
                        accent: const Color(0xFF14B8A6),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Employer combined Transpo & Meal on one line? Tap "Split" on that line to itemize them while matching the printed total.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final row in allowanceRows)
                        _buildLineCard(
                          theme: theme,
                          row: row,
                          spec: spec,
                          accountOptions: incomeAccounts,
                          allAccounts: accounts,
                          profile: profile,
                          domainLines: domainLines,
                          targetNetMinor: pendingNet,
                        ),
                      _QuickPresetChips(
                        presets: const [
                          'Transportation allowance',
                          'Meal allowance',
                          'Communication allowance',
                          'Rice allowance',
                        ],
                        onPick: (label) => _addLine(
                          category: PayslipLineCategory.earningNonTaxable,
                          label: label,
                          accountUuid: resolved.allowances,
                        ),
                        onCustom: () => _addLine(
                          category: PayslipLineCategory.earningNonTaxable,
                          label: '',
                          accountUuid: resolved.allowances,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // SECTION 3: Deductions
                      _buildSectionHeader(
                        theme: theme,
                        title: 'DEDUCTIONS',
                        totalMinor: totals.totalDeductionsMinor,
                        spec: spec,
                        accent: const Color(0xFFEF4444),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Compiled SSS/PHIC/HDMF works as a single statutory line, or tap "Split SSS/PHIC/HDMF" to break out each agency.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final row in deductionRows)
                        _buildLineCard(
                          theme: theme,
                          row: row,
                          spec: spec,
                          accountOptions: expenseAccounts,
                          allAccounts: accounts,
                          profile: profile,
                          domainLines: domainLines,
                          targetNetMinor: pendingNet,
                        ),
                      _QuickPresetChips(
                        presets: const [
                          'Withholding Tax',
                          'SSS, PHIC & HDMF Contributions',
                          'SSS / HDMF Loan',
                          'Other contributions & loans',
                          'Advances to O & E',
                          'Undertime',
                        ],
                        onPick: (label) {
                          final lower = label.toLowerCase();
                          if (lower.contains('withholding')) {
                            _addLine(
                              category: PayslipLineCategory.deductionTax,
                              label: label,
                              accountUuid: resolved.withholdingTax,
                            );
                          } else if (lower.contains('sss, phic') ||
                              lower.contains('contributions')) {
                            _addLine(
                              category: PayslipLineCategory.deductionStatutory,
                              label: label,
                              accountUuid: resolved.compiledStatutory,
                              isLumped: true,
                            );
                          } else {
                            _addLine(
                              category: PayslipLineCategory.deductionOther,
                              label: label,
                              accountUuid: resolved.otherDed,
                            );
                          }
                        },
                        onCustom: () => _addLine(
                          category: PayslipLineCategory.deductionOther,
                          label: '',
                          accountUuid: resolved.otherDed,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Optional Employer YTD Footer
                      HyperGlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Column(
                          children: [
                            InkWell(
                              onTap: () => setState(
                                () => _showEmployerYtd = !_showEmployerYtd,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.fact_check_outlined,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Employer YTD Footer (optional)',
                                      style:
                                          theme.textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    _showEmployerYtd
                                        ? Icons.expand_less_rounded
                                        : Icons.expand_more_rounded,
                                  ),
                                ],
                              ),
                            ),
                            if (_showEmployerYtd) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _empGrossYtdCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      decoration: InputDecoration(
                                        labelText:
                                            'Gross to Date (${spec.symbol})',
                                        hintText: '414670.09',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _empTaxYtdCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      decoration: InputDecoration(
                                        labelText:
                                            'Tax W/held YTD (${spec.symbol})',
                                        hintText: '15460.00',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _notesCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Notes (optional)',
                                  isDense: true,
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Sticky Reconciliation & Submit Bar
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: theme.dividerColor.withValues(alpha: 0.25),
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Computed Net Pay',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          formatMinor(totals.computedNetMinor, spec),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: totals.computedNetMinor > 0
                                ? const Color(0xFF10B981)
                                : theme.colorScheme.error,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    if (pendingNet != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            pendingDiff == 0
                                ? Icons.check_circle_rounded
                                : Icons.warning_amber_rounded,
                            size: 16,
                            color: pendingDiff == 0
                                ? const Color(0xFF10B981)
                                : const Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              pendingDiff == 0
                                  ? 'Matches deposited ${formatMinor(pendingNet, spec)} (wallet unchanged)'
                                  : 'Deposited ${formatMinor(pendingNet, spec)} · Diff ${formatMinor(pendingDiff, spec, showSign: true)}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: pendingDiff == 0
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFF59E0B),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (pendingDiff != 0 &&
                          primarySolveIdx != null &&
                          primarySolveAmt != null) ...[
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ActionChip(
                            avatar: const Icon(
                              Icons.auto_fix_high_rounded,
                              size: 16,
                              color: Color(0xFF0EA5E9),
                            ),
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              'Auto-solve ${_lines[primarySolveIdx].labelCtrl.text.trim()} → ${formatMinor(primarySolveAmt, spec)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            onPressed: () => _autoSolveLine(
                              _lines[primarySolveIdx],
                              solvedMinor: primarySolveAmt,
                              spec: spec,
                              profile: profile,
                            ),
                          ),
                        ),
                      ],
                      if (pendingDiff != 0)
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _allowNetUpdateOnPending,
                          onChanged: (v) => setState(
                            () => _allowNetUpdateOnPending = v ?? false,
                          ),
                          title: Text(
                            'Update bank deposit to ${formatMinor(totals.computedNetMinor, spec)}',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                    ],
                    if (profileChange != null) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                const Color(0xFF0EA5E9).withValues(alpha: 0.3),
                          ),
                        ),
                        child: CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: shouldUpdateProfile,
                          onChanged: (v) =>
                              setState(() => _applyProfileUpdate = v ?? false),
                          title: Text(
                            _describeProfileChange(profileChange, spec),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: profileChange.isLikelyYearEndTaxAdjustment
                              ? Text(
                                  'Looks like a year-end W/Tax adjustment — left unchecked so your regular cutoff default stays unchanged.',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10.5,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                )
                              : (profileChange.newPhStatutory != null
                                  ? Text(
                                      'Logs in Salary History & updates PH statutory to ${formatMinor(profileChange.newPhStatutory!.totalMinor, spec)}/mo.',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        fontSize: 10.5,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    )
                                  : null),
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _saving
                          ? null
                          : () => _submit(
                                spec,
                                profileChange: profileChange,
                                shouldUpdateProfile: shouldUpdateProfile,
                                expectedDepositNetMinor: pendingNet,
                              ),
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                        _isCompletingPending
                            ? 'Save & Reconcile Payslip'
                            : (_isEditingCompleted
                                ? 'Update Payslip'
                                : 'Save Payslip'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _describeProfileChange(
    PayrollProfileChangeSuggestion change,
    CurrencySpec spec,
  ) {
    final parts = <String>[];
    if (change.newBasicPayPerCutoffMinor != null) {
      parts.add(
        'Base Pay → ${formatMinor(change.newBasicPayPerCutoffMinor!, spec)}/cutoff',
      );
    }
    if (change.newWithholdingTaxMinor != null) {
      parts.add(
        'W/Tax → ${formatMinor(change.newWithholdingTaxMinor!, spec)}',
      );
    }
    for (final a in change.updatedAllowances) {
      parts.add('${a.label} → ${formatMinor(a.amountMinor, spec)}');
    }
    return 'Update Payroll Profile (${parts.join(' · ')})';
  }

  Widget _buildSectionHeader({
    required ThemeData theme,
    required String title,
    required int totalMinor,
    required CurrencySpec spec,
    required Color accent,
  }) {
    return Row(
      children: [
        Expanded(child: HyperSectionLabel(title)),
        Text(
          formatMinor(totalMinor, spec),
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: accent,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildLineCard({
    required ThemeData theme,
    required _EditablePayslipLine row,
    required CurrencySpec spec,
    required List<LedgerAccount> accountOptions,
    required List<LedgerAccount> allAccounts,
    required PayrollProfile? profile,
    required List<PayslipLineItem> domainLines,
    required int? targetNetMinor,
  }) {
    final parentMinor = parseMinorInput(row.amountCtrl.text, spec) ?? 0;
    final splitSum = row.subSplits.fold<int>(
      0,
      (s, x) => s + (parseMinorInput(x.amountCtrl.text, spec) ?? 0),
    );
    final splitVariance = parentMinor - splitSum;

    final rowIdx = _lines.indexOf(row);
    final solvedLineMinor = (targetNetMinor != null && rowIdx >= 0)
        ? PayslipCalculator.computeAutoSolveLineAmount(
            lines: domainLines,
            targetIndex: rowIdx,
            targetNetMinor: targetNetMinor,
          )
        : null;

    final isStatutory = row.category == PayslipLineCategory.deductionStatutory;
    final isAllowance = row.category == PayslipLineCategory.earningNonTaxable;
    final splitButtonLabel = row.subSplits.isNotEmpty
        ? 'Add split'
        : (isAllowance
            ? 'Split Transpo + Meal'
            : (isStatutory ? 'Split SSS / PHIC / HDMF' : 'Split line'));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: HyperGlassCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: row.labelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Printed Line',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: row.amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: spec.symbol,
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Remove line',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() {
                    _lines.remove(row);
                    row.dispose();
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue:
                        accountOptions.any((a) => a.uuid == row.accountUuid)
                            ? row.accountUuid
                            : null,
                    decoration: const InputDecoration(
                      labelText: 'Ledger Account',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    items: [
                      for (final a in accountOptions)
                        DropdownMenuItem(
                          value: a.uuid,
                          child: Text(
                            a.name,
                            style: theme.textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => row.accountUuid = v),
                  ),
                ),
                const SizedBox(width: 6),
                if (solvedLineMinor != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip:
                        'Auto-solve to ${formatMinor(solvedLineMinor, spec)}',
                    icon: const Icon(
                      Icons.auto_fix_high_rounded,
                      size: 17,
                      color: Color(0xFF0EA5E9),
                    ),
                    onPressed: () => _autoSolveLine(
                      row,
                      solvedMinor: solvedLineMinor,
                      spec: spec,
                      profile: profile,
                    ),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () {
                    if (row.subSplits.isNotEmpty) {
                      _enableCustomSubSplit(row);
                    } else if (isAllowance) {
                      _enableAllowanceTranspoMealSplit(row, spec, profile);
                    } else if (isStatutory) {
                      _enableStatutoryAgencySplit(
                        row,
                        allAccounts,
                        spec,
                        profile,
                      );
                    } else {
                      _enableCustomSubSplit(row);
                    }
                  },
                  icon: const Icon(Icons.call_split_rounded, size: 16),
                  label: Text(
                    splitButtonLabel,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
            if (isStatutory && row.subSplits.isEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.layers_rounded,
                    size: 13,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Compiled statutory line — counts toward YTD Statutory as-is, or split per agency.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (row.subSplits.isNotEmpty) ...[
              const Divider(height: 16),
              Row(
                children: [
                  Icon(
                    splitVariance == 0
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    size: 14,
                    color: splitVariance == 0
                        ? const Color(0xFF10B981)
                        : const Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      splitVariance == 0
                          ? 'Itemized breakdown matches ${formatMinor(parentMinor, spec)}'
                          : 'Remaining to assign: ${formatMinor(splitVariance, spec, showSign: true)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: splitVariance == 0
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF59E0B),
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: () => setState(() {
                      for (final s in row.subSplits) {
                        s.dispose();
                      }
                      row.subSplits.clear();
                      if (!isStatutory) row.isLumped = false;
                    }),
                    child: const Text(
                      'Clear split',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < row.subSplits.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(
                              Icons.subdirectory_arrow_right_rounded,
                              size: 16,
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: row.subSplits[i].labelCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Itemized Label',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: row.subSplits[i].amountCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: spec.symbol,
                                isDense: true,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Fill remaining balance',
                            icon: const Icon(
                              Icons.auto_fix_high_rounded,
                              size: 16,
                            ),
                            onPressed: () => _fillRemainingOnSplit(
                              row,
                              row.subSplits[i],
                              spec,
                            ),
                          ),
                          if (row.subSplits.length > 1)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.remove_circle_outline_rounded,
                                size: 16,
                              ),
                              onPressed: () => setState(() {
                                row.subSplits.removeAt(i).dispose();
                              }),
                            ),
                        ],
                      ),
                      if (isStatutory) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 22),
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: accountOptions.any(
                              (a) => a.uuid == row.subSplits[i].accountUuid,
                            )
                                ? row.subSplits[i].accountUuid
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Agency Account',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                            ),
                            items: [
                              for (final a in accountOptions)
                                DropdownMenuItem(
                                  value: a.uuid,
                                  child: Text(
                                    a.name,
                                    style: theme.textTheme.bodySmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(
                              () => row.subSplits[i].accountUuid = v,
                            ),
                          ),
                        ),
                      ],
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

class _QuickPresetChips extends StatelessWidget {
  final List<String> presets;
  final ValueChanged<String> onPick;
  final VoidCallback onCustom;

  const _QuickPresetChips({
    required this.presets,
    required this.onPick,
    required this.onCustom,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final label in presets)
          ActionChip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.add_rounded, size: 14),
            label: Text(label, style: const TextStyle(fontSize: 11.5)),
            onPressed: () => onPick(label),
          ),
        ActionChip(
          visualDensity: VisualDensity.compact,
          avatar: const Icon(Icons.edit_note_rounded, size: 14),
          label: const Text('Custom', style: TextStyle(fontSize: 11.5)),
          onPressed: onCustom,
        ),
      ],
    );
  }
}

// ===========================================================================
// Payslip Detail Sheet (Full Structured Breakdown + Actions)
// ===========================================================================

class _PayslipDetailSheet extends ConsumerWidget {
  final PayslipRecord payslip;

  const _PayslipDetailSheet({required this.payslip});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final accById = {for (final a in accounts) a.uuid: a};
    final spec = resolveCurrencySpec(currencies, payslip.currencyCode);
    final depositAcc = accById[payslip.depositAccountUuid];
    final totals = PayslipCalculator.summarizeLines(payslip.lines);
    final delay = payslip.delayDays;

    final taxableLines = payslip.lines
        .where((l) => l.category == PayslipLineCategory.earningTaxable)
        .toList();
    final allowanceLines = payslip.lines
        .where((l) => l.category == PayslipLineCategory.earningNonTaxable)
        .toList();
    final deductionLines =
        payslip.lines.where((l) => l.category.isDeduction).toList();

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HyperSheetHandle(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          payslip.periodLabel ??
                              formatHumanDate(payslip.paydayDate),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (payslip.employerName != null)
                              payslip.employerName!,
                            'Paid ${formatHumanDate(payslip.paydayDate)}',
                            if (depositAcc != null) depositAcc.name,
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (payslip.payslipReceivedDate != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            delay != null && delay > 0
                                ? 'Payslip received ${formatHumanDate(payslip.payslipReceivedDate!)} (+${delay}d after payday)'
                                : 'Payslip received ${formatHumanDate(payslip.payslipReceivedDate!)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: delay != null && delay > 0
                                  ? const Color(0xFFF59E0B)
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Text(
                    formatMinor(payslip.netPayMinor, spec),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF10B981),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (payslip.isPending) ...[
                HyperGlassCard(
                  tintColor: const Color(0xFFF59E0B),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Waiting for Payslip Document',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Your net deposit of ${formatMinor(payslip.netPayMinor, spec)} is already counted in ${depositAcc?.name ?? 'your wallet'}. Add the payslip breakdown when HR emails it.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ] else ...[
                if (taxableLines.isNotEmpty)
                  _DetailSectionCard(
                    title: 'BASIC PAY & COMPENSATION',
                    totalMinor: totals.taxableEarningsMinor,
                    accent: const Color(0xFF10B981),
                    lines: taxableLines,
                    spec: spec,
                  ),
                if (allowanceLines.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _DetailSectionCard(
                    title: 'ALLOWANCES / OTHERS',
                    totalMinor: totals.nonTaxableEarningsMinor,
                    accent: const Color(0xFF14B8A6),
                    lines: allowanceLines,
                    spec: spec,
                  ),
                ],
                if (deductionLines.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _DetailSectionCard(
                    title: 'DEDUCTIONS',
                    totalMinor: totals.totalDeductionsMinor,
                    accent: const Color(0xFFEF4444),
                    lines: deductionLines,
                    spec: spec,
                  ),
                ],
                if (payslip.employerGrossYtdMinor != null ||
                    payslip.employerTaxWithheldYtdMinor != null) ...[
                  const SizedBox(height: 10),
                  HyperGlassCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const HyperSectionLabel('EMPLOYER PRINTED YTD'),
                        const SizedBox(height: 6),
                        if (payslip.employerGrossYtdMinor != null)
                          _DetailKeyVal(
                            label: 'Gross compensation to date',
                            value: formatMinor(
                              payslip.employerGrossYtdMinor!,
                              spec,
                            ),
                          ),
                        if (payslip.employerTaxWithheldYtdMinor != null)
                          _DetailKeyVal(
                            label: 'Tax w/held to date',
                            value: formatMinor(
                              payslip.employerTaxWithheldYtdMinor!,
                              spec,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
              if (payslip.notes != null && payslip.notes!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Notes: ${payslip.notes!}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        showPayslipEditorSheet(
                          context,
                          ref,
                          existing: payslip,
                        );
                      },
                      icon: Icon(
                        payslip.isPending
                            ? Icons.playlist_add_check_rounded
                            : Icons.edit_rounded,
                        size: 18,
                      ),
                      label: Text(
                        payslip.isPending ? 'Add Payslip' : 'Edit',
                      ),
                    ),
                  ),
                  if (payslip.linkedEntryUuid != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        final entryId = payslip.linkedEntryUuid!;
                        Navigator.of(context).pop();
                        showEntryDetailSheet(context, ref, entryId);
                      },
                      icon: const Icon(Icons.receipt_long_rounded, size: 18),
                      label: const Text('Entry'),
                    ),
                  ],
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Delete payslip',
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Delete payslip?'),
                          content: const Text(
                            'This will remove the payslip record and void its linked salary journal entry.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dCtx).pop(false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(dCtx).pop(true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true) return;
                      await ref
                          .read(payslipRepositoryProvider)
                          .deletePayslip(payslip.uuid);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailSectionCard extends StatelessWidget {
  final String title;
  final int totalMinor;
  final Color accent;
  final List<PayslipLineItem> lines;
  final CurrencySpec spec;

  const _DetailSectionCard({
    required this.title,
    required this.totalMinor,
    required this.accent,
    required this.lines,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: HyperSectionLabel(title)),
              Text(
                formatMinor(totalMinor, spec),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        lines[i].label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (lines[i].isLumped && !lines[i].hasSubSplits)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Compiled',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  formatMinor(lines[i].amountMinor, spec),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (lines[i].hasSubSplits)
              Padding(
                padding: const EdgeInsets.only(left: 14, top: 4),
                child: Column(
                  children: [
                    for (final s in lines[i].subSplits)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          children: [
                            Icon(
                              Icons.subdirectory_arrow_right_rounded,
                              size: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                s.label,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Text(
                              formatMinor(s.amountMinor, spec),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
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
    );
  }
}

class _DetailKeyVal extends StatelessWidget {
  final String label;
  final String value;

  const _DetailKeyVal({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Expandable card inside [_PayslipEditorSheet] allowing users to link or
/// combine multiple bank deposits (other pending payslips and/or standalone
/// recent income entries) into one itemized payslip without shifting wallet
/// balances.
class _CombineDepositsCard extends StatefulWidget {
  final String? primaryLabel;
  final List<PayslipRecord> otherPendingPayslips;
  final List<({EntryWithDetails details, int amountMinor, String accountName})>
      unlinkedDeposits;
  final Set<String> selectedPendingUuids;
  final Set<String> selectedEntryUuids;
  final CurrencySpec spec;
  final String Function(String accountUuid) accountNameFor;
  final void Function(String uuid, bool selected) onTogglePending;
  final void Function(String uuid, bool selected) onToggleEntry;

  const _CombineDepositsCard({
    required this.primaryLabel,
    required this.otherPendingPayslips,
    required this.unlinkedDeposits,
    required this.selectedPendingUuids,
    required this.selectedEntryUuids,
    required this.spec,
    required this.accountNameFor,
    required this.onTogglePending,
    required this.onToggleEntry,
  });

  @override
  State<_CombineDepositsCard> createState() => _CombineDepositsCardState();
}

class _CombineDepositsCardState extends State<_CombineDepositsCard> {
  late bool _expanded = widget.selectedPendingUuids.isNotEmpty ||
      widget.selectedEntryUuids.isNotEmpty ||
      widget.otherPendingPayslips.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extraCount =
        widget.selectedPendingUuids.length + widget.selectedEntryUuids.length;
    const accent = Color(0xFF0EA5E9);

    return Container(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: extraCount > 0 ? 0.45 : 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.call_merge_rounded,
                    size: 18,
                    color: accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          extraCount > 0
                              ? 'Combined Deposits (+$extraCount linked)'
                              : 'Combine Multiple Bank Deposits',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                        Text(
                          'Split payday (e.g. salary + bonus)? Link deposits into this 1 payslip.',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.primaryLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: Color(0xFF10B981),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Primary: ${widget.primaryLabel}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (widget.otherPendingPayslips.isNotEmpty) ...[
                    Text(
                      'OTHER PENDING PAYSLIPS',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final p in widget.otherPendingPayslips)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: widget.selectedPendingUuids.contains(p.uuid),
                        onChanged: (v) =>
                            widget.onTogglePending(p.uuid, v ?? false),
                        title: Text(
                          '${formatMinor(p.netPayMinor, widget.spec)} · ${formatHumanDate(p.paydayDate)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        subtitle: Text(
                          [
                            widget.accountNameFor(p.depositAccountUuid),
                            if (p.periodLabel != null &&
                                p.periodLabel!.trim().isNotEmpty)
                              p.periodLabel!.trim(),
                          ].join(' · '),
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                  if (widget.unlinkedDeposits.isNotEmpty) ...[
                    if (widget.otherPendingPayslips.isNotEmpty)
                      const SizedBox(height: 6),
                    Text(
                      'RECENT UNLINKED INCOME DEPOSITS',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final d in widget.unlinkedDeposits.take(8))
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: widget.selectedEntryUuids
                            .contains(d.details.entry.uuid),
                        onChanged: (v) => widget.onToggleEntry(
                          d.details.entry.uuid,
                          v ?? false,
                        ),
                        title: Text(
                          '${formatMinor(d.amountMinor, widget.spec)} · ${formatHumanDate(d.details.entry.date)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        subtitle: Text(
                          [
                            d.accountName,
                            if (d.details.entry.memo != null &&
                                d.details.entry.memo!.trim().isNotEmpty)
                              d.details.entry.memo!.trim(),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
