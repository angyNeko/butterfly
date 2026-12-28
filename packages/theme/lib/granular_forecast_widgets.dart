// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

import 'daily_budget_day_theme.dart';
import 'daily_budget_day_widgets.dart';
import 'forecast_theme.dart';
import 'hyper_glass.dart';

const List<String> _shortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatSignedMoney(int minor, CurrencySpec spec) {
  final sign = minor > 0 ? '+' : (minor < 0 ? '-' : '');
  return '$sign${CashFlowForecastTheme.formatMoney(minor.abs(), spec)}';
}

String _formatSignedCompact(int minor, CurrencySpec spec) {
  final sign = minor > 0 ? '+' : (minor < 0 ? '-' : '');
  return '$sign${CashFlowForecastTheme.formatCompact(minor.abs(), spec)}';
}

String _formatIsoShort(String? iso) {
  if (iso == null) return '';
  final dt = parseIsoDate(iso);
  if (dt == null) return iso;
  return '${_shortMonths[dt.month - 1]} ${dt.day}, ${dt.year}';
}

String _formatIsoTiny(String? iso) {
  if (iso == null) return '';
  final dt = parseIsoDate(iso);
  if (dt == null) return iso;
  return '${_shortMonths[dt.month - 1]} ${dt.day}';
}

/// Top controls bar for Weekly & Daily Cash Forecast:
/// Weekly / Daily granularity toggle + 3M/6M/12M horizon selector + optional
/// shortcut to open the Monthly Cash Forecast scenario planner.
class GranularForecastTopBar extends StatelessWidget {
  final GranularForecastGranularity granularity;
  final ForecastHorizon horizon;
  final ValueChanged<GranularForecastGranularity> onGranularityChanged;
  final ValueChanged<ForecastHorizon> onHorizonChanged;
  final VoidCallback? onOpenMonthlyForecast;

  const GranularForecastTopBar({
    super.key,
    required this.granularity,
    required this.horizon,
    required this.onGranularityChanged,
    required this.onHorizonChanged,
    this.onOpenMonthlyForecast,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        SegmentedButton<GranularForecastGranularity>(
          segments: const [
            ButtonSegment(
              value: GranularForecastGranularity.weekly,
              icon: Icon(Icons.calendar_view_week_rounded, size: 17),
              label: Text('Weekly'),
            ),
            ButtonSegment(
              value: GranularForecastGranularity.daily,
              icon: Icon(Icons.today_rounded, size: 17),
              label: Text('Daily'),
            ),
          ],
          selected: {granularity},
          onSelectionChanged: (set) {
            if (set.isNotEmpty) onGranularityChanged(set.first);
          },
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<ForecastHorizon>(
              segments: [
                for (final h in ForecastHorizon.values)
                  ButtonSegment(value: h, label: Text(h.label)),
              ],
              selected: {horizon},
              onSelectionChanged: (set) {
                if (set.isNotEmpty) onHorizonChanged(set.first);
              },
            ),
            if (onOpenMonthlyForecast != null)
              OutlinedButton.icon(
                onPressed: onOpenMonthlyForecast,
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: const Text('Edit Plan'),
              ),
          ],
        ),
      ],
    );
  }
}

/// 4-card KPI strip for Weekly & Daily Cash Forecast:
/// 1. Lowest Day Balance (true intra-month trough!)
/// 2. True Daily-Safe Limit
/// 3. Adjust vs. Monthly Safe (exact Δ/day and Δ/week)
/// 4. Tight / Short Windows (negative weeks & days)
class GranularForecastKpiStrip extends StatelessWidget {
  final GranularForecastResult result;
  final bool isWide;

  const GranularForecastKpiStrip({
    super.key,
    required this.result,
    this.isWide = false,
  });

