// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/compact_ledger_view.dart';
import '../ledger/entry_composer_sheet.dart';
import '../ledger/entry_detail_sheet.dart';
import '../manage/compact_notifications_screen.dart';
import '../navigation.dart';
import '../people/compact_people_view.dart';
import '../receipts/compact_receipts_view.dart';
import '../shared/ui_helpers.dart';

/// Compact Home Dashboard (Tab 0):
/// Focused strictly on today's operational loop:
/// 1. **Daily Spending** (today's spending gauge + daily limit / left today / 7-day avg)
/// 2. **Transaction Confirmation** (captured bank/e-wallet alerts waiting for review)
/// 3. **Items to Collect** (friends who currently owe you money)
/// 4. **Recent Activity** (today only, max 5 shown, with link to full Activities)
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
  late DateTime _categoryDay = _dateOnly(DateTime.now());

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  void _shiftCategoryDay(int delta) {
    final today = _dateOnly(DateTime.now());
    final next = _categoryDay.add(Duration(days: delta));
    if (next.isAfter(today)) return;
    setState(() => _categoryDay = next);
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
    final now = DateTime.now();
    final todayIso = formatIsoDate(now);
    final sevenDaysStart = formatIsoDate(now.subtract(const Duration(days: 6)));

    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);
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
    final todayDate = _dateOnly(now);
    final selectedDayIso = formatIsoDate(_categoryDay);
    final isSelectedDayToday = _categoryDay == todayDate;

    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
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

    // Daily spending derived stats
    final spentTodayMinor = todaySpend?.totalMinor ?? 0;
    final limitMinor = prefs.dailySpendLimitMinor;
    final remainingMinor = limitMinor - spentTodayMinor;
    final weekTotal = weekSpend?.byDateMinor.values.fold<int>(0, (s, v) => s + v) ?? 0;
    final weekAvg = (weekTotal / 7).round();

    // Spending per category for `_categoryDay`
    final accById = {for (final a in accounts) a.uuid: a};
    final daySpendByCatUuid = <String, int>{};
    for (final e in selectedDayFeedRaw) {
      if (e.entry.status != EntryStatus.posted ||
          e.entry.reversedEntryUuid != null) {
        continue;
      }
      for (final p in e.postings) {
        if (p.currencyCode != spec.code) continue;
        final acc = accById[p.accountUuid];
        if (acc == null) continue;
        if (acc.nature == AccountNature.expense &&
            acc.taxTag == TaxTag.none &&
            acc.code != SystemAccountCodes.roundingVariance) {
          final exp = p.debitMinor - p.creditMinor;
          if (exp > 0) {
            daySpendByCatUuid[acc.uuid] =
                (daySpendByCatUuid[acc.uuid] ?? 0) + exp;
          }
        }
      }
    }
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

    // Items to collect (friends who owe me money, sorted highest first)
    final toCollect = peopleBalances
        .where((b) => b.netMinor > 0)
        .toList()
      ..sort((a, b) => b.netMinor.compareTo(a.netMinor));
    final totalToCollect =
        toCollect.fold<int>(0, (s, b) => s + b.netMinor);
    final totalIOwe = peopleBalances
        .where((b) => b.netMinor < 0)
        .fold<int>(0, (s, b) => s + (-b.netMinor));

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
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              16,
              4,
              16,
              HyperTokens.floatingNavClearance,
            ),
            sliver: SliverList.list(
              children: [
                // 1. DAILY SPENDING HERO
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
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
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'DAILY SPENDING',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.70),
                                letterSpacing: 0.9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => showEntryComposerSheet(context, ref),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(99),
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
                      const SizedBox(height: 8),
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
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _HeroStat(
                                label: remainingMinor >= 0
                                    ? 'Left Today'
                                    : 'Over Limit',
                                value: formatMinor(remainingMinor.abs(), spec),
                                valueColor: remainingMinor >= 0
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFFF87171),
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 28,
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                            Expanded(
                              child: _HeroStat(
                                label: 'Daily Limit',
                                value: formatMinor(limitMinor, spec),
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 28,
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                            Expanded(
                              child: _HeroStat(
                                label: '7-Day Avg',
                                value: formatMinor(weekAvg, spec),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 2. DAILY SPENDING BY CATEGORY (for selected day, defaults to Today)
                Row(
                  children: [
                    const Expanded(
                      child: HyperSectionLabel('SPENDING BY CATEGORY'),
                    ),
                    Text(
                      formatMinor(selectedDayTotalMinor, spec),
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                HyperGlassCard(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Previous day',
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                            ),
                            onPressed: () => _shiftCategoryDay(-1),
                          ),
                          Expanded(
                            child: Text(
                              selectedDayLabel,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Next day',
                            icon: const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                            ),
                            onPressed: isSelectedDayToday
                                ? null
                                : () => _shiftCategoryDay(1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (dayCategoryItems.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Column(
                            children: [
                              Icon(
                                Icons.pie_chart_outline_rounded,
                                size: 34,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                isSelectedDayToday
                                    ? 'No spending logged today yet'
                                    : 'No spending logged on $dayShortLabel',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Expenses you log on this day will appear here by category.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        Center(
                          child: CategoryDonutChart(
                            categories: [
                              for (final d in dayCategoryItems) d.item,
                            ],
                            centerAmountLabel:
                                formatMinor(selectedDayTotalMinor, spec),
                            centerSubtitle:
                                isSelectedDayToday ? 'Today' : dayShortLabel,
                            size: 164,
                          ),
                        ),
                        const SizedBox(height: 16),
                        for (var i = 0; i < dayCategoryItems.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CompactActivitiesScreen(
                                  initialAccountUuid: dayCategoryItems[i].uuid,
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 10,
                                horizontal: 4,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: dayCategoryItems[i].item.color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      dayCategoryItems[i].item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${(dayCategoryItems[i].item.shareFraction * 100).round()}%',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    formatMinor(
                                      dayCategoryItems[i].item.amountMinor,
                                      spec,
                                    ),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 3. TRANSACTION CONFIRMATION (captured alerts waiting review)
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

                // 3. ITEMS TO COLLECT (friends who owe me money)
                Row(
                  children: [
                    const Expanded(child: HyperSectionLabel('ITEMS TO COLLECT')),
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
                HyperGlassCard(
                  tintColor: const Color(0xFF10B981),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: const Color(0xFF10B981)
                                  .withValues(alpha: 0.16),
                              foregroundColor: const Color(0xFF10B981),
                              child: const Icon(
                                Icons.payments_outlined,
                                size: 19,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Total to Collect',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    toCollect.isEmpty
                                        ? 'Everyone is all settled'
                                        : '${toCollect.length} ${toCollect.length == 1 ? 'person owes' : 'people owe'} you',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              formatMinor(totalToCollect, spec),
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: totalToCollect > 0
                                    ? const Color(0xFF10B981)
                                    : theme.colorScheme.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (toCollect.isNotEmpty) ...[
                        const Divider(height: 1),
                        for (var i = 0; i < toCollect.take(5).length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _HomeCollectRow(
                            bal: toCollect[i],
                            spec: resolveCurrencySpec(
                              currencies,
                              toCollect[i].currencyCode,
                            ),
                            onTap: () => showPersonArApDetailSheet(
                              context,
                              ref,
                              toCollect[i],
                            ),
                            onCollect: () => showSettlementSheet(
                              context,
                              ref,
                              personBalance: toCollect[i],
                            ),
                          ),
                        ],
                        if (toCollect.length > 5) ...[
                          const Divider(height: 1),
                          ListTile(
                            dense: true,
                            title: Text(
                              '+${toCollect.length - 5} more in People',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onTap: () => ref
                                .read(compactTabProvider.notifier)
                                .selectTab(CompactTabs.people),
                          ),
                        ],
                      ],
                      if (totalIOwe > 0) ...[
                        const Divider(height: 1),
                        InkWell(
                          onTap: () => ref
                              .read(compactTabProvider.notifier)
                              .selectTab(CompactTabs.people),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'You also owe friends',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  formatMinor(totalIOwe, spec),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: const Color(0xFFEF4444),
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 4. RECENT ACTIVITY (FOR TODAY, MAX 5 SHOWN)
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
    final ctrl = TextEditingController(
      text: editableMajor(prefs.dailySpendLimitMinor, spec),
    );
    await showDialog<void>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Daily Spend Limit'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Daily Limit (${spec.code})',
            prefixText: '${spec.symbol} ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final minor = parseMinorInput(ctrl.text, spec);
              if (minor != null && minor > 0) {
                await ref
                    .read(appPreferencesRepositoryProvider)
                    .update((p) => p.copyWith(dailySpendLimitMinor: minor));
              }
              if (dCtx.mounted) Navigator.pop(dCtx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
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

class _HomeCollectRow extends StatelessWidget {
  final PersonBalance bal;
  final CurrencySpec spec;
  final VoidCallback onTap;
  final VoidCallback onCollect;

  const _HomeCollectRow({
    required this.bal,
    required this.spec,
    required this.onTap,
    required this.onCollect,
  });

  @override
  Widget build(BuildContext context) {
    final p = bal.person;
    final avatarColor = colorFromHex(
      p.avatarColor,
      fallback: avatarColorForName(p.name),
    );
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: CircleAvatar(
        radius: 17,
        backgroundColor: avatarColor.withValues(alpha: 0.20),
        foregroundColor: avatarColor,
        child: Text(
          p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
      ),
      title: Text(
        p.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        'Owes me ${formatMinor(bal.netMinor, spec)}',
        style: const TextStyle(
          color: Color(0xFF10B981),
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      trailing: FilledButton.tonal(
        onPressed: onCollect,
        style: FilledButton.styleFrom(
          visualDensity: VisualDensity.compact,
        ),
        child: const Text('Collect'),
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
