// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';

/// Dedicated Wide (`>= 840dp`) Payslips workspace supporting:
/// - Two-stage salary deposit (no payslip yet) -> late payslip itemization.
/// - Compiled PH statutory deductions (`SSS, PHIC & HDMF`) and inline
///   sub-splitting of lumped lines (e.g. Transportation + Meal allowance).
class WidePayslipsView extends ConsumerStatefulWidget {
  const WidePayslipsView({super.key});

  @override
  ConsumerState<WidePayslipsView> createState() => _WidePayslipsViewState();
}

class _WidePayslipsViewState extends ConsumerState<WidePayslipsView> {
  int _selectedYear = DateTime.now().year;
  String? _selectedPayslipUuid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final payslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final taxYtd = ref.watch(taxYtdProvider(_selectedYear)).asData?.value;

    final accById = {for (final a in accounts) a.uuid: a};
    final pendingPayslips = payslips.where((p) => p.isPending).toList();
    final yearCompleted = payslips
        .where((p) => p.isCompleted && p.paydayYear == _selectedYear)
        .toList();

    final summary = PayslipCalculator.summarizeYear(
      payslips,
      year: _selectedYear,
      currencyCode: spec.code,
    );

    final selectedSlip = _selectedPayslipUuid == null
        ? yearCompleted.firstOrNull
        : payslips
            .where((p) => p.uuid == _selectedPayslipUuid)
            .firstOrNull;

