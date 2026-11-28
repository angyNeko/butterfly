import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../../../core/utils/money_format.dart';
import '../../../accounts/models/account_model.dart';
import '../../../categories/controllers/categories_controller.dart';
import '../../../categories/models/category_model.dart';
import '../../controllers/installments_controller.dart';
import '../../models/installment_plan_model.dart';

/// Opens a modal sheet to create a Split Bill / Installment plan on [account]
/// (e.g., Atome 3-Pay, Luvit 3–6 mo, Maya CC installment).
/// Users simply enter the amount (per mini or total), pick the term, and tick
/// whichever minis have already been paid.
Future<InstallmentPlan?> showAddInstallmentPlanSheet(
  BuildContext context, {
  required Account account,
}) {
  return showModalBottomSheet<InstallmentPlan>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _AddInstallmentPlanSheet(account: account),
  );
}

class _AddInstallmentPlanSheet extends ConsumerStatefulWidget {
  final Account account;

  const _AddInstallmentPlanSheet({required this.account});

  @override
  ConsumerState<_AddInstallmentPlanSheet> createState() =>
      _AddInstallmentPlanSheetState();
}

class _AddInstallmentPlanSheetState
    extends ConsumerState<_AddInstallmentPlanSheet> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _customTermCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  /// `false` = user enters Total Bill (default); `true` = user enters Per Mini.
  bool _perMiniMode = false;
  InstallmentFrequency _frequency = InstallmentFrequency.monthly;
  int _termMonths = 3;
  DateTime _firstDueDate = DateTime.now();
  final Set<int> _paidIndices = <int>{};
  bool _alreadyInCardBalance = false;
  String? _selectedCategoryId;
  bool _saving = false;

  static const List<int> _monthlyPresetTerms = [3, 6, 9, 12];
  static const List<int> _frequentPresetTerms = [6, 12, 18, 24];

  List<int> get _presetTerms => _frequency == InstallmentFrequency.monthly
      ? _monthlyPresetTerms
      : _frequentPresetTerms;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _customTermCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double get _rawAmount =>
      double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;

  double get _totalAmount {
    if (_rawAmount <= 0) return 0.0;
    return _perMiniMode ? _rawAmount * _termMonths : _rawAmount;
  }

  List<InstallmentMini> get _previewMinis {
    if (_totalAmount <= 0) return const [];
    return InstallmentPlan.generateMinis(
      totalAmount: _totalAmount,
      termMonths: _termMonths,
      firstDueDate: _firstDueDate,
      frequency: _frequency,
      initiallyPaidIndices: _paidIndices,
    );
  }

  double get _remainingAmount => _previewMinis
      .where((m) => !m.paid)
      .fold<double>(0.0, (s, m) => s + m.amount);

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

  Future<void> _submit() async {
    if (_totalAmount <= 0) return;
    setState(() => _saving = true);
    try {
      final plan = await ref
          .read(installmentsControllerProvider.notifier)
          .createPlan(
            account: widget.account,
            title: _titleCtrl.text.trim().isEmpty
                ? '${widget.account.name} Split Bill'
                : _titleCtrl.text.trim(),
            totalAmount: _totalAmount,
            termMonths: _termMonths,
            firstDueDate: _firstDueDate,
            frequency: _frequency,
            initiallyPaidIndices: Set<int>.from(_paidIndices),
            alreadyInCardBalance: _alreadyInCardBalance,
            categoryId: _selectedCategoryId,
            notes: _notesCtrl.text,
          );
      if (mounted) Navigator.pop(context, plan);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cur = widget.account.currency;
    final categories =
        ref.watch(categoriesControllerProvider).asData?.value ?? const [];
    final expenseCats = categories
        .where((c) => !c.archived && c.type != CategoryType.income)
        .toList();
    final minis = _previewMinis;
    final unpaidCount = minis.where((m) => !m.paid).length;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final freqHint = _frequencyHint;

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
                    backgroundColor: widget.account.color.withValues(
                      alpha: 0.16,
                    ),
                    foregroundColor: widget.account.color,
                    child: const Icon(Icons.calendar_month_outlined, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Split Bill / Installment',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.account.name,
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
                  TextField(
                    controller: _titleCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Plan Title',
                      hintText:
                          'e.g. ${widget.account.name} Shoes, Nov Statement',
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Amount input mode toggle (Total vs Per Mini)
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
                  if (freqHint != null) ...[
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
                            if (parsed != null && parsed >= 1 && parsed <= 48) {
                              _setTerm(parsed);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // First due date & optional category
                  Row(
                    children: [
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
                      if (expenseCats.isNotEmpty) ...[
                        const SizedBox(width: 10),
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
                    ],
                  ),
                  const SizedBox(height: 12),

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
                          : 'Locks unpaid balance on card now · counts in Daily Spend as each mini is paid',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    value: _alreadyInCardBalance,
                    onChanged: (v) => setState(() => _alreadyInCardBalance = v),
                  ),

                  // Interactive checklist of minis to tick what's already paid
                  if (minis.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tick Already-Paid Minis',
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
                              '$unpaidCount/$_termMonths unpaid · ${formatMoney(_remainingAmount, cur)}',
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
                    Card(
                      margin: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < minis.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            CheckboxListTile(
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _paidIndices.contains(minis[i].index),
                              onChanged: (checked) {
                                setState(() {
                                  if (checked == true) {
                                    _paidIndices.add(minis[i].index);
                                  } else {
                                    _paidIndices.remove(minis[i].index);
                                  }
                                });
                              },
                              title: Text(
                                'Mini ${minis[i].index}/$_termMonths · ${DateFormat.yMMMd().format(minis[i].dueDate)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  decoration:
                                      _paidIndices.contains(minis[i].index)
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              secondary: Text(
                                formatMoney(minis[i].amount, cur),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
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
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: (_saving || _totalAmount <= 0) ? null : _submit,
                    icon: const Icon(Icons.check),
                    label: Text(
                      _totalAmount > 0
                          ? 'Save Plan (${formatMoney(_remainingAmount, cur)} left)'
                          : 'Enter Amount to Save',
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
