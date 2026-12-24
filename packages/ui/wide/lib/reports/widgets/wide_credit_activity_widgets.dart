// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/wide_helpers.dart';

/// Data bundle returned by [watchWideCreditActivity] for building custom Wide
/// Credit Cards, BNPL & Loans layouts.
class WideCreditActivityBundle {
  final CreditActivityReportData report;
  final CurrencySpec spec;
  final String periodLabel;

  const WideCreditActivityBundle({
    required this.report,
    required this.spec,
    required this.periodLabel,
  });
}

/// Watches all providers required for a Credit & BNPL Activity report across
/// `[startDate, endDate]`.
WideCreditActivityBundle watchWideCreditActivity(
  WidgetRef ref, {
  required String startDate,
  required String endDate,
  String? periodLabel,
  bool groupByMonth = false,
}) {
  ref.watch(currentLocalDateProvider);
  final prefs =
      ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
  final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
  final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
  final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
  final balances =
      ref.watch(accountBalancesProvider).asData?.value ?? const [];
  final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
  final rollups = ref
          .watch(
            dailyRollupsProvider(
              DateRange(startDate: startDate, endDate: endDate),
            ),
          )
          .asData
          ?.value ??
      const <DailyRollupBucket>[];

  final report = ReportCalculator.buildCreditActivityReport(
    startDate: startDate,
    endDate: endDate,
    currencyCode: spec.code,
    rollups: rollups,
    accounts: accounts,
    balances: balances,
    merchants: merchants,
    groupByMonth: groupByMonth,
  );

  return WideCreditActivityBundle(
    report: report,
    spec: spec,
    periodLabel: periodLabel ?? '$startDate – $endDate',
  );
}

/// Plug-and-play hero summary card for Wide Credit & BNPL views.
class WideCreditSummaryHeroCard extends StatelessWidget {
  final WideCreditActivityBundle data;

  const WideCreditSummaryHeroCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return HyperCreditSummaryHeroCard(
      report: data.report,
      spec: data.spec,
      periodLabel: data.periodLabel,
    );
  }
}

/// Plug-and-play responsive grid of per-card / BNPL / loan activity cards.
class WideCreditAccountsGrid extends StatelessWidget {
  final CreditActivityReportData report;
  final CurrencySpec spec;

  const WideCreditAccountsGrid({
    super.key,
    required this.report,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    if (report.byAccount.isEmpty) {
      return HyperGlassCard(
        padding: const EdgeInsets.all(20),
        child: Text(
          'No active credit cards, BNPL, or loan accounts yet.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final acc in report.byAccount)
          SizedBox(
            width: 340,
            child: HyperCreditAccountRowCard(account: acc, spec: spec),
          ),
      ],
    );
  }
}

/// Plug-and-play category breakdown donut for what was charged on credit.
class WideCreditCategoriesCard extends StatelessWidget {
  final CreditActivityReportData report;
  final CurrencySpec spec;

  const WideCreditCategoriesCard({
    super.key,
    required this.report,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    const palette = [
      Color(0xFFF59E0B),
      Color(0xFF0EA5E9),
      Color(0xFFEF4444),
      Color(0xFF8B5CF6),
      Color(0xFF10B981),
      Color(0xFFEC4899),
    ];
    final items = <CategoryDonutItem>[
      for (var i = 0; i < report.categories.length; i++)
        CategoryDonutItem(
          label: report.categories[i].name,
          color: colorFromHex(
            report.categories[i].colorHex,
            fallback: palette[i % palette.length],
          ),
          amountMinor: report.categories[i].amountMinor,
          shareFraction: report.categories[i].shareFraction,
        ),
    ];
    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: items.isEmpty
          ? Center(
              child: Text(
                'No credit charges in this period.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            )
          : CategoryDonutChart(
              categories: items,
              centerAmountLabel: wideFormatMinor(report.totalChargedMinor, spec),
              centerSubtitle: 'Charged',
              size: 164,
            ),
    );
  }
}
