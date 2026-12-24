// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';
import 'payroll_profile_sheet.dart';
import 'payslip_sheets.dart';

/// Dedicated Compact Payslips screen supporting:
/// - **Two-stage salary workflow**: log a salary deposit on payday without a
///   payslip, then attach & reconcile the official payslip when HR emails it
///   days or weeks later (keeping the original payday date & tax year intact).
/// - **Non-itemized / compiled PH payslips**: natively supports compiled
///   `SSS, PHIC & HDMF Contributions` as well as sub-splitting lumped lines
///   (e.g. `Transportation allowance` containing Transpo + Meal) with true
///   itemized YTD reporting.
class CompactPayslipsScreen extends ConsumerStatefulWidget {
  const CompactPayslipsScreen({super.key});

  @override
  ConsumerState<CompactPayslipsScreen> createState() =>
      _CompactPayslipsScreenState();
}

class _CompactPayslipsScreenState extends ConsumerState<CompactPayslipsScreen> {
  int _selectedYear = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final payslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);
    final taxYtd = ref.watch(taxYtdProvider(_selectedYear)).asData?.value;
    final profile = ref.watch(defaultPayrollProfileProvider);
    final salaryHistory =
        ref.watch(salaryHistoryProvider).asData?.value ?? const [];
    final capabilities = ref.watch(platformCapabilitiesProvider);

    final accById = {for (final a in accounts) a.uuid: a};

    // Pending payslips stay visible across all years so a late Nov/Dec payslip
    // is never hidden when the calendar rolls over.
    final pendingPayslips = payslips.where((p) => p.isPending).toList();
    final yearCompleted = payslips
        .where((p) => p.isCompleted && p.paydayYear == _selectedYear)
        .toList();

    final summary = PayslipCalculator.summarizeYear(
      payslips,
      year: _selectedYear,
      currencyCode: spec.code,
    );
    final bir13th = PayslipCalculator.summarize13thMonthCap(
      payslips,
      year: _selectedYear,
    );

    final today = DateTime.now();

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Payslips',
              actions: [
                HyperGlassIconButton(
                  icon: const Icon(Icons.tune_rounded, size: 20),
                  tooltip: 'Payroll Profile',
                  onPressed: () => showPayrollProfileSheet(
                    context,
                    ref,
                    existing: profile,
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.add_rounded, size: 22),
                    tooltip: 'Add Full Payslip',
                    onPressed: () => showPayslipEditorSheet(context, ref),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              sliver: SliverList.list(
                children: [
                  // 1. Primary Actions (Log Salary / Full Payslip / AI Scan)
                  Row(
                    children: [
                      Expanded(
                        child: _ActionHeroCard(
                          icon: Icons.schedule_send_rounded,
                          color: const Color(0xFFF59E0B),
                          title: 'Log Salary',
                          subtitle: 'No payslip yet',
                          onTap: () =>
                              showQuickSalaryDepositSheet(context, ref),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ActionHeroCard(
                          icon: Icons.receipt_long_rounded,
                          color: const Color(0xFF10B981),
                          title: 'Full Payslip',
                          subtitle: 'Itemized entry',
                          onTap: () => showPayslipEditorSheet(context, ref),
                        ),
                      ),
                    ],
                  ),
                  if (capabilities.supportsGeminiOcr) ...[
                    const SizedBox(height: 8),
                    HyperGlassCard(
                      tintColor: const Color(0xFF8B5CF6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      onTap: () => scanAndOpenPayslipEditor(context, ref),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.document_scanner_rounded,
                            size: 18,
                            color: Color(0xFF8B5CF6),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'AI Scan Payslip',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            'Auto-fill from photo',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, size: 18),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // 2. Pending Payslips Queue (cross-year so late slips stay front & center)
                  if (pendingPayslips.isNotEmpty) ...[
                    Row(
                      children: [
                        const Expanded(
                          child: HyperSectionLabel('PENDING PAYSLIPS'),
                        ),
                        if (pendingPayslips.length >= 2) ...[
                          TextButton.icon(
                            onPressed: () {
                              final primary = pendingPayslips.first;
                              final sameCcyIds = pendingPayslips
                                  .skip(1)
                                  .where(
                                    (p) =>
                                        p.currencyCode.toUpperCase() ==
                                        primary.currencyCode.toUpperCase(),
                                  )
                                  .map((p) => p.uuid)
                                  .toList();
                              showPayslipEditorSheet(
                                context,
                                ref,
                                existing: primary,
                                initialMergePendingPayslipUuids: sameCcyIds,
                              );
                            },
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            icon: const Icon(
                              Icons.call_merge_rounded,
                              size: 15,
                            ),
                            label: const Text(
                              'Combine',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${pendingPayslips.length} waiting',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFF59E0B),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final pending in pendingPayslips)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _PendingPayslipCard(
                          payslip: pending,
                          depositAccountName:
                              accById[pending.depositAccountUuid]?.name ??
                                  'Wallet',
                          spec: resolveCurrencySpec(
                            currencies,
                            pending.currencyCode,
                          ),
                          today: today,
                          onAttach: () => showPayslipEditorSheet(
                            context,
                            ref,
                            existing: pending,
                          ),
                          onTap: () => showPayslipDetailSheet(
                            context,
                            ref,
                            payslip: pending,
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                  ],

                  // 3. Year Selector Pill
                  HyperGlassCard(
                    borderRadius: 99,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Previous year',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () =>
                              setState(() => _selectedYear -= 1),
                        ),
                        Expanded(
                          child: Text(
                            '$_selectedYear Payroll Summary',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Next year',
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: _selectedYear >= today.year + 1
                              ? null
                              : () => setState(() => _selectedYear += 1),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4. YTD Payroll & Tax Card
                  HyperGlassCard(
                    tintColor: const Color(0xFF10B981),
                    elevated: true,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Net Take-Home ($_selectedYear)',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              '${summary.completedCount} itemized${summary.pendingCount > 0 ? ' · ${summary.pendingCount} pending' : ''}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          formatMinor(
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
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.6,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const Divider(height: 22),
                        Row(
                          children: [
                            Expanded(
                              child: _YtdMetric(
                                label: 'Taxable Gross',
                                value: formatMinor(
                                  taxYtd?.taxableIncomeMinor ??
                                      summary.taxableEarningsMinor,
                                  spec,
                                ),
                                color: const Color(0xFF10B981),
                              ),
                            ),
                            Expanded(
                              child: _YtdMetric(
                                label: 'Allowances',
                                value: formatMinor(
                                  taxYtd?.nonTaxableIncomeMinor ??
                                      summary.nonTaxableEarningsMinor,
                                  spec,
                                ),
                                color: const Color(0xFF14B8A6),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _YtdMetric(
                                label: 'Withholding Tax',
                                value: formatMinor(
                                  taxYtd?.withholdingTaxMinor ??
                                      summary.withholdingTaxMinor,
                                  spec,
                                ),
                                color: const Color(0xFFEF4444),
                              ),
                            ),
                            Expanded(
                              child: _YtdMetric(
                                label: 'Statutory (SSS/PHIC/HDMF)',
                                value: formatMinor(
                                  taxYtd?.statutoryDeductionsMinor ??
                                      summary.statutoryDeductionsMinor,
                                  spec,
                                ),
                                color: const Color(0xFF0EA5E9),
                              ),
                            ),
                          ],
                        ),
                        if (summary.latestEmployerGrossYtdMinor != null ||
                            summary.latestEmployerTaxWithheldYtdMinor !=
                                null) ...[
                          const Divider(height: 22),
                          Text(
                            'EMPLOYER PRINTED YTD (AS OF ${formatHumanDate(summary.latestEmployerYtdDate!)})',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (summary.latestEmployerGrossYtdMinor != null)
                            _EmployerYtdCompareRow(
                              label: 'Gross Comp',
                              employerMinor:
                                  summary.latestEmployerGrossYtdMinor!,
                              loggedMinor: taxYtd?.taxableIncomeMinor ??
                                  summary.taxableEarningsMinor,
                              spec: spec,
                            ),
                          if (summary.latestEmployerTaxWithheldYtdMinor != null)
                            _EmployerYtdCompareRow(
                              label: 'Tax W/held',
                              employerMinor:
                                  summary.latestEmployerTaxWithheldYtdMinor!,
                              loggedMinor: taxYtd?.withholdingTaxMinor ??
                                  summary.withholdingTaxMinor,
                              spec: spec,
                            ),
                        ],
                      ],
                    ),
                  ),

                  // 4b. BIR 13th Month / Bonus Exempt Cap Tracker (₱90,000 TRAIN Law)
                  if (spec.code == 'PHP' &&
                      (bir13th.usedMinor > 0 || summary.completedCount > 0)) ...[
                    const SizedBox(height: 12),
                    _Bir13thMonthCapCard(
                      summary: bir13th,
                      spec: spec,
                    ),
                  ],

                  // 4c. Saved Payroll Profile Banner (placed below summary so data comes first)
                  const SizedBox(height: 12),
                  _PayrollProfileCard(
                    profile: profile,
                    spec: spec,
                    historyCount: salaryHistory.length,
                    onConfigure: () => showPayrollProfileSheet(
                      context,
                      ref,
                      existing: profile,
                    ),
                    onHistory: () => showSalaryHistorySheet(context, ref),
                  ),

                  // 5. Itemized YTD Breakdown (shows true split Transpo vs Meal & Statutory)
                  if (summary.itemizedEarnings.isNotEmpty ||
                      summary.itemizedDeductions.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const HyperSectionLabel('ITEMIZED YTD BREAKDOWN'),
                    const SizedBox(height: 6),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (summary.itemizedEarnings.isNotEmpty) ...[
                            Text(
                              'Earnings & Allowances',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF10B981),
                              ),
                            ),
                            const SizedBox(height: 6),
                            for (final b in summary.itemizedEarnings)
                              _ItemizedBucketRow(bucket: b, spec: spec),
                          ],
                          if (summary.itemizedDeductions.isNotEmpty) ...[
                            if (summary.itemizedEarnings.isNotEmpty)
                              const Divider(height: 18),
                            Text(
                              'Deductions',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFFEF4444),
                              ),
                            ),
                            const SizedBox(height: 6),
                            for (final b in summary.itemizedDeductions)
                              _ItemizedBucketRow(bucket: b, spec: spec),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // 6. Completed Payslips History
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: HyperSectionLabel(
                          '$_selectedYear PAYSLIP HISTORY',
                        ),
                      ),
                      Text(
                        '${yearCompleted.length} record${yearCompleted.length == 1 ? '' : 's'}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (yearCompleted.isEmpty)
                    HyperGlassCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'No itemized payslips for this year yet.',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'On payday, use "Log Salary" to record your bank deposit right away, then attach the itemized payslip when it arrives.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final slip in yearCompleted)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _CompletedPayslipCard(
                          payslip: slip,
                          depositAccountName:
                              accById[slip.depositAccountUuid]?.name ??
                                  'Wallet',
                          spec: resolveCurrencySpec(
                            currencies,
                            slip.currencyCode,
                          ),
                          onTap: () => showPayslipDetailSheet(
                            context,
                            ref,
                            payslip: slip,
                          ),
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

class _ActionHeroCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionHeroCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      tintColor: color,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: color.withValues(alpha: 0.18),
            foregroundColor: color,
            child: Icon(icon, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingPayslipCard extends StatelessWidget {
  final PayslipRecord payslip;
  final String depositAccountName;
  final CurrencySpec spec;
  final DateTime today;
  final VoidCallback onAttach;
  final VoidCallback onTap;

  const _PendingPayslipCard({
    required this.payslip,
    required this.depositAccountName,
    required this.spec,
    required this.today,
    required this.onAttach,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paidDt = parseIsoDate(payslip.paydayDate);
    final waitingDays = paidDt == null
        ? null
        : DateTime(today.year, today.month, today.day)
            .difference(DateTime(paidDt.year, paidDt.month, paidDt.day))
            .inDays;

    return HyperGlassCard(
      tintColor: const Color(0xFFF59E0B),
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.hourglass_top_rounded,
                size: 18,
                color: Color(0xFFF59E0B),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  payslip.periodLabel ?? formatHumanDate(payslip.paydayDate),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                formatMinor(payslip.netPayMinor, spec),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF10B981),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              'Paid ${formatHumanDate(payslip.paydayDate)}',
              depositAccountName,
              if (waitingDays != null && waitingDays > 0)
                'Waiting ${waitingDays}d',
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: onAttach,
                  icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
                  label: const Text('Add Payslip Breakdown'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompletedPayslipCard extends StatelessWidget {
  final PayslipRecord payslip;
  final String depositAccountName;
  final CurrencySpec spec;
  final VoidCallback onTap;

  const _CompletedPayslipCard({
    required this.payslip,
    required this.depositAccountName,
    required this.spec,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totals = PayslipCalculator.summarizeLines(payslip.lines);
    final delay = payslip.delayDays;

    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  payslip.periodLabel ?? formatHumanDate(payslip.paydayDate),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                formatMinor(payslip.netPayMinor, spec),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF10B981),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            [
              'Paid ${formatHumanDate(payslip.paydayDate)}',
              depositAccountName,
              if (payslip.employerName != null) payslip.employerName!,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _TinyTag(
                label: 'Gross ${formatMinor(totals.grossEarningsMinor, spec)}',
                color: const Color(0xFF10B981),
              ),
              if (totals.totalDeductionsMinor > 0)
                _TinyTag(
                  label:
                      'Ded -${formatMinor(totals.totalDeductionsMinor, spec)}',
                  color: const Color(0xFFEF4444),
                ),
              if (delay != null && delay > 0)
                _TinyTag(
                  label:
                      'Rec\'d ${formatHumanDate(payslip.payslipReceivedDate!)} (+${delay}d)',
                  color: const Color(0xFFF59E0B),
                ),
              if (payslip.hasSubSplitLines)
                const _TinyTag(
                  label: 'Split lines',
                  color: Color(0xFF14B8A6),
                ),
              if (payslip.lines.any((l) => l.isLumped && !l.hasSubSplits))
                const _TinyTag(
                  label: 'Compiled statutory',
                  color: Color(0xFF0EA5E9),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _YtdMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _YtdMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _EmployerYtdCompareRow extends StatelessWidget {
  final String label;
  final int employerMinor;
  final int loggedMinor;
  final CurrencySpec spec;

  const _EmployerYtdCompareRow({
    required this.label,
    required this.employerMinor,
    required this.loggedMinor,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diff = loggedMinor - employerMinor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$label: ${formatMinor(employerMinor, spec)}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            diff == 0
                ? 'Exact match'
                : 'Diff ${formatMinor(diff, spec, showSign: true)}',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: diff == 0
                  ? const Color(0xFF10B981)
                  : const Color(0xFFF59E0B),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemizedBucketRow extends StatelessWidget {
  final PayslipItemizedBucket bucket;
  final CurrencySpec spec;

  const _ItemizedBucketRow({required this.bucket, required this.spec});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  bucket.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (bucket.isFromSubSplit)
                  const _TinyTag(label: 'Split', color: Color(0xFF14B8A6)),
                if (bucket.isCompiled)
                  const _TinyTag(label: 'Compiled', color: Color(0xFF0EA5E9)),
              ],
            ),
          ),
          Text(
            formatMinor(bucket.totalMinor, spec),
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _PayrollProfileCard extends StatelessWidget {
  final PayrollProfile? profile;
  final CurrencySpec spec;
  final int historyCount;
  final VoidCallback onConfigure;
  final VoidCallback onHistory;

  const _PayrollProfileCard({
    required this.profile,
    required this.spec,
    required this.historyCount,
    required this.onConfigure,
    required this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = profile;
    if (p == null) {
      return HyperGlassCard(
        tintColor: const Color(0xFF0EA5E9),
        padding: const EdgeInsets.all(14),
        onTap: onConfigure,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF0EA5E9).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Color(0xFF0EA5E9),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Set Up Payroll Profile',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Auto-fill 10th/25th cutoffs, un-compile SSS/PHIC/HDMF, split Transpo+Meal & auto-update on raises.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      );
    }

    final ph = PhStatutoryCalculator.calculateMonthly(p.monthlyBasicPayMinor);
    return HyperGlassCard(
      tintColor: const Color(0xFF0EA5E9),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.work_outline_rounded,
                size: 16,
                color: Color(0xFF0EA5E9),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  p.employerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _TinyTag(
                label: '${p.firstPaydayDay}th & ${p.secondPaydayDay}th',
                color: const Color(0xFF0EA5E9),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                'Base: ${formatMinor(p.basicPayPerCutoffMinor, spec)}/cutoff',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (p.standardWithholdingTaxMinor > 0)
                Text(
                  'W/Tax: ${formatMinor(p.standardWithholdingTaxMinor, spec)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (p.autoCalcPhStatutory)
                Text(
                  'PH Stat: ${formatMinor(ph.totalMinor, spec)}/mo',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF0EA5E9),
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onConfigure,
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text('Edit Profile'),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onHistory,
                icon: const Icon(Icons.timeline_rounded, size: 15),
                label: Text(
                  historyCount > 0
                      ? 'Salary History ($historyCount)'
                      : 'Salary History',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bir13thMonthCapCard extends StatelessWidget {
  final Bir13thMonthSummary summary;
  final CurrencySpec spec;

  const _Bir13thMonthCapCard({
    required this.summary,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exceeded = summary.taxableExcessMinor > 0;
    final barColor =
        exceeded ? const Color(0xFFEF4444) : const Color(0xFF10B981);

    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 16, color: barColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '13th Month & Bonus Exempt Cap (${summary.year})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${formatMinor(summary.usedMinor, spec)} / ${formatMinor(summary.exemptCapMinor, spec)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: barColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: summary.usedFraction,
              minHeight: 7,
              backgroundColor:
                  theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            exceeded
                ? 'Exceeded ₱90,000 TRAIN exempt cap by ${formatMinor(summary.taxableExcessMinor, spec)} (taxable excess).'
                : '${formatMinor(summary.remainingExemptMinor, spec)} remaining tax-exempt room under BIR Form 2316.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
