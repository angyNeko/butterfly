// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

const List<String> _fullWeekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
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

String _formatResetHour(int hour) {
  final h = hour.clamp(0, 23);
  if (h == 0) return '12 AM';
  if (h == 12) return '12 PM';
  return h < 12 ? '$h AM' : '${h - 12} PM';
}

String _formatCycleLabel(DateTime d) =>
    '${_shortWeekdays[d.weekday - 1]}, ${_shortMonths[d.month - 1]} ${d.day}';

/// Result returned when the user saves from [showDailyBudgetAdjustSheet].
class DailyBudgetAdjustResult {
  final int todayLimitMinor;
  final Map<int, int> weekdayCapsMinor;
  final bool syncToForecastScenario;
  final int resetHour;

  const DailyBudgetAdjustResult({
    required this.todayLimitMinor,
    required this.weekdayCapsMinor,
    required this.syncToForecastScenario,
    required this.resetHour,
  });
}

/// Home Dashboard card displaying:
/// - **Unconfirmed state (once per day after reset hour, e.g. 5:00 AM)**:
///   Today's projection-based suggested daily limit (including ₱0 Silent Days),
///   Weekly & Monthly projection budget progress, and 1-tap `Accept`, `Adjust`,
///   and `Keep` actions.
/// - **Confirmed / Pre-reset state**:
///   Compact glanceable Weekly & Monthly projection budget meters with quick
///   access to edit today's limit, Mon–Sun weekday budgets, or open the Weekly
///   & Daily Forecast report.
class DailyBudgetSuggestionCard extends StatelessWidget {
  final DailyBudgetSuggestion suggestion;
  final VoidCallback onAcceptSuggested;
  final VoidCallback onAdjust;
  final VoidCallback onKeepCurrent;
  final VoidCallback? onOpenForecast;

