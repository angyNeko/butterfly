// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ledger/wide_entry_dialogs.dart';
import '../../shared/wide_helpers.dart';

const List<Color> _wideHomeCategoryPalette = [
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

DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// Plug-and-play Projection-Based Daily Budget Check-In & Weekly/Monthly
/// Budget card for the Wide Home dashboard.
class WideDailyBudgetSuggestionCard extends ConsumerWidget {
  final VoidCallback? onOpenForecast;

  const WideDailyBudgetSuggestionCard({
    super.key,
    this.onOpenForecast,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestion =
        ref.watch(dailyBudgetSuggestionProvider).asData?.value;
    if (suggestion == null) return const SizedBox.shrink();

    return DailyBudgetSuggestionCard(
      suggestion: suggestion,
      onOpenForecast: onOpenForecast,
      onAcceptSuggested: () async {
        await ref.read(preferencesActionsProvider).confirmDailyLimitForCycle(
              dailyLimitMinor: suggestion.suggestedTodayLimitMinor,
              cycleIsoDate: suggestion.cycleIsoDate,
            );
      },
      onKeepCurrent: () async {
        await ref.read(preferencesActionsProvider).keepCurrentDailyLimitForCycle(
              suggestion.cycleIsoDate,
              userLimitMinor: suggestion.userLimitTodayMinor,
            );
      },
      onAdjust: () async {
        final updated = await showDailyBudgetAdjustSheet(
          context,
          suggestion: suggestion,
        );
        if (updated == null) return;
        final prefsActions = ref.read(preferencesActionsProvider);
        await prefsActions.setWeekdayBudgetCaps(updated.weekdayCapsMinor);
        await prefsActions.setDailyLimitResetHour(updated.resetHour);
        await prefsActions.confirmDailyLimitForCycle(
          dailyLimitMinor: updated.todayLimitMinor,
          cycleIsoDate: suggestion.cycleIsoDate,
        );
        if (updated.syncToForecastScenario) {
          final scenario = ref.read(projectionScenarioProvider).asData?.value ??
              const ProjectionScenario();
          await ref.read(forecastActionsProvider).saveScenario(
                scenario.copyWith(
                  variableMode: VariableSpendMode.dayByDay,
                  weekdayCapsMinor: updated.weekdayCapsMinor,
                ),
              );
        }
      },
    );
  }
}

/// Plug-and-play header bar for the Wide Home dashboard with title, subtitle,
/// and quick actions (`Log Expense` and `Transactions`).
class WideHomeHeaderBar extends ConsumerWidget {
  final VoidCallback? onOpenTransactions;
  final String subtitle;

  const WideHomeHeaderBar({
    super.key,
    this.onOpenTransactions,
    this.subtitle =
        'Daily spending, pending confirmations, items to collect & today\'s activity',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                prefs.appDisplayName,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.6,
                ),
              ),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => showWideEntryDialog(
                context,
                ref,
                initialMode: WideEntryMode.expense,
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Log Expense'),
            ),
            if (onOpenTransactions != null)
              FilledButton.tonalIcon(
                onPressed: onOpenTransactions,
                icon: const Icon(Icons.receipt_long_rounded, size: 18),
                label: const Text('Transactions'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Plug-and-play dark hero card displaying today's [DailySpendGaugeChart],
/// edit-limit button, Left Today / Over Limit, Daily Limit, and 7-Day Avg.
class WideDailySpendingHeroCard extends ConsumerWidget {
  const WideDailySpendingHeroCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    ref.watch(currentLocalDateProvider);
    ref.watch(currentBudgetCycleDateProvider);
    final now = DateTime.now();
    final todayIso = formatIsoDate(now);
    final sevenDaysStart = formatIsoDate(now.subtract(const Duration(days: 6)));

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final activeCycleIso = DailyBudgetDateKey.activeIso(
      now,
      resetHour: prefs.dailyLimitResetHour,
    );
    final activeSpendRange = DailyBudgetDateKey.activeSpendRange(
      now,
      resetHour: prefs.dailyLimitResetHour,
    );
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);

    final todaySpend = ref
        .watch(dailySpendProvider(activeSpendRange))
        .asData
        ?.value;
    final todayBudgetDay = ref
        .watch(
          dailyBudgetMapProvider(
            DateRange(startDate: activeCycleIso, endDate: activeCycleIso),
          ),
        )
        .asData
        ?.value[activeCycleIso];
    final dailySuggestion =
        ref.watch(dailyBudgetSuggestionProvider).asData?.value;
    final weekSpend = ref
        .watch(
          dailySpendProvider(
            DateRange(startDate: sevenDaysStart, endDate: todayIso),
          ),
        )
        .asData
        ?.value;

    final spentTodayMinor = todaySpend?.totalMinor ?? 0;
    final limitMinor = todayBudgetDay?.budgetMinor ??
        dailySuggestion?.actualTodayLimitMinor ??
        prefs.actualDailyLimitForDate(
          now,
          useBudgetCycleOffset: true,
        );
    final remainingMinor = limitMinor - spentTodayMinor;
    final weekTotal =
        weekSpend?.byDateMinor.values.fold<int>(0, (s, v) => s + v) ?? 0;
    final weekAvg = (weekTotal / 7).round();

    return Container(
      padding: const EdgeInsets.all(22),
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
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'DAILY SPENDING',
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.72),
                letterSpacing: 0.9,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 10),
          DailySpendGaugeChart(
            spentTodayMinor: spentTodayMinor,
            dailyLimitMinor: limitMinor,
            currency: spec,
            onDarkHero: true,
            onEditLimit: () => showWideDailyLimitDialog(
              context,
              ref,
              initialMinor: limitMinor,
              spec: spec,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: WideHeroStat(
                    label: remainingMinor >= 0 ? 'Left Today' : 'Over Limit',
                    value: wideFormatMinor(remainingMinor.abs(), spec),
                    color: remainingMinor >= 0
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFFF87171),
                  ),
                ),
                Expanded(
                  child: WideHeroStat(
                    label: 'Daily Limit',
                    value: wideFormatMinor(limitMinor, spec),
                  ),
                ),
                Expanded(
                  child: WideHeroStat(
                    label: '7-Day Avg',
                    value: wideFormatMinor(weekAvg, spec),
                  ),
                ),
              ],
            ),
          ),
          if ((todaySpend?.cashSpendMinor ?? 0) > 0 ||
              (todaySpend?.eWalletSpendMinor ?? 0) > 0 ||
              (todaySpend?.bankSpendMinor ?? 0) > 0 ||
              (todaySpend?.creditSpendMinor ?? 0) > 0) ...[
            const SizedBox(height: 10),
            HyperDailyCompanionStrip(
              cashSpendLabel: (todaySpend?.cashSpendMinor ?? 0) > 0
                  ? 'Cash: ${wideFormatMinor(todaySpend!.cashSpendMinor, spec)}'
                  : null,
              eWalletSpendLabel: (todaySpend?.eWalletSpendMinor ?? 0) > 0
                  ? 'E-Wallet: ${wideFormatMinor(todaySpend!.eWalletSpendMinor, spec)}'
                  : null,
              bankSpendLabel: (todaySpend?.bankSpendMinor ?? 0) > 0
                  ? 'Bank: ${wideFormatMinor(todaySpend!.bankSpendMinor, spec)}'
                  : null,
              creditSpendLabel: (todaySpend?.creditSpendMinor ?? 0) > 0
                  ? 'Credit: ${wideFormatMinor(todaySpend!.creditSpendMinor, spec)}'
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

/// Plug-and-play dark hero card displaying the daily [CategoryDonutChart],
/// day stepper (`< Today >`), `Daily / Actual` spend toggle, and top-5 legend.
class WideCategorySpendingHeroCard extends ConsumerStatefulWidget {
  final int maxLegendItems;

  const WideCategorySpendingHeroCard({
    super.key,
    this.maxLegendItems = 5,
  });

  @override
  ConsumerState<WideCategorySpendingHeroCard> createState() =>
      _WideCategorySpendingHeroCardState();
}

class _WideCategorySpendingHeroCardState
    extends ConsumerState<WideCategorySpendingHeroCard> {
  late DateTime _lastKnownToday = _dateOnly(DateTime.now());
  late DateTime _categoryDay = _lastKnownToday;
  bool _categoryActualSpend = false;

  void _shiftCategoryDay(int delta) {
    final today = _dateOnly(DateTime.now());
    final next = _categoryDay.add(Duration(days: delta));
    if (next.isAfter(today)) return;
    setState(() => _categoryDay = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(currentLocalDateProvider);
    final now = DateTime.now();
    final todayDate = _dateOnly(now);
    if (todayDate != _lastKnownToday) {
      if (_categoryDay == _lastKnownToday) {
        _categoryDay = todayDate;
      }
      _lastKnownToday = todayDate;
    }

    final selectedDayIso = formatIsoDate(_categoryDay);
    final isSelectedDayToday = _categoryDay == todayDate;

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final selfPersonUuid = people.where((p) => p.isSelf).firstOrNull?.uuid;
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];

    final selectedDayFeedRaw = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(
                  startDate: selectedDayIso,
                  endDate: selectedDayIso,
                ),
              ),
            )
            .asData
            ?.value ??
        const [];
    final selectedDayDailySpend = ref
        .watch(
          dailySpendProvider(
            DateRange(startDate: selectedDayIso, endDate: selectedDayIso),
          ),
        )
        .asData
        ?.value;

    final accById = {for (final a in accounts) a.uuid: a};
    final filteredDayByCat = <String, int>{};
    for (final e
        in (selectedDayDailySpend?.byAccountUuidMinor ?? const <String, int>{})
            .entries) {
      if (e.value > 0) filteredDayByCat[e.key] = e.value;
    }
    final actualDaySpend = computeActualDayCategorySpend(
      dayEntries: selectedDayFeedRaw,
      accountsByUuid: accById,
      currencyCode: spec.code,
      selfPersonUuid: selfPersonUuid,
    );
    final actualDayByCat = actualDaySpend.byCategoryUuidMinor;
    final unpaidSplitSelectedDayMinor = actualDaySpend.unpaidSplitMinor;

    final dailyDayTotalMinor =
        filteredDayByCat.values.fold<int>(0, (s, v) => s + v);
    final actualDayTotalMinor = actualDaySpend.totalMinor;
    final excludedSelectedDayMinor = actualDayTotalMinor - dailyDayTotalMinor;
    final excludedNonSplitMinor =
        excludedSelectedDayMinor - unpaidSplitSelectedDayMinor;
    final actualHasExtras =
        unpaidSplitSelectedDayMinor > 0 || excludedNonSplitMinor > 0;
    final actualModeSubtitle = switch ((
      unpaidSplitSelectedDayMinor > 0,
      excludedNonSplitMinor > 0,
    )) {
      (true, true) =>
        '+${wideFormatMinor(excludedSelectedDayMinor, spec)} excl. & unpaid splits',
      (true, false) =>
        '+${wideFormatMinor(unpaidSplitSelectedDayMinor, spec)} unpaid splits',
      (false, true) =>
        '+${wideFormatMinor(excludedNonSplitMinor, spec)} excluded from daily budget',
      (false, false) => 'All unfiltered spending',
    };

    final daySpendByCat =
        _categoryActualSpend ? actualDayByCat : filteredDayByCat;
    final selectedDayTotalMinor =
        daySpendByCat.values.fold<int>(0, (s, v) => s + v);
    final sortedDayCats = daySpendByCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final dayCategoryItems = <CategoryDonutItem>[];
    for (var i = 0; i < sortedDayCats.length; i++) {
      final entry = sortedDayCats[i];
      final acc = accById[entry.key];
      final fallback =
          _wideHomeCategoryPalette[i % _wideHomeCategoryPalette.length];
      final color = colorFromHex(acc?.colorHex, fallback: fallback);
      dayCategoryItems.add(
        CategoryDonutItem(
          label: acc?.name ?? 'Other',
          color: color,
          amountMinor: entry.value,
          shareFraction: selectedDayTotalMinor > 0
              ? entry.value / selectedDayTotalMinor
              : 0.0,
        ),
      );
    }

    final dayShortLabel =
        '${wideMonthNames[_categoryDay.month - 1].substring(0, 3)} ${_categoryDay.day}';
    final selectedDayLabel = isSelectedDayToday
        ? 'Today · $dayShortLabel'
        : (_categoryDay == todayDate.subtract(const Duration(days: 1))
            ? 'Yesterday · $dayShortLabel'
            : '$dayShortLabel, ${_categoryDay.year}');

    return Container(
      padding: const EdgeInsets.all(22),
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
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'SPENDING BY CATEGORY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Previous day',
                icon: const Icon(
                  Icons.chevron_left_rounded,
                  size: 18,
                  color: Colors.white,
                ),
                onPressed: () => _shiftCategoryDay(-1),
              ),
              Text(
                selectedDayLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Next day',
                icon: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: isSelectedDayToday
                      ? Colors.white.withValues(alpha: 0.30)
                      : Colors.white,
                ),
                onPressed: isSelectedDayToday ? null : () => _shiftCategoryDay(1),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              WideCategoryModeToggle(
                isActual: _categoryActualSpend,
                onChanged: (actual) =>
                    setState(() => _categoryActualSpend = actual),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _categoryActualSpend
                      ? actualModeSubtitle
                      : 'Daily budget only',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _categoryActualSpend && actualHasExtras
                        ? const Color(0xFFFDE68A)
                        : Colors.white.withValues(alpha: 0.62),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (dayCategoryItems.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CategoryDonutChart(
                    categories: const [],
                    centerAmountLabel: wideFormatMinor(0, spec),
                    centerSubtitle: isSelectedDayToday ? 'Today' : dayShortLabel,
                    size: 136,
                    onDarkHero: true,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _categoryActualSpend
                        ? (isSelectedDayToday
                            ? 'No spending logged today yet'
                            : 'No spending logged on $dayShortLabel')
                        : (isSelectedDayToday
                            ? 'No daily-budget spend today'
                            : 'No daily-budget spend on $dayShortLabel'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CategoryDonutChart(
                  categories: dayCategoryItems,
                  centerAmountLabel:
                      wideFormatMinor(selectedDayTotalMinor, spec),
                  centerSubtitle: isSelectedDayToday ? 'Today' : dayShortLabel,
                  size: 156,
                  onDarkHero: true,
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0;
                          i <
                              dayCategoryItems
                                  .take(widget.maxLegendItems)
                                  .length;
                          i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            color: Colors.white.withValues(alpha: 0.10),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: dayCategoryItems[i].color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  dayCategoryItems[i].label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${(dayCategoryItems[i].shareFraction * 100).round()}%',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.62),
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                wideFormatMinor(
                                  dayCategoryItems[i].amountMinor,
                                  spec,
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white,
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
              ],
            ),
        ],
      ),
    );
  }
}

/// Plug-and-play Liquid Balance Distribution card segregating Cash, E-Wallet,
/// and Bank balances with a proportional distribution bar and percentage shares.
class WideLiquidDistributionCard extends ConsumerWidget {
  const WideLiquidDistributionCard({super.key});

  static const _cashColor = Color(0xFF10B981);
  static const _eWalletColor = Color(0xFF0EA5E9);
  static const _bankColor = Color(0xFF6366F1);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final accountBalances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final accountGroups =
        ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final groupById = {for (final g in accountGroups) g.uuid: g};

    final distribution = computeLiquidMoneyDistribution(
      balances: accountBalances,
      groupById: groupById,
      currencyCode: spec.code,
    );
    final hasPositive = distribution.positiveTotalMinor > 0;
    final segments = [
      (
        label: 'Cash',
        icon: Icons.payments_rounded,
        minor: distribution.cashMinor,
        count: distribution.cashCount,
        share: distribution.cashShare,
        color: _cashColor,
      ),
      (
        label: 'E-Wallet',
        icon: Icons.account_balance_wallet_rounded,
        minor: distribution.eWalletMinor,
        count: distribution.eWalletCount,
        share: distribution.eWalletShare,
        color: _eWalletColor,
      ),
      (
        label: 'Bank',
        icon: Icons.account_balance_rounded,
        minor: distribution.bankMinor,
        count: distribution.bankCount,
        share: distribution.bankShare,
        color: _bankColor,
      ),
    ];

    return HyperGlassCard(
      borderRadius: HyperTokens.compactRadius,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'BALANCE DISTRIBUTION',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Text(
                wideFormatMinor(distribution.totalMinor, spec),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: distribution.totalMinor < 0
                      ? const Color(0xFFF59E0B)
                      : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 8,
              child: !hasPositive
                  ? Container(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.black.withValues(alpha: 0.08),
                    )
                  : Row(
                      children: [
                        for (final seg in segments)
                          if (seg.minor > 0)
                            Expanded(
                              flex: seg.minor,
                              child: Container(color: seg.color),
                            ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < segments.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 15,
                        backgroundColor:
                            segments[i].color.withValues(alpha: 0.16),
                        foregroundColor: segments[i].color,
                        child: Icon(segments[i].icon, size: 15),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    segments[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${(segments[i].share * 100).round()}%',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: segments[i].color,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                wideFormatMinor(segments[i].minor, spec),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: segments[i].minor < 0
                                      ? const Color(0xFFF59E0B)
                                      : null,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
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
          ),
        ],
      ),
    );
  }
}

/// Plug-and-play Wallets & Cards section (summary banner + distribution bar +
/// horizontal carousel).
class WideWalletsCarouselSection extends ConsumerWidget {
  final VoidCallback? onOpenFinance;
  final bool showDistribution;

  const WideWalletsCarouselSection({
    super.key,
    this.onOpenFinance,
    this.showDistribution = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final accountBalances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final accountGroups =
        ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final groupById = {for (final g in accountGroups) g.uuid: g};

    final assetWallets = accountBalances
        .where(
          (b) => !b.account.isSystem && b.account.nature == AccountNature.asset,
        )
        .toList();
    final liabilityCards = accountBalances
        .where(
          (b) =>
              !b.account.isSystem &&
              b.account.nature == AccountNature.liability,
        )
        .toList();
    final walletCards = [...assetWallets, ...liabilityCards];
    final homeWalletCards =
        walletCards.where((b) => b.account.showOnHome).toList();
    final liquidTotalMinor = assetWallets
        .where(
          (b) =>
              isLiquidMoneyAccount(b.account, groupById) &&
              b.account.currencyCode.toUpperCase() == spec.code.toUpperCase(),
        )
        .fold<int>(0, (s, b) => s + b.balanceMinor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Expanded(child: HyperSectionLabel('WALLETS')),
            if (onOpenFinance != null)
              TextButton.icon(
                onPressed: onOpenFinance,
                icon: const Icon(Icons.account_balance_wallet_rounded, size: 16),
                label: const Text('Open Finance'),
              ),
          ],
        ),
        WideHomeSummaryBanner(
          icon: Icons.account_balance_wallet_rounded,
          color: theme.colorScheme.primary,
          title: 'Wallets & Cards',
          subtitle: walletCards.isEmpty
              ? 'Set up cash, banks, e-wallets & cards'
              : [
                  if (assetWallets.isNotEmpty)
                    '${assetWallets.length} ${assetWallets.length == 1 ? 'wallet' : 'wallets'}',
                  if (liabilityCards.isNotEmpty)
                    '${liabilityCards.length} ${liabilityCards.length == 1 ? 'card' : 'cards'}',
                ].join(' · '),
          trailingAmount: walletCards.isEmpty
              ? null
              : wideFormatMinor(liquidTotalMinor, spec),
          trailingColor: liquidTotalMinor < 0 ? const Color(0xFFF59E0B) : null,
          onTap: () => onOpenFinance?.call(),
        ),
        if (showDistribution && assetWallets.isNotEmpty) ...[
          const SizedBox(height: 10),
          const WideLiquidDistributionCard(),
        ],
        if (homeWalletCards.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 164,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: homeWalletCards.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final bal = homeWalletCards[index];
                final cardSpec = wideResolveCurrency(
                  currencies,
                  bal.account.currencyCode,
                );
                final groupName =
                    groupById[bal.account.accountGroupUuid]?.name ??
                        (bal.account.nature == AccountNature.liability
                            ? 'Credit Card'
                            : 'Wallet');
                return WideWalletCarouselCard(
                  bal: bal,
                  spec: cardSpec,
                  groupLabel: groupName,
                  onTap: () => onOpenFinance?.call(),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Plug-and-play Collect & Repay section (summary banner + horizontal carousel).
class WideCollectRepayCarouselSection extends ConsumerWidget {
  final VoidCallback? onOpenPeople;

  const WideCollectRepayCarouselSection({super.key, this.onOpenPeople});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final peopleBalances =
        ref.watch(peopleBalancesProvider).asData?.value ?? const [];

    final toCollect = peopleBalances.where((b) => b.netMinor > 0).toList()
      ..sort((a, b) => b.netMinor.compareTo(a.netMinor));
    final toRepay = peopleBalances.where((b) => b.netMinor < 0).toList()
      ..sort((a, b) => a.netMinor.compareTo(b.netMinor));
    final openSettlements = [...toCollect, ...toRepay];
    final totalToCollect = toCollect.fold<int>(0, (s, b) => s + b.netMinor);
    final totalIOwe = toRepay.fold<int>(0, (s, b) => s + b.netMinor.abs());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Expanded(child: HyperSectionLabel('COLLECT & REPAY')),
            if (onOpenPeople != null)
              TextButton(
                onPressed: onOpenPeople,
                child: const Text('Open People'),
              ),
          ],
        ),
        WideHomeSummaryBanner(
          icon: Icons.people_rounded,
          color: toRepay.isNotEmpty && toCollect.isEmpty
              ? const Color(0xFFEF4444)
              : const Color(0xFF10B981),
          title: 'Collect & Repayment',
          subtitle: openSettlements.isEmpty
              ? 'Everyone is all settled'
              : [
                  if (toCollect.isNotEmpty) '${toCollect.length} to collect',
                  if (toRepay.isNotEmpty) '${toRepay.length} to repay',
                ].join(' · '),
          trailingAmount: toCollect.isNotEmpty
              ? wideFormatMinor(totalToCollect, spec)
              : (toRepay.isNotEmpty
                  ? wideFormatMinor(totalIOwe, spec)
                  : wideFormatMinor(0, spec)),
          trailingColor: toCollect.isNotEmpty
              ? const Color(0xFF10B981)
              : (toRepay.isNotEmpty
                  ? const Color(0xFFEF4444)
                  : theme.colorScheme.onSurfaceVariant),
          secondaryTrailingAmount: toCollect.isNotEmpty && toRepay.isNotEmpty
              ? 'Owe ${wideFormatMinor(totalIOwe, spec)}'
              : null,
          secondaryTrailingColor: const Color(0xFFEF4444),
          onTap: () => onOpenPeople?.call(),
        ),
        if (openSettlements.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 164,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: openSettlements.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final bal = openSettlements[index];
                return WideCollectRepayCarouselCard(
                  bal: bal,
                  spec: wideResolveCurrency(currencies, bal.currencyCode),
                  onTap: () => onOpenPeople?.call(),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Plug-and-play Transaction Confirmation card displaying pending captured
/// notification alerts with one-click Ignore.
class WidePendingAlertsCard extends ConsumerWidget {
  final int maxItems;

  const WidePendingAlertsCard({super.key, this.maxItems = 5});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final pendingAlerts = ref
            .watch(stagedEventsProvider(StagedEventStatus.pending))
            .asData
            ?.value ??
        const [];
    final notifBridge = ref.read(notificationCaptureBridgeProvider);

    return HyperGlassCard(
      tintColor: const Color(0xFF0EA5E9),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            pendingAlerts.isNotEmpty
                ? 'TRANSACTION CONFIRMATION (${pendingAlerts.length})'
                : 'TRANSACTION CONFIRMATION',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 12),
          if (pendingAlerts.isEmpty)
            Text(
              'All captured alerts are confirmed.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            for (final ev in pendingAlerts.take(maxItems))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  ev.rawTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  ev.rawBody,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: () => notifBridge.ignoreStagedEvent(ev.uuid),
                  child: const Text('Ignore'),
                ),
              ),
        ],
      ),
    );
  }
}

/// Plug-and-play Today's Activity card showing recent posted transactions
/// (up to [maxItems]) with tap-to-inspect details.
class WideTodayActivityCard extends ConsumerWidget {
  final int maxItems;
  final VoidCallback? onViewAll;

  const WideTodayActivityCard({
    super.key,
    this.maxItems = 5,
    this.onViewAll,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    ref.watch(currentLocalDateProvider);
    final todayIso = formatIsoDate(DateTime.now());
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final todayFeedRaw = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(startDate: todayIso, endDate: todayIso),
              ),
            )
            .asData
            ?.value ??
        const [];
    final visibleToday = todayFeedRaw
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null,
        )
        .take(maxItems)
        .toList();

    return HyperGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'TODAY\'S ACTIVITY (MAX $maxItems)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              if (onViewAll != null)
                TextButton(
                  onPressed: onViewAll,
                  child: const Text('View all in Finance'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (visibleToday.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No activity logged today yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (var i = 0; i < visibleToday.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              Builder(
                builder: (context) {
                  final item = visibleToday[i];
                  final e = item.entry;
                  final itemSpec = wideResolveCurrency(
                    currencies,
                    item.postings.firstOrNull?.currencyCode,
                  );
                  final color = wideEntryColor(e.kind);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => showWideEntryDetailDialog(context, ref, e.uuid),
                    leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.16),
                      foregroundColor: color,
                      child: Icon(wideEntryIcon(e.kind), size: 18),
                    ),
                    title: Text(
                      e.memo ?? item.merchantName ?? wideEntryLabel(e.kind),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(wideEntryLabel(e.kind)),
                    trailing: Text(
                      wideFormatMinor(item.totalDebitMinor, itemSpec),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}

/// Opens the Daily Spend Limit editor dialog and saves via
/// [preferencesActionsProvider].
Future<void> showWideDailyLimitDialog(
  BuildContext context,
  WidgetRef ref, {
  required int initialMinor,
  DailySpendScope? initialScope,
  required CurrencySpec spec,
}) async {
  final currentScope = initialScope ??
      ref.read(appPreferencesProvider).asData?.value.dailySpendScope ??
      DailySpendScope.all;
  final result = await showDialog<({int? limitMinor, DailySpendScope scope})>(
    context: context,
    builder: (_) => _WideDailyLimitDialog(
      initialMinor: initialMinor,
      initialScope: currentScope,
      spec: spec,
    ),
  );
  if (result == null) return;
  final actions = ref.read(preferencesActionsProvider);
  if (result.limitMinor != null && result.limitMinor! > 0) {
    await actions.setDailySpendLimit(result.limitMinor!);
  }
  if (result.scope != currentScope) {
    await actions.setDailySpendScope(result.scope);
  }
}

class _WideDailyLimitDialog extends StatefulWidget {
  final int initialMinor;
  final DailySpendScope initialScope;
  final CurrencySpec spec;

  const _WideDailyLimitDialog({
    required this.initialMinor,
    required this.initialScope,
    required this.spec,
  });

  @override
  State<_WideDailyLimitDialog> createState() => _WideDailyLimitDialogState();
}

class _WideDailyLimitDialogState extends State<_WideDailyLimitDialog> {
  late final TextEditingController _ctrl;
  late DailySpendScope _scope = widget.initialScope;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: wideEditableMajor(widget.initialMinor, widget.spec),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Daily Spend Limit'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Daily Limit (${widget.spec.code})',
              prefixText: '${widget.spec.symbol} ',
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Count toward daily limit',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          SegmentedButton<DailySpendScope>(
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
            onSelectionChanged: (sel) => setState(() => _scope = sel.first),
          ),
          const SizedBox(height: 6),
          Text(
            _scope == DailySpendScope.all
                ? 'Counts Cash, Bank, E-Wallet & Credit Card swipes. Card/BNPL/Loan repayments stay excluded.'
                : 'Counts Cash, Bank & E-Wallet only. Credit swipes & repayments stay excluded and show in the status strip.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final minor = wideParseMinor(_ctrl.text, widget.spec);
            Navigator.pop(context, (limitMinor: minor, scope: _scope));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Compact pill toggle between `Daily` (budget-filtered) and `Actual`
/// (unfiltered) spending modes on dark hero cards.
class WideCategoryModeToggle extends StatelessWidget {
  final bool isActual;
  final ValueChanged<bool> onChanged;

  const WideCategoryModeToggle({
    super.key,
    required this.isActual,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget pill(String label, bool active, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active
                  ? const Color(0xFF0F172A)
                  : Colors.white.withValues(alpha: 0.72),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          pill('Daily', !isActual, () => onChanged(false)),
          pill('Actual', isActual, () => onChanged(true)),
        ],
      ),
    );
  }
}

/// Reusable summary banner used above Home carousels (Wallets, Collect/Repay).
class WideHomeSummaryBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? trailingAmount;
  final Color? trailingColor;
  final String? secondaryTrailingAmount;
  final Color? secondaryTrailingColor;
  final VoidCallback onTap;

  const WideHomeSummaryBanner({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingAmount,
    this.trailingColor,
    this.secondaryTrailingAmount,
    this.secondaryTrailingColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HyperGlassCard(
      tintColor: color,
      borderRadius: HyperTokens.compactRadius,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: 0.16),
            foregroundColor: color,
            child: Icon(icon, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (trailingAmount != null) ...[
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  trailingAmount!,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: trailingColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (secondaryTrailingAmount != null)
                  Text(
                    secondaryTrailingAmount!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: secondaryTrailingColor ??
                          theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(width: 6),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

/// Reusable horizontal carousel card for a single wallet or credit card.
class WideWalletCarouselCard extends StatelessWidget {
  final AccountBalance bal;
  final CurrencySpec spec;
  final String groupLabel;
  final VoidCallback onTap;

  const WideWalletCarouselCard({
    super.key,
    required this.bal,
    required this.spec,
    required this.groupLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = bal.account;
    final color =
        colorFromHex(acc.colorHex, fallback: theme.colorScheme.primary);
    final avail = bal.availableCreditMinor;
    final limit = acc.creditLimitMinor;
    final isLiability = acc.nature == AccountNature.liability;
    final isNegativeOrOwed = (isLiability && bal.balanceMinor > 0) ||
        (!isLiability && bal.balanceMinor < 0);
    final balanceColor = isNegativeOrOwed ? const Color(0xFFF59E0B) : null;
    final hasLimit = limit != null && limit > 0;
    final utilization =
        hasLimit ? (bal.balanceMinor / limit).clamp(0.0, 1.0) : 0.0;
    final utilizationPct =
        hasLimit ? ((bal.balanceMinor / limit) * 100).clamp(0, 999).round() : 0;
    final badgeColor = isLiability
        ? (hasLimit && utilization >= 0.8
            ? const Color(0xFFEF4444)
            : const Color(0xFFF59E0B))
        : const Color(0xFF10B981);
    final subtitleText =
        acc.lastFourDigits != null && acc.lastFourDigits!.isNotEmpty
            ? '•••• ${acc.lastFourDigits} · ${acc.currencyCode}'
            : (isLiability
                ? '${acc.currencyCode} · Credit / Debt'
                : '${acc.currencyCode} · Available');

    return SizedBox(
      width: 212,
      child: HyperGlassCard(
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: color.withValues(alpha: 0.16),
                  foregroundColor: color,
                  child: Icon(iconForKey(acc.iconKey), size: 16),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        groupLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: badgeColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              acc.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              subtitleText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      wideFormatMinor(bal.balanceMinor, spec),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: balanceColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                if (hasLimit) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$utilizationPct%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 5),
            if (hasLimit) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: utilization,
                  minHeight: 4,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.7),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    utilization >= 0.8 ? const Color(0xFFEF4444) : color,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${wideFormatMinor(avail ?? (limit - bal.balanceMinor), spec)} left',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: (avail ?? (limit - bal.balanceMinor)) < 0
                      ? const Color(0xFFEF4444)
                      : const Color(0xFFF59E0B),
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ] else
              Text(
                isLiability
                    ? (bal.balanceMinor > 0 ? 'Balance owed' : 'Paid off')
                    : (bal.balanceMinor < 0 ? 'Overdrawn' : 'Active wallet'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isNegativeOrOwed
                      ? const Color(0xFFF59E0B)
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Reusable horizontal carousel card for a person receivable or payable.
class WideCollectRepayCarouselCard extends StatelessWidget {
  final PersonBalance bal;
  final CurrencySpec spec;
  final VoidCallback onTap;

  const WideCollectRepayCarouselCard({
    super.key,
    required this.bal,
    required this.spec,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = bal.person;
    final isCollect = bal.netMinor > 0;
    final accentColor =
        isCollect ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    final avatarColor = colorFromHex(
      p.avatarColor,
      fallback: avatarColorForName(p.name),
    );
    final subtitleText = isCollect ? 'Pending collection' : 'Pending repayment';

    return SizedBox(
      width: 212,
      child: HyperGlassCard(
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: avatarColor.withValues(alpha: 0.20),
                  foregroundColor: avatarColor,
                  child: Text(
                    p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    isCollect ? 'Owes me' : 'I owe',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              p.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              subtitleText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      wideFormatMinor(bal.netMinor.abs(), spec),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: accentColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  spec.code,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isCollect
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    size: 13,
                    color: accentColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isCollect ? 'Collect' : 'Repay',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w800,
                    ),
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

/// Compact stat column rendered inside dark hero cards.
class WideHeroStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const WideHeroStat({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.68),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color ?? Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
