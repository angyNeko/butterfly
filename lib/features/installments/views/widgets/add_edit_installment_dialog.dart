// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/money_format.dart';
import '../../../accounts/models/account_model.dart';
import '../../../categories/controllers/categories_controller.dart';
import '../../../categories/models/category_model.dart';
import '../../../receipts/controllers/receipts_controller.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../../settings/views/settings_view.dart';
import '../../controllers/installments_controller.dart';
import '../../models/installment_plan_model.dart';
import '../../services/ai_installment_parser.dart';

typedef InstallmentScanLoader = Future<ParsedInstallmentData?> Function();

/// Opens a modal sheet to create or edit an Installment plan on [account],
/// or a standalone loan/BNPL schedule when [account] is null
/// (e.g., Home Credit, GLoan, Maya Personal Loan, BillEase, LazPayLater, Atome).
/// Users can scan 1+ bill screenshots with Gemini AI, enter an equal split,
/// shift all due dates by ±1 month, or edit each mini's amount & due date.
Future<InstallmentPlan?> showAddInstallmentPlanSheet(
  BuildContext context, {
  Account? account,
  InstallmentPlan? existing,
  @visibleForTesting InstallmentScanLoader? scanOverride,
}) {
  return showModalBottomSheet<InstallmentPlan>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _AddInstallmentPlanSheet(
      account: account,
      existing: existing,
      scanOverride: scanOverride,
    ),
  );
}

class _AddInstallmentPlanSheet extends ConsumerStatefulWidget {
  final Account? account;
  final InstallmentPlan? existing;
  final InstallmentScanLoader? scanOverride;

  const _AddInstallmentPlanSheet({
    this.account,
    this.existing,
    this.scanOverride,
  });

  @override
  ConsumerState<_AddInstallmentPlanSheet> createState() =>
      _AddInstallmentPlanSheetState();
}