  const DailyBudgetSuggestionCard({
    super.key,
    required this.suggestion,
    required this.onAcceptSuggested,
    required this.onAdjust,
    required this.onKeepCurrent,
    this.onOpenForecast,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final spec = suggestion.currencySpec;
    final resetLabel = _formatResetHour(suggestion.resetHour);

    if (!suggestion.needsConfirmation) {
      return HyperGlassCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  suggestion.isBeforeResetCutoff
                      ? Icons.nights_stay_rounded
                      : Icons.check_circle_rounded,
                  size: 16,
                  color: suggestion.isBeforeResetCutoff
                      ? ft.activePlanColor
                      : ft.positiveTextColor,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    suggestion.isBeforeResetCutoff
                        ? 'Projection Budgets · resets $resetLabel'
                        : 'Projection Budgets · confirmed today',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (onOpenForecast != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    tooltip: 'Open Weekly & Daily Cash Forecast',
                    onPressed: onOpenForecast,
                    icon: const Icon(Icons.show_chart_rounded, size: 18),
                  ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: onAdjust,
                  child: const Text('Edit / Reanalyze'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _ThreeVarLimitStrip(suggestion: suggestion, spec: spec, ft: ft),
            const SizedBox(height: 8),
            _PeriodBudgetRow(
              weekly: suggestion.weeklyBudget,
              monthly: suggestion.monthlyBudget,
              spec: spec,
              ft: ft,
            ),
          ],
        ),
      );
    }

    final accent = suggestion.hasUnrecoverableBillShortfall
        ? ft.negativeTextColor
        : suggestion.isSilentDay
            ? const Color(0xFF8B5CF6)
            : suggestion.isTrimmedByProjection
                ? ft.breakEvenColor
                : ft.positiveTextColor;

    final String reason;
    if (suggestion.hasUnrecoverableBillShortfall) {
      reason =
          'Upcoming bills exceed cash before payday${suggestion.bottleneckIsoDate != null ? ' (${suggestion.bottleneckIsoDate})' : ''}. Keep today’s spending minimal.';
    } else if (suggestion.isSilentDay) {
      reason =
          'Silent day (${spec.symbol}0) in your Mon–Sun schedule. Tap Adjust if you have plans today.';
    } else if (suggestion.isTrimmedByProjection) {
      reason =
          'Trimmed from ${CashFlowForecastTheme.formatMoney(suggestion.plannedTodayMinor, spec)} to keep every day ≥ ${spec.symbol}0${suggestion.bottleneckIsoDate != null ? ' through ${suggestion.bottleneckIsoDate}' : ''}.';
    } else {
      final headroom =
          suggestion.safeMaxTodayMinor - suggestion.suggestedTodayLimitMinor;
      reason = headroom > 0
          ? 'Fits your projection safely with ${CashFlowForecastTheme.formatCompact(headroom, spec)}/day extra cushion.'
          : 'Matches your projection’s safe daily cap for ${_shortWeekdays[suggestion.cycleDate.weekday - 1]}.';
    }

    final suggestedMoney = CashFlowForecastTheme.formatMoney(
      suggestion.suggestedTodayLimitMinor,
      spec,
    );
    final userLimitCompact = CashFlowForecastTheme.formatCompact(
      suggestion.userLimitTodayMinor,
      spec,
    );

    return HyperGlassCard(
      tintColor: accent,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  suggestion.isSilentDay
                      ? Icons.bedtime_rounded
                      : Icons.auto_awesome_rounded,
                  size: 16,
                  color: accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Suggested Limit · ${_formatCycleLabel(suggestion.cycleDate)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Daily $resetLabel check-in · confirm once for today',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onOpenForecast != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  tooltip: 'Open Weekly & Daily Cash Forecast',
                  onPressed: onOpenForecast,
                  icon: const Icon(Icons.show_chart_rounded, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                suggestedMoney,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 8),
              if (suggestion.isSilentDay)
                _StatusBadge(label: 'Silent Day', color: accent)
              else if (suggestion.deltaVsUserLimitMinor != 0)
                _StatusBadge(
                  label:
                      '${suggestion.deltaVsUserLimitMinor > 0 ? '+' : '-'}${CashFlowForecastTheme.formatCompact(suggestion.deltaVsUserLimitMinor.abs(), spec)} vs User $userLimitCompact',
                  color: suggestion.deltaVsUserLimitMinor < 0
                      ? ft.breakEvenColor
                      : ft.positiveTextColor,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            reason,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),
          _ThreeVarLimitStrip(suggestion: suggestion, spec: spec, ft: ft),
          const SizedBox(height: 10),
          _PeriodBudgetRow(
            weekly: suggestion.weeklyBudget,
            monthly: suggestion.monthlyBudget,
            spec: spec,
            ft: ft,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onAcceptSuggested,
                icon: const Icon(Icons.check_rounded, size: 17),
                label: Text(
                  suggestion.isSilentDay
                      ? 'Approve Silent (${spec.symbol}0)'
                      : 'Approve ${CashFlowForecastTheme.formatCompact(suggestion.suggestedTodayLimitMinor, spec)}',
                ),
              ),
              OutlinedButton.icon(
                onPressed: onAdjust,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('Adjust & Days'),
              ),
              TextButton(
                onPressed: onKeepCurrent,
                child: Text('Use User Limit ($userLimitCompact)'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThreeVarLimitStrip extends StatelessWidget {
  final DailyBudgetSuggestion suggestion;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;

  const _ThreeVarLimitStrip({
    required this.suggestion,
    required this.spec,
    required this.ft,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actualColor = suggestion.hasApprovedLimitForToday
        ? ft.positiveTextColor
        : theme.colorScheme.primary;

    Widget cell({
      required String label,
      required String value,
      required String note,
      Color? accent,
    }) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: accent != null
                ? accent.withValues(alpha: 0.10)
                : ft.summaryCardBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: accent != null
                  ? accent.withValues(alpha: 0.35)
                  : ft.summaryCardBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: accent ?? theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        cell(
          label: '1. User Limit',
          value: CashFlowForecastTheme.formatCompact(
            suggestion.userLimitTodayMinor,
            spec,
          ),
          note: 'Baseline',
        ),
        const SizedBox(width: 6),
        cell(
          label: '2. Suggested',
          value: CashFlowForecastTheme.formatCompact(
            suggestion.suggestedTodayLimitMinor,
            spec,
          ),
          note: suggestion.isSilentDay ? 'Silent day' : 'Projection',
        ),
        const SizedBox(width: 6),
        cell(
          label: '3. Actual Today',
          value: CashFlowForecastTheme.formatCompact(
            suggestion.actualTodayLimitMinor,
            spec,
          ),
          note: suggestion.hasApprovedLimitForToday
              ? 'Approved · logged'
              : 'Using User Limit',
          accent: actualColor,
        ),
      ],
    );
  }
}

class _PeriodBudgetRow extends StatelessWidget {
  final ProjectionPeriodBudget weekly;
  final ProjectionPeriodBudget monthly;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;

  const _PeriodBudgetRow({
    required this.weekly,
    required this.monthly,
    required this.spec,
    required this.ft,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _PeriodBudgetTile(period: weekly, spec: spec, ft: ft),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _PeriodBudgetTile(period: monthly, spec: spec, ft: ft),
        ),
      ],
    );
  }
}

class _PeriodBudgetTile extends StatelessWidget {
  final ProjectionPeriodBudget period;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;

  const _PeriodBudgetTile({
    required this.period,
    required this.spec,
    required this.ft,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = period.usedFraction.clamp(0.0, 1.0);
    final barColor = period.isOverBudget
        ? ft.negativeTextColor
        : (fraction >= 0.85 ? ft.breakEvenColor : ft.positiveTextColor);

    final remText = period.remainingMinor >= 0
        ? '${CashFlowForecastTheme.formatCompact(period.remainingMinor, spec)} left'
        : '${CashFlowForecastTheme.formatCompact(-period.remainingMinor, spec)} over';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: ft.summaryCardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ft.summaryCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  period.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                remText,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: barColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${CashFlowForecastTheme.formatCompact(period.spentMinor, spec)} / ${CashFlowForecastTheme.formatCompact(period.budgetMinor, spec)}',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 4,
              backgroundColor: theme.colorScheme.outlineVariant
                  .withValues(alpha: 0.35),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 10.5,
        ),
      ),
    );
  }
}

/// Interactive bottom sheet to adjust today's daily limit, configure full
/// Mon–Sun per-weekday budgets (with 1-tap `Silent ₱0` toggles for days like
/// Mon & Sat), sync the weekday schedule to Cash Forecast, and pick the daily
/// reset hour (default `5 AM`).
Future<DailyBudgetAdjustResult?> showDailyBudgetAdjustSheet(
  BuildContext context, {
  required DailyBudgetSuggestion suggestion,
}) {
  return showModalBottomSheet<DailyBudgetAdjustResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _DailyBudgetAdjustSheetBody(suggestion: suggestion),
  );
}