    final today = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            HyperGlassCard(
              borderRadius: 99,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => setState(() => _selectedYear -= 1),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '$_selectedYear Payroll',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: _selectedYear >= today.year + 1
                        ? null
                        : () => setState(() => _selectedYear += 1),
                  ),
                ],
              ),
            ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: () => showWideQuickSalaryDialog(context, ref),
              icon: const Icon(Icons.schedule_send_rounded, size: 18),
              label: const Text('Log Salary (No Payslip)'),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: () => showWidePayslipEditorDialog(context, ref),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Full Payslip'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left column: YTD Payroll Summary + Itemized YTD Breakdown
              SizedBox(
                width: 360,
                child: ListView(
                  children: [
                    HyperGlassCard(
                      tintColor: const Color(0xFF10B981),
                      elevated: true,
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Net Take-Home ($_selectedYear)',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            wideFormatMinor(
                              summary.totalNetPayMinor > 0
                                  ? summary.totalNetPayMinor
                                  : (taxYtd == null
                                      ? 0
                                      : (taxYtd.taxableIncomeMinor +
                                          taxYtd.nonTaxableIncomeMinor -
                                          taxYtd.withholdingTaxMinor -
                                          taxYtd.statutoryDeductionsMinor)),
                              spec,
                            ),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${summary.completedCount} itemized${summary.pendingCount > 0 ? ' · ${summary.pendingCount} pending' : ''}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const Divider(height: 22),
                          _WideKvRow(
                            label: 'Taxable Gross',
                            value: wideFormatMinor(
                              taxYtd?.taxableIncomeMinor ??
                                  summary.taxableEarningsMinor,
                              spec,
                            ),
                            color: const Color(0xFF10B981),
                          ),
                          _WideKvRow(
                            label: 'Allowances / De Minimis',
                            value: wideFormatMinor(
                              taxYtd?.nonTaxableIncomeMinor ??
                                  summary.nonTaxableEarningsMinor,
                              spec,
                            ),
                            color: const Color(0xFF14B8A6),
                          ),
                          _WideKvRow(
                            label: 'Withholding Tax',
                            value: wideFormatMinor(
                              taxYtd?.withholdingTaxMinor ??
                                  summary.withholdingTaxMinor,
                              spec,
                            ),
                            color: const Color(0xFFEF4444),
                          ),
                          _WideKvRow(
                            label: 'Statutory (SSS/PHIC/HDMF)',
                            value: wideFormatMinor(
                              taxYtd?.statutoryDeductionsMinor ??
                                  summary.statutoryDeductionsMinor,
                              spec,
                            ),
                            color: const Color(0xFF0EA5E9),
                          ),
                          if (summary.latestEmployerGrossYtdMinor != null ||
                              summary.latestEmployerTaxWithheldYtdMinor !=
                                  null) ...[
                            const Divider(height: 20),
                            Text(
                              'EMPLOYER PRINTED YTD',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (summary.latestEmployerGrossYtdMinor != null)
                              _WideKvRow(
                                label: 'Gross Comp',
                                value: wideFormatMinor(
                                  summary.latestEmployerGrossYtdMinor!,
                                  spec,
                                ),
                              ),
                            if (summary.latestEmployerTaxWithheldYtdMinor !=
                                null)
                              _WideKvRow(
                                label: 'Tax W/held',
                                value: wideFormatMinor(
                                  summary.latestEmployerTaxWithheldYtdMinor!,
                                  spec,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    if (summary.itemizedEarnings.isNotEmpty ||
                        summary.itemizedDeductions.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const HyperSectionLabel('ITEMIZED YTD BREAKDOWN'),
                      const SizedBox(height: 6),
                      HyperGlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final b in summary.itemizedEarnings)
                              _WideKvRow(
                                label: b.isFromSubSplit
                                    ? '${b.label} (Split)'
                                    : b.label,
                                value: wideFormatMinor(b.totalMinor, spec),
                                color: const Color(0xFF10B981),
                              ),
                            if (summary.itemizedEarnings.isNotEmpty &&
                                summary.itemizedDeductions.isNotEmpty)
                              const Divider(height: 16),
                            for (final b in summary.itemizedDeductions)
                              _WideKvRow(
                                label: b.isCompiled
                                    ? '${b.label} (Compiled)'
                                    : (b.isFromSubSplit
                                        ? '${b.label} (Split)'
                                        : b.label),
                                value: wideFormatMinor(b.totalMinor, spec),
                                color: const Color(0xFFEF4444),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 20),

              // Right column: Pending Queue + History + Selected Detail
              Expanded(
                child: ListView(
                  children: [
                    if (pendingPayslips.isNotEmpty) ...[
                      const HyperSectionLabel('PENDING PAYSLIPS'),
                      const SizedBox(height: 8),
                      for (final p in pendingPayslips)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: HyperGlassCard(
                            tintColor: const Color(0xFFF59E0B),
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.hourglass_top_rounded,
                                  color: Color(0xFFF59E0B),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.periodLabel ??
                                            wideFormatDate(p.paydayDate),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        'Paid ${wideFormatDate(p.paydayDate)} · ${accById[p.depositAccountUuid]?.name ?? 'Wallet'} · Waiting for payslip',
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  wideFormatMinor(
                                    p.netPayMinor,
                                    wideResolveCurrency(
                                      currencies,
                                      p.currencyCode,
                                    ),
                                  ),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    color: const Color(0xFF10B981),
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                FilledButton.tonalIcon(
                                  onPressed: () => showWidePayslipEditorDialog(
                                    context,
                                    ref,
                                    existing: p,
                                  ),
                                  icon: const Icon(
                                    Icons.playlist_add_check_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Add Payslip'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    HyperSectionLabel('$_selectedYear PAYSLIP HISTORY'),
                    const SizedBox(height: 8),
                    if (yearCompleted.isEmpty)
                      HyperGlassCard(
                        padding: const EdgeInsets.all(18),
                        child: Text(
                          'No itemized payslips logged for $_selectedYear yet. Click "Log Salary (No Payslip)" on payday or "Full Payslip" when you have the breakdown.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      HyperGlassCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            for (var i = 0; i < yearCompleted.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              Builder(
                                builder: (_) {
                                  final slip = yearCompleted[i];
                                  final slipSpec = wideResolveCurrency(
                                    currencies,
                                    slip.currencyCode,
                                  );
                                  final totals =
                                      PayslipCalculator.summarizeLines(
                                    slip.lines,
                                  );
                                  final delay = slip.delayDays;
                                  final isSelected =
                                      selectedSlip?.uuid == slip.uuid;
                                  return ListTile(
                                    selected: isSelected,
                                    title: Text(
                                      slip.periodLabel ??
                                          wideFormatDate(slip.paydayDate),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    subtitle: Text(
                                      [
                                        'Paid ${wideFormatDate(slip.paydayDate)}',
                                        if (delay != null && delay > 0)
                                          'Rec\'d ${wideFormatDate(slip.payslipReceivedDate!)} (+${delay}d)',
                                        accById[slip.depositAccountUuid]
                                                ?.name ??
                                            'Wallet',
                                        'Gross ${wideFormatMinor(totals.grossEarningsMinor, slipSpec)}',
                                      ].join(' · '),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          wideFormatMinor(
                                            slip.netPayMinor,
                                            slipSpec,
                                          ),
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                            color: const Color(0xFF10B981),
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          tooltip: 'Edit payslip',
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                          ),
                                          onPressed: () =>
                                              showWidePayslipEditorDialog(
                                            context,
                                            ref,
                                            existing: slip,
                                          ),
                                        ),
                                      ],
                                    ),
                                    onTap: () => setState(
                                      () => _selectedPayslipUuid = slip.uuid,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (selectedSlip != null && selectedSlip.isCompleted) ...[
                      const SizedBox(height: 16),
                      _WidePayslipDetailCard(
                        payslip: selectedSlip,
                        spec: wideResolveCurrency(
                          currencies,
                          selectedSlip.currencyCode,
                        ),
                        onEdit: () => showWidePayslipEditorDialog(
                          context,
                          ref,
                          existing: selectedSlip,
                        ),
                        onDelete: () async {
                          await ref
                              .read(payslipRepositoryProvider)
                              .deletePayslip(selectedSlip.uuid);
                          if (mounted) {
                            setState(() => _selectedPayslipUuid = null);
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WideKvRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _WideKvRow({
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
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
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _WidePayslipDetailCard extends StatelessWidget {
  final PayslipRecord payslip;
  final CurrencySpec spec;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _WidePayslipDetailCard({
    required this.payslip,
    required this.spec,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Breakdown · ${payslip.periodLabel ?? wideFormatDate(payslip.paydayDate)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Edit'),
              ),
              IconButton(
                tooltip: 'Delete payslip',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ),
          const Divider(height: 16),
          for (final line in payslip.lines) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${line.label}${line.isLumped && !line.hasSubSplits ? ' (Compiled)' : ''}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${line.category.isDeduction ? '-' : ''}${wideFormatMinor(line.amountMinor, spec)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: line.category.isDeduction
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF10B981),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            if (line.hasSubSplits)
              Padding(
                padding: const EdgeInsets.only(left: 18, top: 2, bottom: 4),
                child: Column(
                  children: [
                    for (final s in line.subSplits)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '↳ ${s.label}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Text(
                            wideFormatMinor(s.amountMinor, spec),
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
                  ],
                ),
              ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

/// Wide dialog for logging a provisional salary deposit (without payslip yet).
Future<String?> showWideQuickSalaryDialog(
  BuildContext context,
  WidgetRef ref,
) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _WideQuickSalaryDialog(),
  );
}

class _WideQuickSalaryDialog extends ConsumerStatefulWidget {
  const _WideQuickSalaryDialog();

  @override
  ConsumerState<_WideQuickSalaryDialog> createState() =>
      _WideQuickSalaryDialogState();
}

class _WideQuickSalaryDialogState
    extends ConsumerState<_WideQuickSalaryDialog> {
  late String _paydayDate = formatIsoDate(DateTime.now());
  String? _depositAccountUuid;
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _periodCtrl = TextEditingController();
  final TextEditingController _employerCtrl = TextEditingController();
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final assets = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.asset)
        .toList();
    _depositAccountUuid ??= assets.firstOrNull?.uuid;
    final selected =
        assets.where((a) => a.uuid == _depositAccountUuid).firstOrNull;
    final spec = wideResolveCurrency(
      currencies,
      selected?.currencyCode ?? prefs.activeCurrencyCode,
    );

    return AlertDialog(
      title: const Text('Log Salary (No Payslip Yet)'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final picked = await widePickDate(context, _paydayDate);
                      if (picked != null && mounted) {
                        setState(() {
                          _paydayDate = picked;
                          _periodCtrl.text =
                              PayslipCalculator.suggestPeriodLabel(picked);
                        });
                      }
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Payday Date',
                      ),
                      child: Text(wideFormatDate(_paydayDate)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Net Received (${spec.symbol})',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: assets.any((a) => a.uuid == _depositAccountUuid)
                  ? _depositAccountUuid
                  : null,
              decoration: const InputDecoration(
                labelText: 'Deposit Bank / Wallet',
              ),
              items: [
                for (final a in assets)
                  DropdownMenuItem(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _depositAccountUuid = v),
            ),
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
              ),
              value: !_affectWalletBalance,
              onChanged: (alreadyInWallet) =>
                  setState(() => _affectWalletBalance = !alreadyInWallet),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _periodCtrl,
              decoration: const InputDecoration(labelText: 'Pay Period'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _employerCtrl,
              decoration: const InputDecoration(
                labelText: 'Employer (optional)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final dep = _depositAccountUuid;
                  final net = wideParseMinor(_amountCtrl.text, spec);
                  if (dep == null || net == null || net <= 0) {
                    setState(
                      () => _error = 'Enter a valid deposit wallet & amount.',
                    );
                    return;
                  }
                  setState(() => _saving = true);
                  try {
                    final id = await ref
                        .read(payslipRepositoryProvider)
                        .recordProvisionalSalary(
                          paydayDate: _paydayDate,
                          depositAccountUuid: dep,
                          netPayMinor: net,
                          currencyCode: spec.code,
                          periodLabel: _periodCtrl.text,
                          employerName: _employerCtrl.text,
                          affectWalletBalance: _affectWalletBalance,
                        );
                    if (context.mounted) Navigator.of(context).pop(id);
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _saving = false;
                        _error = e.toString();
                      });
                    }
                  }
                },
          child: const Text('Save Pending Salary'),
        ),
      ],
    );
  }
}

/// Wide dialog for adding, completing, or editing a full itemized payslip
/// (including compiled statutory deductions & line sub-splits).
Future<String?> showWidePayslipEditorDialog(
  BuildContext context,
  WidgetRef ref, {
  PayslipRecord? existing,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _WidePayslipEditorDialog(existing: existing),
  );
}

class _WideSplitRow {
  final String id;
  final TextEditingController labelCtrl;
  final TextEditingController amountCtrl;
  String? accountUuid;

  _WideSplitRow({
    required this.id,
    required String label,
    required String amount,
    this.accountUuid,
  })  : labelCtrl = TextEditingController(text: label),
        amountCtrl = TextEditingController(text: amount);

  void dispose() {
    labelCtrl.dispose();
    amountCtrl.dispose();
  }
}

class _WideLineRow {
  final String id;
  final PayslipLineCategory category;
  final TextEditingController labelCtrl;
  final TextEditingController amountCtrl;
  String? accountUuid;
  bool isLumped;
  final List<_WideSplitRow> splits;

  _WideLineRow({
    required this.id,
    required this.category,
    required String label,
    required String amount,
    this.accountUuid,
    this.isLumped = false,
    List<_WideSplitRow>? splits,
  })  : labelCtrl = TextEditingController(text: label),
        amountCtrl = TextEditingController(text: amount),
        splits = splits ?? <_WideSplitRow>[];

  void dispose() {
    labelCtrl.dispose();
    amountCtrl.dispose();
    for (final s in splits) {
      s.dispose();
    }
  }
}

class _WidePayslipEditorDialog extends ConsumerStatefulWidget {
  final PayslipRecord? existing;
  const _WidePayslipEditorDialog({this.existing});

  @override
  ConsumerState<_WidePayslipEditorDialog> createState() =>
      _WidePayslipEditorDialogState();
}

class _WidePayslipEditorDialogState
    extends ConsumerState<_WidePayslipEditorDialog> {
  late String _paydayDate;
  late String _receivedDate;
  String? _depositAccountUuid;
  final TextEditingController _periodCtrl = TextEditingController();
  final TextEditingController _employerCtrl = TextEditingController();
  final TextEditingController _empGrossCtrl = TextEditingController();
  final TextEditingController _empTaxCtrl = TextEditingController();
  final List<_WideLineRow> _lines = [];
  bool _hydrated = false;
  bool _affectWalletBalance = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final today = formatIsoDate(DateTime.now());
    _paydayDate = ex?.paydayDate ?? today;
    _receivedDate = ex?.payslipReceivedDate ?? today;
    _depositAccountUuid = ex?.depositAccountUuid;
    _periodCtrl.text =
        ex?.periodLabel ?? PayslipCalculator.suggestPeriodLabel(_paydayDate);
    _employerCtrl.text = ex?.employerName ?? '';
  }

  @override
  void dispose() {
    _periodCtrl.dispose();
    _employerCtrl.dispose();
    _empGrossCtrl.dispose();
    _empTaxCtrl.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  void _loadLines(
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
        _WideLineRow(
          id: item.id.isEmpty ? newUuidV7() : item.id,
          category: item.category,
          label: item.label,
          amount: (emptyZero && item.amountMinor == 0)
              ? ''
              : wideEditableMajor(item.amountMinor, spec),
          accountUuid: item.accountUuid,
          isLumped: item.isLumped,
          splits: item.subSplits
              .map(
                (s) => _WideSplitRow(
                  id: s.id.isEmpty ? newUuidV7() : s.id,
                  label: s.label,
                  amount: (emptyZero && s.amountMinor == 0)
                      ? ''
                      : wideEditableMajor(s.amountMinor, spec),
                  accountUuid: s.accountUuid,
                ),
              )
              .toList(),
        ),
      );
    }
  }

  List<PayslipLineItem> _buildDomainLines(CurrencySpec spec) => _lines
      .map(
        (r) => PayslipLineItem(
          id: r.id,
          label: r.labelCtrl.text.trim(),
          category: r.category,
          amountMinor: wideParseMinor(r.amountCtrl.text, spec) ?? 0,
          accountUuid: r.accountUuid,
          isLumped: r.isLumped || r.splits.isNotEmpty,
          subSplits: r.splits
              .map(
                (s) => PayslipSubSplit(
                  id: s.id,
                  label: s.labelCtrl.text.trim(),
                  amountMinor: wideParseMinor(s.amountCtrl.text, spec) ?? 0,
                  accountUuid: s.accountUuid,
                ),
              )
              .toList(growable: false),
        ),
      )
      .toList(growable: false);

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final allPayslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    final assets = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.asset)
        .toList();
    final incomes = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.income)
        .toList();
    final expenses = accounts
        .where((a) => !a.isSystem && a.nature == AccountNature.expense)
        .toList();

    final grossUuid = incomes
            .where((a) => a.taxTag == TaxTag.taxableIncome)
            .firstOrNull
            ?.uuid ??
        incomes.firstOrNull?.uuid;
    final allowUuid = incomes
            .where((a) => a.taxTag == TaxTag.nonTaxableIncome)
            .firstOrNull
            ?.uuid ??
        grossUuid;
    final wtaxUuid = expenses
            .where((a) => a.taxTag == TaxTag.withholdingTax)
            .firstOrNull
            ?.uuid ??
        expenses.firstOrNull?.uuid;
    final compStatUuid =
        expenses.where((a) => a.code == '5915').firstOrNull?.uuid ??
            expenses
                .where((a) => a.taxTag == TaxTag.statutory)
                .firstOrNull
                ?.uuid ??
            expenses.firstOrNull?.uuid;

    _depositAccountUuid ??= assets.firstOrNull?.uuid;
    final selected =
        assets.where((a) => a.uuid == _depositAccountUuid).firstOrNull;
    final spec = wideResolveCurrency(
      currencies,
      widget.existing?.currencyCode ??
          selected?.currencyCode ??
          prefs.activeCurrencyCode,
    );

    if (!_hydrated) {
      _hydrated = true;
      final ex = widget.existing;
      if (ex != null && ex.lines.isNotEmpty) {
        _loadLines(ex.lines, spec);
        if (ex.employerGrossYtdMinor != null) {
          _empGrossCtrl.text = wideEditableMajor(ex.employerGrossYtdMinor!, spec);
        }
        if (ex.employerTaxWithheldYtdMinor != null) {
          _empTaxCtrl.text =
              wideEditableMajor(ex.employerTaxWithheldYtdMinor!, spec);
        }
      } else {
        _loadLines(
          PayslipCalculator.defaultPhTemplate(
            grossSalaryAccountUuid: grossUuid,
            allowancesAccountUuid: allowUuid,
            withholdingTaxAccountUuid: wtaxUuid,
            compiledStatutoryAccountUuid: compStatUuid,
          ),
          spec,
          emptyZero: true,
        );
      }
    }

    final latestCompleted = allPayslips
        .where((p) => p.isCompleted && p.uuid != widget.existing?.uuid)
        .firstOrNull;
    final domainLines = _buildDomainLines(spec);
    final totals = PayslipCalculator.summarizeLines(domainLines);

    return AlertDialog(
      title: Row(
        children: [
          Expanded(
            child: Text(
              widget.existing?.isPending == true
                  ? 'Attach Payslip Breakdown'
                  : (widget.existing != null
                      ? 'Edit Payslip'
                      : 'New Full Payslip'),
            ),
          ),
          if (latestCompleted != null)
            TextButton.icon(
              onPressed: () => setState(() {
                _loadLines(
                  PayslipCalculator.cloneLinesForNewPayslip(
                    latestCompleted.lines,
                  ),
                  spec,
                );
              }),
              icon: const Icon(Icons.copy_all_rounded, size: 16),
              label: const Text('Copy Previous'),
            ),
        ],
      ),
      content: SizedBox(
        width: 680,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final p = await widePickDate(context, _paydayDate);
                        if (p != null && mounted) {
                          setState(() => _paydayDate = p);
                        }
                      },
                      child: InputDecorator(
                        decoration:
                            const InputDecoration(labelText: 'Payday Date'),
                        child: Text(wideFormatDate(_paydayDate)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final p = await widePickDate(context, _receivedDate);
                        if (p != null && mounted) {
                          setState(() => _receivedDate = p);
                        }
                      },
                      child: InputDecorator(
                        decoration:
                            const InputDecoration(labelText: 'Payslip Rec\'d'),
                        child: Text(wideFormatDate(_receivedDate)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue:
                          assets.any((a) => a.uuid == _depositAccountUuid)
                              ? _depositAccountUuid
                              : null,
                      decoration:
                          const InputDecoration(labelText: 'Deposit Wallet'),
                      items: [
                        for (final a in assets)
                          DropdownMenuItem(value: a.uuid, child: Text(a.name)),
                      ],
                      onChanged: (v) => setState(() => _depositAccountUuid = v),
                    ),
                  ),
                ],
              ),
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
                ),
                value: !_affectWalletBalance,
                onChanged: (alreadyInWallet) =>
                    setState(() => _affectWalletBalance = !alreadyInWallet),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _periodCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Pay Period'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _employerCtrl,
                      decoration: const InputDecoration(labelText: 'Employer'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (final row in _lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: row.labelCtrl,
                              decoration: InputDecoration(
                                labelText: row.category.displayName,
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: row.amountCtrl,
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
                          TextButton(
                            onPressed: () => setState(() {
                              row.isLumped = true;
                              if (row.splits.isEmpty) {
                                if (row.category ==
                                    PayslipLineCategory.earningNonTaxable) {
                                  row.splits.addAll([
                                    _WideSplitRow(
                                      id: newUuidV7(),
                                      label: 'Transportation Allowance',
                                      amount: '',
                                      accountUuid: row.accountUuid,
                                    ),
                                    _WideSplitRow(
                                      id: newUuidV7(),
                                      label: 'Meal Allowance',
                                      amount: '',
                                      accountUuid: row.accountUuid,
                                    ),
                                  ]);
                                } else {
                                  row.splits.addAll([
                                    _WideSplitRow(
                                      id: newUuidV7(),
                                      label: 'Part 1',
                                      amount: '',
                                      accountUuid: row.accountUuid,
                                    ),
                                    _WideSplitRow(
                                      id: newUuidV7(),
                                      label: 'Part 2',
                                      amount: '',
                                      accountUuid: row.accountUuid,
                                    ),
                                  ]);
                                }
                              } else {
                                row.splits.add(
                                  _WideSplitRow(
                                    id: newUuidV7(),
                                    label: 'Part ${row.splits.length + 1}',
                                    amount: '',
                                    accountUuid: row.accountUuid,
                                  ),
                                );
                              }
                            }),
                            child: const Text('Split'),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setState(() {
                              _lines.remove(row);
                              row.dispose();
                            }),
                          ),
                        ],
                      ),
                      for (final s in row.splits)
                        Padding(
                          padding: const EdgeInsets.only(left: 24, top: 6),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: s.labelCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Sub-item',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: s.amountCtrl,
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
                                icon: const Icon(
                                  Icons.remove_circle_outline,
                                  size: 16,
                                ),
                                onPressed: () => setState(() {
                                  row.splits.remove(s);
                                  s.dispose();
                                }),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('+ Earning'),
                    onPressed: () => setState(
                      () => _lines.add(
                        _WideLineRow(
                          id: newUuidV7(),
                          category: PayslipLineCategory.earningTaxable,
                          label: 'Other compensation',
                          amount: '',
                          accountUuid: grossUuid,
                        ),
                      ),
                    ),
                  ),
                  ActionChip(
                    label: const Text('+ Allowance'),
                    onPressed: () => setState(
                      () => _lines.add(
                        _WideLineRow(
                          id: newUuidV7(),
                          category: PayslipLineCategory.earningNonTaxable,
                          label: 'Allowance',
                          amount: '',
                          accountUuid: allowUuid,
                        ),
                      ),
                    ),
                  ),
                  ActionChip(
                    label: const Text('+ Deduction'),
                    onPressed: () => setState(
                      () => _lines.add(
                        _WideLineRow(
                          id: newUuidV7(),
                          category: PayslipLineCategory.deductionOther,
                          label: 'Other deduction',
                          amount: '',
                          accountUuid: expenses.firstOrNull?.uuid,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _empGrossCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Employer YTD Gross (${spec.symbol})',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _empTaxCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Employer YTD Tax (${spec.symbol})',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Computed Net Pay: ${wideFormatMinor(totals.computedNetMinor, spec)}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF10B981),
                    ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final dep = _depositAccountUuid;
                  if (dep == null) return;
                  final active = _buildDomainLines(spec)
                      .where((l) => l.amountMinor != 0)
                      .toList();
                  final t = PayslipCalculator.summarizeLines(active);
                  if (t.hasUnbalancedSubSplits) {
                    setState(
                      () => _error =
                          'Sub-splits must add up to their parent line amount.',
                    );
                    return;
                  }
                  if (t.computedNetMinor <= 0) {
                    setState(
                      () => _error = 'Computed net pay must be positive.',
                    );
                    return;
                  }
                  setState(() => _saving = true);
                  try {
                    final id = await ref
                        .read(payslipRepositoryProvider)
                        .saveCompletedPayslip(
                          payslipUuid: widget.existing?.uuid,
                          paydayDate: _paydayDate,
                          payslipReceivedDate: _receivedDate,
                          depositAccountUuid: dep,
                          netPayMinor: t.computedNetMinor,
                          currencyCode: spec.code,
                          lines: active,
                          periodLabel: _periodCtrl.text,
                          employerName: _employerCtrl.text,
                          employerGrossYtdMinor:
                              _empGrossCtrl.text.trim().isEmpty
                                  ? null
                                  : wideParseMinor(_empGrossCtrl.text, spec),
                          employerTaxWithheldYtdMinor:
                              _empTaxCtrl.text.trim().isEmpty
                                  ? null
                                  : wideParseMinor(_empTaxCtrl.text, spec),
                          affectWalletBalance: _affectWalletBalance,
                        );
                    if (context.mounted) Navigator.of(context).pop(id);
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _saving = false;
                        _error = e.toString();
                      });
                    }
                  }
                },
          child: const Text('Save Payslip'),
        ),
      ],
    );
  }
}
