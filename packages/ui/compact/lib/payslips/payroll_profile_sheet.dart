// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

/// Opens the Saved Payroll Profile setup / editor sheet.
Future<String?> showPayrollProfileSheet(
  BuildContext context,
  WidgetRef ref, {
  PayrollProfile? existing,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _PayrollProfileSheet(existing: existing),
  );
}

/// Opens the chronological Salary History timeline sheet.
Future<void> showSalaryHistorySheet(
  BuildContext context,
  WidgetRef ref,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => const _SalaryHistorySheet(),
  );
}

class _AllowanceDraft {
  final String id;
  final TextEditingController labelCtrl;
  final TextEditingController amountCtrl;
  PayrollCutoffSchedule schedule;
  PayslipLineCategory category;
  bool isTranspoMealLumped;

  _AllowanceDraft({
    required this.id,
    required String label,
    required String amountText,
    required this.schedule,
    required this.category,
    required this.isTranspoMealLumped,
  })  : labelCtrl = TextEditingController(text: label),
        amountCtrl = TextEditingController(text: amountText);

  void dispose() {
    labelCtrl.dispose();
    amountCtrl.dispose();
  }
}

class _PayrollProfileSheet extends ConsumerStatefulWidget {
  final PayrollProfile? existing;

  const _PayrollProfileSheet({this.existing});

  @override
  ConsumerState<_PayrollProfileSheet> createState() =>
      _PayrollProfileSheetState();
}

class _PayrollProfileSheetState extends ConsumerState<_PayrollProfileSheet> {
  final TextEditingController _employerCtrl = TextEditingController();
  final TextEditingController _firstDayCtrl = TextEditingController(text: '10');
  final TextEditingController _secondDayCtrl = TextEditingController(text: '25');
  final TextEditingController _basicPayCtrl = TextEditingController();
  final TextEditingController _wtaxCtrl = TextEditingController();
  final TextEditingController _customStatCtrl = TextEditingController();
  final TextEditingController _splitPrimaryLabelCtrl =
      TextEditingController(text: 'Transportation Allowance');
  final TextEditingController _splitSecondaryLabelCtrl =
      TextEditingController(text: 'Meal Allowance');
  final TextEditingController _splitFixedCtrl = TextEditingController();

  String? _depositAccountUuid;
  StatutorySchedule _statutorySchedule = StatutorySchedule.secondCutoffOnly;
  bool _autoCalcPhStatutory = true;
  bool _autoUncompileStatutory = true;
  TranspoMealSplitMode _splitMode = TranspoMealSplitMode.none;
  int _splitPrimaryPct = 50;
  bool _overtimeOnSecondCutoff = true;
  bool _paydayAlertMatching = true;

