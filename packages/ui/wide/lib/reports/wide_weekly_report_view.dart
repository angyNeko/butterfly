// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Plug-and-play Weekly Report data hook & widgets ready to drop in:
// import 'wide_report_glance.dart';
// import 'widgets/wide_report_shared_widgets.dart';
// import 'widgets/wide_weekly_report_widgets.dart';
//
// Data helper:
// - final data = watchWideWeeklyReport(ref, anchorDate: _anchorDate, spendMode: ..., projectionBasis: ...);
//
// Available widgets:
// - WideReportHeaderBar(...)
// - WideReportVerdictBanner(verdict: data.verdict)
// - WideWeeklyKpiRow(report: data.report, spec: data.spec)
// - WideWeeklyDailyBarChartCard(report: data.report, spec: data.spec, ...)
// - WideWeeklyBudgetPaceCard(report: data.report, spec: data.spec, ...)
// - WideWeeklyBillsVsDailyCard(billsVsDaily: data.billsVsDaily, spec: data.spec)
// - WideReportCategoryBreakdownCard(categories: data.report.categories, spec: data.spec, ...)
// - WideReportScheduledItemsCard(items: data.report.scheduledItems, spec: data.spec)
// - WideReportInsightsCard(insights: data.report.insights)

/// Blank Wide (`>= 840dp`) Weekly Report canvas ready for custom composition.
class WideWeeklyReportView extends ConsumerWidget {
  final DateTime? initialWeekDate;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectCategory;

  const WideWeeklyReportView({
    super.key,
    this.initialWeekDate,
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
        // Drop plug-and-play Weekly Report widgets here!
      ],
    );
  }
}