  @override
  Widget build(BuildContext context) {
    final ft = CashFlowForecastTheme.of(context);
    final spec = result.currencySpec;
    final adj = result.limitAdjustment;
    final lowest = result.lowestDay;
    final lowNeg = lowest != null && lowest.isNegative;

    final safeTitle = adj.needsUniformFallback
        ? 'Safe All-Day Cap'
        : adj.dailySafe.isWeekdaySplitHighCap
            ? 'Safe Busy Cap'
            : adj.dailySafe.isDayByDayScaled
                ? 'Safe Daily Avg'
                : 'Daily-Safe Cap';

    final safeValue = !adj.hasFeasibleUniformDailyCap
        ? 'Bills too high'
        : '${CashFlowForecastTheme.formatMoney(adj.recommendedDailyCapMinor, spec)}/day';

    final safeSub = !adj.hasFeasibleUniformDailyCap
        ? 'Short ${_formatIsoTiny(adj.lowestFixedOnlyIsoDate)}'
        : '${CashFlowForecastTheme.formatCompact(adj.recommendedWeeklySpendMinor, spec)}/wk · ${_formatIsoTiny(adj.dailyBottleneckIsoDate)}';

    final deltaDay = adj.dailyDeltaVsMonthlySafeMinor;
    final deltaWk = adj.weeklyDeltaVsMonthlySafeMinor;
    final needsCutVsMonthly =
        !adj.hasFeasibleUniformDailyCap || deltaDay < 0 || deltaWk < 0;

    final cards = [
      _GranularKpiCard(
        title: 'Lowest Day',
        value: lowest != null
            ? CashFlowForecastTheme.formatMoney(lowest.endingCashMinor, spec)
            : '—',
        subtitle: lowest != null
            ? (lowNeg
                ? 'Short on ${_formatIsoShort(lowest.isoDate)}'
                : 'Low on ${_formatIsoShort(lowest.isoDate)}')
            : 'No projected days',
        tooltip:
            'The lowest single-day balance across the entire horizon, capturing pre-payday dips hidden by month-end summaries.',
        icon: lowNeg
            ? Icons.warning_amber_rounded
            : Icons.trending_down_rounded,
        accent: lowNeg ? ft.negativeTextColor : ft.positiveTextColor,
        highlightNegative: lowNeg,
      ),
      _GranularKpiCard(
        title: safeTitle,
        value: safeValue,
        subtitle: safeSub,
        tooltip:
            'The highest spending cap that keeps EVERY single calendar day at or above ${spec.symbol}0.',
        icon: Icons.shield_rounded,
        accent: adj.hasFeasibleUniformDailyCap
            ? ft.positiveTextColor
            : ft.negativeTextColor,
        highlightNegative: !adj.hasFeasibleUniformDailyCap,
      ),
      _GranularKpiCard(
        title: 'vs. Monthly Safe',
        value: !adj.hasFeasibleUniformDailyCap
            ? 'Shortfall'
            : (deltaDay == 0 && deltaWk == 0
                ? 'No cut'
                : '${_formatSignedMoney(deltaDay, spec)}/day'),
        subtitle: !adj.hasFeasibleUniformDailyCap
            ? 'Bills exceed cash by ${CashFlowForecastTheme.formatCompact(-adj.lowestFixedOnlyCashMinor, spec)}'
            : '${_formatSignedCompact(deltaWk, spec)}/wk vs. monthly',
        tooltip:
            'How much you need to tighten your daily and weekly limit relative to the current monthly Cash Forecast safe limit.',
        icon: Icons.compare_arrows_rounded,
        accent: needsCutVsMonthly ? ft.breakEvenColor : ft.positiveTextColor,
        highlightNegative: !adj.hasFeasibleUniformDailyCap,
      ),
      _GranularKpiCard(
        title: 'Dip Windows',
        value: result.hasNegativeDay
            ? '${result.negativeWeekCount}w · ${result.negativeDayCount}d'
            : (adj.monthlySafeHasHiddenMidMonthDip
                ? '${result.monthlySafeNegativeWeekCount}w dip'
                : '0 days'),
        subtitle: result.hasNegativeDay
            ? 'Under current plan'
            : (adj.monthlySafeHasHiddenMidMonthDip
                ? 'If using monthly safe cap'
                : 'All ${result.weeks.length} weeks ≥ ${spec.symbol}0'),
        tooltip:
            'Count of weeks and days where projected cash drops below ${spec.symbol}0.',
        icon: Icons.event_busy_rounded,
        accent: result.hasNegativeDay
            ? ft.negativeTextColor
            : (adj.monthlySafeHasHiddenMidMonthDip
                ? ft.breakEvenColor
                : ft.positiveTextColor),
        highlightNegative: result.hasNegativeDay,
      ),
    ];

    if (isWide) {
      return Row(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            Expanded(child: cards[i]),
            if (i < cards.length - 1) const SizedBox(width: 12),
          ],
        ],
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
      ],
    );
  }
}

class _GranularKpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final String tooltip;
  final IconData icon;
  final Color accent;
  final bool highlightNegative;

  const _GranularKpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.tooltip,
    required this.icon,
    required this.accent,
    this.highlightNegative = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      triggerMode: TooltipTriggerMode.tap,
      child: HyperGlassCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.65),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: highlightNegative ? accent : null,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: highlightNegative
                    ? accent
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Side-by-side Safe Limit Adjustment Guide comparing Monthly Safe Limit,
/// Weekly-End Safe Limit, True Daily-Safe Limit, Current Forecast Plan, and
/// App Daily Limit — with one-tap apply actions.
class LimitAdjustmentGuideCard extends StatelessWidget {
  final GranularForecastResult result;
  final VoidCallback? onApplySafeLimitToScenario;
  final VoidCallback? onApplySafeLimitToAppPrefs;