class _AddInstallmentPlanSheetState
    extends ConsumerState<_AddInstallmentPlanSheet> {
  final _titleCtrl = TextEditingController();
  final _providerCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _customTermCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _limitInterestCtrl = TextEditingController();

  static const List<String> _providerPresets = [
    'Home Credit',
    'GLoan',
    'Maya Personal Loan',
    'BillEase',
    'SB Salad',
    'LazPayLater',
    'Atome',
  ];

  /// `false` = user enters Total Bill (default); `true` = user enters Per Mini.
  bool _perMiniMode = false;
  InstallmentFrequency _frequency = InstallmentFrequency.monthly;
  int _termMonths = 3;
  DateTime _firstDueDate = DateTime.now();
  final Set<int> _paidIndices = <int>{};
  bool _alreadyInCardBalance = false;

  /// When `true`, installment interest/fees are tracked in Total Owed but do
  /// NOT consume the card's credit limit (e.g. LazPayLater Used Credit).
  bool _excludeInterestFromLimit = false;

  /// `false` = enter Used Credit (Principal); `true` = enter Interest / Fees.
  bool _inputAsInterestFee = false;
  String? _selectedCategoryId;
  bool _saving = false;

  /// When non-null, overrides equal-split generation with exact per-mini
  /// amounts & due dates (populated via Gemini screenshot scan or manual edits).
  List<InstallmentMini>? _customMinis;
  bool _scanning = false;
  String? _aiNote;
  double? _aiReportedTotalPayable;

  static const List<int> _monthlyPresetTerms = [3, 6, 9, 12];
  static const List<int> _frequentPresetTerms = [6, 12, 18, 24];

  bool get _isEditing => widget.existing != null;

  bool get _isStandaloneLoan => widget.account == null;

  bool get _isCustomSchedule => _customMinis != null;

  bool get _hasCreditLimit =>
      widget.account != null &&
      widget.account!.isCreditCard &&
      (widget.account!.creditLimit ?? 0) > 0;

  String get _currency =>
      widget.account?.currency ??
      widget.existing?.currency ??
      ref.read(currencyProvider);

  String get _providerLabel {
    if (widget.account != null) return widget.account!.name;
    final typed = _providerCtrl.text.trim();
    if (typed.isNotEmpty) return typed;
    return widget.existing?.effectiveProviderName ?? 'Standalone Loan';
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _titleCtrl.text = existing.title;
      _providerCtrl.text = existing.providerName ?? '';
      _notesCtrl.text = existing.notes ?? '';
      _frequency = existing.frequency;
      _selectedCategoryId =
          existing.categoryId ?? FinanceCategory.billsUtilitiesId;
      _alreadyInCardBalance =
          !_isStandaloneLoan && existing.alreadyInCardBalance;
      _termMonths = existing.termMonths;
      if (existing.minis.isNotEmpty) {
        final copied = existing.minis.map((m) => m.copyWith()).toList();
        _reindexCustomMinis(copied);
      }
      if (existing.hasExcludedInterest && _hasCreditLimit) {
        _excludeInterestFromLimit = true;
        _inputAsInterestFee = false;
        _limitInterestCtrl.text = existing.remainingPrincipal.toStringAsFixed(
          2,
        );
      }
    } else {
      _selectedCategoryId = FinanceCategory.billsUtilitiesId;
    }
  }

  double get _excludedInterestRatio {
    if (!_excludeInterestFromLimit || !_hasCreditLimit) return 0.0;
    final raw = double.tryParse(
      _limitInterestCtrl.text.trim().replaceAll(',', ''),
    );
    if (raw == null || raw < 0) return 0.0;
    return InstallmentPlan.computeExcludedInterestRatio(
      unpaidPayable: _remainingAmount,
      principalUsedCredit: _inputAsInterestFee ? null : raw,
      interestFees: _inputAsInterestFee ? raw : null,
    );
  }

  List<int> get _presetTerms => _frequency == InstallmentFrequency.monthly
      ? _monthlyPresetTerms
      : _frequentPresetTerms;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _providerCtrl.dispose();
    _amountCtrl.dispose();
    _customTermCtrl.dispose();
    _notesCtrl.dispose();
    _limitInterestCtrl.dispose();
    super.dispose();
  }

  double get _rawAmount =>
      double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;

  double get _totalAmount {
    if (_customMinis != null) {
      return _customMinis!.fold<double>(0.0, (s, m) => s + m.amount);
    }
    if (_rawAmount <= 0) return 0.0;
    return _perMiniMode ? _rawAmount * _termMonths : _rawAmount;
  }

  List<InstallmentMini> get _previewMinis {
    if (_customMinis != null) {
      return _customMinis!;
    }
    if (_totalAmount <= 0) return const [];
    return InstallmentPlan.generateMinis(
      totalAmount: _totalAmount,
      termMonths: _termMonths,
      firstDueDate: _firstDueDate,
      frequency: _frequency,
      initiallyPaidIndices: _paidIndices,
    );
  }

  int get _effectiveTermCount =>
      _customMinis != null ? _customMinis!.length : _termMonths;

  double get _remainingAmount =>
      _previewMinis.fold<double>(0.0, (s, m) => s + m.remainingAmount);

  static String _ordinal(int day) {
    if (day >= 11 && day <= 13) return '${day}th';
    switch (day % 10) {
      case 1:
        return '${day}st';
      case 2:
        return '${day}nd';
      case 3:
        return '${day}rd';
      default:
        return '${day}th';
    }
  }

  String? get _frequencyHint {
    switch (_frequency) {
      case InstallmentFrequency.monthly:
        return null;
      case InstallmentFrequency.semiMonthly:
        final (firstDay, secondDay) = InstallmentPlan.semiMonthlyDayPair(
          _firstDueDate,
        );
        final secondLabel = secondDay == 31 ? 'month-end' : _ordinal(secondDay);
        return '2×/month schedule: ${_ordinal(firstDay)} & $secondLabel each month';
      case InstallmentFrequency.biweekly:
        return 'Every 14 days starting ${DateFormat.MMMd().format(_firstDueDate)}';
    }
  }

  String _amountLabel(String cur) {
    if (!_perMiniMode) return 'Total Installment Amount ($cur)';
    switch (_frequency) {
      case InstallmentFrequency.monthly:
        return 'Monthly Mini Amount ($cur)';
      case InstallmentFrequency.semiMonthly:
        return 'Per-Payment Mini Amount ($cur)';
      case InstallmentFrequency.biweekly:
        return 'Biweekly Mini Amount ($cur)';
    }
  }

  String _amountHelper(String cur) {
    if (_totalAmount <= 0) {
      return 'Include any interest/fee in the amount if applicable';
    }
    if (_perMiniMode) {
      return switch (_frequency) {
        InstallmentFrequency.monthly =>
          'Total across $_termMonths mos: ${formatMoney(_totalAmount, cur)}',
        InstallmentFrequency.semiMonthly =>
          'Total across $_termMonths payments (2×/mo): ${formatMoney(_totalAmount, cur)}',
        InstallmentFrequency.biweekly =>
          'Total across $_termMonths payments (14d): ${formatMoney(_totalAmount, cur)}',
      };
    }
    final perMini = formatMoney(_totalAmount / _termMonths, cur);
    return switch (_frequency) {
      InstallmentFrequency.monthly => '≈ $perMini / month',
      InstallmentFrequency.semiMonthly => '≈ $perMini / payment (2×/mo)',
      InstallmentFrequency.biweekly => '≈ $perMini / payment (every 14d)',
    };
  }

  Future<void> _pickFirstDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _firstDueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _firstDueDate = picked);
    }
  }

  void _setTerm(int count) {
    final clamped = count.clamp(1, 48);
    setState(() {
      _termMonths = clamped;
      _paidIndices.removeWhere((i) => i > clamped);
    });
  }

  void _reindexCustomMinis(List<InstallmentMini> list) {
    list.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final reindexed = List<InstallmentMini>.generate(
      list.length,
      (i) => list[i].copyWith(index: i + 1),
    );
    _customMinis = reindexed;
    _termMonths = reindexed.length;
    _paidIndices
      ..clear()
      ..addAll(reindexed.where((m) => m.paid).map((m) => m.index));
    if (reindexed.isNotEmpty) {
      _firstDueDate = reindexed.first.dueDate;
    }
  }

  void _shiftAllDueDatesByMonths(int monthDelta) {
    setState(() {
      if (_customMinis != null) {
        final shifted = _customMinis!
            .map(
              (m) => m.copyWith(
                dueDate: InstallmentPlan.addMonthsClamped(
                  m.dueDate,
                  monthDelta,
                ),
              ),
            )
            .toList();
        _reindexCustomMinis(shifted);
      } else {
        _firstDueDate = InstallmentPlan.addMonthsClamped(
          _firstDueDate,
          monthDelta,
        );
      }
    });
  }

  void _switchToEqualSplit() {
    final currentTotal = _totalAmount;
    final currentCount = _effectiveTermCount.clamp(1, 48);
    setState(() {
      _customMinis = null;
      _aiNote = null;
      _aiReportedTotalPayable = null;
      _perMiniMode = false;
      _termMonths = currentCount;
      _amountCtrl.text = currentTotal > 0
          ? currentTotal.toStringAsFixed(2)
          : '';
    });
  }

  Future<void> _scanScreenshots({required bool merge}) async {
    if (_scanning) return;

    ParsedInstallmentData? parsed;
    if (widget.scanOverride != null) {
      setState(() => _scanning = true);
      try {
        parsed = await widget.scanOverride!();
      } catch (e) {
        if (mounted) {
          final msg = e.toString().replaceAll('Exception: ', '');
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Scan failed: $msg')));
        }
        return;
      } finally {
        if (mounted) setState(() => _scanning = false);
      }
    } else {
      final apiKey = await ref
          .read(receiptsControllerProvider.notifier)
          .getGeminiApiKey();
      if (apiKey.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Please set your Gemini API key in Settings first',
              ),
              action: SnackBarAction(
                label: 'Settings',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsView()),
                  );
                },
              ),
            ),
          );
        }
        return;
      }

      final picked = await ImagePicker().pickMultiImage();
      if (picked.isEmpty || !mounted) return;

      setState(() => _scanning = true);
      try {
        final files = picked.map((x) => File(x.path)).toList();
        parsed = await AiInstallmentParser.parseScreenshots(
          files,
          apiKey,
          accountNameHint: _providerLabel,
        );
      } catch (e) {
        if (mounted) {
          final msg = e.toString().replaceAll('Exception: ', '');
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Scan failed: $msg')));
        }
        return;
      } finally {
        if (mounted) setState(() => _scanning = false);
      }
    }

    if (parsed == null || !mounted) return;
    if (parsed.minis.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            parsed.note ?? 'No non-zero upcoming installments were found in the screenshot(s).',
          ),
        ),
      );
      return;
    }

    final result = parsed;
    setState(() {
      if (!merge || _titleCtrl.text.trim().isEmpty) {
        if (result.title != null && result.title!.isNotEmpty) {
          _titleCtrl.text = result.title!;
        }
      }
      if (!merge || _customMinis == null) {
        _frequency = result.frequency;
      }
      final merged = (merge && _customMinis != null)
          ? AiInstallmentParser.mergeMinis(_customMinis!, result.minis)
          : List<InstallmentMini>.generate(
              result.minis.length,
              (i) => result.minis[i].toInstallmentMini(i + 1),
            );
      _reindexCustomMinis(merged);
      if (result.totalPayable != null) {
        _aiReportedTotalPayable = result.totalPayable;
      }
      if (result.usedCredit != null && _hasCreditLimit) {
        _excludeInterestFromLimit = true;
        _inputAsInterestFee = false;
        _limitInterestCtrl.text = result.usedCredit!.toStringAsFixed(2);
      }
      _aiNote = result.note;
    });
  }

  Future<void> _editMini(int listIndex) async {
    final currentList = List<InstallmentMini>.from(_previewMinis);
    if (listIndex < 0 || listIndex >= currentList.length) return;
    final target = currentList[listIndex];
    final cur = _currency;

    final result = await _showMiniEditorDialog(
      title: 'Edit Mini ${target.index}/${currentList.length}',
      currency: cur,
      initialAmount: target.amount,
      initialDueDate: target.dueDate,
      allowDelete: currentList.length > 1,
    );
    if (result == null || !mounted) return;

    setState(() {
      if (result.deleted) {
        currentList.removeAt(listIndex);
      } else {
        currentList[listIndex] = target.copyWith(
          amount: result.amount,
          dueDate: result.dueDate!,
        );
      }
      _reindexCustomMinis(currentList);
    });
  }

  Future<void> _addCustomMini() async {
    final currentList = List<InstallmentMini>.from(_previewMinis);
    final cur = _currency;
    final defaultDate = currentList.isNotEmpty
        ? InstallmentPlan.dueDateAt(currentList.last.dueDate, 1, _frequency)
        : _firstDueDate;
    double defaultAmount = 0.0;
    if (_aiReportedTotalPayable != null) {
      final gap = _aiReportedTotalPayable! - _remainingAmount;
      if (gap > 0.005) defaultAmount = gap;
    }
    if (defaultAmount <= 0.005 && currentList.isNotEmpty) {
      defaultAmount = currentList.last.amount;
    }

    final result = await _showMiniEditorDialog(
      title: 'Add Mini ${currentList.length + 1}',
      currency: cur,
      initialAmount: defaultAmount,
      initialDueDate: defaultDate,
      allowDelete: false,
    );
    if (result == null || result.deleted || !mounted) return;

    setState(() {
      currentList.add(
        InstallmentMini(
          index: currentList.length + 1,
          amount: result.amount,
          dueDate: result.dueDate!,
        ),
      );
      _reindexCustomMinis(currentList);
    });
  }

  Future<_MiniEditResult?> _showMiniEditorDialog({
    required String title,
    required String currency,
    required double initialAmount,
    required DateTime initialDueDate,
    required bool allowDelete,
  }) {
    return showDialog<_MiniEditResult>(
      context: context,
      builder: (_) => _MiniEditorDialog(
        title: title,
        currency: currency,
        initialAmount: initialAmount,
        initialDueDate: initialDueDate,
        allowDelete: allowDelete,
      ),
    );
  }

  Future<void> _submit() async {
    if (_totalAmount <= 0 || _previewMinis.isEmpty) return;
    setState(() => _saving = true);
    try {
      final cleanTitle = _titleCtrl.text.trim().isEmpty
          ? '$_providerLabel ${_isStandaloneLoan ? 'Loan' : 'Installment'}'
          : _titleCtrl.text.trim();
      final cleanProvider = _isStandaloneLoan
          ? (_providerCtrl.text.trim().isEmpty
                ? null
                : _providerCtrl.text.trim())
          : null;
      final InstallmentPlan plan;
      if (_isEditing) {
        plan = await ref
            .read(installmentsControllerProvider.notifier)
            .updatePlan(
              account: widget.account,
              existing: widget.existing!,
              title: cleanTitle,
              providerName: cleanProvider,
              minis: _previewMinis,
              frequency: _frequency,
              excludedInterestRatio: _excludedInterestRatio,
              alreadyInCardBalance:
                  !_isStandaloneLoan && _alreadyInCardBalance,
              categoryId: _selectedCategoryId,
              notes: _notesCtrl.text,
            );
      } else {
        plan = await ref
            .read(installmentsControllerProvider.notifier)
            .createPlan(
              account: widget.account,
              title: cleanTitle,
              providerName: cleanProvider,
              currency: _currency,
              totalAmount: _totalAmount,
              termMonths: _effectiveTermCount,
              firstDueDate: _firstDueDate,
              frequency: _frequency,
              initiallyPaidIndices: Set<int>.from(_paidIndices),
              customMinis: _customMinis,
              excludedInterestRatio: _excludedInterestRatio,
              alreadyInCardBalance:
                  !_isStandaloneLoan && _alreadyInCardBalance,
              categoryId: _selectedCategoryId,
              notes: _notesCtrl.text,
            );
      }
      if (mounted) Navigator.pop(context, plan);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cur = _currency;
    final accentColor = widget.account?.color ?? theme.colorScheme.primary;
    final categories =
        ref.watch(categoriesControllerProvider).asData?.value ?? const [];
    final expenseCats = categories
        .where((c) => !c.archived && c.type != CategoryType.income)
        .toList();
    final minis = _previewMinis;
    final unpaidCount = minis.where((m) => !m.paid).length;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final freqHint = _frequencyHint;
    final unaccountedGap = _aiReportedTotalPayable != null
        ? (_aiReportedTotalPayable! - _remainingAmount)
        : 0.0;
    final hasGapWarning =
        _aiReportedTotalPayable != null && unaccountedGap.abs() > 1.0;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.86,
        minChildSize: 0.55,
        maxChildSize: 0.95,
        builder: (context, scrollController) => Column(
          children: [
            const HyperSheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: accentColor.withValues(
                      alpha: 0.16,
                    ),
                    foregroundColor: accentColor,
                    child: Icon(
                      _isStandaloneLoan
                          ? Icons.account_balance_outlined
                          : Icons.calendar_month_outlined,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isStandaloneLoan
                              ? (_isEditing
                                    ? 'Edit Loan / Plan'
                                    : 'New Loan / Plan')
                              : (_isEditing
                                    ? 'Edit Installment'
                                    : 'Add Installment'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _isStandaloneLoan
                              ? 'Standalone loan · no extra wallet needed'
                              : widget.account!.name,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                children: [
                  // Gemini Vision Screenshot Scanner Card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.28,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _scanning
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                    ),
                                  )
                                : Icon(
                                    Icons.auto_awesome,
                                    size: 18,
                                    color: theme.colorScheme.primary,
                                  ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _scanning
                                    ? 'Reading bill schedule with Gemini...'
                                    : 'Scan Bill Screenshot(s)',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (!_scanning && !_isCustomSchedule)
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                ),
                                onPressed: () => _scanScreenshots(merge: false),
                                child: const Text('Upload'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isCustomSchedule
                              ? (_aiNote ??
                                    'Custom schedule active · tap any mini to edit amount or due date.')
                              : 'Pick 1+ screenshots from LazPayLater, BillEase, Maya Loan, or Atome — Gemini extracts uneven bills & dates.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (_aiReportedTotalPayable != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                hasGapWarning
                                    ? Icons.info_outline_rounded
                                    : Icons.check_circle_outline_rounded,
                                size: 15,
                                color: hasGapWarning
                                    ? const Color(0xFFF59E0B)
                                    : Colors.green,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  hasGapWarning
                                      ? 'Scanned ${formatMoney(_remainingAmount, cur)} unpaid vs ${formatMoney(_aiReportedTotalPayable!, cur)} total payable (${formatMoney(unaccountedGap.abs(), cur)} ${unaccountedGap > 0 ? 'more below' : 'over'})'
                                      : 'Matches ${formatMoney(_aiReportedTotalPayable!, cur)} total payable on screenshot',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: hasGapWarning
                                        ? const Color(0xFFF59E0B)
                                        : Colors.green,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_isCustomSchedule && !_scanning) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => _scanScreenshots(merge: true),
                                icon: const Icon(
                                  Icons.add_photo_alternate_outlined,
                                  size: 16,
                                ),
                                label: const Text('Scan More'),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => _scanScreenshots(merge: false),
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Rescan'),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: _switchToEqualSplit,
                                child: const Text('Equal Split'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (_isStandaloneLoan) ...[
                    TextField(
                      controller: _providerCtrl,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Lender / Provider',
                        hintText: 'e.g. Home Credit, GLoan, BillEase, SB Salad',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in _providerPresets)
                          ChoiceChip(
                            label: Text(
                              preset,
                              style: const TextStyle(fontSize: 12),
                            ),
                            visualDensity: VisualDensity.compact,
                            selected:
                                _providerCtrl.text.trim().toLowerCase() ==
                                preset.toLowerCase(),
                            onSelected: (_) => setState(() {
                              _providerCtrl.text = preset;
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],

                  TextField(
                    controller: _titleCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: _isStandaloneLoan
                          ? 'Loan / Plan Title'
                          : 'Plan Title',
                      hintText: _isStandaloneLoan
                          ? 'e.g. XIAOMI Loan, Cash Loan, Laptop 12-mo'
                          : 'e.g. ${widget.account!.name} Shoes, Nov Statement',
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Equal-split inputs (hidden when custom per-mini schedule is active)
                  if (!_isCustomSchedule) ...[
                    HyperSegmentedControl<bool>(
                      selected: _perMiniMode,
                      segments: const [
                        HyperSegment<bool>(value: false, label: 'Total Amount'),
                        HyperSegment<bool>(value: true, label: 'Per Mini'),
                      ],
                      onChanged: (v) => setState(() => _perMiniMode = v),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _amountLabel(cur),
                        hintText: _perMiniMode ? 'e.g. 1000' : 'e.g. 3000',
                        helperText: _amountHelper(cur),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Payment cadence selector (Monthly, 2x/Month, Biweekly)
                  Text(
                    'Payment Schedule',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  HyperSegmentedControl<InstallmentFrequency>(
                    selected: _frequency,
                    segments: const [
                      HyperSegment<InstallmentFrequency>(
                        value: InstallmentFrequency.monthly,
                        label: 'Monthly',
                      ),
                      HyperSegment<InstallmentFrequency>(
                        value: InstallmentFrequency.semiMonthly,
                        label: '2× / Month',
                      ),
                      HyperSegment<InstallmentFrequency>(
                        value: InstallmentFrequency.biweekly,
                        label: 'Biweekly',
                      ),
                    ],
                    onChanged: (v) => setState(() => _frequency = v),
                  ),
                  if (!_isCustomSchedule && freqHint != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      freqHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  if (!_isCustomSchedule) ...[
                    // Term / payment count selector
                    Text(
                      _frequency == InstallmentFrequency.monthly
                          ? 'Installment Term'
                          : 'Number of Payments',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final count in _presetTerms)
                          ChoiceChip(
                            label: Text(
                              _frequency == InstallmentFrequency.monthly
                                  ? '$count mos'
                                  : '$count×',
                            ),
                            selected: _termMonths == count,
                            onSelected: (_) {
                              _customTermCtrl.clear();
                              _setTerm(count);
                            },
                          ),
                        SizedBox(
                          width: 84,
                          child: TextField(
                            controller: _customTermCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              hintText: 'Custom',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                            ),
                            onChanged: (raw) {
                              final parsed = int.tryParse(raw.trim());
                              if (parsed != null &&
                                  parsed >= 1 &&
                                  parsed <= 48) {
                                _setTerm(parsed);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],

                  // First due date (equal mode) & optional category
                  Row(
                    children: [
                      if (!_isCustomSchedule) ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickFirstDueDate,
                            icon: const Icon(Icons.event_outlined, size: 18),
                            label: Text(
                              '1st Due: ${DateFormat.MMMd().format(_firstDueDate)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (expenseCats.isNotEmpty) const SizedBox(width: 10),
                      ],
                      if (expenseCats.isNotEmpty)
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: _selectedCategoryId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Category',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('None'),
                              ),
                              for (final cat in expenseCats)
                                DropdownMenuItem<String?>(
                                  value: cat.categoryId,
                                  child: Text(
                                    cat.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedCategoryId = v),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (!_isStandaloneLoan)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Already in card balance',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        _alreadyInCardBalance
                            ? 'Converting already-logged swipes (won\'t add to Owed or Daily Spend again)'
                            : 'Locks unpaid balance on card now · counts in Bills Paid as each mini is paid',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      value: _alreadyInCardBalance,
                      onChanged: (v) =>
                          setState(() => _alreadyInCardBalance = v),
                    ),

                  if (_hasCreditLimit) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Interest doesn\'t use credit limit',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        _excludeInterestFromLimit
                            ? 'Total Owed tracks full payable · Available Credit reserves principal only'
                            : 'Turn on if your app only deducts principal (not fees) from your credit limit',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      value: _excludeInterestFromLimit,
                      onChanged: (v) =>
                          setState(() => _excludeInterestFromLimit = v),
                    ),
                    if (_excludeInterestFromLimit) ...[
                      HyperSegmentedControl<bool>(
                        selected: _inputAsInterestFee,
                        segments: const [
                          HyperSegment<bool>(
                            value: false,
                            label: 'Used Credit',
                          ),
                          HyperSegment<bool>(
                            value: true,
                            label: 'Interest / Fees',
                          ),
                        ],
                        onChanged: (v) => setState(() {
                          _inputAsInterestFee = v;
                          _limitInterestCtrl.clear();
                        }),
                      ),
                      const SizedBox(height: 8),
                      Builder(
                        builder: (context) {
                          final ratio = _excludedInterestRatio;
                          final excluded = _remainingAmount * ratio;
                          final principal = (_remainingAmount - excluded).clamp(
                            0.0,
                            _remainingAmount,
                          );
                          return TextField(
                            controller: _limitInterestCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: _inputAsInterestFee
                                  ? 'Interest / Fees Not in Limit ($cur)'
                                  : 'Used Credit / Principal ($cur)',
                              hintText: _inputAsInterestFee
                                  ? 'e.g. 2500'
                                  : 'e.g. 10000',
                              helperText: (_remainingAmount > 0 && ratio > 0)
                                  ? 'Uses ${formatMoney(principal, cur)} of limit · ${formatMoney(excluded, cur)} interest excluded'
                                  : 'Enter the principal deducted from your credit limit',
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],

                  // Interactive checklist of minis to tick paid or customize individually
                  if (minis.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Minis (Tick Paid / Tap Edit)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              '$unpaidCount/$_effectiveTermCount unpaid · ${formatMoney(_remainingAmount, cur)}',
                              maxLines: 1,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Shift all due dates:',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _shiftAllDueDatesByMonths(-1),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                          ),
                          icon: const Icon(
                            Icons.chevron_left_rounded,
                            size: 16,
                          ),
                          label: const Text('-1 mo'),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          onPressed: () => _shiftAllDueDatesByMonths(1),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                          ),
                          icon: const Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                          ),
                          iconAlignment: IconAlignment.end,
                          label: const Text('+1 mo'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < minis.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            CheckboxListTile(
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _isCustomSchedule
                                  ? minis[i].paid
                                  : _paidIndices.contains(minis[i].index),
                              onChanged: (checked) {
                                setState(() {
                                  if (_customMinis != null) {
                                    final nextPaid = checked == true;
                                    _customMinis![i] = _customMinis![i]
                                        .copyWith(
                                          paid: nextPaid,
                                          paidDate: nextPaid
                                              ? _customMinis![i].dueDate
                                              : null,
                                          clearPaidDate: !nextPaid,
                                        );
                                    if (nextPaid) {
                                      _paidIndices.add(_customMinis![i].index);
                                    } else {
                                      _paidIndices.remove(
                                        _customMinis![i].index,
                                      );
                                    }
                                  } else {
                                    if (checked == true) {
                                      _paidIndices.add(minis[i].index);
                                    } else {
                                      _paidIndices.remove(minis[i].index);
                                    }
                                  }
                                });
                              },
                              title: Text(
                                'Mini ${minis[i].index}/$_effectiveTermCount · ${DateFormat.yMMMd().format(minis[i].dueDate)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  decoration:
                                      (_isCustomSchedule
                                          ? minis[i].paid
                                          : _paidIndices.contains(
                                              minis[i].index,
                                            ))
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              secondary: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    formatMoney(minis[i].amount, cur),
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 16,
                                    ),
                                    tooltip: 'Edit mini ${minis[i].index}',
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.only(left: 4),
                                    constraints: const BoxConstraints(
                                      minWidth: 28,
                                      minHeight: 28,
                                    ),
                                    onPressed: () => _editMini(i),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const Divider(height: 1),
                          TextButton.icon(
                            onPressed: _addCustomMini,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add Mini'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed:
                        (_saving ||
                            _scanning ||
                            _totalAmount <= 0 ||
                            minis.isEmpty)
                        ? null
                        : _submit,
                    icon: const Icon(Icons.check),
                    label: Text(
                      _totalAmount > 0
                          ? (_isEditing
                                ? 'Save Changes (${formatMoney(_remainingAmount, cur)} left)'
                                : 'Save Plan (${formatMoney(_remainingAmount, cur)} left)')
                          : 'Enter Amount or Scan Screenshot',
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniEditorDialog extends StatefulWidget {
  final String title;
  final String currency;
  final double initialAmount;
  final DateTime initialDueDate;
  final bool allowDelete;

  const _MiniEditorDialog({
    required this.title,
    required this.currency,
    required this.initialAmount,
    required this.initialDueDate,
    required this.allowDelete,
  });

  @override
  State<_MiniEditorDialog> createState() => _MiniEditorDialogState();
}

class _MiniEditorDialogState extends State<_MiniEditorDialog> {
  late final TextEditingController _amountCtrl;
  late DateTime _selectedDate;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.initialAmount > 0
          ? widget.initialAmount.toStringAsFixed(2)
          : '',
    );
    _selectedDate = widget.initialDueDate;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _amountCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _errorText = null),
            decoration: InputDecoration(
              labelText: 'Mini Amount (${widget.currency})',
              prefixText: '${widget.currency} ',
              errorText: _errorText,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null && mounted) {
                setState(() => _selectedDate = picked);
              }
            },
            icon: const Icon(Icons.event_outlined, size: 18),
            label: Text('Due: ${DateFormat.yMMMd().format(_selectedDate)}'),
          ),
        ],
      ),
      actions: [
        if (widget.allowDelete)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () =>
                Navigator.pop(context, const _MiniEditResult.delete()),
            child: const Text('Remove'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = double.tryParse(
              _amountCtrl.text.trim().replaceAll(',', ''),
            );
            if (parsed == null || parsed <= 0.005) {
              setState(() => _errorText = 'Enter an amount greater than 0');
              return;
            }
            Navigator.pop(
              context,
              _MiniEditResult(
                amount: double.parse(parsed.toStringAsFixed(2)),
                dueDate: _selectedDate,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _MiniEditResult {
  final double amount;
  final DateTime? dueDate;
  final bool deleted;

  const _MiniEditResult({required this.amount, required this.dueDate})
    : deleted = false;

  const _MiniEditResult.delete() : amount = 0.0, dueDate = null, deleted = true;
}
