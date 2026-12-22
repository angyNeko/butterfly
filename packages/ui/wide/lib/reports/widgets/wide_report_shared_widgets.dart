// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';

import '../../shared/wide_helpers.dart';
import '../wide_report_glance.dart';

const List<Color> wideReportCategoryPalette = [
  Color(0xFF3B82F6),
  Color(0xFFF97316),
  Color(0xFF10B981),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
  Color(0xFFF59E0B),
  Color(0xFF06B6D4),
  Color(0xFFEF4444),
  Color(0xFF6366F1),
  Color(0xFF14B8A6),
];

/// Plug-and-play KPI card used across Daily, Weekly, and Monthly wide reports.
class WideReportKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color? valueColor;

  const WideReportKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.sub,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: valueColor,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Plug-and-play top toolbar for Wide reports: back button, title, period
/// stepper (`< label >`), optional quick actions, spend mode toggle, and
/// optional projection basis toggle.
class WideReportHeaderBar extends StatelessWidget {
  final String title;
  final String periodLabel;
  final VoidCallback? onBack;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onTapPeriodLabel;
  final String previousTooltip;
  final String nextTooltip;
  final List<Widget> extraLeadingWidgets;
  final ReportSpendMode? spendMode;
  final ValueChanged<ReportSpendMode>? onSpendModeChanged;
  final ReportProjectionBasis? projectionBasis;
  final ValueChanged<ReportProjectionBasis>? onProjectionBasisChanged;