  const LimitAdjustmentGuideCard({
    super.key,
    required this.result,
    this.onApplySafeLimitToScenario,
    this.onApplySafeLimitToAppPrefs,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = result.currencySpec;
    final adj = result.limitAdjustment;

    final isWeekdaySplit = adj.variableMode == VariableSpendMode.weekdaySplit;
    final capDescriptor = adj.needsUniformFallback
        ? 'all days'
        : isWeekdaySplit
            ? 'busy days'
            : adj.variableMode == VariableSpendMode.dayByDay
                ? 'avg/day'
                : 'per day';

    final weeklyEndCapMinor = adj.weeklySafe.isFeasible
        ? adj.weeklySafe.dailyCapMinor
        : (adj.weeklyUniformFallbackCapMinor ?? 0);
    final weeklyEndWeeklyMinor = adj.weeklySafe.isFeasible
        ? adj.weeklySafeWeeklyMinor
        : ((adj.weeklyUniformFallbackCapMinor ?? 0) * 7);

    final canApply = adj.hasFeasibleUniformDailyCap &&
        (adj.recommendedDailyCapMinor != adj.plannedDailyCapMinor ||
            adj.needsUniformFallback);
    final canApplyAppLimit = adj.hasFeasibleUniformDailyCap &&
        adj.appDailyLimitMinor > 0 &&
        adj.recommendedDailyCapMinor != adj.appDailyLimitMinor;

    return HyperGlassCard(
      padding: EdgeInsets.all(ft.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.tune_rounded,
                size: 20,
                color: ft.breakEvenColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Safe Limit Adjustment Guide',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: ft.badgeSurface,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  adj.variableMode.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Compares the month-end Cash Forecast safe limit against week-end and day-by-day pre-payday troughs.',
            style: ft.panelSubtitleStyle,
          ),
          const SizedBox(height: 14),

          // Row 1: Monthly Forecast Safe Limit (baseline)
          _LimitCompareRow(
            badge: 'Monthly',
            badgeColor: ft.breakEvenColor,
            title: 'Monthly Cash Forecast Safe Limit',
            subtitle: adj.monthlySafeHasHiddenMidMonthDip
                ? 'Month-end ≥ ${spec.symbol}0, but dips to ${CashFlowForecastTheme.formatMoney(adj.monthlySafeLowestDailyCashMinor, spec)} on ${_formatIsoShort(adj.monthlySafeLowestIsoDate)}'
                : (adj.monthlySafe.isFeasible
                    ? 'Checks month-end balances only'
                    : 'Infeasible even at month-end'),
            subtitleColor: adj.monthlySafeHasHiddenMidMonthDip
                ? ft.negativeTextColor
                : null,
            dailyText: adj.monthlySafe.isFeasible
                ? '${CashFlowForecastTheme.formatMoney(adj.monthlySafe.dailyCapMinor, spec)}/day'
                : 'Infeasible',
            weeklyText: adj.monthlySafe.isFeasible
                ? '${CashFlowForecastTheme.formatMoney(adj.monthlySafeWeeklyMinor, spec)}/wk'
                : '—',
            deltaText: 'Baseline',
            deltaColor: theme.colorScheme.onSurfaceVariant,
            ft: ft,
          ),
          const Divider(height: 16),

          // Row 2: Weekly-End Safe Limit
          _LimitCompareRow(
            badge: 'Weekly',
            badgeColor: ft.activePlanColor,
            title: 'Weekly-Safe Limit (every week-end ≥ ${spec.symbol}0)',
            subtitle: adj.weeklyBottleneckLabel != null
                ? 'Tightest week-end: ${adj.weeklyBottleneckLabel}'
                : 'Keeps every week-end positive',
            dailyText: (adj.weeklySafe.isFeasible ||
                    adj.weeklyUniformFallbackCapMinor != null)
                ? '${CashFlowForecastTheme.formatMoney(weeklyEndCapMinor, spec)}/day'
                : 'Bills exceed cash',
            weeklyText: (adj.weeklySafe.isFeasible ||
                    adj.weeklyUniformFallbackCapMinor != null)
                ? '${CashFlowForecastTheme.formatMoney(weeklyEndWeeklyMinor, spec)}/wk'
                : '—',
            deltaText: (adj.weeklySafe.isFeasible ||
                    adj.weeklyUniformFallbackCapMinor != null)
                ? '${_formatSignedMoney(adj.weeklyEndDeltaDailyVsMonthlySafeMinor, spec)}/d · ${_formatSignedCompact(adj.weeklyEndDeltaWeeklyVsMonthlySafeMinor, spec)}/wk'
                : 'Shortfall',
            deltaColor: adj.weeklyEndDeltaDailyVsMonthlySafeMinor < 0
                ? ft.breakEvenColor
                : ft.positiveTextColor,
            ft: ft,
          ),
          const Divider(height: 16),

          // Row 3: True Daily-Safe Limit (highlighted!)
          _LimitCompareRow(
            badge: 'Daily',
            badgeColor: ft.positiveTextColor,
            highlighted: true,
            title: adj.needsUniformFallback
                ? 'True Daily-Safe Cap (lower both busy & quiet days)'
                : 'True Daily-Safe Limit ($capDescriptor, every day ≥ ${spec.symbol}0)',
            subtitle: !adj.hasFeasibleUniformDailyCap
                ? 'Bills alone dip to ${CashFlowForecastTheme.formatMoney(adj.lowestFixedOnlyCashMinor, spec)} on ${_formatIsoShort(adj.lowestFixedOnlyIsoDate)}'
                : adj.dailyBottleneckIsoDate != null
                    ? 'Bottleneck day: ${_formatIsoShort(adj.dailyBottleneckIsoDate)}'
                    : 'Every single calendar day stays ≥ ${spec.symbol}0',
            subtitleColor:
                !adj.hasFeasibleUniformDailyCap ? ft.negativeTextColor : null,
            dailyText: adj.hasFeasibleUniformDailyCap
                ? '${CashFlowForecastTheme.formatMoney(adj.recommendedDailyCapMinor, spec)}/day'
                : 'Bills exceed cash',
            weeklyText: adj.hasFeasibleUniformDailyCap
                ? '${CashFlowForecastTheme.formatMoney(adj.recommendedWeeklySpendMinor, spec)}/wk'
                : '—',
            deltaText: adj.hasFeasibleUniformDailyCap
                ? '${_formatSignedMoney(adj.dailyDeltaVsMonthlySafeMinor, spec)}/d · ${_formatSignedCompact(adj.weeklyDeltaVsMonthlySafeMinor, spec)}/wk'
                : 'Adjust bills/cash',
            deltaColor: !adj.hasFeasibleUniformDailyCap
                ? ft.negativeTextColor
                : (adj.dailyDeltaVsMonthlySafeMinor < 0
                    ? ft.negativeTextColor
                    : ft.positiveTextColor),
            ft: ft,
          ),

          // Quiet-day note when weekdaySplit is active
          if (isWeekdaySplit && adj.dailySafe.isFeasible) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: ft.badgeSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Busy days (${result.scenario.highSpendWeekdays.length}d/wk): '
                '${CashFlowForecastTheme.formatMoney(adj.recommendedDailyCapMinor, spec)}/day · '
                'Quiet days (${7 - result.scenario.highSpendWeekdays.length}d/wk): '
                '${CashFlowForecastTheme.formatMoney(adj.dailySafe.lowDayCapMinor ?? result.scenario.lowDayCapMinor, spec)}/day',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],

          // Comparison vs Current Plan & App Daily Limit
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ft.summaryCardBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ft.summaryCardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Adjustment from your current settings',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                _SettingDeltaLine(
                  label: 'Forecast Plan',
                  currentText:
                      '${CashFlowForecastTheme.formatMoney(adj.plannedDailyCapMinor, spec)}/day (${CashFlowForecastTheme.formatCompact(adj.plannedWeeklySpendMinor, spec)}/wk)',
                  deltaText: adj.hasFeasibleUniformDailyCap
                      ? '${_formatSignedMoney(adj.dailyDeltaVsPlanMinor, spec)}/day · ${_formatSignedCompact(adj.weeklyDeltaVsPlanMinor, spec)}/wk'
                      : 'Needs extra cash or fewer bills',
                  isNegative: !adj.hasFeasibleUniformDailyCap ||
                      adj.dailyDeltaVsPlanMinor < 0,
                  ft: ft,
                ),
                if (adj.appDailyLimitMinor > 0) ...[
                  const SizedBox(height: 6),
                  _SettingDeltaLine(
                    label: 'App Daily Limit',
                    currentText:
                        '${CashFlowForecastTheme.formatMoney(adj.appDailyLimitMinor, spec)}/day (${CashFlowForecastTheme.formatCompact(adj.appDailyLimitMinor * 7, spec)}/wk)',
                    deltaText: adj.hasFeasibleUniformDailyCap
                        ? '${_formatSignedMoney(adj.dailyDeltaVsAppLimitMinor, spec)}/day · ${_formatSignedCompact(adj.weeklyDeltaVsAppLimitMinor, spec)}/wk'
                        : 'Needs extra cash or fewer bills',
                    isNegative: !adj.hasFeasibleUniformDailyCap ||
                        adj.dailyDeltaVsAppLimitMinor < 0,
                    ft: ft,
                  ),
                ],
              ],
            ),
          ),

          if ((canApply && onApplySafeLimitToScenario != null) ||
              (canApplyAppLimit && onApplySafeLimitToAppPrefs != null)) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (canApply && onApplySafeLimitToScenario != null)
                  FilledButton.icon(
                    onPressed: onApplySafeLimitToScenario,
                    icon: const Icon(Icons.check_rounded, size: 17),
                    label: Text(
                      adj.needsUniformFallback
                          ? 'Apply ${CashFlowForecastTheme.formatCompact(adj.recommendedDailyCapMinor, spec)}/day to All Days'
                          : 'Apply Safe Cap to Forecast',
                    ),
                  ),
                if (canApplyAppLimit && onApplySafeLimitToAppPrefs != null)
                  OutlinedButton.icon(
                    onPressed: onApplySafeLimitToAppPrefs,
                    icon: const Icon(Icons.speed_rounded, size: 17),
                    label: Text(
                      'Set App Limit to ${CashFlowForecastTheme.formatCompact(adj.recommendedDailyCapMinor, spec)}/day',
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LimitCompareRow extends StatelessWidget {
  final String badge;
  final Color badgeColor;
  final String title;
  final String subtitle;
  final Color? subtitleColor;
  final String dailyText;
  final String weeklyText;
  final String deltaText;
  final Color deltaColor;
  final bool highlighted;
  final CashFlowForecastTheme ft;

  const _LimitCompareRow({
    required this.badge,
    required this.badgeColor,
    required this.title,
    required this.subtitle,
    this.subtitleColor,
    required this.dailyText,
    required this.weeklyText,
    required this.deltaText,
    required this.deltaColor,
    this.highlighted = false,
    required this.ft,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 62,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            badge,
            style: theme.textTheme.labelSmall?.copyWith(
              color: badgeColor,
              fontWeight: FontWeight.w800,
              fontSize: 10.5,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: subtitleColor ?? theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              dailyText,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              weeklyText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              deltaText,
              style: theme.textTheme.labelSmall?.copyWith(
                color: deltaColor,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ],
    );

    if (!highlighted) return content;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: badgeColor.withValues(alpha: 0.30)),
      ),
      child: content,
    );
  }
}

