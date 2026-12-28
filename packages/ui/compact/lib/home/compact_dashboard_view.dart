// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../forecast/compact_daily_budget_planner_screen.dart';
import '../forecast/compact_granular_forecast_screen.dart';
import '../ledger/compact_ledger_view.dart';
import '../ledger/entry_composer_sheet.dart';
import '../ledger/entry_detail_sheet.dart';
import '../manage/compact_notifications_screen.dart';
import '../manage/manage_sections.dart';
import '../navigation.dart';
import '../people/compact_people_view.dart';
import '../receipts/compact_receipts_view.dart';
import '../reports/compact_credit_activity_screen.dart';
import '../reports/compact_daily_report_screen.dart';
import '../reports/compact_weekly_report_screen.dart';
import '../shared/ui_helpers.dart';

/// Compact Home Dashboard (Tab 0):
/// Focused strictly on today's operational loop:
/// 1. **Swipeable Graphs Row** (Daily Spending gauge <-> Spending by Category
///    donut with Daily / Actual toggle)
/// 2. **Transaction Confirmation** (captured bank/e-wallet alerts waiting for review)
/// 3. **Wallets & Cards** (summary banner + horizontal carousel of wallets/cards)
/// 4. **Collect & Repay** (summary banner + horizontal carousel of open AR/AP balances)
/// 5. **Recent Activity** (today only, max 5 shown, with link to full Activities)
class CompactDashboardView extends ConsumerStatefulWidget {
  const CompactDashboardView({super.key});

  @override
  ConsumerState<CompactDashboardView> createState() =>
      _CompactDashboardViewState();
}

