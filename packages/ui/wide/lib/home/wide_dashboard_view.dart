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
/// 1. **Daily Spending** (today's gauge + Left Today / Daily Limit / 7-Day Avg)
/// 2. **Spending by Category** (for the selected day, defaulting to Today)
/// 3. **Transaction Confirmation** (captured bank/e-wallet alerts awaiting review)
/// 4. **Items to Collect** (friends who owe you money right now)
/// 5. **Today's Activity** (for the day, max 5 shown)
class WideDashboardView extends ConsumerStatefulWidget {
  final ValueChanged<int>? onNavigateIndex;
  const WideDashboardView({super.key, this.onNavigateIndex});

  @override
  ConsumerState<WideDashboardView> createState() => _WideDashboardViewState();
}

class _WideDashboardViewState extends ConsumerState<WideDashboardView> {
  late DateTime _categoryDay = _dateOnly(DateTime.now());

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
    final now = DateTime.now();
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

    final spentTodayMinor = todaySpend?.totalMinor ?? 0;
    final limitMinor = prefs.dailySpendLimitMinor;
    final remainingMinor = limitMinor - spentTodayMinor;
    final weekTotal =
        weekSpend?.byDateMinor.values.fold<int>(0, (s, v) => s + v) ?? 0;
    final weekAvg = (weekTotal / 7).round();

    // Spending per category for `_categoryDay`
    final accById = {for (final a in accounts) a.uuid: a};
    final daySpendByCat = <String, int>{};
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
            daySpendByCat[acc.uuid] = (daySpendByCat[acc.uuid] ?? 0) + exp;
          }
        }
      }
    }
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
    final totalToCollect = toCollect.fold<int>(0, (s, b) => s + b.netMinor);
    final totalIOwe = peopleBalances
        .where((b) => b.netMinor < 0)
        .fold<int>(0, (s, b) => s + (-b.netMinor));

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

          // Row 1: Daily Spending Hero + Items to Collect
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
                  child: HyperGlassCard(
                    tintColor: const Color(0xFF10B981),
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'ITEMS TO COLLECT',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => widget.onNavigateIndex?.call(3),
                              child: const Text('Open People'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                toCollect.isEmpty
                                    ? 'Everyone is all settled'
                                    : '${toCollect.length} ${toCollect.length == 1 ? 'person owes' : 'people owe'} you',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              wideFormatMinor(totalToCollect, spec),
                              style: theme.textTheme.headlineSmall?.copyWith(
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
                        const Divider(height: 18),
                        if (toCollect.isEmpty)
                          Expanded(
                            child: Center(
                              child: Text(
                                'Nothing to collect right now.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                        else
                          for (final b in toCollect.take(5))
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              onTap: () => widget.onNavigateIndex?.call(3),
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor: colorFromHex(
                                  b.person.avatarColor,
                                  fallback: avatarColorForName(b.person.name),
                                ).withValues(alpha: 0.2),
                                child: Text(
                                  b.person.name.isEmpty
                                      ? '?'
                                      : b.person.name[0].toUpperCase(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              title: Text(
                                b.person.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              trailing: Text(
                                wideFormatMinor(
                                  b.netMinor,
                                  wideResolveCurrency(
                                    currencies,
                                    b.currencyCode,
                                  ),
                                ),
                                style: const TextStyle(
                                  color: Color(0xFF10B981),
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                        if (totalIOwe > 0) ...[
                          const Divider(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'You also owe friends',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                wideFormatMinor(totalIOwe, spec),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: const Color(0xFFEF4444),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Row 2: Daily Spending by Category (for selected day, defaults to Today)
          HyperGlassCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'SPENDING BY CATEGORY',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Previous day',
                      icon: const Icon(Icons.chevron_left_rounded, size: 20),
                      onPressed: () => _shiftCategoryDay(-1),
                    ),
                    Text(
                      selectedDayLabel,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Next day',
                      icon: const Icon(Icons.chevron_right_rounded, size: 20),
                      onPressed: isSelectedDayToday
                          ? null
                          : () => _shiftCategoryDay(1),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      wideFormatMinor(selectedDayTotalMinor, spec),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (dayCategoryItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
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
                        centerSubtitle:
                            isSelectedDayToday ? 'Today' : dayShortLabel,
                        size: 164,
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          children: [
                            for (var i = 0;
                                i < dayCategoryItems.length;
                                i++) ...[
                              if (i > 0) const Divider(height: 1),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 11,
                                      height: 11,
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
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${(dayCategoryItems[i].shareFraction * 100).round()}%',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      wideFormatMinor(
                                        dayCategoryItems[i].amountMinor,
                                        spec,
                                      ),
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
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
          ),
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
    final ctrl = TextEditingController(
      text: wideEditableMajor(prefs.dailySpendLimitMinor, spec),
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
              final minor = wideParseMinor(ctrl.text, spec);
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
