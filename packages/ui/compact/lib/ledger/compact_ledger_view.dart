// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../manage/manage_sections.dart';
import '../receipts/compact_receipts_view.dart';
import '../schedules/compact_schedules_view.dart';
import '../shared/ui_helpers.dart';
import 'entry_composer_sheet.dart';
import 'entry_detail_sheet.dart';

const List<Color> _categoryPalette = [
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

/// Compact Finance Tab (Tab 1):
/// - Top **Month Selector** driving **My Spending** and **Spending by Category**.
/// - **My Spending** summary (Month total, Today badge, Daily Avg, Income, Net).
/// - **Wallets & Cards** horizontal overview (management lives on
///   [CompactAccountsManageScreen]).
/// - **Bills** navigation shortcut ([CompactSchedulesScreen]).
/// - **Spending by Category** interactive donut graph.
class CompactFinanceView extends ConsumerStatefulWidget {
  const CompactFinanceView({super.key});

  @override
  ConsumerState<CompactFinanceView> createState() => _CompactFinanceViewState();
}

class _CompactFinanceViewState extends ConsumerState<CompactFinanceView> {
  late DateTime _selectedMonth =
      DateTime(DateTime.now().year, DateTime.now().month);

  void _shiftMonth(int delta) {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final todayIso = formatIsoDate(now);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final groups = ref.watch(accountGroupsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);

    final monthStart = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
    final monthEnd =
        DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0);
    final monthFeed = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(
                  startDate: formatIsoDate(monthStart),
                  endDate: formatIsoDate(monthEnd),
                ),
              ),
            )
            .asData
            ?.value ??
        const [];
    final currentMonthDues = ref
            .watch(monthlyDuesProvider((year: now.year, month: now.month)))
            .asData
            ?.value ??
        const [];
    final unpaidBillsCount =
        currentMonthDues.where((d) => !d.isPaid && !d.isSkipped).length;
    final activeSchedules =
        (ref.watch(schedulesProvider).asData?.value ?? const []).toList()
          ..sort((a, b) => a.nextRunDate.compareTo(b.nextRunDate));
    final allOccurrences =
        ref.watch(allScheduleOccurrencesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final cadenceById = {for (final c in cadences) c.uuid: c};
    final occsBySchedule = <String, List<ScheduleOccurrence>>{};
    for (final o in allOccurrences) {
      occsBySchedule.putIfAbsent(o.scheduleUuid, () => []).add(o);
    }

    final assets = balances
        .where(
          (b) => !b.account.isSystem && b.account.nature == AccountNature.asset,
        )
        .toList();
    final liabilities = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              b.account.nature == AccountNature.liability,
        )
        .toList();
    final walletCards = [...assets, ...liabilities];
    final groupById = {for (final g in groups) g.uuid: g};

    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

    // Aggregate posted spending, income, today's spend, and category breakdown
    final accById = {for (final a in accounts) a.uuid: a};
    final spendByCatUuid = <String, int>{};
    var postedActivityCount = 0;
    var todaySpendMinor = 0;
    var totalIncomeMinor = 0;

    for (final e in monthFeed) {
      if (e.entry.status != EntryStatus.posted ||
          e.entry.reversedEntryUuid != null) {
        continue;
      }
      postedActivityCount++;
      for (final p in e.postings) {
        if (p.currencyCode != spec.code) continue;
        final acc = accById[p.accountUuid];
        if (acc == null) continue;
        if (acc.nature == AccountNature.expense &&
            acc.taxTag == TaxTag.none &&
            acc.code != SystemAccountCodes.roundingVariance) {
          final exp = p.debitMinor - p.creditMinor;
          if (exp > 0) {
            spendByCatUuid[acc.uuid] = (spendByCatUuid[acc.uuid] ?? 0) + exp;
            if (isCurrentMonth && e.entry.date == todayIso) {
              todaySpendMinor += exp;
            }
          }
        } else if (acc.nature == AccountNature.income) {
          final inc = p.creditMinor - p.debitMinor;
          if (inc > 0) {
            totalIncomeMinor += inc;
          }
        }
      }
    }

    final totalCategorySpend =
        spendByCatUuid.values.fold<int>(0, (s, v) => s + v);
    final elapsedDays =
        isCurrentMonth ? now.day.clamp(1, monthEnd.day) : monthEnd.day;
    final dailyAvgMinor = (totalCategorySpend / elapsedDays).round();
    final netMinor = totalIncomeMinor - totalCategorySpend;

    final sortedCategories = spendByCatUuid.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final donutItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < sortedCategories.length; i++) {
      final entry = sortedCategories[i];
      final acc = accById[entry.key];
      final fallbackColor = _categoryPalette[i % _categoryPalette.length];
      final color = colorFromHex(acc?.colorHex, fallback: fallbackColor);
      final share =
          totalCategorySpend > 0 ? entry.value / totalCategorySpend : 0.0;
      donutItems.add((
        uuid: entry.key,
        item: CategoryDonutItem(
          label: acc?.name ?? 'Other',
          color: color,
          amountMinor: entry.value,
          shareFraction: share,
        ),
      ));
    }

    final monthLabel =
        '${monthNames[_selectedMonth.month - 1]} ${_selectedMonth.year}';
    final shortMonthLabel =
        '${shortMonthNames[_selectedMonth.month - 1]} ${_selectedMonth.year}';

    void openManageWallets() {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const CompactAccountsManageScreen(),
        ),
      );
    }

    void openBills({bool showActiveBills = false}) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CompactSchedulesScreen(
            initialShowActiveBills: showActiveBills,
          ),
        ),
      );
    }

    void openActivities({String? accountUuid}) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CompactActivitiesScreen(
            initialAccountUuid: accountUuid,
          ),
        ),
      );
    }

    return HyperAmbientCanvas(
      child: CustomScrollView(
        slivers: [
          HyperSliverAppBar(
            title: 'Finance',
            automaticallyImplyLeading: false,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.edit_note_rounded, size: 22),
                  tooltip: 'Manage Wallets & Cards',
                  onPressed: openManageWallets,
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
                // 1. Month Selector Pill
                HyperGlassCard(
                  borderRadius: 99,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Previous month',
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => _shiftMonth(-1),
                      ),
                      Expanded(
                        child: Text(
                          monthLabel,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Next month',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: isCurrentMonth ? null : () => _shiftMonth(1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 2. My Spending Summary Card
                HyperGlassCard(
                  tintColor: theme.colorScheme.primary,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.auto_graph_rounded,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'My Spending • $shortMonthLabel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              isCurrentMonth
                                  ? 'Today ${formatMinor(todaySpendMinor, spec)}'
                                  : '$postedActivityCount txn${postedActivityCount == 1 ? '' : 's'}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        formatMinor(totalCategorySpend, spec),
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.8,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _SpendingStatCol(
                              icon: Icons.calendar_today_rounded,
                              iconColor: theme.colorScheme.primary,
                              label: 'Daily Avg',
                              value: formatMinor(dailyAvgMinor, spec),
                            ),
                          ),
                          Expanded(
                            child: _SpendingStatCol(
                              icon: Icons.arrow_downward_rounded,
                              iconColor: const Color(0xFF10B981),
                              label: 'Income',
                              value: formatMinor(totalIncomeMinor, spec),
                            ),
                          ),
                          Expanded(
                            child: _SpendingStatCol(
                              icon: Icons.balance_rounded,
                              iconColor: const Color(0xFFF59E0B),
                              label: 'Net',
                              value: formatMinor(
                                netMinor,
                                spec,
                                showSign: true,
                              ),
                              valueColor: netMinor > 0
                                  ? const Color(0xFF10B981)
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 3. Wallets & Cards (read-only carousel; management is on another page)
                Row(
                  children: [
                    const Expanded(child: HyperSectionLabel('WALLETS & CARDS')),
                    TextButton.icon(
                      onPressed: openManageWallets,
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Manage'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                if (walletCards.isEmpty)
                  HyperGlassCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'No wallets or cards set up yet.',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Set up your cash, banks, e-wallets, and credit cards on the Wallets management page.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: openManageWallets,
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: const Text('Manage Wallets & Cards'),
                        ),
                      ],
                    ),
                  )
                else
                  SizedBox(
                    height: 164,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: walletCards.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final bal = walletCards[index];
                        final cardSpec = resolveCurrencySpec(
                          currencies,
                          bal.account.currencyCode,
                        );
                        final groupName =
                            groupById[bal.account.accountGroupUuid]?.name ??
                                (bal.account.nature == AccountNature.liability
                                    ? 'Credit Card'
                                    : 'Wallet');
                        return _WalletCarouselCard(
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
                const SizedBox(height: 18),

                // 4. Bills & Plans (Active bills carousel + Dues navigation)
                Row(
                  children: [
                    const Expanded(child: HyperSectionLabel('BILLS & PLANS')),
                    TextButton.icon(
                      onPressed: () => openBills(showActiveBills: false),
                      icon: const Icon(Icons.calendar_month_rounded, size: 16),
                      label: const Text('Dues'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => showScheduleEditorSheet(context, ref),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                _FinanceNavCard(
                  icon: Icons.event_repeat_rounded,
                  color: const Color(0xFF6366F1),
                  title: 'Bills',
                  subtitle: [
                    if (activeSchedules.isNotEmpty)
                      '${activeSchedules.length} active',
                    if (unpaidBillsCount > 0)
                      '$unpaidBillsCount due this month'
                    else if (activeSchedules.isEmpty)
                      'Recurring bills & installments'
                    else
                      'All paid this month',
                  ].join(' · '),
                  onTap: () => openBills(showActiveBills: false),
                ),
                if (activeSchedules.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 158,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: activeSchedules.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final sched = activeSchedules[index];
                        final tpl =
                            ScheduleTemplate.fromJsonString(sched.templateJson);
                        final billSpec =
                            resolveCurrencySpec(currencies, tpl.currencyCode);
                        final occs = occsBySchedule[sched.uuid] ?? const [];
                        final timingLabel =
                            sched.timingMode == ScheduleTimingMode.manual
                                ? 'Custom dates'
                                : (sched.cadenceUuid == null
                                    ? 'Recurring'
                                    : (cadenceById[sched.cadenceUuid]?.name ??
                                        'Recurring'));
                        return _ActiveBillCarouselCard(
                          schedule: sched,
                          template: tpl,
                          spec: billSpec,
                          occurrences: occs,
                          timingLabel: timingLabel,
                          onTap: () => showScheduleEditorSheet(
                            context,
                            ref,
                            existing: sched,
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 18),

                // 5. Spending by Category Graph (synced to top Month Selector)
                Row(
                  children: [
                    const Expanded(
                      child: HyperSectionLabel('SPENDING BY CATEGORY'),
                    ),
                    Text(
                      shortMonthLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                HyperGlassCard(
                  padding: const EdgeInsets.all(16),
                  child: donutItems.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Column(
                            children: [
                              Icon(
                                Icons.pie_chart_outline_rounded,
                                size: 36,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'No category spending in $monthLabel',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Log expenses in Transactions to see your spending breakdown.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          children: [
                            Center(
                              child: CategoryDonutChart(
                                categories: [
                                  for (final d in donutItems) d.item,
                                ],
                                centerAmountLabel: formatMinor(
                                  totalCategorySpend,
                                  spec,
                                ),
                                centerSubtitle: 'Spent',
                                size: 164,
                              ),
                            ),
                            const SizedBox(height: 16),
                            for (var i = 0; i < donutItems.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => openActivities(
                                  accountUuid: donutItems[i].uuid,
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
                                          color: donutItems[i].item.color,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          donutItems[i].item.label,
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
                                        '${(donutItems[i].item.shareFraction * 100).round()}%',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        formatMinor(
                                          donutItems[i].item.amountMinor,
                                          spec,
                                        ),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpendingStatCol extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color? valueColor;

  const _SpendingStatCol({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _FinanceNavCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _FinanceNavCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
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

class _ActiveBillCarouselCard extends StatelessWidget {
  final LedgerSchedule schedule;
  final ScheduleTemplate template;
  final CurrencySpec spec;
  final List<ScheduleOccurrence> occurrences;
  final String timingLabel;
  final VoidCallback onTap;

  const _ActiveBillCarouselCard({
    required this.schedule,
    required this.template,
    required this.spec,
    required this.occurrences,
    required this.timingLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = scheduleKindColor(schedule.kind);
    final totalCount = occurrences.length;
    final paidCount = occurrences
        .where((o) => o.status == ScheduleOccurrenceStatus.paid)
        .length;
    final unpaid = occurrences
        .where((o) => o.status == ScheduleOccurrenceStatus.unpaid)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final remainingMinor = totalCount > 0
        ? unpaid.fold<int>(0, (s, o) => s + o.amountMinor)
        : (schedule.remainingCycles != null
            ? schedule.remainingCycles! * template.amountMinor
            : null);
    final nextDue = unpaid.firstOrNull?.dueDate ?? schedule.nextRunDate;
    final progress =
        totalCount > 0 ? (paidCount / totalCount).clamp(0.0, 1.0) : 0.0;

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
                  backgroundColor: color.withValues(alpha: 0.16),
                  foregroundColor: color,
                  child: Icon(
                    schedule.kind == ScheduleKind.installment
                        ? Icons.credit_score_rounded
                        : schedule.kind == ScheduleKind.income
                            ? Icons.payments_rounded
                            : Icons.event_repeat_rounded,
                    size: 16,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    'Active',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF10B981),
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              schedule.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Next ${formatHumanDate(nextDue)}',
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
                  child: Text(
                    formatMinor(template.amountMinor, spec),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (totalCount > 0)
                  Text(
                    '$paidCount/$totalCount',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            if (totalCount > 0) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 4,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.7),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${formatMinor(remainingMinor ?? 0, spec)} left',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: const Color(0xFFF59E0B),
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ] else
              Text(
                timingLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WalletCarouselCard extends StatelessWidget {
  final AccountBalance bal;
  final CurrencySpec spec;
  final String groupLabel;
  final VoidCallback onTap;

  const _WalletCarouselCard({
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
    final statusLabel = isLiability
        ? (avail != null ? 'Avail ${formatMinor(avail, spec)}' : 'Owed')
        : 'Available';
    final isNegativeOrOwed =
        (isLiability && bal.balanceMinor > 0) || (!isLiability && bal.balanceMinor < 0);
    final balanceColor = isNegativeOrOwed ? const Color(0xFFF59E0B) : null;

    return SizedBox(
      width: 176,
      child: HyperGlassCard(
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: color.withValues(alpha: 0.16),
              foregroundColor: color,
              child: Icon(iconForKey(acc.iconKey), size: 18),
            ),
            const SizedBox(height: 10),
            Text(
              acc.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              [
                groupLabel,
                if (acc.lastFourDigits != null && acc.lastFourDigits!.isNotEmpty)
                  '•••• ${acc.lastFourDigits}',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Text(
              statusLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatMinor(bal.balanceMinor, spec),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: balanceColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (limit != null && limit > 0) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (bal.balanceMinor / limit).clamp(0.0, 1.0),
                  minHeight: 4,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  color: (bal.balanceMinor / limit) >= 0.8
                      ? const Color(0xFFEF4444)
                      : color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Per-Account Ledger drill-down bottom sheet showing balance, CC limit,
/// and all entries touching this wallet/card.
Future<void> showAccountLedgerSheet(
  BuildContext context,
  WidgetRef ref,
  AccountBalance initialBalance,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AccountLedgerSheet(accountUuid: initialBalance.account.uuid),
  );
}

class _AccountLedgerSheet extends ConsumerWidget {
  final String accountUuid;
  const _AccountLedgerSheet({required this.accountUuid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final bal =
        balances.where((b) => b.account.uuid == accountUuid).firstOrNull;
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final feed = ref
            .watch(activityFeedProvider(ActivityFilter(accountUuid: accountUuid)))
            .asData
            ?.value ??
        const [];

    if (bal == null) {
      return const SizedBox(
        height: 220,
        child: Center(child: Text('Wallet not found.')),
      );
    }

    final acc = bal.account;
    final spec = resolveCurrencySpec(currencies, acc.currencyCode);
    final avail = bal.availableCreditMinor;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (ctx, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
        children: [
          const HyperSheetHandle(),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      acc.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      avail != null
                          ? 'Balance ${formatMinor(bal.balanceMinor, spec)} · Avail ${formatMinor(avail, spec)}'
                          : 'Balance ${formatMinor(bal.balanceMinor, spec)}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => showEntryComposerSheet(
                  context,
                  ref,
                  initialMode: ManualEntryMode.opening,
                  preselectedAccountUuid: acc.uuid,
                ),
                icon: const Icon(Icons.flag_rounded, size: 16),
                label: const Text('Starting Bal.'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const HyperSectionLabel('RECENT TRANSACTIONS'),
          if (feed.isEmpty)
            const HyperGlassCard(
              padding: EdgeInsets.all(16),
              child: Text('No transactions in this wallet yet.'),
            )
          else
            HyperGlassCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < feed.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    CompactActivityTile(
                      details: feed[i],
                      currencies: currencies,
                      focusAccountUuid: acc.uuid,
                      focusAccountNature: acc.nature,
                      onTap: () => showEntryDetailSheet(
                        context,
                        ref,
                        feed[i].entry.uuid,
                        onEditReceipt: feed[i].entry.kind == EntryKind.receipt
                            ? () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => CompactReceiptDetailScreen(
                                      existingEntryUuid: feed[i].entry.uuid,
                                    ),
                                  ),
                                )
                            : null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Full-screen Activities screen navigated from Finance → Activities,
/// Finance → Category slice tap, or Home → Today's Activity → View all.
class CompactActivitiesScreen extends ConsumerStatefulWidget {
  final String? initialAccountUuid;
  final EntryKind? initialKind;

  const CompactActivitiesScreen({
    super.key,
    this.initialAccountUuid,
    this.initialKind,
  });

  @override
  ConsumerState<CompactActivitiesScreen> createState() =>
      _CompactActivitiesScreenState();
}

class _CompactActivitiesScreenState
    extends ConsumerState<CompactActivitiesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  late String? _filterAccountUuid = widget.initialAccountUuid;
  String? _filterTagUuid;
  late EntryKind? _filterKind = widget.initialKind;
  bool _includeVoid = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    final filter = ActivityFilter(
      accountUuid: _filterAccountUuid,
      tagUuid: _filterTagUuid,
      kind: _filterKind,
      searchQuery: _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text,
      includeVoid: _includeVoid,
    );
    final feed =
        ref.watch(activityFeedProvider(filter)).asData?.value ?? const [];

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Activities',
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.add_rounded, size: 22),
                    tooltip: 'Add Transaction',
                    onPressed: () => showEntryComposerSheet(context, ref),
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search notes, store, reference...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchCtrl.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: const Text('Show Cancelled'),
                          selected: _includeVoid,
                          onSelected: (v) => setState(() => _includeVoid = v),
                        ),
                        const SizedBox(width: 8),
                        for (final k in [
                          EntryKind.expense,
                          EntryKind.receipt,
                          EntryKind.income,
                          EntryKind.transfer,
                          EntryKind.payment,
                          EntryKind.refund,
                        ]) ...[
                          ChoiceChip(
                            label: Text(entryKindLabel(k)),
                            selected: _filterKind == k,
                            onSelected: (sel) =>
                                setState(() => _filterKind = sel ? k : null),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                  if (accounts.isNotEmpty || tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            isExpanded: true,
                            initialValue: _filterAccountUuid,
                            decoration: const InputDecoration(
                              labelText: 'Wallet / Category',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('All wallets & categories'),
                              ),
                              for (final a in accounts.where((x) => !x.isSystem))
                                DropdownMenuItem<String?>(
                                  value: a.uuid,
                                  child: Text(
                                    a.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _filterAccountUuid = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            isExpanded: true,
                            initialValue: _filterTagUuid,
                            decoration: const InputDecoration(
                              labelText: 'Tag',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('All tags'),
                              ),
                              for (final t in tags)
                                DropdownMenuItem<String?>(
                                  value: t.uuid,
                                  child: Text(
                                    t.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _filterTagUuid = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (feed.isEmpty)
                    HyperGlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'No activities match your filters.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    HyperGlassCard(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          for (var i = 0; i < feed.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            CompactActivityTile(
                              details: feed[i],
                              currencies: currencies,
                              onTap: () => showEntryDetailSheet(
                                context,
                                ref,
                                feed[i].entry.uuid,
                                onEditReceipt:
                                    feed[i].entry.kind == EntryKind.receipt
                                        ? () => Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    CompactReceiptDetailScreen(
                                                  existingEntryUuid:
                                                      feed[i].entry.uuid,
                                                ),
                                              ),
                                            )
                                        : null,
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
    );
  }
}

/// Reusable activity list row shared across Home, Activities, Transactions,
/// and per-wallet history sheets.
class CompactActivityTile extends StatelessWidget {
  final EntryWithDetails details;
  final List<CurrencyRecord> currencies;
  final String? focusAccountUuid;
  final AccountNature? focusAccountNature;
  final VoidCallback onTap;

  const CompactActivityTile({
    super.key,
    required this.details,
    required this.currencies,
    required this.onTap,
    this.focusAccountUuid,
    this.focusAccountNature,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = details.entry;
    final color = entryKindColor(entry.kind);
    final isVoid = entry.status == EntryStatus.voided;
    final ccy = details.postings.firstOrNull?.currencyCode ?? 'PHP';
    final spec = resolveCurrencySpec(currencies, ccy);

    int displayMinor = details.totalDebitMinor;
    bool showSign = false;
    if (focusAccountUuid != null && focusAccountNature != null) {
      var delta = 0;
      for (final p in details.postings) {
        if (p.accountUuid != focusAccountUuid) continue;
        delta += focusAccountNature!.isDebitNormal
            ? (p.debitMinor - p.creditMinor)
            : (p.creditMinor - p.debitMinor);
      }
      displayMinor = delta;
      showSign = true;
    }

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: isVoid ? 0.08 : 0.16),
        foregroundColor: isVoid ? theme.colorScheme.outline : color,
        child: Icon(entryKindIcon(entry.kind), size: 20),
      ),
      title: Text(
        entry.memo ?? details.merchantName ?? entryKindLabel(entry.kind),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          decoration: isVoid ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text(
        [
          formatHumanDate(entry.date),
          entryKindLabel(entry.kind),
          if (details.merchantName != null) details.merchantName!,
          if (isVoid) 'CANCELLED',
          if (entry.reversedEntryUuid != null) 'REVERSAL',
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        formatMinor(displayMinor, spec, showSign: showSign),
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: isVoid
              ? theme.colorScheme.outline
              : (showSign
                  ? (displayMinor >= 0
                      ? const Color(0xFF10B981)
                      : const Color(0xFFEF4444))
                  : null),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}