const List<Color> _homeCategoryPalette = [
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

class _CompactDashboardViewState extends ConsumerState<CompactDashboardView> {
  bool _scanning = false;
  late DateTime _lastKnownToday = _dateOnly(DateTime.now());
  late DateTime _categoryDay = _lastKnownToday;
  bool _categoryActualSpend = false;
  late final PageController _heroPageCtrl = PageController();
  int _heroPage = 0;

  @override
  void dispose() {
    _heroPageCtrl.dispose();
    super.dispose();
  }

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  void _shiftCategoryDay(int delta) {
    final today = _dateOnly(DateTime.now());
    final next = _categoryDay.add(Duration(days: delta));
    if (next.isAfter(today)) return;
    setState(() => _categoryDay = next);
  }

  void _goToHeroPage(int index) {
    if (!_heroPageCtrl.hasClients) return;
    _heroPageCtrl.animateToPage(
      index,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _acceptSuggestedDailyLimit(
    DailyBudgetSuggestion suggestion,
  ) async {
    await ref.read(preferencesActionsProvider).confirmDailyLimitForCycle(
          dailyLimitMinor: suggestion.suggestedTodayLimitMinor,
          cycleIsoDate: suggestion.cycleIsoDate,
        );
    if (!mounted) return;
    final money = CashFlowForecastTheme.formatMoney(
      suggestion.suggestedTodayLimitMinor,
      suggestion.currencySpec,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Confirmed today’s daily limit: $money')),
    );
  }

  Future<void> _keepCurrentDailyLimit(DailyBudgetSuggestion suggestion) async {
    await ref.read(preferencesActionsProvider).keepCurrentDailyLimitForCycle(
          suggestion.cycleIsoDate,
          userLimitMinor: suggestion.userLimitTodayMinor,
        );
  }

  void _openDailyBudgetPlanner() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const CompactDailyBudgetPlannerScreen(),
      ),
    );
  }

  Future<void> _scanStatusBar() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final bridge = ref.read(notificationCaptureBridgeProvider);
      final found = await bridge.scanStatusBarNow();
      if (!mounted) return;
      final msg = found > 0
          ? 'Found $found new notification(s)'
          : 'No new notifications found in status bar';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.watch(currentLocalDateProvider);
    ref.watch(currentBudgetCycleDateProvider);
    final now = DateTime.now();
    final todayDate = _dateOnly(now);
    if (todayDate != _lastKnownToday) {
      if (_categoryDay == _lastKnownToday) {
        _categoryDay = todayDate;
      }
      _lastKnownToday = todayDate;
    }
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
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);
    final capabilities = ref.watch(platformCapabilitiesProvider);

    final todaySpend = ref
        .watch(dailySpendProvider(activeSpendRange))
        .asData
        ?.value;
    final weekSpend = ref
        .watch(
          dailySpendProvider(
            DateRange(startDate: sevenDaysStart, endDate: todayIso),
          ),
        )
        .asData
        ?.value;
    final pendingAlerts = ref
            .watch(stagedEventsProvider(StagedEventStatus.pending))
            .asData
            ?.value ??
        const [];
    final dailySuggestion =
        ref.watch(dailyBudgetSuggestionProvider).asData?.value;
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final selfPersonUuid = people.where((p) => p.isSelf).firstOrNull?.uuid;
    final peopleBalances =
        ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final selectedDayIso = formatIsoDate(_categoryDay);
    final isSelectedDayToday = _categoryDay == todayDate;

    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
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
    final todayFeedRaw = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(startDate: todayIso, endDate: todayIso),
              ),
            )
            .asData
            ?.value ??
        const [];
    final selectedDayFeedRaw = isSelectedDayToday
        ? todayFeedRaw
        : (ref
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
            const []);
    final selectedDayDailySpend = isSelectedDayToday
        ? todaySpend
        : ref
            .watch(
              dailySpendProvider(
                DateRange(
                  startDate: selectedDayIso,
                  endDate: selectedDayIso,
                ),
              ),
            )
            .asData
            ?.value;

    // Daily spending derived stats (filtered by daily-budget rules).
    // Uses Variable 3 (Actual Limit for Today): persisted `daily_budget_days`
    // row for the active cycle date (falling back to User Limit if unset).
    final todayBudgetDay = ref
        .watch(
          dailyBudgetMapProvider(
            DateRange(startDate: activeCycleIso, endDate: activeCycleIso),
          ),
        )
        .asData
        ?.value[activeCycleIso];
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

    // Spending per category for `_categoryDay` — Daily (budget-filtered) vs Actual (unfiltered)
    final accById = {for (final a in accounts) a.uuid: a};
    final filteredDayByCatUuid = <String, int>{};
    for (final e
        in (selectedDayDailySpend?.byAccountUuidMinor ?? const <String, int>{})
            .entries) {
      if (e.value > 0) filteredDayByCatUuid[e.key] = e.value;
    }
    final actualDaySpend = computeActualDayCategorySpend(
      dayEntries: selectedDayFeedRaw,
      accountsByUuid: accById,
      currencyCode: spec.code,
      selfPersonUuid: selfPersonUuid,
    );
    final actualDayByCatUuid = actualDaySpend.byCategoryUuidMinor;
    final unpaidSplitSelectedDayMinor = actualDaySpend.unpaidSplitMinor;

    final dailyDayTotalMinor =
        filteredDayByCatUuid.values.fold<int>(0, (s, v) => s + v);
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
        '+${formatMinor(excludedSelectedDayMinor, spec)} excl. & split',
      (true, false) =>
        '+${formatMinor(unpaidSplitSelectedDayMinor, spec)} split',
      (false, true) => '+${formatMinor(excludedNonSplitMinor, spec)} excl.',
      (false, false) => 'All unfiltered',
    };

    final daySpendByCatUuid =
        _categoryActualSpend ? actualDayByCatUuid : filteredDayByCatUuid;
    final selectedDayTotalMinor =
        daySpendByCatUuid.values.fold<int>(0, (s, v) => s + v);
    final sortedDayCats = daySpendByCatUuid.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final dayCategoryItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < sortedDayCats.length; i++) {
      final entry = sortedDayCats[i];
      final acc = accById[entry.key];
      final fallbackColor =
          _homeCategoryPalette[i % _homeCategoryPalette.length];
      final color = colorFromHex(acc?.colorHex, fallback: fallbackColor);
      final share = selectedDayTotalMinor > 0
          ? entry.value / selectedDayTotalMinor
          : 0.0;
      dayCategoryItems.add((
        uuid: entry.key,
        item: CategoryDonutItem(
          label: acc?.name ?? 'Other',
          color: color,
          amountMinor: entry.value,
          shareFraction: share,
        ),
      ));
    }
    final dayShortLabel =
        '${shortMonthNames[_categoryDay.month - 1]} ${_categoryDay.day}';
    final selectedDayLabel = isSelectedDayToday
        ? 'Today · $dayShortLabel'
        : (_categoryDay == todayDate.subtract(const Duration(days: 1))
            ? 'Yesterday · $dayShortLabel'
            : '$dayShortLabel, ${_categoryDay.year}');

    // Open Collect & Repay balances (friends who owe me first, then friends I owe)
    final toCollect = peopleBalances
        .where((b) => b.netMinor > 0)
        .toList()
      ..sort((a, b) => b.netMinor.compareTo(a.netMinor));
    final toRepay = peopleBalances
        .where((b) => b.netMinor < 0)
        .toList()
      ..sort((a, b) => a.netMinor.compareTo(b.netMinor));
    final openSettlements = [...toCollect, ...toRepay];
    final totalToCollect = toCollect.fold<int>(0, (s, b) => s + b.netMinor);
    final totalIOwe = toRepay.fold<int>(0, (s, b) => s + (-b.netMinor));

    // Recent activity strictly for today, max 5 shown
    final todayPosted = todayFeedRaw
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null,
        )
        .toList();
    final visibleTodayActivity = todayPosted.take(5).toList();

    final notifBridge = ref.read(notificationCaptureBridgeProvider);
    final visual = HyperVisualTheme.of(context);
    final isOled = visual.isOled;

    BoxDecoration heroCardDecoration() => BoxDecoration(
          borderRadius: BorderRadius.circular(HyperTokens.cardRadius),
          color: isOled ? visual.cardFill : null,
          gradient: isOled
              ? null
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0F172A),
                    Color(0xFF1E293B),
                    Color(0xFF1E1B4B),
                  ],
                ),
          boxShadow: isOled
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
        );

    return HyperAmbientCanvas(
      child: CustomScrollView(
        slivers: [
          HyperSliverAppBar(
            title: prefs.appDisplayName,
            automaticallyImplyLeading: false,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.receipt_long_rounded, size: 20),
                  tooltip: 'New Split Receipt',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactReceiptDetailScreen(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // 1. SWIPEABLE GRAPHS HERO ROW (Daily Spending Gauge <-> Spending by Category Donut)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                children: [
                  SizedBox(
                    height: 296,
                    child: PageView(
                      controller: _heroPageCtrl,
                      onPageChanged: (idx) => setState(() => _heroPage = idx),
                      children: [
                        // Slide 0: Daily Spending Speedometer Gauge
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                            decoration: heroCardDecoration(),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                const CompactDailyReportScreen(),
                                          ),
                                        ),
                                        child: Text(
                                          'DAILY SPENDING',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: Colors.white
                                                .withValues(alpha: 0.70),
                                            letterSpacing: 0.9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      onTap: () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const CompactDailyReportScreen(),
                                        ),
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isOled
                                              ? const Color(0xFF2C2C30)
                                              : Colors.white
                                                  .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '30d',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            SizedBox(width: 2),
                                            Icon(
                                              Icons.chevron_right_rounded,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      onTap: () =>
                                          showEntryComposerSheet(context, ref),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isOled
                                              ? const Color(0xFF2C2C30)
                                              : Colors.white
                                                  .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.add_rounded,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                            SizedBox(width: 3),
                                            Text(
                                              'Log',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                DailySpendGaugeChart(
                                  spentTodayMinor: spentTodayMinor,
                                  dailyLimitMinor: limitMinor,
                                  currency: spec,
                                  onDarkHero: true,
                                  onEditLimit: () =>
                                      _editDailyLimit(context, ref, prefs, spec),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isOled
                                        ? const Color(0xFF141416)
                                        : Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(16),
                                    border: isOled
                                        ? null
                                        : Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.12),
                                          ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: _HeroStat(
                                          label: remainingMinor >= 0
                                              ? 'Left Today'
                                              : 'Over Limit',
                                          value: formatMinor(
                                            remainingMinor.abs(),
                                            spec,
                                          ),
                                          valueColor: remainingMinor >= 0
                                              ? const Color(0xFF4ADE80)
                                              : const Color(0xFFF87171),
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 28,
                                        color: Colors.white.withValues(
                                          alpha: isOled ? 0.08 : 0.14,
                                        ),
                                      ),
                                      Expanded(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => _editDailyLimit(
                                            context,
                                            ref,
                                            prefs,
                                            spec,
                                          ),
                                          child: _HeroStat(
                                            label: 'Daily Limit',
                                            value: formatMinor(limitMinor, spec),
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 28,
                                        color: Colors.white.withValues(
                                          alpha: isOled ? 0.08 : 0.14,
                                        ),
                                      ),
                                      Expanded(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  const CompactWeeklyReportScreen(),
                                            ),
                                          ),
                                          child: _HeroStat(
                                            label: '7-Day Avg',
                                            value: formatMinor(weekAvg, spec),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if ((todaySpend?.cashSpendMinor ?? 0) > 0 ||
                                    (todaySpend?.eWalletSpendMinor ?? 0) > 0 ||
                                    (todaySpend?.bankSpendMinor ?? 0) > 0 ||
                                    (todaySpend?.creditSpendMinor ?? 0) >
                                        0) ...[
                                  const SizedBox(height: 8),
                                  HyperDailyCompanionStrip(
                                    cashSpendLabel:
                                        (todaySpend?.cashSpendMinor ?? 0) > 0
                                            ? 'Cash: ${formatMinor(todaySpend!.cashSpendMinor, spec)}'
                                            : null,
                                    eWalletSpendLabel:
                                        (todaySpend?.eWalletSpendMinor ?? 0) > 0
                                            ? 'E-Wallet: ${formatMinor(todaySpend!.eWalletSpendMinor, spec)}'
                                            : null,
                                    bankSpendLabel:
                                        (todaySpend?.bankSpendMinor ?? 0) > 0
                                            ? 'Bank: ${formatMinor(todaySpend!.bankSpendMinor, spec)}'
                                            : null,
                                    creditSpendLabel:
                                        (todaySpend?.creditSpendMinor ?? 0) > 0
                                            ? 'Credit: ${formatMinor(todaySpend!.creditSpendMinor, spec)}'
                                            : null,
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const CompactCreditActivityScreen(),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),

                        // Slide 1: Spending by Category Donut (Daily vs Actual toggle)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                            decoration: heroCardDecoration(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'SPENDING BY CATEGORY',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          color: Colors.white
                                              .withValues(alpha: 0.70),
                                          letterSpacing: 0.9,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isOled
                                            ? const Color(0xFF141416)
                                            : Colors.white
                                                .withValues(alpha: 0.10),
                                        borderRadius: BorderRadius.circular(99),
                                        border: isOled
                                            ? null
                                            : Border.all(
                                                color: Colors.white
                                                    .withValues(alpha: 0.14),
                                              ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(99),
                                            onTap: () => _shiftCategoryDay(-1),
                                            child: const Padding(
                                              padding: EdgeInsets.all(4),
                                              child: Icon(
                                                Icons.chevron_left_rounded,
                                                size: 16,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                            ),
                                            child: Text(
                                              selectedDayLabel,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(99),
                                            onTap: isSelectedDayToday
                                                ? null
                                                : () => _shiftCategoryDay(1),
                                            child: Padding(
                                              padding: const EdgeInsets.all(4),
                                              child: Icon(
                                                Icons.chevron_right_rounded,
                                                size: 16,
                                                color: isSelectedDayToday
                                                    ? Colors.white
                                                        .withValues(alpha: 0.28)
                                                    : Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    _HeroCategoryModeToggle(
                                      isActual: _categoryActualSpend,
                                      onChanged: (actual) => setState(
                                        () => _categoryActualSpend = actual,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _categoryActualSpend
                                            ? actualModeSubtitle
                                            : 'Daily budget only',
                                        textAlign: TextAlign.right,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            theme.textTheme.labelSmall?.copyWith(
                                          color: _categoryActualSpend &&
                                                  actualHasExtras
                                              ? const Color(0xFFFDE68A)
                                              : Colors.white
                                                  .withValues(alpha: 0.62),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: dayCategoryItems.isEmpty
                                      ? Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            CategoryDonutChart(
                                              categories: const [],
                                              centerAmountLabel:
                                                  formatMinor(0, spec),
                                              centerSubtitle: isSelectedDayToday
                                                  ? 'Today'
                                                  : dayShortLabel,
                                              size: 120,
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
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              _categoryActualSpend
                                                  ? 'All expenses & unpaid same-day splits appear here.'
                                                  : 'Switch to Actual to include excluded bills & splits.',
                                              textAlign: TextAlign.center,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: Colors.white
                                                    .withValues(alpha: 0.65),
                                              ),
                                            ),
                                          ],
                                        )
                                      : Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            CategoryDonutChart(
                                              categories: [
                                                for (final d
                                                    in dayCategoryItems)
                                                  d.item,
                                              ],
                                              centerAmountLabel: formatMinor(
                                                selectedDayTotalMinor,
                                                spec,
                                              ),
                                              centerSubtitle: isSelectedDayToday
                                                  ? 'Today'
                                                  : dayShortLabel,
                                              size: 142,
                                              onDarkHero: true,
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: ListView.separated(
                                                primary: false,
                                                padding: EdgeInsets.zero,
                                                itemCount:
                                                    dayCategoryItems.length,
                                                separatorBuilder: (_, _) =>
                                                    Divider(
                                                  height: 1,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.10),
                                                ),
                                                itemBuilder: (context, i) {
                                                  final entry =
                                                      dayCategoryItems[i];
                                                  return InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      8,
                                                    ),
                                                    onTap: () => Navigator.of(
                                                      context,
                                                    ).push(
                                                      MaterialPageRoute<void>(
                                                        builder: (_) =>
                                                            CompactActivitiesScreen(
                                                          initialAccountUuid:
                                                              entry.uuid,
                                                        ),
                                                      ),
                                                    ),
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        vertical: 8,
                                                        horizontal: 2,
                                                      ),
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Row(
                                                            children: [
                                                              Container(
                                                                width: 9,
                                                                height: 9,
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: entry
                                                                      .item
                                                                      .color,
                                                                  shape: BoxShape
                                                                      .circle,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                width: 7,
                                                              ),
                                                              Expanded(
                                                                child: Text(
                                                                  entry.item
                                                                      .label,
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style: theme
                                                                      .textTheme
                                                                      .labelMedium
                                                                      ?.copyWith(
                                                                    color: Colors
                                                                        .white,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                          const SizedBox(
                                                            height: 2,
                                                          ),
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                              left: 16,
                                                            ),
                                                            child: Row(
                                                              children: [
                                                                Text(
                                                                  formatMinor(
                                                                    entry.item
                                                                        .amountMinor,
                                                                    spec,
                                                                  ),
                                                                  style: theme
                                                                      .textTheme
                                                                      .labelSmall
                                                                      ?.copyWith(
                                                                    color: Colors
                                                                        .white
                                                                        .withValues(
                                                                      alpha:
                                                                          0.90,
                                                                    ),
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w800,
                                                                    fontFeatures:
                                                                        const [
                                                                      FontFeature
                                                                          .tabularFigures(),
                                                                    ],
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 6,
                                                                ),
                                                                Text(
                                                                  '${(entry.item.shareFraction * 100).round()}%',
                                                                  style: theme
                                                                      .textTheme
                                                                      .labelSmall
                                                                      ?.copyWith(
                                                                    color: Colors
                                                                        .white
                                                                        .withValues(
                                                                      alpha:
                                                                          0.55,
                                                                    ),
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    fontFeatures:
                                                                        const [
                                                                      FontFeature
                                                                          .tabularFigures(),
                                                                    ],
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Slide 2: Projection Budgets & Daily 5 AM Check-In
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                            decoration: heroCardDecoration(),
                            child: _HeroProjectionBudgetSlide(
                              suggestion: dailySuggestion,
                              isOled: isOled,
                              onAcceptSuggested: dailySuggestion == null
                                  ? null
                                  : () => _acceptSuggestedDailyLimit(
                                        dailySuggestion,
                                      ),
                              onAdjust: _openDailyBudgetPlanner,
                              onKeepCurrent: dailySuggestion == null
                                  ? null
                                  : () =>
                                      _keepCurrentDailyLimit(dailySuggestion),
                              onOpenForecast: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const CompactGranularForecastScreen(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _HeroPagerChip(
                          label: 'Daily Limit',
                          selected: _heroPage == 0,
                          onTap: () => _goToHeroPage(0),
                        ),
                        _HeroPagerChip(
                          label: 'By Category',
                          selected: _heroPage == 1,
                          onTap: () => _goToHeroPage(1),
                        ),
                        _HeroPagerChip(
                          label: 'Budgets',
                          selected: _heroPage == 2,
                          showAlertDot:
                              dailySuggestion?.needsConfirmation ?? false,
                          onTap: () => _goToHeroPage(2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              16,
              14,
              16,
              HyperTokens.floatingNavClearance,
            ),
            sliver: SliverList.list(
              children: [
                // 2. TRANSACTION CONFIRMATION (captured alerts waiting review)
                if (capabilities.supportsNotificationCapture ||
                    pendingAlerts.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: HyperSectionLabel(
                          pendingAlerts.isNotEmpty
                              ? 'NEEDS CONFIRMATION (${pendingAlerts.length})'
                              : 'TRANSACTION CONFIRMATION',
                        ),
                      ),
                      if (capabilities.supportsNotificationCapture)
                        TextButton.icon(
                          onPressed: _scanning ? null : _scanStatusBar,
                          icon: _scanning
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.radar_rounded, size: 16),
                          label: const Text('Scan'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                    ],
                  ),
                  if (pendingAlerts.isEmpty)
                    HyperGlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: capabilities.supportsNotificationCapture
                          ? () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const CompactNotificationsScreen(),
                                ),
                              )
                          : null,
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: const Color(0xFF0EA5E9)
                                .withValues(alpha: 0.14),
                            foregroundColor: const Color(0xFF0EA5E9),
                            child: const Icon(
                              Icons.mark_email_read_rounded,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'All alerts confirmed',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Tap Scan or open Alert Settings to check bank alerts.',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    )
                  else
                    HyperGlassCard(
                      tintColor: const Color(0xFF0EA5E9),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          for (var i = 0;
                              i < pendingAlerts.take(3).length;
                              i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _HomePendingAlertTile(
                              event: pendingAlerts[i],
                              currencies: currencies,
                              onConfirm: () => showStagedEventConfirmSheet(
                                context,
                                ref,
                                pendingAlerts[i],
                              ),
                              onIgnore: () async {
                                await notifBridge.ignoreStagedEvent(
                                  pendingAlerts[i].uuid,
                                );
                              },
                            ),
                          ],
                          if (pendingAlerts.length > 3) ...[
                            const Divider(height: 1),
                            ListTile(
                              dense: true,
                              title: Text(
                                'Review all ${pendingAlerts.length} pending alerts',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const CompactNotificationsScreen(),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 18),
                ],

                // 3. WALLETS & CARDS (summary nav banner + horizontal carousel)
                Row(
                  children: [
                    const Expanded(child: HyperSectionLabel('WALLETS')),
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CompactAccountsManageScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Edit'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                _HomeSummaryBanner(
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
                      : formatMinor(liquidTotalMinor, spec),
                  trailingAmountColor: liquidTotalMinor < 0
                      ? const Color(0xFFF59E0B)
                      : null,
                  onTap: () {
                    if (walletCards.isEmpty) {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CompactAccountsManageScreen(),
                        ),
                      );
                    } else {
                      ref
                          .read(compactTabProvider.notifier)
                          .selectTab(CompactTabs.finance);
                    }
                  },
                ),
                if (assetWallets.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _CompactLiquidDistributionCard(
                    distribution: computeLiquidMoneyDistribution(
                      balances: accountBalances,
                      groupById: groupById,
                      currencyCode: spec.code,
                    ),
                    spec: spec,
                  ),
                ],
                if (homeWalletCards.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 116,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: homeWalletCards.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final bal = homeWalletCards[index];
                        final cardSpec = resolveCurrencySpec(
                          currencies,
                          bal.account.currencyCode,
                        );
                        final groupName =
                            groupById[bal.account.accountGroupUuid]?.name ??
                                (bal.account.nature == AccountNature.liability
                                    ? 'Credit Card'
                                    : 'Wallet');
                        return CompactWalletCarouselCard(
                          bal: bal,
                          spec: cardSpec,
                          groupLabel: groupName,
                          onTap: () => showAccountLedgerSheet(
                            context,
                            ref,
                            bal,
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 18),

                // 4. COLLECT & REPAY (summary nav banner + horizontal carousel)
                Row(
                  children: [
                    const Expanded(child: HyperSectionLabel('COLLECT & REPAY')),
                    TextButton(
                      onPressed: () => ref
                          .read(compactTabProvider.notifier)
                          .selectTab(CompactTabs.people),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('People'),
                    ),
                  ],
                ),
                _HomeSummaryBanner(
                  icon: Icons.payments_outlined,
                  color: totalIOwe > totalToCollect
                      ? const Color(0xFFEF4444)
                      : const Color(0xFF10B981),
                  title: 'Collect & Repayment',
                  subtitle: openSettlements.isEmpty
                      ? 'Everyone is all settled'
                      : [
                          if (toCollect.isNotEmpty)
                            '${toCollect.length} to collect',
                          if (toRepay.isNotEmpty)
                            '${toRepay.length} to repay',
                        ].join(' · '),
                  trailingAmount: toCollect.isNotEmpty
                      ? formatMinor(totalToCollect, spec)
                      : (toRepay.isNotEmpty
                          ? formatMinor(totalIOwe, spec)
                          : formatMinor(0, spec)),
                  trailingAmountColor: toCollect.isNotEmpty
                      ? const Color(0xFF10B981)
                      : (toRepay.isNotEmpty
                          ? const Color(0xFFEF4444)
                          : theme.colorScheme.onSurfaceVariant),
                  secondaryTrailingAmount:
                      toCollect.isNotEmpty && toRepay.isNotEmpty
                          ? 'Owe ${formatMinor(totalIOwe, spec)}'
                          : null,
                  secondaryTrailingColor: const Color(0xFFEF4444),
                  onTap: () => ref
                      .read(compactTabProvider.notifier)
                      .selectTab(CompactTabs.people),
                ),
                if (openSettlements.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 164,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: openSettlements.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final bal = openSettlements[index];
                        final personSpec = resolveCurrencySpec(
                          currencies,
                          bal.currencyCode,
                        );
                        return _CollectRepayCarouselCard(
                          bal: bal,
                          spec: personSpec,
                          onTap: () => showPersonArApDetailSheet(
                            context,
                            ref,
                            bal,
                          ),
                          onSettle: () => showSettlementSheet(
                            context,
                            ref,
                            personBalance: bal,
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 18),

                // 5. RECENT ACTIVITY (FOR TODAY, MAX 5 SHOWN)
                Row(
                  children: [
                    const Expanded(child: HyperSectionLabel('TODAY\'S ACTIVITY')),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CompactActivitiesScreen(),
                        ),
                      ),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('View all'),
                    ),
                  ],
                ),
                if (visibleTodayActivity.isEmpty)
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          Icons.today_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'No activity logged today yet.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () => showEntryComposerSheet(context, ref),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Log'),
                        ),
                      ],
                    ),
                  )
                else
                  HyperGlassCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: [
                        for (var i = 0; i < visibleTodayActivity.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          CompactActivityTile(
                            details: visibleTodayActivity[i],
                            currencies: currencies,
                            onTap: () => showEntryDetailSheet(
                              context,
                              ref,
                              visibleTodayActivity[i].entry.uuid,
                              onEditReceipt: visibleTodayActivity[i].entry.kind ==
                                      EntryKind.receipt
                                  ? () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              CompactReceiptDetailScreen(
                                            existingEntryUuid:
                                                visibleTodayActivity[i]
                                                    .entry
                                                    .uuid,
                                          ),
                                        ),
                                      )
                                  : null,
                            ),
                          ),
                        ],
                        if (todayPosted.length > 5) ...[
                          const Divider(height: 1),
                          ListTile(
                            dense: true,
                            title: Text(
                              'See all ${todayPosted.length} activities from today',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const CompactActivitiesScreen(),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editDailyLimit(
    BuildContext context,
    WidgetRef ref,
    AppPreferences prefs,
    CurrencySpec spec,
  ) async {
    final result = await showDialog<
        ({int? limitMinor, DailySpendScope scope, bool openPlanner})>(
      context: context,
      builder: (_) => _DailyLimitDialog(
        initialMinor: prefs.dailySpendLimitMinor,
        initialScope: prefs.dailySpendScope,
        spec: spec,
      ),
    );
    if (result == null) return;
    if (result.openPlanner) {
      if (context.mounted) _openDailyBudgetPlanner();
      return;
    }
    final actions = ref.read(preferencesActionsProvider);
    if (result.limitMinor != null && result.limitMinor! >= 0) {
      await actions.setDailySpendLimit(result.limitMinor!);
    }
    if (result.scope != prefs.dailySpendScope) {
      await actions.setDailySpendScope(result.scope);
    }
  }
}

class _DailyLimitDialog extends StatefulWidget {
  final int initialMinor;
  final DailySpendScope initialScope;
  final CurrencySpec spec;

  const _DailyLimitDialog({
    required this.initialMinor,
    required this.initialScope,
    required this.spec,
  });

  @override
  State<_DailyLimitDialog> createState() => _DailyLimitDialogState();
}

class _DailyLimitDialogState extends State<_DailyLimitDialog> {
  late final TextEditingController _ctrl;
  late DailySpendScope _scope = widget.initialScope;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: editableMajor(widget.initialMinor, widget.spec),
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
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(
              context,
              (limitMinor: null, scope: _scope, openPlanner: true),
            ),
            icon: const Icon(Icons.calendar_view_week_rounded, size: 17),
            label: const Text('Weekday Limits & Reanalyze'),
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
            final minor = parseMinorInput(_ctrl.text, widget.spec);
            Navigator.pop(
              context,
              (limitMinor: minor, scope: _scope, openPlanner: false),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _HeroCategoryModeToggle extends StatelessWidget {
  final bool isActual;
  final ValueChanged<bool> onChanged;

  const _HeroCategoryModeToggle({
    required this.isActual,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isOled = HyperVisualTheme.of(context).isOled;
    Widget pill(String label, bool active, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? (isOled ? const Color(0xFF2E2E32) : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active
                  ? (isOled ? Colors.white : const Color(0xFF0F172A))
                  : Colors.white.withValues(alpha: 0.65),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: isOled
            ? const Color(0xFF141416)
            : Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
        border: isOled
            ? null
            : Border.all(color: Colors.white.withValues(alpha: 0.14)),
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

class _HomePendingAlertTile extends StatelessWidget {
  final StagedEvent event;
  final List<CurrencyRecord> currencies;
  final VoidCallback onConfirm;
  final VoidCallback onIgnore;

  const _HomePendingAlertTile({
    required this.event,
    required this.currencies,
    required this.onConfirm,
    required this.onIgnore,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ccy = event.parsedCurrency ?? 'PHP';
    final spec = resolveCurrencySpec(currencies, ccy);
    final amountText = event.parsedAmountMinor != null
        ? Money(event.parsedAmountMinor!, spec.code).format(spec)
        : '—';

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  event.rawTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                amountText,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            event.rawBody,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onIgnore,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Ignore'),
              ),
              const SizedBox(width: 6),
              FilledButton.tonal(
                onPressed: onConfirm,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Confirm'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HomeSummaryBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? trailingAmount;
  final Color? trailingAmountColor;
  final String? secondaryTrailingAmount;
  final Color? secondaryTrailingColor;
  final VoidCallback onTap;

  const _HomeSummaryBanner({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingAmount,
    this.trailingAmountColor,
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
          const SizedBox(width: 10),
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
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  trailingAmount!,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: trailingAmountColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (secondaryTrailingAmount != null)
                  Text(
                    secondaryTrailingAmount!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                      color: secondaryTrailingColor ??
                          theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(width: 4),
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

class _CollectRepayCarouselCard extends StatelessWidget {
  final PersonBalance bal;
  final CurrencySpec spec;
  final VoidCallback onTap;
  final VoidCallback onSettle;

  const _CollectRepayCarouselCard({
    required this.bal,
    required this.spec,
    required this.onTap,
    required this.onSettle,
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
    final isNetted = bal.receivableMinor > 0 && bal.payableMinor > 0;
    final subtitleText = isNetted
        ? (isCollect ? 'Net receivable' : 'Net payable')
        : (isCollect ? 'Owes you' : 'You owe');

    return SizedBox(
      width: 196,
      child: HyperGlassCard(
        padding: const EdgeInsets.all(13),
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
                      formatMinor(bal.netMinor.abs(), spec),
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
            Material(
              color: accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onSettle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _HeroStat({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.68),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: valueColor ?? Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactLiquidDistributionCard extends StatelessWidget {
  final LiquidMoneyDistribution distribution;
  final CurrencySpec spec;

  const _CompactLiquidDistributionCard({
    required this.distribution,
    required this.spec,
  });

  static const _cashColor = Color(0xFF10B981);
  static const _eWalletColor = Color(0xFF0EA5E9);
  static const _bankColor = Color(0xFF6366F1);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasPositive = distribution.positiveTotalMinor > 0;
    final segments = [
      (
        label: 'Cash',
        minor: distribution.cashMinor,
        share: distribution.cashShare,
        color: _cashColor,
      ),
      (
        label: 'E-Wallet',
        minor: distribution.eWalletMinor,
        share: distribution.eWalletShare,
        color: _eWalletColor,
      ),
      (
        label: 'Bank',
        minor: distribution.bankMinor,
        share: distribution.bankShare,
        color: _bankColor,
      ),
    ];

    return HyperGlassCard(
      borderRadius: HyperTokens.compactRadius,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 7,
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
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < segments.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: segments[i].color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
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
                          const SizedBox(width: 4),
                          Text(
                            '${(segments[i].share * 100).round()}%',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: segments[i].color,
                              fontWeight: FontWeight.w800,
                              fontSize: 10,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatMinor(segments[i].minor, spec),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: segments[i].minor < 0
                                ? const Color(0xFFF59E0B)
                                : null,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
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

class _HeroPagerChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool showAlertDot;
  final VoidCallback onTap;

  const _HeroPagerChip({
    required this.label,
    required this.selected,
    this.showAlertDot = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final bgColor = selected
        ? theme.colorScheme.primary
        : (visual.isOled
            ? visual.cardFill
            : theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.65,
              ));
    final fgColor = selected
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: selected ? 14 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: showAlertDot && !selected
                      ? const Color(0xFFF59E0B)
                      : fgColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: fgColor,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroProjectionBudgetSlide extends StatelessWidget {
  final DailyBudgetSuggestion? suggestion;
  final bool isOled;
  final VoidCallback? onAcceptSuggested;
  final VoidCallback onAdjust;
  final VoidCallback? onKeepCurrent;
  final VoidCallback onOpenForecast;

  const _HeroProjectionBudgetSlide({
    required this.suggestion,
    required this.isOled,
    required this.onAcceptSuggested,
    required this.onAdjust,
    required this.onKeepCurrent,
    required this.onOpenForecast,
  });

  static String _formatResetHour(int hour) {
    final h = hour.clamp(0, 23);
    if (h == 0) return '12 AM';
    if (h == 12) return '12 PM';
    return h < 12 ? '$h AM' : '${h - 12} PM';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = suggestion;
    final pillBg =
        isOled ? const Color(0xFF2C2C30) : Colors.white.withValues(alpha: 0.14);
    final cellBg =
        isOled ? const Color(0xFF1A1A1E) : Colors.white.withValues(alpha: 0.08);
    final cellBorder = Colors.white.withValues(alpha: 0.12);

    if (s == null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.auto_awesome_rounded,
            color: Colors.white.withValues(alpha: 0.65),
            size: 28,
          ),
          const SizedBox(height: 8),
          Text(
            'Loading projection budgets…',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.80),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
    }

    final spec = s.currencySpec;
    final resetLabel = _formatResetHour(s.resetHour);
    final actualAccent = s.hasApprovedLimitForToday
        ? const Color(0xFF34D399)
        : const Color(0xFF60A5FA);

    Widget varTile({
      required String label,
      required String value,
      required String sub,
      Color? highlight,
    }) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: highlight != null
                ? highlight.withValues(alpha: 0.16)
                : cellBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: highlight != null
                  ? highlight.withValues(alpha: 0.45)
                  : cellBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: highlight ?? Colors.white.withValues(alpha: 0.68),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.60),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget periodTile(ProjectionPeriodBudget period) {
      final frac = period.usedFraction.clamp(0.0, 1.0);
      final barColor = period.isOverBudget
          ? const Color(0xFFF87171)
          : (frac >= 0.85
              ? const Color(0xFFFBBF24)
              : const Color(0xFF34D399));
      final remText = period.remainingMinor >= 0
          ? '${CashFlowForecastTheme.formatCompact(period.remainingMinor, spec)} left'
          : '${CashFlowForecastTheme.formatCompact(-period.remainingMinor, spec)} over';

      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: cellBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: cellBorder),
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
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    remText,
                    style: TextStyle(
                      color: barColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${CashFlowForecastTheme.formatCompact(period.spentMinor, spec)} / ${CashFlowForecastTheme.formatCompact(period.budgetMinor, spec)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: frac,
                  minHeight: 4,
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  valueColor: AlwaysStoppedAnimation<Color>(barColor),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              s.needsConfirmation
                  ? Icons.auto_awesome_rounded
                  : (s.isBeforeResetCutoff
                      ? Icons.nights_stay_rounded
                      : Icons.check_circle_rounded),
              size: 14,
              color: s.needsConfirmation
                  ? const Color(0xFFFBBF24)
                  : (s.isBeforeResetCutoff
                      ? const Color(0xFF93C5FD)
                      : const Color(0xFF34D399)),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                s.needsConfirmation
                    ? 'DAILY $resetLabel CHECK-IN'
                    : 'PROJECTION BUDGETS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.74),
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onOpenForecast,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Forecast',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onAdjust,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text(
                  'Edit',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            varTile(
              label: '1. User Limit',
              value: CashFlowForecastTheme.formatCompact(
                s.userLimitTodayMinor,
                spec,
              ),
              sub: 'Baseline',
            ),
            const SizedBox(width: 6),
            varTile(
              label: '2. Suggested',
              value: CashFlowForecastTheme.formatCompact(
                s.suggestedTodayLimitMinor,
                spec,
              ),
              sub: s.isSilentDay ? 'Silent day' : 'Projection',
            ),
            const SizedBox(width: 6),
            varTile(
              label: '3. Actual Today',
              value: CashFlowForecastTheme.formatCompact(
                s.actualTodayLimitMinor,
                spec,
              ),
              sub: s.hasApprovedLimitForToday ? 'Approved' : 'User Limit',
              highlight: actualAccent,
            ),
          ],
        ),
        Row(
          children: [
            periodTile(s.weeklyBudget),
            const SizedBox(width: 8),
            periodTile(s.monthlyBudget),
          ],
        ),
        if (s.needsConfirmation)
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                  ),
                  onPressed: onAcceptSuggested,
                  child: Text(
                    s.isSilentDay
                        ? 'Approve ${spec.symbol}0'
                        : 'Approve ${CashFlowForecastTheme.formatCompact(s.suggestedTodayLimitMinor, spec)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.28),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 34),
                  ),
                  onPressed: onAdjust,
                  child: const Text(
                    'Adjust',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: Colors.white.withValues(alpha: 0.85),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 34),
                ),
                onPressed: onKeepCurrent,
                child: Text(
                  'Use ${CashFlowForecastTheme.formatCompact(s.userLimitTodayMinor, spec)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          )
        else
          Row(
            children: [
              Expanded(
                child: Text(
                  s.isBeforeResetCutoff
                      ? 'OT window · next check-in at $resetLabel'
                      : 'Confirmed for today · resets $resetLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onAdjust,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3B82F6).withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: const Color(0xFF60A5FA).withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.refresh_rounded,
                        size: 13,
                        color: Color(0xFF93C5FD),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Edit / Reanalyze',
                        style: TextStyle(
                          color: Color(0xFFBFDBFE),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