  const WideReportHeaderBar({
    super.key,
    required this.title,
    required this.periodLabel,
    required this.onPrevious,
    required this.onNext,
    this.onBack,
    this.onTapPeriodLabel,
    this.previousTooltip = 'Previous',
    this.nextTooltip = 'Next',
    this.extraLeadingWidgets = const [],
    this.spendMode,
    this.onSpendModeChanged,
    this.projectionBasis,
    this.onProjectionBasisChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (onBack != null)
              IconButton(
                tooltip: 'Back to Overview',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: onBack,
              ),
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(width: 6),
            HyperGlassCard(
              borderRadius: 99,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: previousTooltip,
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: onPrevious,
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: onTapPeriodLabel,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Text(
                        periodLabel,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: nextTooltip,
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: onNext,
                  ),
                ],
              ),
            ),
            ...extraLeadingWidgets,
          ],
        ),
        if (spendMode != null && onSpendModeChanged != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 220,
                child: HyperSegmentedControl<ReportSpendMode>(
                  selected: spendMode!,
                  onChanged: onSpendModeChanged!,
                  segments: const [
                    HyperSegment(
                      value: ReportSpendMode.actual,
                      label: 'Everything (incl. bills)',
                    ),
                    HyperSegment(
                      value: ReportSpendMode.discretionary,
                      label: 'Everyday Spending',
                    ),
                  ],
                ),
              ),
              if (projectionBasis != null &&
                  onProjectionBasisChanged != null) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 210,
                  child: HyperSegmentedControl<ReportProjectionBasis>(
                    selected: projectionBasis!,
                    onChanged: onProjectionBasisChanged!,
                    segments: const [
                      HyperSegment(
                        value: ReportProjectionBasis.historicalDailyAvg,
                        label: 'Daily Avg',
                      ),
                      HyperSegment(
                        value: ReportProjectionBasis.dailyLimit,
                        label: 'My Budget',
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

/// Plug-and-play Category Breakdown card combining [CategoryDonutChart] and
/// interactive category rows with [WideCategoryDeltaChip].
class WideReportCategoryBreakdownCard extends StatelessWidget {
  final String sectionLabel;
  final List<ReportCategorySlice> categories;
  final CurrencySpec spec;
  final int totalAmountMinor;
  final String centerSubtitle;
  final String emptyMessage;
  final ValueChanged<String>? onSelectCategory;

  const WideReportCategoryBreakdownCard({
    super.key,
    required this.categories,
    required this.spec,
    required this.totalAmountMinor,
    required this.centerSubtitle,
    this.sectionLabel = 'SPENDING BY CATEGORY',
    this.emptyMessage = 'No categorized spending in this period.',
    this.onSelectCategory,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final donutItems = <CategoryDonutItem>[];
    for (var i = 0; i < categories.length; i++) {
      final c = categories[i];
      donutItems.add(
        CategoryDonutItem(
          label: c.name,
          color: colorFromHex(
            c.colorHex,
            fallback:
                wideReportCategoryPalette[i % wideReportCategoryPalette.length],
          ),
          amountMinor: c.amountMinor,
          shareFraction: c.shareFraction,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        HyperSectionLabel(sectionLabel),
        HyperGlassCard(
          padding: const EdgeInsets.all(16),
          child: donutItems.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    emptyMessage,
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
                        centerAmountLabel:
                            wideFormatMinor(totalAmountMinor, spec),
                        centerSubtitle: centerSubtitle,
                        size: 164,
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < categories.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: donutItems[i].color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        title: Text(
                          categories[i].name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${(categories[i].shareFraction * 100).round()}% of spend',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            WideCategoryDeltaChip(
                              slice: categories[i],
                              spec: spec,
                            ),
                            if (categories[i].previousAmountMinor > 0 &&
                                categories[i].deltaMinor != 0)
                              const SizedBox(width: 8),
                            Text(
                              wideFormatMinor(categories[i].amountMinor, spec),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        onTap: onSelectCategory == null
                            ? null
                            : () => onSelectCategory!(categories[i].accountUuid),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// Plug-and-play card listing scheduled bills & recurring income for a report
/// period.
class WideReportScheduledItemsCard extends StatelessWidget {
  final String sectionLabel;
  final List<ProjectedScheduleItem> items;
  final CurrencySpec spec;
  final bool showDates;
  final bool showSignedInflows;

  const WideReportScheduledItemsCard({
    super.key,
    required this.items,
    required this.spec,
    this.sectionLabel = 'SCHEDULED BILLS & INCOME',
    this.showDates = true,
    this.showSignedInflows = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        HyperSectionLabel(sectionLabel),
        HyperGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    items[i].title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    showDates
                        ? '${wideFormatDate(items[i].date)} · ${wideScheduleKindLabel(items[i].kind)}'
                        : (items[i].isPaid
                            ? 'Paid'
                            : (items[i].isSkipped ? 'Skipped' : 'Due')),
                  ),
                  trailing: Text(
                    showSignedInflows
                        ? wideFormatMinor(
                            items[i].isInflow
                                ? items[i].amountMinor
                                : -items[i].amountMinor,
                            spec,
                            showSign: true,
                          )
                        : wideFormatMinor(items[i].amountMinor, spec),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: showSignedInflows && items[i].isInflow
                          ? const Color(0xFF10B981)
                          : null,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Plug-and-play plain-English insights list card for any Wide report.
class WideReportInsightsCard extends StatelessWidget {
  final String sectionLabel;
  final List<String> insights;
  final Color? accentColor;

  const WideReportInsightsCard({
    super.key,
    required this.insights,
    this.sectionLabel = 'KEY INSIGHTS',
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (insights.isEmpty) return const SizedBox.shrink();
    final iconColor = accentColor ?? theme.colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        HyperSectionLabel(sectionLabel),
        HyperGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < insights.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: iconColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        insights[i],
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Builds a [BillsVsDailyData] breakdown from report totals and scheduled items.
BillsVsDailyData wideBuildBillsVsDaily({
  required int actualBillsMinor,
  required int billsMinor,
  required int dailyMinor,
  required List<ProjectedScheduleItem> scheduledItems,
  required String todayIso,
}) {
  final billByTitle = <String, ({
    int amount,
    int paidCount,
    int pendingCount,
    bool isInstallment,
  })>{};
  for (final s in scheduledItems) {
    if (!s.isOutflow || s.isSkipped) continue;
    if (s.isPending && s.date.compareTo(todayIso) < 0) continue;
    if (s.isPaid && actualBillsMinor <= 0) continue;
    final prev = billByTitle[s.title];
    billByTitle[s.title] = (
      amount: (prev?.amount ?? 0) + s.amountMinor,
      paidCount: (prev?.paidCount ?? 0) + (s.isPaid ? 1 : 0),
      pendingCount: (prev?.pendingCount ?? 0) + (s.isPending ? 1 : 0),
      isInstallment:
          (prev?.isInstallment ?? false) || s.kind == ScheduleKind.installment,
    );
  }
  final sorted = billByTitle.entries.toList()
    ..sort((a, b) => b.value.amount.compareTo(a.value.amount));
  final scheduledTotal = sorted.fold<int>(0, (s, e) => s + e.value.amount);
  final untaggedFixedDelta = billsMinor - scheduledTotal;
  final denom = billsMinor > scheduledTotal ? billsMinor : scheduledTotal;

  final items = <BillBreakdownItem>[];
  for (final e in sorted) {
    final v = e.value;
    final totalCount = v.paidCount + v.pendingCount;
    final String suffix;
    if (v.paidCount > 0 && v.pendingCount > 0) {
      suffix = ' (${v.paidCount} paid, ${v.pendingCount} due)';
    } else if (v.paidCount > 0) {
      suffix = ' (Paid)';
    } else {
      suffix = ' (Due)';
    }
    items.add(
      BillBreakdownItem(
        title: '${e.key}$suffix',
        amountMinor: v.amount,
        count: totalCount,
        isInstallment: v.isInstallment,
        shareOfBills: denom > 0 ? (v.amount / denom).clamp(0.0, 1.0) : 0.0,
      ),
    );
  }
  if (untaggedFixedDelta > 0) {
    items.add(
      BillBreakdownItem(
        title: 'Other fixed & tagged bills',
        amountMinor: untaggedFixedDelta,
        count: 1,
        isInstallment: false,
        shareOfBills:
            denom > 0 ? (untaggedFixedDelta / denom).clamp(0.0, 1.0) : 0.0,
      ),
    );
  }

  return BillsVsDailyData(
    billsMinor: billsMinor,
    dailyMinor: dailyMinor,
    items: items,
  );
}