class _DailyBudgetAdjustSheetBody extends StatefulWidget {
  final DailyBudgetSuggestion suggestion;

  const _DailyBudgetAdjustSheetBody({required this.suggestion});

  @override
  State<_DailyBudgetAdjustSheetBody> createState() =>
      _DailyBudgetAdjustSheetBodyState();
}

class _DailyBudgetAdjustSheetBodyState
    extends State<_DailyBudgetAdjustSheetBody> {
  static const List<int> _resetHourChoices = [0, 3, 4, 5, 6, 7, 8];

  late final TextEditingController _todayCtrl;
  late final Map<int, TextEditingController> _weekdayCtrls;
  late final Map<int, int> _lastNonZeroWeekdayMinor;
  late int _resetHour = widget.suggestion.resetHour;
  bool _syncToForecast = true;

  CurrencySpec get _spec => widget.suggestion.currencySpec;
  int get _factor => _spec.minorUnitFactor;

  String _formatEditable(int minor) {
    final major = minor / _factor;
    if (minor % _factor == 0) return major.toInt().toString();
    return major.toStringAsFixed(2);
  }

  int _parseMinor(String raw) {
    final cleaned = raw.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return 0;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed < 0) return 0;
    return (parsed * _factor).round();
  }

  @override
  void initState() {
    super.initState();
    _todayCtrl = TextEditingController(
      text: _formatEditable(widget.suggestion.suggestedTodayLimitMinor),
    );
    _weekdayCtrls = {};
    _lastNonZeroWeekdayMinor = {};
    for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
      final cap = widget.suggestion.weekdayTargetsMinor[wd] ?? 0;
      _weekdayCtrls[wd] = TextEditingController(text: _formatEditable(cap));
      _lastNonZeroWeekdayMinor[wd] = cap > 0
          ? cap
          : math.max(20000, widget.suggestion.currentDailyLimitMinor);
    }
  }

  @override
  void dispose() {
    _todayCtrl.dispose();
    for (final c in _weekdayCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<int, int> _currentWeekdayCaps() => {
        for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++)
          wd: _parseMinor(_weekdayCtrls[wd]!.text),
      };

  void _toggleSilentDay(int wd) {
    final current = _parseMinor(_weekdayCtrls[wd]!.text);
    setState(() {
      if (current == 0) {
        final restored = _lastNonZeroWeekdayMinor[wd] ?? 30000;
        _weekdayCtrls[wd]!.text = _formatEditable(restored);
      } else {
        _lastNonZeroWeekdayMinor[wd] = current;
        _weekdayCtrls[wd]!.text = '0';
      }
      if (wd == widget.suggestion.cycleDate.weekday) {
        _todayCtrl.text = _weekdayCtrls[wd]!.text;
      }
    });
  }

  void _save() {
    final todayMinor = _parseMinor(_todayCtrl.text);
    final caps = _currentWeekdayCaps();
    Navigator.of(context).pop(
      DailyBudgetAdjustResult(
        todayLimitMinor: todayMinor,
        weekdayCapsMinor: caps,
        syncToForecastScenario: _syncToForecast,
        resetHour: _resetHour,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final caps = _currentWeekdayCaps();
    final weeklySum = caps.values.fold<int>(0, (s, v) => s + v);
    final monthlyEst = ((weeklySum / 7) * 30).round();
    final silentCount = caps.values.where((v) => v == 0).length;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Daily & Weekday Budgets',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Confirm today’s limit and customize Mon–Sun targets (set silent days like Mon & Sat to ${_spec.symbol}0).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),

            // Section 1: Today's Limit
            Text(
              'Today (${_formatCycleLabel(widget.suggestion.cycleDate)})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _todayCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixText: '${_spec.symbol} ',
                labelText: 'Limit for today',
                helperText:
                    'Safe max today: ${CashFlowForecastTheme.formatMoney(widget.suggestion.safeMaxTodayMinor, _spec)}',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text('Silent (${_spec.symbol}0)'),
                  onPressed: () => setState(() => _todayCtrl.text = '0'),
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'Suggested (${CashFlowForecastTheme.formatCompact(widget.suggestion.suggestedTodayLimitMinor, _spec)})',
                  ),
                  onPressed: () => setState(
                    () => _todayCtrl.text = _formatEditable(
                      widget.suggestion.suggestedTodayLimitMinor,
                    ),
                  ),
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'Current (${CashFlowForecastTheme.formatCompact(widget.suggestion.currentDailyLimitMinor, _spec)})',
                  ),
                  onPressed: () => setState(
                    () => _todayCtrl.text = _formatEditable(
                      widget.suggestion.currentDailyLimitMinor,
                    ),
                  ),
                ),
              ],
            ),

            const Divider(height: 28),

            // Section 2: Mon-Sun Weekday Schedule
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Per-Weekday Schedule (Mon–Sun)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${CashFlowForecastTheme.formatCompact(weeklySum, _spec)}/wk',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Est. ~${CashFlowForecastTheme.formatCompact(monthlyEst, _spec)}/mo · $silentCount silent ${silentCount == 1 ? 'day' : 'days'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) ...[
              _WeekdayBudgetEditorRow(
                dayName: _fullWeekdays[wd - 1],
                controller: _weekdayCtrls[wd]!,
                isSilent: caps[wd] == 0,
                safeCapMinor: widget.suggestion.weekdaySafeCapsMinor[wd] ?? 0,
                spec: _spec,
                ft: ft,
                onChanged: () => setState(() {}),
                onToggleSilent: () => _toggleSilentDay(wd),
              ),
              if (wd < DateTime.sunday) const SizedBox(height: 8),
            ],
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _syncToForecast,
              onChanged: (v) => setState(() => _syncToForecast = v),
              title: const Text(
                'Sync Mon–Sun schedule to Cash Forecast',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              subtitle: const Text(
                'Uses these exact weekday caps (including ₱0 silent days) in Cash Forecast & Weekly/Daily Forecast.',
                style: TextStyle(fontSize: 12),
              ),
            ),

            const Divider(height: 24),

            // Section 3: Daily Reset Hour
            Text(
              'Daily Recalculation & Check-In Time',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Before this hour (e.g. midnight OT), yesterday’s cycle stays active.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final h in _resetHourChoices)
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(_formatResetHour(h)),
                    selected: _resetHour == h,
                    onSelected: (_) => setState(() => _resetHour = h),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Save & Confirm for Today'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekdayBudgetEditorRow extends StatelessWidget {
  final String dayName;
  final TextEditingController controller;
  final bool isSilent;
  final int safeCapMinor;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;
  final VoidCallback onChanged;
  final VoidCallback onToggleSilent;

  const _WeekdayBudgetEditorRow({
    required this.dayName,
    required this.controller,
    required this.isSilent,
    required this.safeCapMinor,
    required this.spec,
    required this.ft,
    required this.onChanged,
    required this.onToggleSilent,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dayName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                isSilent
                    ? 'Silent'
                    : 'Safe ≤ ${CashFlowForecastTheme.formatCompact(safeCapMinor, spec)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isSilent
                      ? const Color(0xFF8B5CF6)
                      : theme.colorScheme.onSurfaceVariant,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: controller,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            onChanged: (_) => onChanged(),
            decoration: InputDecoration(
              isDense: true,
              prefixText: '${spec.symbol} ',
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilterChip(
          visualDensity: VisualDensity.compact,
          selected: isSilent,
          showCheckmark: false,
          label: const Text('₱0'),
          selectedColor: const Color(0xFF8B5CF6).withValues(alpha: 0.18),
          labelStyle: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: isSilent
                ? const Color(0xFF8B5CF6)
                : theme.colorScheme.onSurfaceVariant,
          ),
          onSelected: (_) => onToggleSilent(),
        ),
      ],
    );
  }
}
