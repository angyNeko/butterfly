// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'compact_granular_forecast_screen.dart';

const List<String> _fullWeekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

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

String _formatResetHourLabel(int hour) {
  final h = hour.clamp(0, 23);
  if (h == 0) return '12 AM';
  if (h == 12) return '12 PM';
  return h < 12 ? '$h AM' : '${h - 12} PM';
}

/// Dedicated page to:
/// 1. Reanalyze today's projection-based suggested spend on demand
/// 2. Configure Today's Limit & Count Toward Daily Limit scope (All: Cash,
///    Bank, E-Wallet & Credit vs. Cash/E-Wallet Only)
/// 3. Edit full Monday–Sunday per-weekday limits (with 1-tap `₱0` Silent day
///    toggles & live Weekly/Monthly/Safe-Cap preview)
/// 4. Configure the daily recalculation reset hour (default `5:00 AM`).
class CompactDailyBudgetPlannerScreen extends ConsumerStatefulWidget {
  const CompactDailyBudgetPlannerScreen({super.key});

  @override
  ConsumerState<CompactDailyBudgetPlannerScreen> createState() =>
      _CompactDailyBudgetPlannerScreenState();
}

class _CompactDailyBudgetPlannerScreenState
    extends ConsumerState<CompactDailyBudgetPlannerScreen> {
  static const List<int> _resetHourChoices = [0, 3, 4, 5, 6, 7, 8];

  bool _initialized = false;
  bool _saving = false;
  bool _syncToForecast = true;
  late DailySpendScope _scope;
  late int _resetHour;
  DateTime? _lastReanalyzedAt;

  late final TextEditingController _todayCtrl = TextEditingController();
  final Map<int, TextEditingController> _weekdayCtrls = {
    for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++)
      wd: TextEditingController(),
  };
  final Map<int, int> _lastNonZeroWeekdayMinor = {};

  @override
  void dispose() {
    _todayCtrl.dispose();
    for (final c in _weekdayCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _formatEditable(int minor, CurrencySpec spec) {
    final factor = spec.minorUnitFactor;
    final major = minor / factor;
    if (minor % factor == 0) return major.toInt().toString();
    return major.toStringAsFixed(2);
  }

  int _parseMinor(String raw, CurrencySpec spec) {
    final cleaned = raw.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return 0;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed < 0) return 0;
    return (parsed * spec.minorUnitFactor).round();
  }

  void _initFromState(DailyBudgetSuggestion suggestion, AppPreferences prefs) {
    if (_initialized) return;
    _initialized = true;
    _scope = prefs.dailySpendScope;
    _resetHour = prefs.dailyLimitResetHour.clamp(0, 23);
    final spec = suggestion.currencySpec;
    _todayCtrl.text = _formatEditable(
      suggestion.hasApprovedLimitForToday
          ? suggestion.actualTodayLimitMinor
          : suggestion.suggestedTodayLimitMinor,
      spec,
    );
    for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
      final cap = suggestion.weekdayTargetsMinor[wd] ?? 0;
      _weekdayCtrls[wd]!.text = _formatEditable(cap, spec);
      _lastNonZeroWeekdayMinor[wd] = cap > 0
          ? cap
          : math.max(20000, prefs.dailySpendLimitMinor);
    }
  }

  Map<int, int> _readDraftWeekdayCaps(CurrencySpec spec) => {
        for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++)
          wd: _parseMinor(_weekdayCtrls[wd]!.text, spec),
      };

  void _toggleSilentDay(int wd, CurrencySpec spec, DateTime cycleDate) {
    final current = _parseMinor(_weekdayCtrls[wd]!.text, spec);
    setState(() {
      if (current == 0) {
        final restored = _lastNonZeroWeekdayMinor[wd] ?? 30000;
        _weekdayCtrls[wd]!.text = _formatEditable(restored, spec);
      } else {
        _lastNonZeroWeekdayMinor[wd] = current;
        _weekdayCtrls[wd]!.text = '0';
      }
      if (wd == cycleDate.weekday) {
        _todayCtrl.text = _weekdayCtrls[wd]!.text;
      }
    });
  }

  void _applyPreset(
    Set<int> silentWeekdays,
    CurrencySpec spec,
    DateTime cycleDate,
  ) {
    final draft = _readDraftWeekdayCaps(spec);
    final nonZero = draft.values.where((v) => v > 0).toList();
    final activeFallback = nonZero.isNotEmpty
        ? nonZero.reduce((a, b) => a + b) ~/ nonZero.length
        : 40000;
    setState(() {
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
        if (silentWeekdays.contains(wd)) {
          if (draft[wd]! > 0) _lastNonZeroWeekdayMinor[wd] = draft[wd]!;
          _weekdayCtrls[wd]!.text = '0';
        } else {
          final nextVal =
              draft[wd]! > 0 ? draft[wd]! : (_lastNonZeroWeekdayMinor[wd] ?? activeFallback);
          _weekdayCtrls[wd]!.text = _formatEditable(nextVal, spec);
        }
      }
      _todayCtrl.text = _weekdayCtrls[cycleDate.weekday]!.text;
    });
  }

  void _reanalyzeNow(DailyBudgetSuggestion liveSuggestion) {
    ref.read(currentLocalDateProvider.notifier).refreshIfChanged();
    ref.read(currentBudgetCycleDateProvider.notifier).refreshIfChanged();
    ref.invalidate(cashFlowForecastProvider);

    final spec = liveSuggestion.currencySpec;
    setState(() {
      _lastReanalyzedAt = DateTime.now();
      _todayCtrl.text = _formatEditable(
        liveSuggestion.suggestedTodayLimitMinor,
        spec,
      );
    });

    final money = CashFlowForecastTheme.formatMoney(
      liveSuggestion.suggestedTodayLimitMinor,
      spec,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          liveSuggestion.isSilentDay
              ? 'Reanalyzed: today is a Silent Day (${spec.symbol}0).'
              : 'Reanalyzed suggested limit for today: $money.',
        ),
      ),
    );
  }

  Future<void> _reopenHomeCheckIn(String cycleIsoDate) async {
    await ref
        .read(preferencesActionsProvider)
        .clearDailyLimitConfirmation(cycleIsoDate: cycleIsoDate);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Reset today’s approval: Actual Limit now uses your User Limit and Home check-in is active.',
        ),
      ),
    );
  }

  Future<void> _saveAll({
    required DailyBudgetSuggestion liveSuggestion,
    required AppPreferences prefs,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final spec = liveSuggestion.currencySpec;
      final todayMinor = _parseMinor(_todayCtrl.text, spec);
      final caps = _readDraftWeekdayCaps(spec);
      final actions = ref.read(preferencesActionsProvider);

      await actions.setWeekdayBudgetCaps(caps);
      await actions.setDailyLimitResetHour(_resetHour);
      if (_scope != prefs.dailySpendScope) {
        await actions.setDailySpendScope(_scope);
      }
      await actions.confirmDailyLimitForCycle(
        dailyLimitMinor: todayMinor,
        cycleIsoDate: liveSuggestion.cycleIsoDate,
      );
      if (_syncToForecast) {
        final scenario = ref.read(projectionScenarioProvider).asData?.value ??
            const ProjectionScenario();
        await ref.read(forecastActionsProvider).saveScenario(
              scenario.copyWith(
                variableMode: VariableSpendMode.dayByDay,
                weekdayCapsMinor: caps,
              ),
            );
      }
      if (!mounted) return;
      final money = CashFlowForecastTheme.formatMoney(todayMinor, spec);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved weekday limits & confirmed today’s limit: $money.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ft = CashFlowForecastTheme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final granularAsync = ref.watch(granularCashForecastProvider);
    final baseSuggestionAsync = ref.watch(dailyBudgetSuggestionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily & Weekday Budget'),
        actions: [
          IconButton(
            tooltip: 'Weekly & Daily Cash Forecast',
            icon: const Icon(Icons.show_chart_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CompactGranularForecastScreen(),
              ),
            ),
          ),
        ],
      ),
      body: HyperAmbientCanvas(
        child: baseSuggestionAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Unable to load budget planner: $err'),
            ),
          ),
          data: (baseSuggestion) {
            _initFromState(baseSuggestion, prefs);
            final spec = baseSuggestion.currencySpec;
            final draftCaps = _readDraftWeekdayCaps(spec);

            // Live preview: recompute suggestion using the user's in-progress
            // Mon–Sun weekday edits & reset hour so they immediately see the
            // impact of setting Mon/Sat = ₱0!
            final granular = granularAsync.asData?.value;
            final liveSuggestion = granular != null
                ? DailyBudgetAdvisor.compute(
                    granular: granular,
                    prefs: prefs.copyWith(
                      weekdayBudgetCapsMinor: draftCaps,
                      dailyLimitResetHour: _resetHour,
                    ),
                    now: DateTime.now(),
                    spentTodayMinor: baseSuggestion.spentTodayMinor,
                    spentThisWeekMinor: baseSuggestion.weeklyBudget.spentMinor,
                    spentThisMonthMinor:
                        baseSuggestion.monthlyBudget.spentMinor,
                  )
                : baseSuggestion;

            final weeklyPlanSum = draftCaps.values.fold<int>(0, (s, v) => s + v);
            final monthlyPlanEst = ((weeklyPlanSum / 7) * 30).round();
            final silentCount = draftCaps.values.where((v) => v == 0).length;
            final cycleLabel =
                '${_shortWeekdays[liveSuggestion.cycleDate.weekday - 1]}, ${_shortMonths[liveSuggestion.cycleDate.month - 1]} ${liveSuggestion.cycleDate.day}';

            final reanalyzedLabel = _lastReanalyzedAt == null
                ? 'Live from current cash & projection'
                : 'Reanalyzed at ${_lastReanalyzedAt!.hour.toString().padLeft(2, '0')}:${_lastReanalyzedAt!.minute.toString().padLeft(2, '0')}';

            final accent = liveSuggestion.hasUnrecoverableBillShortfall
                ? ft.negativeTextColor
                : liveSuggestion.isSilentDay
                    ? const Color(0xFF8B5CF6)
                    : liveSuggestion.isTrimmedByProjection
                        ? ft.breakEvenColor
                        : ft.positiveTextColor;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
              children: [
                // 1. Live Suggested Spend Analysis & Reanalyze Card
                HyperGlassCard(
                  tintColor: accent,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            liveSuggestion.isSilentDay
                                ? Icons.bedtime_rounded
                                : Icons.auto_awesome_rounded,
                            size: 18,
                            color: accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Suggested Spend · $cycleLabel',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            reanalyzedLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _ThreeVarPlannerRow(
                        userLimitMinor: liveSuggestion.userLimitTodayMinor,
                        suggestedMinor: liveSuggestion.suggestedTodayLimitMinor,
                        actualMinor: baseSuggestion.actualTodayLimitMinor,
                        isApproved: baseSuggestion.hasApprovedLimitForToday,
                        spec: spec,
                        ft: ft,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Safe ceiling: ${CashFlowForecastTheme.formatMoney(liveSuggestion.safeMaxTodayMinor, spec)}/day · '
                        'Week budget: ${CashFlowForecastTheme.formatCompact(liveSuggestion.weeklyBudget.budgetMinor, spec)} · '
                        'Month budget: ${CashFlowForecastTheme.formatCompact(liveSuggestion.monthlyBudget.budgetMinor, spec)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (liveSuggestion.bottleneckIsoDate != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Tightest day in projection: ${liveSuggestion.bottleneckIsoDate}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _reanalyzeNow(liveSuggestion),
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: const Text('Reanalyze Suggested Spend'),
                          ),
                          if (baseSuggestion.isConfirmedForCycle ||
                              baseSuggestion.hasApprovedLimitForToday)
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _reopenHomeCheckIn(baseSuggestion.cycleIsoDate),
                              icon: const Icon(
                                Icons.replay_rounded,
                                size: 16,
                              ),
                              label: const Text('Revert to User Limit'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 2. Today's Limit & Count Toward Daily Limit Scope
                HyperGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '3. Actual Limit for Today & Scope',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Logged for today’s Home ring and Overspend Report. Does not overwrite your User Limit.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _todayCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          prefixText: '${spec.symbol} ',
                          labelText: 'Actual Limit for $cycleLabel (${spec.code})',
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
                            label: Text('Silent (${spec.symbol}0)'),
                            onPressed: () =>
                                setState(() => _todayCtrl.text = '0'),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              'Suggested (${CashFlowForecastTheme.formatCompact(liveSuggestion.suggestedTodayLimitMinor, spec)})',
                            ),
                            onPressed: () => setState(
                              () => _todayCtrl.text = _formatEditable(
                                liveSuggestion.suggestedTodayLimitMinor,
                                spec,
                              ),
                            ),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              'User Limit (${CashFlowForecastTheme.formatCompact(liveSuggestion.userLimitTodayMinor, spec)})',
                            ),
                            onPressed: () => setState(
                              () => _todayCtrl.text = _formatEditable(
                                liveSuggestion.userLimitTodayMinor,
                                spec,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Count toward daily limit',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<DailySpendScope>(
                          segments: const [
                            ButtonSegment(
                              value: DailySpendScope.all,
                              label: Text('All + Credit'),
                            ),
                            ButtonSegment(
                              value: DailySpendScope.liquidOnly,
                              label: Text('Cash/E-Wallet'),
                            ),
                          ],
                          selected: {_scope},
                          onSelectionChanged: (sel) {
                            if (sel.isNotEmpty) {
                              setState(() => _scope = sel.first);
                            }
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _scope == DailySpendScope.all
                            ? 'Counts Cash, Bank, E-Wallet, and Credit Card swipes toward your daily limit. Card/BNPL/Loan repayments stay excluded.'
                            : 'Counts Cash, Bank, and E-Wallet spending only. Credit Card swipes and repayments stay excluded and show in the status strip.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 3. Per-Weekday Limits (Mon–Sun)
                HyperGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '1. User Limit · Mon–Sun Schedule',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            '${CashFlowForecastTheme.formatCompact(weeklyPlanSum, spec)}/wk',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Est. ~${CashFlowForecastTheme.formatCompact(monthlyPlanEst, spec)}/mo · $silentCount silent ${silentCount == 1 ? 'day' : 'days'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Mon & Sat Silent'),
                            onPressed: () => _applyPreset(
                              const {DateTime.monday, DateTime.saturday},
                              spec,
                              liveSuggestion.cycleDate,
                            ),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Weekends Silent'),
                            onPressed: () => _applyPreset(
                              const {DateTime.saturday, DateTime.sunday},
                              spec,
                              liveSuggestion.cycleDate,
                            ),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('All Active'),
                            onPressed: () => _applyPreset(
                              const {},
                              spec,
                              liveSuggestion.cycleDate,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (var wd = DateTime.monday;
                          wd <= DateTime.sunday;
                          wd++) ...[
                        _PlannerWeekdayRow(
                          dayName: _fullWeekdays[wd - 1],
                          isToday: wd == liveSuggestion.cycleDate.weekday,
                          controller: _weekdayCtrls[wd]!,
                          isSilent: draftCaps[wd] == 0,
                          safeCapMinor:
                              liveSuggestion.weekdaySafeCapsMinor[wd] ?? 0,
                          spec: spec,
                          onChanged: () => setState(() {}),
                          onToggleSilent: () => _toggleSilentDay(
                            wd,
                            spec,
                            liveSuggestion.cycleDate,
                          ),
                        ),
                        if (wd < DateTime.sunday) const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 10),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: _syncToForecast,
                        onChanged: (v) => setState(() => _syncToForecast = v),
                        title: const Text(
                          'Sync Mon–Sun schedule to Cash Forecast',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: const Text(
                          'Updates Cash Forecast & Weekly/Daily Forecast to use these exact weekday caps (including ₱0 silent days).',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 4. Daily Recalculation Time (5 AM OT cutoff)
                HyperGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Daily Recalculation & Check-In Time',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Calculates once per day at ${_formatResetHourLabel(_resetHour)} so late-night OT spending around midnight stays on yesterday’s check-in cycle.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final h in _resetHourChoices)
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(_formatResetHourLabel(h)),
                              selected: _resetHour == h,
                              onSelected: (_) => setState(() => _resetHour = h),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                FilledButton.icon(
                  onPressed: _saving
                      ? null
                      : () => _saveAll(
                            liveSuggestion: liveSuggestion,
                            prefs: prefs,
                          ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(
                    _saving ? 'Saving...' : 'Save & Confirm for Today',
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ThreeVarPlannerRow extends StatelessWidget {
  final int userLimitMinor;
  final int suggestedMinor;
  final int actualMinor;
  final bool isApproved;
  final CurrencySpec spec;
  final CashFlowForecastTheme ft;

  const _ThreeVarPlannerRow({
    required this.userLimitMinor,
    required this.suggestedMinor,
    required this.actualMinor,
    required this.isApproved,
    required this.spec,
    required this.ft,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actualColor =
        isApproved ? ft.positiveTextColor : theme.colorScheme.primary;

    Widget tile({
      required String title,
      required String value,
      required String subtitle,
      Color? accent,
    }) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: accent != null
                ? accent.withValues(alpha: 0.12)
                : ft.summaryCardBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: accent != null
                  ? accent.withValues(alpha: 0.38)
                  : ft.summaryCardBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: accent ?? theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w800,
                  fontSize: 10.5,
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(
          title: '1. User Limit',
          value: CashFlowForecastTheme.formatCompact(userLimitMinor, spec),
          subtitle: 'Your baseline',
        ),
        const SizedBox(width: 8),
        tile(
          title: '2. Suggested',
          value: CashFlowForecastTheme.formatCompact(suggestedMinor, spec),
          subtitle: 'Projection',
        ),
        const SizedBox(width: 8),
        tile(
          title: '3. Actual Today',
          value: CashFlowForecastTheme.formatCompact(actualMinor, spec),
          subtitle: isApproved ? 'Approved' : 'User Limit',
          accent: actualColor,
        ),
      ],
    );
  }
}

class _PlannerWeekdayRow extends StatelessWidget {
  final String dayName;
  final bool isToday;
  final TextEditingController controller;
  final bool isSilent;
  final int safeCapMinor;
  final CurrencySpec spec;
  final VoidCallback onChanged;
  final VoidCallback onToggleSilent;

  const _PlannerWeekdayRow({
    required this.dayName,
    required this.isToday,
    required this.controller,
    required this.isSilent,
    required this.safeCapMinor,
    required this.spec,
    required this.onChanged,
    required this.onToggleSilent,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      dayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (isToday) ...[
                    const SizedBox(width: 4),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                isSilent
                    ? 'Silent (${spec.symbol}0)'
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
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
          label: Text('${spec.symbol}0'),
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
