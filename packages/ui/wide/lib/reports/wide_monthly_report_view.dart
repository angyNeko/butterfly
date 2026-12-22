// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Plug-and-play Monthly Report data hook & widgets ready to drop in:
// import 'wide_report_glance.dart';
// import 'widgets/wide_monthly_report_widgets.dart';
// import 'widgets/wide_report_shared_widgets.dart';
//
// Data helper:
// - final data = watchWideMonthlyReport(ref, windowMonths: 6, windowEndMonth: _endMonth, ...);
//
// Available widgets:
// - WideReportHeaderBar(...)
// - WideReportVerdictBanner(verdict: data.verdict)
// - WideMonthlyKpiRow(report: data.report, spec: data.spec)
// - WideMonthlyCashflowChartCard(report: data.report, duesSeries: data.duesSeries, spec: data.spec, ...)
// - WideDailyLimitPlannerCard(plan: data.dailyLimitPlan, spec: data.spec)
// - WideMonthlyProjectionCard(report: data.report, spec: data.spec)
// - WideFocusedMonthWeeksCard(shortFocusedLabel: data.shortFocusedLabel, buckets: data.weekBuckets, spec: data.spec)
// - WideMonthlyCumulativePaceCard(report: data.report, spec: data.spec, ...)
// - WideMonthlyHeatmapCard(report: data.report, spec: data.spec, ...)
// - WideMonthlyWeekdayRhythmCard(points: data.report.weekdayPattern, spec: data.spec)
// - WideMonthlyTopMerchantsCard(merchants: data.report.topMerchants, spec: data.spec)
// - WideReportCategoryBreakdownCard(categories: data.report.categories, spec: data.spec, ...)
// - WideReportInsightsCard(insights: data.report.insights)

/// Blank Wide (`>= 840dp`) Monthly Report canvas ready for custom composition.
class WideMonthlyReportView extends ConsumerWidget {
  final DateTime? initialAnchorMonth;
  final int initialWindowMonths;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectCategory;

  const WideMonthlyReportView({
    super.key,
    this.initialAnchorMonth,
    this.initialWindowMonths = 6,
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
        // Drop plug-and-play Monthly Report widgets here!
      ],
    );
  }
}
