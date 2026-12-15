// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/wide_entry_dialogs.dart';
import '../shared/wide_helpers.dart';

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

/// Wide (`>= 840dp`) Home Dashboard matching the focused daily loop:
/// 1. **Daily Spending** & **Spending by Category** (with Daily / Actual toggle)
/// 2. **Wallets & Cards** horizontal carousel
/// 3. **Collect & Repay** horizontal carousel (receivables & payables)
/// 4. **Transaction Confirmation** & **Today's Activity** (max 5 shown)
class WideDashboardView extends ConsumerStatefulWidget {
  final ValueChanged<int>? onNavigateIndex;
  const WideDashboardView({super.key, this.onNavigateIndex});

  @override
  ConsumerState<WideDashboardView> createState() => _WideDashboardViewState();
}

class _WideDashboardViewState extends ConsumerState<WideDashboardView> {
  late DateTime _lastKnownToday = _dateOnly(DateTime.now());
  late DateTime _categoryDay = _lastKnownToday;
  bool _categoryActualSpend = false;

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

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
    final todayIso = formatIsoDate(now);
    final sevenDaysStart = formatIsoDate(now.subtract(const Duration(days: 6)));

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final capabilities = ref.watch(platformCapabilitiesProvider);

    final todaySpend = ref
        .watch(
          dailySpendProvider(DateRange(startDate: todayIso, endDate: todayIso)),
        )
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
    final peopleBalances =
        ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final selectedDayIso = formatIsoDate(_categoryDay);
    final isSelectedDayToday = _categoryDay == todayDate;

    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final selfPersonUuid = people.where((p) => p.isSelf).firstOrNull?.uuid;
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

    final spentTodayMinor = todaySpend?.totalMinor ?? 0;
    final limitMinor = prefs.dailySpendLimitMinor;
    final remainingMinor = limitMinor - spentTodayMinor;
    final weekTotal =
        weekSpend?.byDateMinor.values.fold<int>(0, (s, v) => s + v) ?? 0;
    final weekAvg = (weekTotal / 7).round();

    // Spending per category for `_categoryDay` — Daily (budget-filtered) vs Actual (unfiltered)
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

