// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

const List<Color> _creditPalette = [
  Color(0xFFF59E0B),
  Color(0xFF0EA5E9),
  Color(0xFFEF4444),
  Color(0xFF8B5CF6),
  Color(0xFF10B981),
  Color(0xFFEC4899),
  Color(0xFF6366F1),
  Color(0xFF14B8A6),
];

/// Reusable inline Credit & BNPL body shared between the report screen tab
/// (`ReportLedgerLens.creditCard`) and the standalone [CompactCreditActivityScreen].
class CreditActivityReportBody extends StatelessWidget {
  final CreditActivityReportData report;
  final CurrencySpec spec;
  final String periodLabel;

  const CreditActivityReportBody({
    super.key,
    required this.report,
    required this.spec,
    required this.periodLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final donutItems = <CategoryDonutItem>[
      for (var i = 0; i < report.categories.length; i++)
        CategoryDonutItem(
          label: report.categories[i].name,
          color: colorFromHex(
            report.categories[i].colorHex,
            fallback: _creditPalette[i % _creditPalette.length],
          ),
          amountMinor: report.categories[i].amountMinor,
          shareFraction: report.categories[i].shareFraction,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HyperCreditSummaryHeroCard(
          report: report,
          spec: spec,
          periodLabel: periodLabel,
        ),
        const SizedBox(height: 16),
        if (report.byAccount.isNotEmpty) ...[
          const HyperSectionLabel('CARDS, BNPL & LOANS'),
          for (final acc in report.byAccount) ...[
            HyperCreditAccountRowCard(account: acc, spec: spec),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
        ],
        const HyperSectionLabel('WHAT YOU SWIPED ON'),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: donutItems.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No credit card charges logged in this period.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Column(
                  children: [
                    Center(
                      child: CategoryDonutChart(
                        categories: donutItems,
                        centerAmountLabel: formatMinor(
                          report.totalChargedMinor,
                          spec,
                        ),
                        centerSubtitle: 'Charged',
                        size: 148,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < report.categories.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: donutItems[i].color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                report.categories[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              '${(report.categories[i].shareFraction * 100).round()}%  ',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              formatMinor(
                                report.categories[i].amountMinor,
                                spec,
                              ),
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
        if (report.topMerchants.isNotEmpty) ...[
          const SizedBox(height: 16),
          const HyperSectionLabel('TOP CREDIT MERCHANTS'),
          HyperGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < report.topMerchants.take(6).length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            report.topMerchants[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${report.topMerchants[i].entryCount}×  ',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          formatMinor(
                            report.topMerchants[i].amountMinor,
                            spec,
                          ),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (report.insights.isNotEmpty) ...[
          const SizedBox(height: 16),
          const HyperSectionLabel('INSIGHTS'),
          HyperGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final tip in report.insights)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: ReportLensColors.creditAndBnpl,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tip,
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.35,
                            ),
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
    );
  }
}

/// Dedicated System 2 screen for **Credit Cards, BNPL & Loans** activity:
/// charges vs. repayments, net debt delta, interest/fees, swipe categories,
/// top merchants, and per-card owed & utilization summaries.
class CompactCreditActivityScreen extends ConsumerStatefulWidget {
  final int initialWindowMonths;
  final DateTime? initialEndMonth;

  const CompactCreditActivityScreen({
    super.key,
    this.initialWindowMonths = 1,
    this.initialEndMonth,
  });

  @override
  ConsumerState<CompactCreditActivityScreen> createState() =>
      _CompactCreditActivityScreenState();
}

class _CompactCreditActivityScreenState
    extends ConsumerState<CompactCreditActivityScreen> {
  late int _windowMonths = widget.initialWindowMonths;
  late DateTime _endMonth = DateTime(
    (widget.initialEndMonth ?? DateTime.now()).year,
    (widget.initialEndMonth ?? DateTime.now()).month,
    1,
  );

  void _shiftMonth(int delta) {
    setState(() {
      _endMonth = ReportCalculator.shiftMonth(_endMonth, delta);
    });
  }

  String _formatPeriodLabel(DateTime start, DateTime end) {
    final s = '${shortMonthNames[start.month - 1]} ${start.year}';
    final e = '${shortMonthNames[end.month - 1]} ${end.year}';
    return start == end ? e : '$s – $e';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(currentLocalDateProvider);

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];

    final startMonth = ReportCalculator.shiftMonth(_endMonth, -(_windowMonths - 1));
    final startIso = formatIsoDate(startMonth);
    final endIso = formatIsoDate(
      ReportCalculator.endOfMonth(_endMonth.year, _endMonth.month),
    );
    final rollups = ref
            .watch(
              dailyRollupsProvider(
                DateRange(startDate: startIso, endDate: endIso),
              ),
            )
            .asData
            ?.value ??
        const <DailyRollupBucket>[];

    final report = ReportCalculator.buildCreditActivityReport(
      startDate: startIso,
      endDate: endIso,
      currencyCode: spec.code,
      rollups: rollups,
      accounts: accounts,
      balances: balances,
      merchants: merchants,
      groupByMonth: _windowMonths > 1,
    );

    final now = DateTime.now();
    final isCurrentMonth =
        _endMonth.year == now.year && _endMonth.month == now.month;
    final periodLabel = _formatPeriodLabel(startMonth, _endMonth);

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Credit & BNPL',
              actions: [
                if (!isCurrentMonth)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: TextButton(
                      onPressed: () => setState(
                        () => _endMonth = DateTime(now.year, now.month, 1),
                      ),
                      child: const Text('Current'),
                    ),
                  ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
              sliver: SliverList.list(
                children: [
                  HyperSegmentedControl<int>(
                    selected: _windowMonths,
                    onChanged: (v) => setState(() => _windowMonths = v),
                    segments: const [
                      HyperSegment(value: 1, label: '1M'),
                      HyperSegment(value: 3, label: '3M'),
                      HyperSegment(value: 6, label: '6M'),
                      HyperSegment(value: 12, label: '12M'),
                    ],
                  ),
                  const SizedBox(height: 10),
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
                          tooltip: 'Previous month',
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => _shiftMonth(-1),
                        ),
                        Expanded(
                          child: Text(
                            periodLabel,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Next month',
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: () => _shiftMonth(1),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  CreditActivityReportBody(
                    report: report,
                    spec: spec,
                    periodLabel: periodLabel,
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
