// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/compact_ledger_view.dart';
import '../ledger/entry_composer_sheet.dart';
import '../navigation.dart';
import '../receipts/compact_receipts_view.dart';
import '../shared/ui_helpers.dart';

/// Compact HyperOS 4 Bento Dashboard (Tab 0):
/// Pure reactive projections over Drift / Mock `postings` streams — zero
/// stored balances or legacy Sembast caches.
class CompactDashboardView extends ConsumerWidget {
  const CompactDashboardView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final todayIso = formatIsoDate(now);
    final sevenDaysStart = formatIsoDate(now.subtract(const Duration(days: 6)));
    final sixMonthStart =
        formatIsoDate(DateTime(now.year, now.month - 5, 1));
    final monthPrefix =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);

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

    // Derived KPIs in active currency
    final balByAccId = {for (final b in balances) b.account.uuid: b};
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

    // 7-day bar points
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

    // Derive 6-month Cashflow & current-month Bills vs Daily strictly from postings
    final monthSpend = <String, int>{};
    final monthIncome = <String, int>{};
    var thisMonthBillsMinor = 0;
    var thisMonthDailyMinor = 0;
    final billItemsByTitle = <String, ({int minor, int count, bool inst})>{};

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
              thisMonthBillsMinor += exp;
              final title = e.entry.memo ?? e.merchantName ?? acc.name;
              final prev = billItemsByTitle[title];
              billItemsByTitle[title] = (
                minor: (prev?.minor ?? 0) + exp,
                count: (prev?.count ?? 0) + 1,
                inst: (prev?.inst ?? false) || isInst,
              );
            } else {
              thisMonthDailyMinor += exp;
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

    final billBreakdown = billItemsByTitle.entries.map((entry) {
      final share = thisMonthBillsMinor > 0
          ? entry.value.minor / thisMonthBillsMinor
          : 0.0;
      return BillBreakdownItem(
        title: entry.key,
        amountMinor: entry.value.minor,
        count: entry.value.count,
        isInstallment: entry.value.inst,
        shareOfBills: share,
      );
    }).toList()
      ..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));

    return HyperAmbientCanvas(
      child: CustomScrollView(
        slivers: [
          HyperSliverAppBar(
            title: prefs.appDisplayName,
            automaticallyImplyLeading: false,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.receipt_long_rounded, size: 20),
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
              4,
              16,
              HyperTokens.floatingNavClearance,
            ),
            sliver: SliverList.list(
              children: [
                // 1. Dark HyperGlass Hero: Daily Spend Speedometer + Net Worth Strip
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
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
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'TODAY\'S SPENDING',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.70),
                                letterSpacing: 0.9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => showEntryComposerSheet(context, ref),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.add_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Log',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      DailySpendGaugeChart(
                        spentTodayMinor: todaySpend?.totalMinor ?? 0,
                        dailyLimitMinor: prefs.dailySpendLimitMinor,
                        currency: spec,
                        onDarkHero: true,
                        onEditLimit: () =>
                            _editDailyLimit(context, ref, prefs, spec),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _HeroStat(
                                label: 'Total Balance',
                                value: formatMinor(netWorth, spec),
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 28,
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                            Expanded(
                              child: _HeroStat(
                                label: 'Cash & Banks',
                                value: formatMinor(liquidCash, spec),
                                valueColor: const Color(0xFF4ADE80),
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 28,
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                            Expanded(
                              child: _HeroStat(
                                label: 'Cards & Debt',
                                value: formatMinor(totalDebt, spec),
                                valueColor: const Color(0xFFF87171),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 2. Home Wallets Horizontal Strip
                if (homeAccounts.isNotEmpty) ...[
                  Row(
                    children: [
                      const Expanded(child: HyperSectionLabel('HOME WALLETS')),
                      TextButton(
                        onPressed: () => ref
                            .read(compactTabProvider.notifier)
                            .selectTab(CompactTabs.ledger),
                        child: const Text('All'),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 112,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: homeAccounts.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, idx) {
                        final acc = homeAccounts[idx];
                        final bal = balByAccId[acc.uuid] ??
                            AccountBalance(account: acc, balanceMinor: 0);
                        final accSpec =
                            resolveCurrencySpec(currencies, acc.currencyCode);
                        final accent = colorFromHex(
                          acc.colorHex,
                          fallback: theme.colorScheme.primary,
                        );
                        final avail = bal.availableCreditMinor;
                        return SizedBox(
                          width: 164,
                          child: HyperGlassCard(
                            tintColor: accent,
                            borderRadius: HyperTokens.compactRadius,
                            padding: const EdgeInsets.all(13),
                            onTap: () =>
                                showAccountLedgerSheet(context, ref, bal),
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
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        acc.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    formatMinor(bal.balanceMinor, accSpec),
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                Text(
                                  avail != null
                                      ? 'Avail ${formatMinor(avail, accSpec)}'
                                      : acc.currencyCode,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // 3. Friends & Splits Summary Card (collections at a glance)
                HyperGlassCard(
                  tintColor: const Color(0xFFEC4899),
                  padding: const EdgeInsets.all(15),
                  onTap: () => ref
                      .read(compactTabProvider.notifier)
                      .selectTab(CompactTabs.people),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor:
                            const Color(0xFFEC4899).withValues(alpha: 0.16),
                        foregroundColor: const Color(0xFFEC4899),
                        child: const Icon(Icons.people_rounded, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Friends & Splits',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              iOwe > 0
                                  ? 'I owe ${formatMinor(iOwe, spec)}'
                                  : owesMe > 0
                                      ? 'Pending collections from splits'
                                      : 'Everyone is all settled',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Owes Me',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            formatMinor(owesMe, spec),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFF10B981),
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
                const SizedBox(height: 16),

                // 4. 7-Day Daily Spending Bar Chart
                const HyperSectionLabel('LAST 7 DAYS'),
                HyperGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '7-Day Total: ${formatMinor(weekTotal, spec)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 0,
                            child: Text(
                              'Avg ${formatMinor(weekAvg, spec)}/day',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      DailySpendingBarChart(
                        points: weekPoints,
                        currency: spec,
                        averageMinor: weekAvg,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 5. Bills vs Everyday Spending
                const HyperSectionLabel('BILLS VS. EVERYDAY SPENDING'),
                HyperGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: BillsVsDailyChart(
                    data: BillsVsDailyData(
                      billsMinor: thisMonthBillsMinor,
                      dailyMinor: thisMonthDailyMinor,
                      items: billBreakdown,
                    ),
                    currency: spec,
                  ),
                ),
                const SizedBox(height: 16),

                // 6. 6-Month Income vs Spending
                const HyperSectionLabel('INCOME VS. SPENDING (6 MOS)'),
                HyperGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: MonthlyCashflowChart(
                    points: sixMonthPoints,
                    currency: spec,
                  ),
                ),
                if (hasPayslipData) ...[
                  const SizedBox(height: 16),
                  HyperSectionLabel('PAYSLIP DEDUCTIONS (${now.year})'),
                  HyperGlassCard(
                    tintColor: const Color(0xFF0EA5E9),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _TaxRow(
                          label: 'Taxable Pay',
                          value: formatMinor(
                            taxYtd.taxableIncomeMinor,
                            spec,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _TaxRow(
                          label: 'Allowances / Tax-Free',
                          value: formatMinor(
                            taxYtd.nonTaxableIncomeMinor,
                            spec,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _TaxRow(
                          label: 'Withholding Tax (BIR)',
                          value: formatMinor(
                            taxYtd.withholdingTaxMinor,
                            spec,
                          ),
                          color: const Color(0xFFEF4444),
                        ),
                        const SizedBox(height: 6),
                        _TaxRow(
                          label: 'Gov\'t Contributions (SSS / PhilHealth / Pag-IBIG)',
                          value: formatMinor(
                            taxYtd.statutoryDeductionsMinor,
                            spec,
                          ),
                          color: const Color(0xFFF59E0B),
                        ),
                        const Divider(height: 16),
                        _TaxRow(
                          label: 'Take-Home Pay',
                          value: formatMinor(taxYtd.netTakeHomeMinor, spec),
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
    );
  }

  Future<void> _editDailyLimit(
    BuildContext context,
    WidgetRef ref,
    AppPreferences prefs,
    CurrencySpec spec,
  ) async {
    final ctrl = TextEditingController(
      text: editableMajor(prefs.dailySpendLimitMinor, spec),
    );
    await showDialog<void>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Daily Spend Gauge Limit'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Daily Limit (${spec.code})',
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
              final minor = parseMinorInput(ctrl.text, spec);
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

class _HeroStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _HeroStat({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.68),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: valueColor ?? Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TaxRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  const _TaxRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: bold
                ? theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  )
                : theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
          ),
        ),
        Text(
          value,
          style: (bold
                  ? theme.textTheme.titleSmall
                  : theme.textTheme.bodyMedium)
              ?.copyWith(
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