class _SettingDeltaLine extends StatelessWidget {
  final String label;
  final String currentText;
  final String deltaText;
  final bool isNegative;
  final CashFlowForecastTheme ft;

  const _SettingDeltaLine({
    required this.label,
    required this.currentText,
    required this.deltaText,
    required this.isNegative,
    required this.ft,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                currentText,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Text(
          deltaText,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: isNegative ? ft.negativeTextColor : ft.positiveTextColor,
          ),
        ),
      ],
    );
  }
}

/// Expandable Week-by-Week Breakdown table showing each week's end balance,
/// mid-week low, inflows/bills/spend, per-week safe-cap delta vs. the monthly
/// safe limit, and expandable day-by-day rows inside each week.
class WeeklyForecastBreakdownTable extends StatefulWidget {
  final GranularForecastResult result;
  final Map<String, DailyBudgetDay> dailyBudgetDays;
  final void Function(DailyForecastPoint day, DailyBudgetDay? record)?
      onEditDayBudget;

  const WeeklyForecastBreakdownTable({
    super.key,
    required this.result,
    this.dailyBudgetDays = const {},
    this.onEditDayBudget,
  });

  @override
  State<WeeklyForecastBreakdownTable> createState() =>
      _WeeklyForecastBreakdownTableState();
}