  final List<_AllowanceDraft> _allowances = [];
  bool _initialized = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _employerCtrl.dispose();
    _firstDayCtrl.dispose();
    _secondDayCtrl.dispose();
    _basicPayCtrl.dispose();
    _wtaxCtrl.dispose();
    _customStatCtrl.dispose();
    _splitPrimaryLabelCtrl.dispose();
    _splitSecondaryLabelCtrl.dispose();
    _splitFixedCtrl.dispose();
    for (final a in _allowances) {
      a.dispose();
    }
    super.dispose();
  }

  void _hydrate(
    List<LedgerAccount> assetAccounts,
    List<PayslipRecord> payslips,
    CurrencySpec spec,
  ) {
    if (_initialized) return;
    _initialized = true;

    final existing = widget.existing;
    if (existing != null) {
      _employerCtrl.text = existing.employerName;
      _depositAccountUuid = existing.depositAccountUuid;
      _firstDayCtrl.text = '${existing.firstPaydayDay}';
      _secondDayCtrl.text = '${existing.secondPaydayDay}';
      _basicPayCtrl.text = editableMajor(existing.basicPayPerCutoffMinor, spec);
      _wtaxCtrl.text = existing.standardWithholdingTaxMinor > 0
          ? editableMajor(existing.standardWithholdingTaxMinor, spec)
          : '';
      _statutorySchedule = existing.statutorySchedule;
      _autoCalcPhStatutory = existing.autoCalcPhStatutory;
      _autoUncompileStatutory = existing.autoUncompileStatutory;
      if (existing.customStatutoryMinor != null &&
          existing.customStatutoryMinor! > 0) {
        _customStatCtrl.text =
            editableMajor(existing.customStatutoryMinor!, spec);
      }
      _splitMode = existing.transpoMealSplitMode;
      _splitPrimaryLabelCtrl.text = existing.transpoMealPrimaryLabel;
      _splitSecondaryLabelCtrl.text = existing.transpoMealSecondaryLabel;
      if (existing.transpoMealFixedMinor > 0) {
        _splitFixedCtrl.text =
            editableMajor(existing.transpoMealFixedMinor, spec);
      }
      _splitPrimaryPct = existing.transpoMealPrimaryPct;
      _overtimeOnSecondCutoff = existing.overtimeOnSecondCutoff;
      _paydayAlertMatching = existing.paydayAlertMatchingEnabled;
      for (final a in existing.allowances) {
        _allowances.add(
          _AllowanceDraft(
            id: a.id.isEmpty ? newUuidV7() : a.id,
            label: a.label,
            amountText: a.amountMinor > 0 ? editableMajor(a.amountMinor, spec) : '',
            schedule: a.schedule,
            category: a.category,
            isTranspoMealLumped: a.isTranspoMealLumped,
          ),
        );
      }
      return;
    }

    // Seed smart starter defaults from latest completed payslip if available.
    final latest = payslips.where((p) => p.isCompleted).firstOrNull;
    if (latest != null) {
      _prefillFromPayslip(latest, spec);
    } else {
      if (assetAccounts.isNotEmpty) {
        _depositAccountUuid = assetAccounts.first.uuid;
      }
      _allowances.addAll([
        _AllowanceDraft(
          id: newUuidV7(),
          label: 'Transportation allowance',
          amountText: '',
          schedule: PayrollCutoffSchedule.everyCutoff,
          category: PayslipLineCategory.earningNonTaxable,
          isTranspoMealLumped: true,
        ),
        _AllowanceDraft(
          id: newUuidV7(),
          label: 'Communication allowance',
          amountText: '',
          schedule: PayrollCutoffSchedule.everyCutoff,
          category: PayslipLineCategory.earningNonTaxable,
          isTranspoMealLumped: false,
        ),
        _AllowanceDraft(
          id: newUuidV7(),
          label: 'Rice allowance',
          amountText: '',
          schedule: PayrollCutoffSchedule.quarterlySecondCutoff,
          category: PayslipLineCategory.earningNonTaxable,
          isTranspoMealLumped: false,
        ),
      ]);
    }
  }

  void _prefillFromPayslip(PayslipRecord slip, CurrencySpec spec) {
    _employerCtrl.text = slip.employerName ?? '';
    _depositAccountUuid = slip.depositAccountUuid;
    final basic = slip.lines
        .where(
          (l) =>
              l.category == PayslipLineCategory.earningTaxable &&
              l.label.toLowerCase().contains('basic'),
        )
        .firstOrNull;
    if (basic != null && basic.amountMinor > 0) {
      _basicPayCtrl.text = editableMajor(basic.amountMinor, spec);
    }
    final wtax = slip.lines
        .where((l) => l.category == PayslipLineCategory.deductionTax)
        .firstOrNull;
    if (wtax != null && wtax.amountMinor > 0) {
      _wtaxCtrl.text = editableMajor(wtax.amountMinor, spec);
    }
    for (final a in _allowances) {
      a.dispose();
    }
    _allowances.clear();
    for (final line
        in slip.lines.where((l) => l.category == PayslipLineCategory.earningNonTaxable)) {
      final lower = line.label.toLowerCase();
      final isRice = lower.contains('rice');
      final isTranspo = lower.contains('transpo');
      _allowances.add(
        _AllowanceDraft(
          id: newUuidV7(),
          label: line.label,
          amountText: editableMajor(line.amountMinor, spec),
          schedule: isRice
              ? PayrollCutoffSchedule.quarterlySecondCutoff
              : PayrollCutoffSchedule.everyCutoff,
          category: line.category,
          isTranspoMealLumped: isTranspo,
        ),
      );
    }
  }

  void _addAllowanceRow() {
    setState(() {
      _allowances.add(
        _AllowanceDraft(
          id: newUuidV7(),
          label: '',
          amountText: '',
          schedule: PayrollCutoffSchedule.everyCutoff,
          category: PayslipLineCategory.earningNonTaxable,
          isTranspoMealLumped: false,
        ),
      );
    });
  }

  Future<void> _save(CurrencySpec spec) async {
    final employer = _employerCtrl.text.trim();
    if (employer.isEmpty) {
      setState(() => _error = 'Enter your employer name.');
      return;
    }
    final basicMinor = parseMinorInput(_basicPayCtrl.text, spec) ?? 0;
    if (basicMinor <= 0) {
      setState(() => _error = 'Enter your Base Pay per cutoff.');
      return;
    }
    final firstDay = (int.tryParse(_firstDayCtrl.text.trim()) ?? 10).clamp(1, 31);
    final secondDay =
        (int.tryParse(_secondDayCtrl.text.trim()) ?? 25).clamp(1, 31);
    final wtaxMinor = parseMinorInput(_wtaxCtrl.text, spec) ?? 0;
    final customStatMinor = _autoCalcPhStatutory
        ? null
        : (parseMinorInput(_customStatCtrl.text, spec) ?? 0);
    final fixedSplitMinor = parseMinorInput(_splitFixedCtrl.text, spec) ?? 0;

    final allowances = <PayrollAllowanceTemplate>[];
    for (final d in _allowances) {
      final label = d.labelCtrl.text.trim();
      if (label.isEmpty) continue;
      final amt = parseMinorInput(d.amountCtrl.text, spec) ?? 0;
      allowances.add(
        PayrollAllowanceTemplate(
          id: d.id,
          label: label,
          amountMinor: amt,
          schedule: d.schedule,
          category: d.category,
          isTranspoMealLumped: d.isTranspoMealLumped,
        ),
      );
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final profile = PayrollProfile(
        uuid: widget.existing?.uuid ?? '',
        employerName: employer,
        depositAccountUuid: _depositAccountUuid,
        currencyCode: spec.code,
        firstPaydayDay: firstDay,
        secondPaydayDay: secondDay,
        basicPayPerCutoffMinor: basicMinor,
        standardWithholdingTaxMinor: wtaxMinor,
        statutorySchedule: _statutorySchedule,
        autoCalcPhStatutory: _autoCalcPhStatutory,
        autoUncompileStatutory: _autoUncompileStatutory,
        customStatutoryMinor: customStatMinor,
        allowances: allowances,
        transpoMealSplitMode: _splitMode,
        transpoMealPrimaryLabel: _splitPrimaryLabelCtrl.text.trim().isEmpty
            ? 'Transportation Allowance'
            : _splitPrimaryLabelCtrl.text.trim(),
        transpoMealSecondaryLabel: _splitSecondaryLabelCtrl.text.trim().isEmpty
            ? 'Meal Allowance'
            : _splitSecondaryLabelCtrl.text.trim(),
        transpoMealFixedMinor: fixedSplitMinor,
        transpoMealPrimaryPct: _splitPrimaryPct,
        overtimeOnSecondCutoff: _overtimeOnSecondCutoff,
        paydayAlertMatchingEnabled: _paydayAlertMatching,
      );
      final savedId = await ref.read(payslipRepositoryProvider).saveProfile(
            profile,
            recordHistoryIfChanged: true,
          );
      if (mounted) Navigator.pop(context, savedId);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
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
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = resolveCurrencySpec(
      currencies,
      widget.existing?.currencyCode ?? prefs.activeCurrencyCode,
    );
    final assetAccounts = accounts
        .where((a) => !a.isSystem && !a.archived && a.nature == AccountNature.asset)
        .toList();

    _hydrate(assetAccounts, payslips, spec);

    final basicMinor = parseMinorInput(_basicPayCtrl.text, spec) ?? 0;
    final monthlyBasic = basicMinor * 2;
    final phMonthly = PhStatutoryCalculator.calculateMonthly(monthlyBasic);
    final latestCompleted = payslips.where((p) => p.isCompleted).firstOrNull;

    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 6,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.existing == null
                            ? 'Set Up Payroll Profile'
                            : 'Edit Payroll Profile',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Auto-fills 1st & 2nd cutoffs, PH statutory breakdown, and payday alert detection.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (latestCompleted != null && widget.existing != null)
                  IconButton(
                    tooltip: 'Pull values from latest payslip',
                    icon: const Icon(Icons.auto_fix_high_rounded),
                    onPressed: () => setState(
                      () => _prefillFromPayslip(latestCompleted, spec),
                    ),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: theme.colorScheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),

            // 1. Employer & Schedule
            TextField(
              controller: _employerCtrl,
              decoration: const InputDecoration(
                labelText: 'Employer Name',
                hintText: 'e.g. H. DE JESUS AND COMPANY',
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue:
                  assetAccounts.any((a) => a.uuid == _depositAccountUuid)
                      ? _depositAccountUuid
                      : null,
              decoration: const InputDecoration(
                labelText: 'Payroll Deposit Account',
              ),
              items: [
                for (final a in assetAccounts)
                  DropdownMenuItem(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _depositAccountUuid = v),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _firstDayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '1st Payday Day',
                      hintText: '10',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _secondDayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '2nd Payday Day',
                      hintText: '25',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 2. Base Salary & Withholding Tax
            const HyperSectionLabel('BASE PAY & TAX'),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _basicPayCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Basic Pay / Cutoff',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _wtaxCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Standard W/Tax',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
              ],
            ),
            if (monthlyBasic > 0) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.28),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.calculate_rounded,
                          size: 16,
                          color: Color(0xFF0EA5E9),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Monthly Basic: ${formatMinor(monthlyBasic, spec)}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0EA5E9),
                            ),
                          ),
                        ),
                        Text(
                          'PH Total: ${formatMinor(phMonthly.totalMinor, spec)}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'SSS (MSC ${formatMinor(phMonthly.sssMscMinor, spec)}): ${formatMinor(phMonthly.sssEmployeeMinor, spec)} · '
                      'PhilHealth: ${formatMinor(phMonthly.philHealthEmployeeMinor, spec)} · '
                      'Pag-IBIG: ${formatMinor(phMonthly.pagIbigEmployeeMinor, spec)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),

            // 3. Statutory Contributions Rules
            const HyperSectionLabel('STATUTORY CONTRIBUTIONS (SSS / PHIC / HDMF)'),
            const SizedBox(height: 6),
            DropdownButtonFormField<StatutorySchedule>(
              initialValue: _statutorySchedule,
              decoration: const InputDecoration(
                labelText: 'Deduction Schedule',
              ),
              items: [
                for (final s in StatutorySchedule.values)
                  DropdownMenuItem(value: s, child: Text(s.displayName)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _statutorySchedule = v);
              },
            ),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _autoCalcPhStatutory,
              onChanged: (v) => setState(() => _autoCalcPhStatutory = v),
              title: const Text(
                'Auto-calculate from Monthly Basic Pay',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              subtitle: const Text(
                'Uses 2025/2026 PH SSS 5%, PhilHealth 2.5%, Pag-IBIG 2% tables and updates automatically on raises',
                style: TextStyle(fontSize: 11),
              ),
            ),
            if (!_autoCalcPhStatutory) ...[
              TextField(
                controller: _customStatCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Fixed Statutory Amount',
                  prefixText: '${spec.symbol} ',
                ),
              ),
              const SizedBox(height: 6),
            ],
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _autoUncompileStatutory,
              onChanged: (v) => setState(() => _autoUncompileStatutory = v),
              title: const Text(
                'Auto-uncompile into SSS, PhilHealth & Pag-IBIG',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              subtitle: const Text(
                'Automatically breaks down compiled "SSS, PHIC & HDMF" into separate agency sub-splits & accounts',
                style: TextStyle(fontSize: 11),
              ),
            ),
            const SizedBox(height: 12),

            // 4. Recurring Allowances
            Row(
              children: [
                const Expanded(child: HyperSectionLabel('RECURRING ALLOWANCES')),
                TextButton.icon(
                  onPressed: _addAllowanceRow,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add'),
                ),
              ],
            ),
            for (var i = 0; i < _allowances.length; i++) ...[
              _buildAllowanceCard(i, _allowances[i], spec, theme),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),

            // 5. Lumped Transpo + Meal Auto-Split Rule
            const HyperSectionLabel('TRANSPO + MEAL AUTO-SPLIT RULE'),
            const SizedBox(height: 6),
            DropdownButtonFormField<TranspoMealSplitMode>(
              initialValue: _splitMode,
              decoration: const InputDecoration(
                labelText: 'How to split lumped allowance lines',
              ),
              items: [
                for (final m in TranspoMealSplitMode.values)
                  DropdownMenuItem(value: m, child: Text(m.displayName)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _splitMode = v);
              },
            ),
            if (_splitMode != TranspoMealSplitMode.none) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _splitPrimaryLabelCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Primary Label'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _splitSecondaryLabelCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Secondary Label'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_splitMode == TranspoMealSplitMode.percentageSplit) ...[
                Row(
                  children: [
                    Text(
                      '$_splitPrimaryPct% / ${100 - _splitPrimaryPct}%',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: _splitPrimaryPct.toDouble(),
                        min: 5,
                        max: 95,
                        divisions: 18,
                        onChanged: (v) =>
                            setState(() => _splitPrimaryPct = v.round()),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                TextField(
                  controller: _splitFixedCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: _splitMode ==
                            TranspoMealSplitMode.fixedPrimaryRemainderSecondary
                        ? 'Fixed ${_splitPrimaryLabelCtrl.text} Amount'
                        : 'Fixed ${_splitSecondaryLabelCtrl.text} Amount',
                    prefixText: '${spec.symbol} ',
                    helperText: 'Remaining balance goes automatically to the other label.',
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),

            // 6. Cutoff & Notification Smart Defaults
            const HyperSectionLabel('SMART AUTOMATION'),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _overtimeOnSecondCutoff,
              onChanged: (v) => setState(() => _overtimeOnSecondCutoff = v),
              title: const Text(
                'Overtime paid on 2nd cutoff only',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              subtitle: const Text(
                'Hides Overtime on 1st cutoff and focuses Auto-Solve on Transpo (1st) vs Overtime (2nd)',
                style: TextStyle(fontSize: 11),
              ),
            ),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _paydayAlertMatching,
              onChanged: (v) => setState(() => _paydayAlertMatching = v),
              title: const Text(
                'Match bank credit alerts near paydays',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              subtitle: const Text(
                'Offers 1-tap "Log Pending Payslip" on incoming payroll notifications',
                style: TextStyle(fontSize: 11),
              ),
            ),
            const SizedBox(height: 16),

            FilledButton.icon(
              onPressed: _saving ? null : () => _save(spec),
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_rounded),
              label: Text(
                widget.existing == null
                    ? 'Save Payroll Profile'
                    : 'Update Payroll Profile',
              ),
            ),
            if (widget.existing != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        await ref
                            .read(payslipRepositoryProvider)
                            .deleteProfile(widget.existing!.uuid);
                        if (context.mounted) Navigator.pop(context);
                      },
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: theme.colorScheme.error,
                ),
                label: Text(
                  'Remove Profile',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAllowanceCard(
    int index,
    _AllowanceDraft draft,
    CurrencySpec spec,
    ThemeData theme,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: draft.labelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Allowance Name',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: draft.amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Default',
                    prefixText: '${spec.symbol} ',
                    isDense: true,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  setState(() {
                    _allowances.removeAt(index).dispose();
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<PayrollCutoffSchedule>(
                  initialValue: draft.schedule,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Schedule',
                    isDense: true,
                  ),
                  items: [
                    for (final s in PayrollCutoffSchedule.values)
                      DropdownMenuItem(
                        value: s,
                        child: Text(s.displayName, style: const TextStyle(fontSize: 12)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => draft.schedule = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Lumped', style: TextStyle(fontSize: 11)),
                selected: draft.isTranspoMealLumped,
                onSelected: (v) => setState(() => draft.isTranspoMealLumped = v),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SalaryHistorySheet extends ConsumerWidget {
  const _SalaryHistorySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final history = ref.watch(salaryHistoryProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final profile = ref.watch(defaultPayrollProfileProvider);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = resolveCurrencySpec(
      currencies,
      profile?.currencyCode ?? prefs.activeCurrencyCode,
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      maxChildSize: 0.9,
      builder: (_, ctrl) => ListView(
        controller: ctrl,
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
        children: [
          const HyperSheetHandle(),
          Text(
            'Salary History',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            'Automatically logged whenever your base pay increases or changes.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          if (history.isEmpty)
            HyperGlassCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No salary history yet. Set up your Payroll Profile to start tracking base pay raises over time.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (var i = 0; i < history.length; i++) ...[
              _SalaryHistoryTile(
                entry: history[i],
                previous: i + 1 < history.length ? history[i + 1] : null,
                spec: spec,
                onDelete: () => ref
                    .read(payslipRepositoryProvider)
                    .deleteSalaryHistoryEntry(history[i].uuid),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _SalaryHistoryTile extends StatelessWidget {
  final SalaryHistoryEntry entry;
  final SalaryHistoryEntry? previous;
  final CurrencySpec spec;
  final VoidCallback onDelete;

  const _SalaryHistoryTile({
    required this.entry,
    required this.previous,
    required this.spec,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final delta = previous == null
        ? null
        : entry.basicPayPerCutoffMinor - previous!.basicPayPerCutoffMinor;
    final pct = (previous != null && previous!.basicPayPerCutoffMinor > 0)
        ? (delta! * 100.0 / previous!.basicPayPerCutoffMinor)
        : null;
    final isRaise = delta != null && delta > 0;
    final badgeColor = isRaise
        ? const Color(0xFF10B981)
        : (delta != null && delta < 0
            ? const Color(0xFFEF4444)
            : theme.colorScheme.primary);

    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isRaise ? Icons.trending_up_rounded : Icons.payments_rounded,
              size: 18,
              color: badgeColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${formatMinor(entry.monthlyBasicPayMinor, spec)}/mo',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (delta != null && delta != 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${delta > 0 ? '+' : ''}${pct != null ? '${pct.toStringAsFixed(1)}%' : formatMinor(delta, spec)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: badgeColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatMinor(entry.basicPayPerCutoffMinor, spec)} / cutoff · Effective ${formatHumanDate(entry.effectiveDate)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (entry.notes != null && entry.notes!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.notes!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Remove history entry',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
