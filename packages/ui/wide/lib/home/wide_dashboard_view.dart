// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/wide_entry_dialogs.dart';
import '../shared/wide_helpers.dart';

/// Wide (`>= 840dp`) Bento Dashboard built strictly on reactive Drift/Mock
/// `postings` streams — displaying Speedometer Gauge, Net Worth/Cash/Debt KPIs,
/// Home Wallets, 7-Day Bar Chart, Bills vs Daily, 6-Month Cashflow, Upcoming
/// Dues, People AR/AP, and PH Tax YTD.
class WideDashboardView extends ConsumerWidget {
  final ValueChanged<int>? onNavigateIndex;
  const WideDashboardView({super.key, this.onNavigateIndex});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final todayIso = formatIsoDate(now);
    final sevenDaysStart = formatIsoDate(now.subtract(const Duration(days: 6)));
    final sixMonthStart = formatIsoDate(DateTime(now.year, now.month - 5, 1));
    final monthPrefix =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);

    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final homeAccounts =
        ref.watch(homeAccountsProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final todaySpend = ref
        .watch(
          dailySpendProvider(DateRange(startDate: todayIso, endDate: todayIso)),
        )
        .asData
        ?.value;
    final weekSpend = ref
        .watch(
          dailySpendProvider(
            DateRange(startDate: sevenDaysStart, endDate: todayIso),
          ),
        )
        .asData
        ?.value;
    final peopleBalances =
        ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final taxYtd = ref.watch(taxYtdProvider(now.year)).asData?.value;
    final sixMonthFeed = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(startDate: sixMonthStart, endDate: todayIso),
              ),
            )
            .asData
            ?.value ??
        const [];

    final balByAcc = {for (final b in balances) b.account.uuid: b};
    final accById = {for (final a in accounts) a.uuid: a};
    final tagById = {for (final t in tags) t.uuid: t};

    final liquidCash = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              b.account.nature == AccountNature.asset &&
              b.account.currencyCode == spec.code,
        )
        .fold<int>(0, (s, b) => s + b.balanceMinor);
    final totalDebt = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              b.account.nature == AccountNature.liability &&
              b.account.currencyCode == spec.code,
        )
        .fold<int>(0, (s, b) => s + b.balanceMinor);
    final netWorth = liquidCash - totalDebt;

    final owesMe = peopleBalances.fold<int>(
      0,
      (s, b) => s + (b.receivableMinor > 0 ? b.receivableMinor : 0),
    );
    final iOwe = peopleBalances.fold<int>(
      0,
      (s, b) => s + (b.payableMinor > 0 ? b.payableMinor : 0),
    );
    final hasPayslipData = taxYtd != null &&
        (taxYtd.taxableIncomeMinor > 0 ||
            taxYtd.nonTaxableIncomeMinor > 0 ||
            taxYtd.withholdingTaxMinor > 0 ||
            taxYtd.statutoryDeductionsMinor > 0);

    final weekPoints = <DailyBarPoint>[];
    var weekTotal = 0;
    for (var offset = 6; offset >= 0; offset--) {
      final dt = now.subtract(Duration(days: offset));
      final iso = formatIsoDate(dt);
      final amt = weekSpend?.byDateMinor[iso] ?? 0;
      weekTotal += amt;
      weekPoints.add(
        DailyBarPoint(date: dt, amountMinor: amt, isToday: offset == 0),
      );
    }
    final weekAvg = (weekTotal / 7).round();

    final monthSpend = <String, int>{};
    final monthIncome = <String, int>{};
    var billsMinor = 0;
    var dailyMinor = 0;
    final billItems = <String, ({int minor, int count, bool inst})>{};

    for (final e in sixMonthFeed) {
      if (e.entry.status != EntryStatus.posted ||
          e.entry.reversedEntryUuid != null) {
        continue;
      }
      final ym = e.entry.date.length >= 7 ? e.entry.date.substring(0, 7) : '';
      for (final p in e.postings) {
        if (p.currencyCode != spec.code) continue;
        final acc = accById[p.accountUuid];
        if (acc == null) continue;
        if (acc.nature == AccountNature.income) {
          final inc = p.creditMinor - p.debitMinor;
          if (inc > 0) monthIncome[ym] = (monthIncome[ym] ?? 0) + inc;
        } else if (acc.nature == AccountNature.expense &&
            acc.taxTag == TaxTag.none &&
            acc.code != SystemAccountCodes.roundingVariance) {
          final exp = p.debitMinor - p.creditMinor;
          if (exp <= 0) continue;
          monthSpend[ym] = (monthSpend[ym] ?? 0) + exp;
          if (ym == monthPrefix) {
            final isExcluded = p.tagUuids.any(
              (id) => tagById[id]?.excludeFromDailyGauge ?? false,
            );
            final isInst = p.tagUuids.any(
              (id) =>
                  (tagById[id]?.name.toLowerCase().contains('installment') ??
                      false),
            );
            if (isExcluded) {
              billsMinor += exp;
              final title = e.entry.memo ?? e.merchantName ?? acc.name;
              final prev = billItems[title];
              billItems[title] = (
                minor: (prev?.minor ?? 0) + exp,
                count: (prev?.count ?? 0) + 1,
                inst: (prev?.inst ?? false) || isInst,
              );
            } else {
              dailyMinor += exp;
            }
          }
        }
      }
    }

    final sixMonthPoints = <MonthlyFlowPoint>[];
    for (var offset = 5; offset >= 0; offset--) {
      final dt = DateTime(now.year, now.month - offset, 1);
      final ym =
          '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';
      sixMonthPoints.add(
        MonthlyFlowPoint(
          year: dt.year,
          month: dt.month,
          spendingMinor: monthSpend[ym] ?? 0,
          incomeMinor: monthIncome[ym] ?? 0,
          isSelected: offset == 0,
        ),
      );
    }

    final breakdown = billItems.entries
        .map(
          (e) => BillBreakdownItem(
            title: e.key,
            amountMinor: e.value.minor,
            count: e.value.count,
            isInstallment: e.value.inst,
            shareOfBills: billsMinor > 0 ? e.value.minor / billsMinor : 0.0,
          ),
        )
        .toList()
      ..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Command Dashboard',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => showWideEntryDialog(
                    context,
                    ref,
                    initialMode: WideEntryMode.expense,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Expense'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => onNavigateIndex?.call(2),
                  icon: const Icon(Icons.receipt_long_rounded, size: 18),
                  label: const Text('Split Receipt'),
                ),
                OutlinedButton.icon(
                  onPressed: () => showWideEntryDialog(
                    context,
                    ref,
                    initialMode: WideEntryMode.payslip,
                  ),
                  icon: const Icon(Icons.payments_rounded, size: 18),
                  label: const Text('Payslip'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Row 1: Dark Speedometer Hero + KPI Stack
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(HyperTokens.cardRadius),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF0F172A),
                      Color(0xFF1E293B),
                      Color(0xFF1E1B4B),
                    ],
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      'TODAY\'S SPENDING',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.7),
                        letterSpacing: 0.9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DailySpendGaugeChart(
                      spentTodayMinor: todaySpend?.totalMinor ?? 0,
                      dailyLimitMinor: prefs.dailySpendLimitMinor,
                      currency: spec,
                      onDarkHero: true,
                      onEditLimit: () =>
                          _editLimitDialog(context, ref, prefs, spec),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 6,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _WideKpiCard(
                          label: 'Total Balance',
                          value: wideFormatMinor(netWorth, spec),
                          color: theme.colorScheme.primary,
                          icon: Icons.account_balance_wallet_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _WideKpiCard(
                          label: 'Cash & Banks',
                          value: wideFormatMinor(liquidCash, spec),
                          color: const Color(0xFF10B981),
                          icon: Icons.savings_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _WideKpiCard(
                          label: 'Cards & Debt',
                          value: wideFormatMinor(totalDebt, spec),
                          color: const Color(0xFFEF4444),
                          icon: Icons.credit_card_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _WideKpiCard(
                          label: 'Owes Me',
                          value: wideFormatMinor(owesMe, spec),
                          subtitle: iOwe > 0
                              ? 'I owe ${wideFormatMinor(iOwe, spec)}'
                              : 'Friends & Splits',
                          color: const Color(0xFFEC4899),
                          icon: Icons.people_rounded,
                          onTap: () => onNavigateIndex?.call(3),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Row 2: Home Wallets Strip
        if (homeAccounts.isNotEmpty) ...[
          const HyperSectionLabel('HOME WALLETS'),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final acc in homeAccounts)
                Builder(
                  builder: (context) {
                    final bal = balByAcc[acc.uuid] ??
                        AccountBalance(account: acc, balanceMinor: 0);
                    final accSpec =
                        wideResolveCurrency(currencies, acc.currencyCode);
                    final accent = colorFromHex(
                      acc.colorHex,
                      fallback: theme.colorScheme.primary,
                    );
                    final avail = bal.availableCreditMinor;
                    return SizedBox(
                      width: 210,
                      child: HyperGlassCard(
                        tintColor: accent,
                        padding: const EdgeInsets.all(14),
                        onTap: () => onNavigateIndex?.call(1),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  iconForKey(acc.iconKey),
                                  size: 18,
                                  color: accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    acc.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              wideFormatMinor(bal.balanceMinor, accSpec),
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              avail != null
                                  ? 'Avail ${wideFormatMinor(avail, accSpec)}'
                                  : acc.currencyCode,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],

        // Row 3: 7-Day Bar Chart + 6-Month Cashflow Chart
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: HyperGlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Last 7 Days',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          flex: 0,
                          child: Text(
                            'Avg ${wideFormatMinor(weekAvg, spec)}/day',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DailySpendingBarChart(
                      points: weekPoints,
                      currency: spec,
                      averageMinor: weekAvg,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: HyperGlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Income vs. Spending (6 Mos)',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    MonthlyCashflowChart(
                      points: sixMonthPoints,
                      currency: spec,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Row 4: Bills vs Everyday Spending + Friends & Splits + Payslip Deductions
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: HyperGlassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Bills vs. Everyday Spending',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    BillsVsDailyChart(
                      data: BillsVsDailyData(
                        billsMinor: billsMinor,
                        dailyMinor: dailyMinor,
                        items: breakdown,
                      ),
                      currency: spec,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  HyperGlassCard(
                    tintColor: const Color(0xFFEC4899),
                    padding: const EdgeInsets.all(16),
                    onTap: () => onNavigateIndex?.call(3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Friends & Splits',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Owes Me'),
                            Text(
                              wideFormatMinor(owesMe, spec),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF10B981),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('I Owe'),
                            Text(
                              wideFormatMinor(iOwe, spec),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFEF4444),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (hasPayslipData) ...[
                    const SizedBox(height: 14),
                    HyperGlassCard(
                      tintColor: const Color(0xFF0EA5E9),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Payslip Deductions (${now.year})',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 10),
                          _WideTaxLine(
                            'Taxable Pay',
                            wideFormatMinor(taxYtd.taxableIncomeMinor, spec),
                          ),
                          _WideTaxLine(
                            'Allowances / Tax-Free',
                            wideFormatMinor(
                              taxYtd.nonTaxableIncomeMinor,
                              spec,
                            ),
                          ),
                          _WideTaxLine(
                            'Withholding Tax (BIR)',
                            wideFormatMinor(
                              taxYtd.withholdingTaxMinor,
                              spec,
                            ),
                            color: const Color(0xFFEF4444),
                          ),
                          _WideTaxLine(
                            'Gov\'t Contributions',
                            wideFormatMinor(
                              taxYtd.statutoryDeductionsMinor,
                              spec,
                            ),
                            color: const Color(0xFFF59E0B),
                          ),
                          const Divider(height: 14),
                          _WideTaxLine(
                            'Take-Home Pay',
                            wideFormatMinor(taxYtd.netTakeHomeMinor, spec),
                            bold: true,
                            color: const Color(0xFF10B981),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _editLimitDialog(
    BuildContext context,
    WidgetRef ref,
    AppPreferences prefs,
    CurrencySpec spec,
  ) async {
    final ctrl = TextEditingController(
      text: wideEditableMajor(prefs.dailySpendLimitMinor, spec),
    );
    await showDialog<void>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Daily Spend Limit'),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: 'Limit (${spec.code})',
            prefixText: '${spec.symbol} ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final minor = wideParseMinor(ctrl.text, spec);
              if (minor != null && minor > 0) {
                await ref
                    .read(appPreferencesRepositoryProvider)
                    .update((p) => p.copyWith(dailySpendLimitMinor: minor));
              }
              if (dCtx.mounted) Navigator.pop(dCtx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }
}

class _WideKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;

  const _WideKpiCard({
    required this.label,
    required this.value,
    this.subtitle,
    required this.color,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      tintColor: color,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WideTaxLine extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  const _WideTaxLine(
    this.label,
    this.value, {
    this.bold = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