class _WeeklyForecastBreakdownTableState
    extends State<WeeklyForecastBreakdownTable> {
  final Set<String> _expandedWeeks = {};
  GranularForecastFilter _filter = GranularForecastFilter.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = widget.result.currencySpec;
    final allWeeks = widget.result.weeks;

    final tightCount = allWeeks.where((w) => w.isTightOrShort).length;
    final negCount = allWeeks.where((w) => w.hasShortfall).length;

    final visibleWeeks = switch (_filter) {
      GranularForecastFilter.all => allWeeks,
      GranularForecastFilter.tightOrShort =>
        allWeeks.where((w) => w.isTightOrShort).toList(),
      GranularForecastFilter.shortfallOnly =>
        allWeeks.where((w) => w.hasShortfall).toList(),
    };

    final lowestWeekKey = widget.result.lowestWeek?.weekKey;

    return HyperGlassCard(
      padding: EdgeInsets.all(ft.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Week-by-Week Breakdown',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap any week to inspect day-by-day running balances, paydays, and bills.',
            style: ft.panelSubtitleStyle,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _FilterChip(
                label: 'All (${allWeeks.length})',
                selected: _filter == GranularForecastFilter.all,
                ft: ft,
                onTap: () => setState(() => _filter = GranularForecastFilter.all),
              ),
              _FilterChip(
                label: 'Tight & Short ($tightCount)',
                selected: _filter == GranularForecastFilter.tightOrShort,
                ft: ft,
                onTap: () => setState(
                  () => _filter = GranularForecastFilter.tightOrShort,
                ),
              ),
              _FilterChip(
                label: 'Negative ($negCount)',
                selected: _filter == GranularForecastFilter.shortfallOnly,
                ft: ft,
                onTap: () => setState(
                  () => _filter = GranularForecastFilter.shortfallOnly,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (visibleWeeks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No weeks match this filter — all weeks stay safely positive!',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: ft.positiveTextColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            for (var i = 0; i < visibleWeeks.length; i++) ...[
              _WeekBreakdownTile(
                week: visibleWeeks[i],
                isLowestWeek: visibleWeeks[i].weekKey == lowestWeekKey,
                isWeekdaySplit: widget.result.scenario.variableMode ==
                    VariableSpendMode.weekdaySplit,
                spec: spec,
                ft: ft,
                dailyBudgetDays: widget.dailyBudgetDays,
                onEditDayBudget: widget.onEditDayBudget,
                expanded: _expandedWeeks.contains(visibleWeeks[i].weekKey),
                onTap: () {
                  final key = visibleWeeks[i].weekKey;
                  setState(() {
                    if (_expandedWeeks.contains(key)) {
                      _expandedWeeks.remove(key);
                    } else {
                      _expandedWeeks.add(key);
                    }
                  });
                },
              ),
              if (i < visibleWeeks.length - 1) const Divider(height: 1),
            ],
        ],
      ),
    );
  }
}

class _WeekBreakdownTile extends StatelessWidget {
  final WeeklyForecastBucket week;
  final bool isLowestWeek;
  final bool isWeekdaySplit;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final Map<String, DailyBudgetDay> dailyBudgetDays;
  final void Function(DailyForecastPoint day, DailyBudgetDay? record)?
      onEditDayBudget;
  final bool expanded;
  final VoidCallback onTap;