    final todayPosted = todayFeedRaw
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null,
        )
        .toList();
    final visibleToday = todayPosted.take(5).toList();
    final notifBridge = ref.read(notificationCaptureBridgeProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
                      'Daily spending, pending confirmations, items to collect & today\'s activity',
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
                  FilledButton.tonalIcon(
                    onPressed: () => widget.onNavigateIndex?.call(2),
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    label: const Text('Transactions'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Row 1: Both Graphs Side-by-Side (Daily Spending Gauge + Spending by Category Donut)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 6,
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(HyperTokens.cardRadius),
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
                          onEditLimit: () =>
                              _editDailyLimit(context, ref, prefs, spec),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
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
                                child: _WideHeroStat(
                                  label: remainingMinor >= 0
                                      ? 'Left Today'
                                      : 'Over Limit',
                                  value: wideFormatMinor(
                                    remainingMinor.abs(),
                                    spec,
                                  ),
                                  color: remainingMinor >= 0
                                      ? const Color(0xFF4ADE80)
                                      : const Color(0xFFF87171),
                                ),
                              ),
                              Expanded(
                                child: _WideHeroStat(
                                  label: 'Daily Limit',
                                  value: wideFormatMinor(limitMinor, spec),
                                ),
                              ),
                              Expanded(
                                child: _WideHeroStat(
                                  label: '7-Day Avg',
                                  value: wideFormatMinor(weekAvg, spec),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 6,
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(HyperTokens.cardRadius),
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
                              onPressed: isSelectedDayToday
                                  ? null
                                  : () => _shiftCategoryDay(1),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _WideCategoryModeToggle(
                              isActual: _categoryActualSpend,
                              onChanged: (actual) => setState(
                                () => _categoryActualSpend = actual,
                              ),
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
                        const SizedBox(height: 10),
                        if (dayCategoryItems.isEmpty)
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CategoryDonutChart(
                                  categories: const [],
                                  centerAmountLabel: wideFormatMinor(0, spec),
                                  centerSubtitle: isSelectedDayToday
                                      ? 'Today'
                                      : dayShortLabel,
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
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                CategoryDonutChart(
                                  categories: dayCategoryItems,
                                  centerAmountLabel: wideFormatMinor(
                                    selectedDayTotalMinor,
                                    spec,
                                  ),
                                  centerSubtitle: isSelectedDayToday
                                      ? 'Today'
                                      : dayShortLabel,
                                  size: 156,
                                  onDarkHero: true,
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      for (var i = 0;
                                          i < dayCategoryItems.take(5).length;
                                          i++) ...[
                                        if (i > 0)
                                          Divider(
                                            height: 1,
                                            color: Colors.white
                                                .withValues(alpha: 0.10),
                                          ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 10,
                                                height: 10,
                                                decoration: BoxDecoration(
                                                  color:
                                                      dayCategoryItems[i].color,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  dayCategoryItems[i].label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '${(dayCategoryItems[i].shareFraction * 100).round()}%',
                                                style: theme
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.62),
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: const [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                wideFormatMinor(
                                                  dayCategoryItems[i]
                                                      .amountMinor,
                                                  spec,
                                                ),
                                                style: theme
                                                    .textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                  fontFeatures: const [
                                                    FontFeature
                                                        .tabularFigures(),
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
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Row 2: Wallets & Cards Carousel
          Row(
            children: [
              const Expanded(child: HyperSectionLabel('WALLETS')),
              TextButton.icon(
                onPressed: () => widget.onNavigateIndex?.call(1),
                icon: const Icon(Icons.account_balance_wallet_rounded, size: 16),
                label: const Text('Open Finance'),
              ),
            ],
          ),
          _WideHomeSummaryBanner(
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
            trailingColor:
                liquidTotalMinor < 0 ? const Color(0xFFF59E0B) : null,
            onTap: () => widget.onNavigateIndex?.call(1),
          ),
          if (walletCards.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 164,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: walletCards.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final bal = walletCards[index];
                  final cardSpec = wideResolveCurrency(
                    currencies,
                    bal.account.currencyCode,
                  );
                  final groupName =
                      groupById[bal.account.accountGroupUuid]?.name ??
                          (bal.account.nature == AccountNature.liability
                              ? 'Credit Card'
                              : 'Wallet');
                  return _WideWalletCarouselCard(
                    bal: bal,
                    spec: cardSpec,
                    groupLabel: groupName,
                    onTap: () => widget.onNavigateIndex?.call(1),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 18),

          // Row 3: Collect & Repay Carousel
          Row(
            children: [
              const Expanded(child: HyperSectionLabel('COLLECT & REPAY')),
              TextButton(
                onPressed: () => widget.onNavigateIndex?.call(3),
                child: const Text('Open People'),
              ),
            ],
          ),
          _WideHomeSummaryBanner(
            icon: Icons.payments_outlined,
            color: totalIOwe > totalToCollect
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
            onTap: () => widget.onNavigateIndex?.call(3),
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
                  return _WideCollectRepayCarouselCard(
                    bal: bal,
                    spec: wideResolveCurrency(currencies, bal.currencyCode),
                    onTap: () => widget.onNavigateIndex?.call(3),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 18),

          // Row 3: Transaction Confirmation + Today's Activity (max 5)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (capabilities.supportsNotificationCapture ||
                  pendingAlerts.isNotEmpty) ...[
                Expanded(
                  flex: 5,
                  child: HyperGlassCard(
                    tintColor: const Color(0xFF0EA5E9),
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                          for (final ev in pendingAlerts.take(5))
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                ev.rawTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                ev.rawBody,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: TextButton(
                                onPressed: () =>
                                    notifBridge.ignoreStagedEvent(ev.uuid),
                                child: const Text('Ignore'),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
              ],
              Expanded(
                flex: 7,
                child: HyperGlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'TODAY\'S ACTIVITY (MAX 5)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => widget.onNavigateIndex?.call(1),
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
                                onTap: () => showWideEntryDetailDialog(
                                  context,
                                  ref,
                                  e.uuid,
                                ),
                                leading: CircleAvatar(
                                  backgroundColor:
                                      color.withValues(alpha: 0.16),
                                  foregroundColor: color,
                                  child: Icon(
                                    wideEntryIcon(e.kind),
                                    size: 18,
                                  ),
                                ),
                                title: Text(
                                  e.memo ??
                                      item.merchantName ??
                                      wideEntryLabel(e.kind),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(wideEntryLabel(e.kind)),
                                trailing: Text(
                                  wideFormatMinor(
                                    item.totalDebitMinor,
                                    itemSpec,
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                    ],
                  ),
                ),
              ),
            ],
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
    final minor = await showDialog<int>(
      context: context,
      builder: (_) => _WideDailyLimitDialog(
        initialMinor: prefs.dailySpendLimitMinor,
        spec: spec,
      ),
    );
    if (minor != null && minor > 0) {
      await ref
          .read(appPreferencesRepositoryProvider)
          .update((p) => p.copyWith(dailySpendLimitMinor: minor));
    }
  }
}

class _WideDailyLimitDialog extends StatefulWidget {
  final int initialMinor;
  final CurrencySpec spec;

  const _WideDailyLimitDialog({
    required this.initialMinor,
    required this.spec,
  });

  @override
  State<_WideDailyLimitDialog> createState() => _WideDailyLimitDialogState();
}

class _WideDailyLimitDialogState extends State<_WideDailyLimitDialog> {
  late final TextEditingController _ctrl;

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
    return AlertDialog(
      title: const Text('Daily Spend Limit'),
      content: TextField(
        controller: _ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Daily Limit (${widget.spec.code})',
          prefixText: '${widget.spec.symbol} ',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final minor = wideParseMinor(_ctrl.text, widget.spec);
            Navigator.pop(context, minor);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _WideCategoryModeToggle extends StatelessWidget {
  final bool isActual;
  final ValueChanged<bool> onChanged;

  const _WideCategoryModeToggle({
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

class _WideHomeSummaryBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? trailingAmount;
  final Color? trailingColor;
  final String? secondaryTrailingAmount;
  final Color? secondaryTrailingColor;
  final VoidCallback onTap;

  const _WideHomeSummaryBanner({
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

class _WideWalletCarouselCard extends StatelessWidget {
  final AccountBalance bal;
  final CurrencySpec spec;
  final String groupLabel;
  final VoidCallback onTap;

  const _WideWalletCarouselCard({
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

class _WideCollectRepayCarouselCard extends StatelessWidget {
  final PersonBalance bal;
  final CurrencySpec spec;
  final VoidCallback onTap;

  const _WideCollectRepayCarouselCard({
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
    final isNetted = bal.receivableMinor > 0 && bal.payableMinor > 0;
    final subtitleText = isNetted
        ? (isCollect ? 'Net receivable' : 'Net payable')
        : (isCollect ? 'Owes you' : 'You owe');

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

class _WideHeroStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _WideHeroStat({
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
