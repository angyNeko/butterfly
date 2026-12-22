// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Plug-and-play Daily Report data hook & widgets ready to drop in:
// import 'wide_report_glance.dart';
// import 'widgets/wide_daily_report_widgets.dart';
// import 'widgets/wide_report_shared_widgets.dart';
//
// Data helper:
// - final data = watchWideDailyReport(ref, selectedDate: _date, spendMode: ..., projectionBasis: ...);
//
// Available widgets:
// - WideReportHeaderBar(...)
// - WideReportVerdictBanner(verdict: data.verdict)
// - WideDailyActivityChartCard(report: data.report, spec: data.spec, ...)
// - WideDailySpendHeroCard(report: data.report, spec: data.spec, spendMode: ...)
// - WideDailyBillsVsDailyCard(billsVsDaily: data.billsVsDaily, spec: data.spec)
// - WideDailyTransactionsCard(entries: data.postedEntries, currencies: data.currencies, fallbackSpec: data.spec)
// - WideReportCategoryBreakdownCard(categories: data.report.categories, spec: data.spec, ...)
// - WideReportScheduledItemsCard(items: data.report.scheduledItems, spec: data.spec)
// - WideReportInsightsCard(insights: data.report.insights)

/// Blank Wide (`>= 840dp`) Daily Report canvas ready for custom composition.
class WideDailyReportView extends ConsumerWidget {
  final DateTime? initialDate;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectCategory;

  const WideDailyReportView({
    super.key,
    this.initialDate,
    this.onBack,
    this.onSelectCategory,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      children: [
        if (onBack != null)
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Back to Overview',
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: onBack,
            ),
          ),
        // Drop plug-and-play Daily Report widgets here!
      ],
    );
  }
}