  const _WeekBreakdownTile({
    required this.week,
    required this.isLowestWeek,
    required this.isWeekdaySplit,
    required this.spec,
    required this.ft,
    required this.dailyBudgetDays,
    this.onEditDayBudget,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isNegEnd = week.endingCashMinor < 0;
    final isNegLow = week.lowestIntradayBalanceMinor < 0;
    final deltaDay = week.deltaDailyVsMonthlySafeMinor;
    final deltaWk = week.deltaWeeklyVsMonthlySafeMinor;

    String? adjustmentBanner;
    Color? adjustmentColor;
    if (week.lowestFixedOnlyMinor < 0) {
      adjustmentBanner =
          'Bills exceed cash by ${CashFlowForecastTheme.formatCompact(-week.lowestFixedOnlyMinor, spec)} on ${_formatIsoTiny(week.lowestFixedOnlyIsoDate)}';
      adjustmentColor = ft.negativeTextColor;
    } else if (week.breaksMonthlySafeLimit || (deltaDay != null && deltaDay < 0)) {
      final capMinor =
          week.weekSafeDailyCapMinor ?? week.weekUniformSafeDailyCapMinor ?? 0;
      final dDayStr = deltaDay != null
          ? ' (${_formatSignedCompact(deltaDay, spec)}/d · ${_formatSignedCompact(deltaWk ?? deltaDay * 7, spec)}/wk vs monthly)'
          : '';
      adjustmentBanner =
          'Safe thru wk: ${CashFlowForecastTheme.formatMoney(capMinor, spec)}/day$dDayStr';
      adjustmentColor = week.breaksMonthlySafeLimit
          ? ft.negativeTextColor
          : ft.breakEvenColor;
    } else if (week.hasShortfall) {
      final capMinor =
          week.weekSafeDailyCapMinor ?? week.weekUniformSafeDailyCapMinor ?? 0;
      adjustmentBanner =
          'Dips ${CashFlowForecastTheme.formatCompact(week.lowestIntradayBalanceMinor, spec)} · cap ${CashFlowForecastTheme.formatMoney(capMinor, spec)}/day';
      adjustmentColor = ft.negativeTextColor;
    }

    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.keyboard_arrow_right_rounded,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            week.label,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (week.isPartialFirstWeek || week.isPartialLastWeek)
                            _TinyPill(
                              text: '${week.totalDays}d',
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          if (isLowestWeek)
                            _TinyPill(
                              text: 'Lowest',
                              color: isNegLow
                                  ? ft.negativeTextColor
                                  : ft.breakEvenColor,
                            ),
                          if (week.breaksMonthlySafeLimit)
                            _TinyPill(
                              text: 'Breaks monthly safe',
                              color: ft.negativeTextColor,
                            ),
                          if (week.hasPayday)
                            _TinyPill(
                              text: 'Payday',
                              color: ft.inflowsColor,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          CashFlowForecastTheme.formatCompact(
                            week.endingCashMinor,
                            spec,
                          ),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: isNegEnd ? ft.negativeTextColor : null,
                          ),
                        ),
                        if (week.hasIntraWeekDip)
                          Text(
                            'Low ${CashFlowForecastTheme.formatCompact(week.lowestIntradayBalanceMinor, spec)} · ${_formatIsoTiny(week.lowestIntradayIsoDate)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isNegLow
                                  ? ft.negativeTextColor
                                  : ft.breakEvenColor,
                            ),
                          )
                        else
                          Text(
                            _formatSignedCompact(week.netFlowMinor, spec),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: week.netFlowMinor < 0
                                  ? ft.negativeTextColor
                                  : ft.positiveTextColor,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(left: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'In ${CashFlowForecastTheme.formatCompact(week.totalInflowsMinor, spec)} · '
                        'Bills ${CashFlowForecastTheme.formatCompact(week.fixedOutflowsMinor, spec)} · '
                        'Daily ${CashFlowForecastTheme.formatCompact(week.variableSpendMinor, spec)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (adjustmentBanner != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          adjustmentBanner,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: adjustmentColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (expanded)
          Container(
            margin: const EdgeInsets.only(left: 12, right: 4, bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: ft.summaryCardBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ft.summaryCardBorder),
            ),
            child: Column(
              children: [
                for (var i = 0; i < week.days.length; i++) ...[
                  _NestedDayRow(
                    day: week.days[i],
                    record: dailyBudgetDays[week.days[i].isoDate],
                    isWeekdaySplit: isWeekdaySplit,
                    spec: spec,
                    ft: ft,
                    onEditBudget: onEditDayBudget == null
                        ? null
                        : () => onEditDayBudget!(
                              week.days[i],
                              dailyBudgetDays[week.days[i].isoDate],
                            ),
                  ),
                  if (i < week.days.length - 1) const Divider(height: 10),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _NestedDayRow extends StatelessWidget {
  final DailyForecastPoint day;
  final DailyBudgetDay? record;
  final bool isWeekdaySplit;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final VoidCallback? onEditBudget;

  const _NestedDayRow({
    required this.day,
    this.record,
    required this.isWeekdaySplit,
    required this.spec,
    required this.ft,
    this.onEditBudget,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dt = DailyBudgetDayTheme.of(context);
    final wd = _shortWeekdays[day.weekday - 1];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '$wd, ${_formatIsoTiny(day.isoDate)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  DailyBudgetSourcePill(record: record),
                  if (isWeekdaySplit)
                    _TinyPill(
                      text: day.isBusyDay ? 'Busy' : 'Quiet',
                      color: day.isBusyDay
                          ? ft.variableSpendColor
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  if (day.isMonthlySafeNegative)
                    _TinyPill(
                      text: 'Monthly safe < 0',
                      color: ft.negativeTextColor,
                    ),
                ],
              ),
            ),
            Text(
              CashFlowForecastTheme.formatMoney(day.endingCashMinor, spec),
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: day.isNegative ? ft.negativeTextColor : null,
              ),
            ),
            if (onEditBudget != null) ...[
              SizedBox(width: dt.inlineGap * 0.5),
              IconButton(
                tooltip: "Edit day's budget",
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: Icon(
                  Icons.edit_outlined,
                  size: 15,
                  color: dt.editActionForeground,
                ),
                onPressed: onEditBudget,
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Expanded(
              child: Text(
                'Daily ${CashFlowForecastTheme.formatMoney(day.plannedVariableSpendMinor, spec)}'
                '${day.dailyDeltaVsPlanMinor != 0 ? ' (Safe ${CashFlowForecastTheme.formatMoney(day.dailySafeVariableSpendMinor, spec)})' : ''}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (day.isMonthlySafeNegative)
              Text(
                'M-Safe: ${CashFlowForecastTheme.formatCompact(day.monthlySafeEndingCashMinor, spec)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: ft.negativeTextColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
        if (day.lineItems.isNotEmpty) ...[
          const SizedBox(height: 4),
          for (final item in day.lineItems)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.title +
                          (item.isFinalLoanPayment ? ' (Final)' : ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${item.isInflow ? '+' : '-'}${CashFlowForecastTheme.formatMoney(item.amountMinor, spec)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: item.isInflow
                          ? ft.inflowsColor
                          : ft.negativeTextColor,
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

/// Day-by-Day Breakdown table with month filter synchronization and
/// event/negative filtering so browsing 90–365 projected days stays fast.
class DailyForecastBreakdownTable extends StatefulWidget {
  final GranularForecastResult result;
  final String? selectedMonthKey;
  final ValueChanged<String?>? onSelectMonthKey;
  final Map<String, DailyBudgetDay> dailyBudgetDays;
  final void Function(DailyForecastPoint day, DailyBudgetDay? record)?
      onEditDayBudget;

  const DailyForecastBreakdownTable({
    super.key,
    required this.result,
    this.selectedMonthKey,
    this.onSelectMonthKey,
    this.dailyBudgetDays = const {},
    this.onEditDayBudget,
  });

  @override
  State<DailyForecastBreakdownTable> createState() =>
      _DailyForecastBreakdownTableState();
}

enum _DailyListFilter { eventsAndDips, all, negativeOnly }

class _DailyForecastBreakdownTableState
    extends State<DailyForecastBreakdownTable> {
  _DailyListFilter _filter = _DailyListFilter.eventsAndDips;
  final Set<String> _expandedDays = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = widget.result.currencySpec;
    final isWeekdaySplit =
        widget.result.scenario.variableMode == VariableSpendMode.weekdaySplit;

    final monthScoped = widget.selectedMonthKey == null
        ? widget.result.days
        : widget.result.days
            .where((d) => d.monthKey == widget.selectedMonthKey)
            .toList();

    final eventsAndDipsCount = monthScoped
        .where(
          (d) =>
              d.hasScheduledEvents || d.isNegative || d.isMonthlySafeNegative,
        )
        .length;
    final negCount = monthScoped.where((d) => d.isNegative).length;

    final visibleDays = switch (_filter) {
      _DailyListFilter.all => monthScoped,
      _DailyListFilter.eventsAndDips => monthScoped
          .where(
            (d) =>
                d.hasScheduledEvents || d.isNegative || d.isMonthlySafeNegative,
          )
          .toList(),
      _DailyListFilter.negativeOnly =>
        monthScoped.where((d) => d.isNegative).toList(),
    };

    final lowestIso = widget.result.lowestDay?.isoDate;

    return HyperGlassCard(
      padding: EdgeInsets.all(ft.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Day-by-Day Cash Ledger',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Daily running balance, scheduled paydays/bills, and safe-spend target per day.',
            style: ft.panelSubtitleStyle,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _FilterChip(
                label: 'Events & Dips ($eventsAndDipsCount)',
                selected: _filter == _DailyListFilter.eventsAndDips,
                ft: ft,
                onTap: () =>
                    setState(() => _filter = _DailyListFilter.eventsAndDips),
              ),
              _FilterChip(
                label: 'All Days (${monthScoped.length})',
                selected: _filter == _DailyListFilter.all,
                ft: ft,
                onTap: () => setState(() => _filter = _DailyListFilter.all),
              ),
              _FilterChip(
                label: 'Negative ($negCount)',
                selected: _filter == _DailyListFilter.negativeOnly,
                ft: ft,
                onTap: () =>
                    setState(() => _filter = _DailyListFilter.negativeOnly),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (visibleDays.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No days match this filter.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (var i = 0; i < visibleDays.length; i++) ...[
              _DailyLedgerTile(
                day: visibleDays[i],
                record: widget.dailyBudgetDays[visibleDays[i].isoDate],
                isLowestDay: visibleDays[i].isoDate == lowestIso,
                isWeekdaySplit: isWeekdaySplit,
                spec: spec,
                ft: ft,
                expanded: _expandedDays.contains(visibleDays[i].isoDate),
                onEditBudget: widget.onEditDayBudget == null
                    ? null
                    : () => widget.onEditDayBudget!(
                          visibleDays[i],
                          widget.dailyBudgetDays[visibleDays[i].isoDate],
                        ),
                onTap: visibleDays[i].lineItems.isEmpty
                    ? null
                    : () {
                        final iso = visibleDays[i].isoDate;
                        setState(() {
                          if (_expandedDays.contains(iso)) {
                            _expandedDays.remove(iso);
                          } else {
                            _expandedDays.add(iso);
                          }
                        });
                      },
              ),
              if (i < visibleDays.length - 1) const Divider(height: 1),
            ],
        ],
      ),
    );
  }
}

class _DailyLedgerTile extends StatelessWidget {
  final DailyForecastPoint day;
  final DailyBudgetDay? record;
  final bool isLowestDay;
  final bool isWeekdaySplit;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final bool expanded;
  final VoidCallback? onTap;
  final VoidCallback? onEditBudget;

  const _DailyLedgerTile({
    required this.day,
    this.record,
    required this.isLowestDay,
    required this.isWeekdaySplit,
    required this.spec,
    required this.ft,
    required this.expanded,
    required this.onTap,
    this.onEditBudget,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dt = DailyBudgetDayTheme.of(context);
    final wd = _shortWeekdays[day.weekday - 1];
    final hasItems = day.lineItems.isNotEmpty;

    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasItems)
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  )
                else
                  const SizedBox(width: 18),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 3,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '$wd, ${_formatIsoShort(day.isoDate)}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          DailyBudgetSourcePill(record: record),
                          if (isWeekdaySplit)
                            _TinyPill(
                              text: day.isBusyDay ? 'Busy' : 'Quiet',
                              color: day.isBusyDay
                                  ? ft.variableSpendColor
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          if (isLowestDay)
                            _TinyPill(
                              text: 'Lowest',
                              color: day.isNegative
                                  ? ft.negativeTextColor
                                  : ft.breakEvenColor,
                            ),
                          if (day.hasPayday)
                            _TinyPill(
                              text: 'Payday',
                              color: ft.inflowsColor,
                            ),
                          if (day.isMonthlySafeNegative)
                            _TinyPill(
                              text: 'M-Safe < 0',
                              color: ft.negativeTextColor,
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          if (day.totalInflowsMinor > 0)
                            'In +${CashFlowForecastTheme.formatCompact(day.totalInflowsMinor, spec)}',
                          if (day.fixedOutflowsMinor > 0)
                            'Bills -${CashFlowForecastTheme.formatCompact(day.fixedOutflowsMinor, spec)}',
                          'Daily ${CashFlowForecastTheme.formatMoney(day.plannedVariableSpendMinor, spec)}',
                          if (day.dailyDeltaVsPlanMinor != 0)
                            'Safe ${CashFlowForecastTheme.formatMoney(day.dailySafeVariableSpendMinor, spec)}',
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CashFlowForecastTheme.formatMoney(
                        day.endingCashMinor,
                        spec,
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: day.isNegative ? ft.negativeTextColor : null,
                      ),
                    ),
                    Text(
                      'Safe: ${CashFlowForecastTheme.formatCompact(day.dailySafeEndingCashMinor, spec)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: ft.positiveTextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                if (onEditBudget != null) ...[
                  SizedBox(width: dt.inlineGap * 0.5),
                  IconButton(
                    tooltip: "Edit day's budget",
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: dt.editActionForeground,
                    ),
                    onPressed: onEditBudget,
                  ),
                ],
              ],
            ),
          ),
        ),
        if (expanded && hasItems)
          Container(
            margin: const EdgeInsets.only(left: 22, right: 4, bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: ft.summaryCardBackground,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ft.summaryCardBorder),
            ),
            child: Column(
              children: [
                for (final item in day.lineItems)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title +
                                (item.isFinalLoanPayment ? ' · Final' : ''),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${item.isInflow ? '+' : '-'}${CashFlowForecastTheme.formatMoney(item.amountMinor, spec)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: item.isInflow
                                ? ft.inflowsColor
                                : ft.negativeTextColor,
                          ),
                        ),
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

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final CashFlowForecastTheme ft;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.ft,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(label),
      selected: selected,
      selectedColor: ft.selectedChipBackground,
      checkmarkColor: ft.selectedChipForeground,
      labelStyle:
          selected ? ft.selectedChipLabelStyle : ft.unselectedChipLabelStyle,
      onSelected: (_) => onTap(),
    );
  }
}

class _TinyPill extends StatelessWidget {
  final String text;
  final Color color;

  const _TinyPill({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 10,
        ),
      ),
    );
  }
}
