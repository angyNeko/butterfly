// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../manage/wide_editors.dart';
import '../reports/wide_monthly_report_view.dart';
import '../reports/wide_weekly_report_view.dart';
import '../schedules/wide_schedules_view.dart';
import '../shared/wide_helpers.dart';
import 'wide_entry_dialogs.dart';

enum _WideFinanceSection {
  overview,
  bills,
  activities,
  weeklyReport,
  monthlyReport,
}

const List<String> _wideMonthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const List<String> _wideShortMonthNames = [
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

const List<Color> _wideCategoryPalette = [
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

/// Wide Finance workspace (Tab 1):
/// - **Overview**: Wallets & Cards (read-only; management lives in Manage),
///   top Month Selector, **My Spending** summary, **Bills & Dues** shortcut +
///   unpaid bills due within the next 5 days, and **Spending by Category** donut.
/// - **Bills**: Embedded [WideSchedulesView] (Monthly Dues + Active Bills).
/// - **Drill-down Activities**: Shown when clicking a wallet or category slice.
class WideLedgerView extends ConsumerStatefulWidget {
  final VoidCallback? onManageWallets;
  const WideLedgerView({super.key, this.onManageWallets});

  @override
  ConsumerState<WideLedgerView> createState() => _WideLedgerViewState();
}

class _WideLedgerViewState extends ConsumerState<WideLedgerView> {
  _WideFinanceSection _section = _WideFinanceSection.overview;
  late DateTime _selectedMonth =
      DateTime(DateTime.now().year, DateTime.now().month);
  final TextEditingController _searchCtrl = TextEditingController();
  String? _selectedAccountUuid;
  String? _selectedTagUuid;
  EntryKind? _selectedKind;
  bool _includeVoid = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _shiftMonth(int delta) {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Finance',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              SizedBox(
                width: 240,
                child: HyperSegmentedControl<_WideFinanceSection>(
                  selected: _section == _WideFinanceSection.bills
                      ? _WideFinanceSection.bills
                      : _WideFinanceSection.overview,
                  onChanged: (v) => setState(() => _section = v),
                  segments: const [
                    HyperSegment(
                      value: _WideFinanceSection.overview,
                      label: 'Overview',
                    ),
                    HyperSegment(
                      value: _WideFinanceSection.bills,
                      label: 'Bills',
                    ),
                  ],
                ),
              ),
              if (widget.onManageWallets != null) ...[
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: widget.onManageWallets,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Manage Wallets'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: switch (_section) {
              _WideFinanceSection.overview => _buildOverview(context, theme),
              _WideFinanceSection.bills => const WideSchedulesView(),
              _WideFinanceSection.activities => _buildActivities(context, theme),
              _WideFinanceSection.weeklyReport => WideWeeklyReportView(
                  onBack: () => setState(
                    () => _section = _WideFinanceSection.overview,
                  ),
                  onSelectCategory: (accUuid) => setState(() {
                    _selectedAccountUuid = accUuid;
                    _section = _WideFinanceSection.activities;
                  }),
                ),
              _WideFinanceSection.monthlyReport => WideMonthlyReportView(
                  initialAnchorMonth: _selectedMonth,
                  onBack: () => setState(
                    () => _section = _WideFinanceSection.overview,
                  ),
                  onSelectCategory: (accUuid) => setState(() {
                    _selectedAccountUuid = accUuid;
                    _section = _WideFinanceSection.activities;
                  }),
                ),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOverview(BuildContext context, ThemeData theme) {
    final now = DateTime.now();
    final todayIso = formatIsoDate(now);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);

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

    // Upcoming unpaid bills strictly within today .. today + 5 days (handles month rollover)
    final todayDate = DateTime(now.year, now.month, now.day);
    final fiveDaysOutDate = todayDate.add(const Duration(days: 5));
    final fiveDaysOutIso = formatIsoDate(fiveDaysOutDate);
    final thisMonthDues = ref
            .watch(
              monthlyDuesProvider((year: todayDate.year, month: todayDate.month)),
            )
            .asData
            ?.value ??
        const [];
    final nextMonthDues = (fiveDaysOutDate.year != todayDate.year ||
            fiveDaysOutDate.month != todayDate.month)
        ? (ref
                .watch(
                  monthlyDuesProvider((
                    year: fiveDaysOutDate.year,
                    month: fiveDaysOutDate.month,
                  )),
                )
                .asData
                ?.value ??
            const [])
        : const <MonthlyDueItem>[];
    final seenDueIds = <String>{};
    final upcomingUnpaidDues = <MonthlyDueItem>[];
    for (final d in [...thisMonthDues, ...nextMonthDues]) {
      if (d.isPaid || d.isSkipped) continue;
      if (d.dueDate.compareTo(todayIso) < 0 ||
          d.dueDate.compareTo(fiveDaysOutIso) > 0) {
        continue;
      }
      if (seenDueIds.add(d.id)) {
        upcomingUnpaidDues.add(d);
      }
    }
    upcomingUnpaidDues.sort((a, b) {
      final byDate = a.dueDate.compareTo(b.dueDate);
      return byDate != 0 ? byDate : a.title.compareTo(b.title);
    });
    final allSchedules =
        ref.watch(allSchedulesProvider).asData?.value ?? const [];
    final activeSchedulesCount = allSchedules.where((s) => s.active).length;
    final scheduleById = {for (final s in allSchedules) s.uuid: s};
    final upcomingSameCurrency = upcomingUnpaidDues.every(
      (d) => d.currencyCode.toUpperCase() == spec.code.toUpperCase(),
    );
    final upcomingTotalMinor = upcomingUnpaidDues.fold<int>(
      0,
      (sum, d) => sum + d.amountMinor,
    );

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

    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

    final accById = {for (final a in accounts) a.uuid: a};
    final spendByCat = <String, int>{};
    var postedCount = 0;
    var todaySpendMinor = 0;
    var totalIncomeMinor = 0;

    for (final e in monthFeed) {
      if (e.entry.status != EntryStatus.posted ||
          e.entry.reversedEntryUuid != null) {
        continue;
      }
      postedCount++;
      for (final p in e.postings) {
        if (p.currencyCode != spec.code) continue;
        final acc = accById[p.accountUuid];
        if (acc == null) continue;
        if (acc.nature == AccountNature.expense &&
            acc.taxTag == TaxTag.none &&
            acc.code != SystemAccountCodes.roundingVariance) {
          final exp = p.debitMinor - p.creditMinor;
          if (exp > 0) {
            spendByCat[acc.uuid] = (spendByCat[acc.uuid] ?? 0) + exp;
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

    final totalCatSpend = spendByCat.values.fold<int>(0, (s, v) => s + v);
    final elapsedDays =
        isCurrentMonth ? now.day.clamp(1, monthEnd.day) : monthEnd.day;
    final dailyAvgMinor = (totalCatSpend / elapsedDays).round();
    final netMinor = totalIncomeMinor - totalCatSpend;

    final sortedCats = spendByCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final donutItems = <({String uuid, CategoryDonutItem item})>[];
    for (var i = 0; i < sortedCats.length; i++) {
      final entry = sortedCats[i];
      final acc = accById[entry.key];
      final color = colorFromHex(
        acc?.colorHex,
        fallback: _wideCategoryPalette[i % _wideCategoryPalette.length],
      );
      donutItems.add((
        uuid: entry.key,
        item: CategoryDonutItem(
          label: acc?.name ?? 'Other',
          color: color,
          amountMinor: entry.value,
          shareFraction: totalCatSpend > 0 ? entry.value / totalCatSpend : 0.0,
        ),
      ));
    }

    final monthLabel =
        '${_wideMonthNames[_selectedMonth.month - 1]} ${_selectedMonth.year}';
    final shortMonthLabel =
        '${_wideShortMonthNames[_selectedMonth.month - 1]} ${_selectedMonth.year}';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left column: Wallets & Cards (no Total Balance card)
        SizedBox(
          width: 360,
          child: ListView(
            children: [
              const HyperSectionLabel('WALLETS'),
              HyperGlassCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: assets.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('No wallets yet.'),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < assets.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _WideAccountRow(
                              bal: assets[i],
                              spec: wideResolveCurrency(
                                currencies,
                                assets[i].account.currencyCode,
                              ),
                              selected: false,
                              onTap: () => setState(() {
                                _selectedAccountUuid = assets[i].account.uuid;
                                _section = _WideFinanceSection.activities;
                              }),
                              onReconcile: () => showWideReconcileBalanceDialog(
                                context,
                                ref,
                                assets[i],
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 14),
              const HyperSectionLabel('CREDIT CARDS & DEBT'),
              HyperGlassCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: liabilities.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('No credit cards or debt accounts yet.'),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < liabilities.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _WideAccountRow(
                              bal: liabilities[i],
                              spec: wideResolveCurrency(
                                currencies,
                                liabilities[i].account.currencyCode,
                              ),
                              selected: false,
                              onTap: () => setState(() {
                                _selectedAccountUuid =
                                    liabilities[i].account.uuid;
                                _section = _WideFinanceSection.activities;
                              }),
                              onReconcile: () => showWideReconcileBalanceDialog(
                                context,
                                ref,
                                liabilities[i],
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 16),
              const HyperSectionLabel('REPORTS & ANALYSIS'),
              HyperGlassCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor:
                            const Color(0xFF0EA5E9).withValues(alpha: 0.16),
                        foregroundColor: const Color(0xFF0EA5E9),
                        child: const Icon(
                          Icons.calendar_view_week_rounded,
                          size: 18,
                        ),
                      ),
                      title: const Text(
                        'Weekly Report',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text('Past, live & future forecast'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => setState(
                        () => _section = _WideFinanceSection.weeklyReport,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor:
                            const Color(0xFF8B5CF6).withValues(alpha: 0.16),
                        foregroundColor: const Color(0xFF8B5CF6),
                        child: const Icon(Icons.bar_chart_rounded, size: 18),
                      ),
                      title: const Text(
                        'Monthly Report',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text('3M–12M trends & projections'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => setState(
                        () => _section = _WideFinanceSection.monthlyReport,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 18),

        // Right column: Month Selector + My Spending + Bills + Spending by Category
        Expanded(
          child: ListView(
            children: [
              HyperGlassCard(
                borderRadius: 99,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Row(
                  children: [
                    IconButton(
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
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: isCurrentMonth ? null : () => _shiftMonth(1),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              HyperGlassCard(
                tintColor: theme.colorScheme.primary,
                padding: const EdgeInsets.all(20),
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
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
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
                                ? 'Today ${wideFormatMinor(todaySpendMinor, spec)}'
                                : '$postedCount txn${postedCount == 1 ? '' : 's'}',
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
                      wideFormatMinor(totalCatSpend, spec),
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
                          child: _WideSpendingStat(
                            icon: Icons.calendar_today_rounded,
                            iconColor: theme.colorScheme.primary,
                            label: 'Daily Avg',
                            value: wideFormatMinor(dailyAvgMinor, spec),
                          ),
                        ),
                        Expanded(
                          child: _WideSpendingStat(
                            icon: Icons.arrow_downward_rounded,
                            iconColor: const Color(0xFF10B981),
                            label: 'Income',
                            value: wideFormatMinor(totalIncomeMinor, spec),
                          ),
                        ),
                        Expanded(
                          child: _WideSpendingStat(
                            icon: Icons.balance_rounded,
                            iconColor: const Color(0xFFF59E0B),
                            label: 'Net',
                            value: wideFormatMinor(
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
              HyperGlassCard(
                tintColor: const Color(0xFF6366F1),
                padding: const EdgeInsets.all(16),
                onTap: () =>
                    setState(() => _section = _WideFinanceSection.bills),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: Color(0x286366F1),
                          foregroundColor: Color(0xFF6366F1),
                          child: Icon(Icons.event_repeat_rounded),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Bills & Dues',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              Text(
                                upcomingUnpaidDues.isNotEmpty
                                    ? [
                                        '${upcomingUnpaidDues.length} due in next 5 days',
                                        if (upcomingSameCurrency)
                                          wideFormatMinor(
                                            upcomingTotalMinor,
                                            spec,
                                          ),
                                      ].join(' · ')
                                    : (activeSchedulesCount > 0
                                        ? '$activeSchedulesCount active · Nothing due in next 5 days'
                                        : 'View recurring bills & installment dues'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    if (upcomingUnpaidDues.isNotEmpty) ...[
                      const Divider(height: 18),
                      for (var i = 0; i < upcomingUnpaidDues.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        Builder(
                          builder: (context) {
                            final due = upcomingUnpaidDues[i];
                            final dueSpec = wideResolveCurrency(
                              currencies,
                              due.currencyCode,
                            );
                            final parsedDue = parseIsoDate(due.dueDate);
                            final daysUntil = parsedDue == null
                                ? 0
                                : DateTime(
                                    parsedDue.year,
                                    parsedDue.month,
                                    parsedDue.day,
                                  ).difference(todayDate).inDays;
                            final timing = switch (daysUntil) {
                              <= 0 => 'Due today',
                              1 => 'Due tomorrow',
                              _ => 'In $daysUntil days',
                            };
                            return Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: daysUntil <= 0
                                        ? const Color(0xFFEF4444)
                                        : (daysUntil <= 2
                                            ? const Color(0xFFF59E0B)
                                            : const Color(0xFF6366F1)),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    due.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '$timing · ${wideFormatDate(due.dueDate)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  wideFormatMinor(due.amountMinor, dueSpec),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.tonal(
                                  onPressed: () => showWidePayDueDialog(
                                    context,
                                    ref,
                                    due: due,
                                    schedule: due.scheduleUuid == null
                                        ? null
                                        : scheduleById[due.scheduleUuid!],
                                  ),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    minimumSize: const Size(0, 28),
                                  ),
                                  child: const Text('Pay'),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              HyperGlassCard(
                padding: const EdgeInsets.all(20),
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
                        Text(
                          shortMonthLabel,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (donutItems.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'No category spending in $monthLabel.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          CategoryDonutChart(
                            categories: [for (final d in donutItems) d.item],
                            centerAmountLabel: wideFormatMinor(
                              totalCatSpend,
                              spec,
                            ),
                            centerSubtitle: 'Spent',
                            size: 180,
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            child: Column(
                              children: [
                                for (var i = 0; i < donutItems.length; i++) ...[
                                  if (i > 0) const Divider(height: 1),
                                  ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    onTap: () => setState(() {
                                      _selectedAccountUuid = donutItems[i].uuid;
                                      _section = _WideFinanceSection.activities;
                                    }),
                                    leading: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: donutItems[i].item.color,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    title: Text(
                                      donutItems[i].item.label,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    trailing: Text(
                                      '${(donutItems[i].item.shareFraction * 100).round()}%  ·  ${wideFormatMinor(donutItems[i].item.amountMinor, spec)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActivities(BuildContext context, ThemeData theme) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final selectedBalance = _selectedAccountUuid == null
        ? null
        : balances
            .where(
              (b) =>
                  b.account.uuid == _selectedAccountUuid &&
                  !b.account.isSystem &&
                  (b.account.nature == AccountNature.asset ||
                      b.account.nature == AccountNature.liability),
            )
            .firstOrNull;
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final feed = ref
            .watch(
              activityFeedProvider(
                ActivityFilter(
                  accountUuid: _selectedAccountUuid,
                  tagUuid: _selectedTagUuid,
                  kind: _selectedKind,
                  searchQuery: _searchCtrl.text.trim().isEmpty
                      ? null
                      : _searchCtrl.text,
                  includeVoid: _includeVoid,
                ),
              ),
            )
            .asData
            ?.value ??
        const [];

    return HyperGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: () => setState(() {
                  _selectedAccountUuid = null;
                  _section = _WideFinanceSection.overview;
                }),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Back to Overview'),
              ),
              if (selectedBalance != null) ...[
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => showWideReconcileBalanceDialog(
                    context,
                    ref,
                    selectedBalance,
                  ),
                  icon: const Icon(Icons.fact_check_rounded, size: 16),
                  label: const Text('Reconcile'),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Search activities...',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _selectedAccountUuid,
                  decoration: const InputDecoration(
                    labelText: 'Wallet / Category',
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All'),
                    ),
                    for (final a in accounts.where((x) => !x.isSystem))
                      DropdownMenuItem<String?>(
                        value: a.uuid,
                        child: Text(a.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selectedAccountUuid = v),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _selectedTagUuid,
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
                        child: Text(t.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selectedTagUuid = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text('Show Cancelled'),
                selected: _includeVoid,
                onSelected: (v) => setState(() => _includeVoid = v),
              ),
              for (final k in [
                EntryKind.expense,
                EntryKind.receipt,
                EntryKind.income,
                EntryKind.transfer,
                EntryKind.payment,
                EntryKind.refund,
              ])
                ChoiceChip(
                  label: Text(wideEntryLabel(k)),
                  selected: _selectedKind == k,
                  onSelected: (sel) =>
                      setState(() => _selectedKind = sel ? k : null),
                ),
            ],
          ),
          const Divider(height: 18),
          Expanded(
            child: feed.isEmpty
                ? Center(
                    child: Text(
                      'No activities match your filters.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: feed.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final item = feed[idx];
                      final e = item.entry;
                      final isVoid = e.status == EntryStatus.voided;
                      final itemSpec = wideResolveCurrency(
                        currencies,
                        item.postings.firstOrNull?.currencyCode,
                      );
                      final color = wideEntryColor(e.kind);
                      return ListTile(
                        onTap: () => showWideEntryDetailDialog(
                          context,
                          ref,
                          e.uuid,
                        ),
                        leading: CircleAvatar(
                          backgroundColor:
                              color.withValues(alpha: isVoid ? 0.08 : 0.16),
                          foregroundColor:
                              isVoid ? theme.colorScheme.outline : color,
                          child: Icon(wideEntryIcon(e.kind), size: 18),
                        ),
                        title: Text(
                          e.memo ??
                              item.merchantName ??
                              wideEntryLabel(e.kind),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            decoration:
                                isVoid ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        subtitle: Text(
                          [
                            e.date,
                            wideEntryLabel(e.kind),
                            if (item.merchantName != null) item.merchantName!,
                            if (isVoid) 'CANCELLED',
                          ].join(' · '),
                        ),
                        trailing: Text(
                          wideFormatMinor(item.totalDebitMinor, itemSpec),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _WideAccountRow extends StatelessWidget {
  final AccountBalance bal;
  final CurrencySpec spec;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onReconcile;

  const _WideAccountRow({
    required this.bal,
    required this.spec,
    required this.selected,
    required this.onTap,
    this.onReconcile,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = bal.account;
    final color =
        colorFromHex(acc.colorHex, fallback: theme.colorScheme.primary);
    final avail = bal.availableCreditMinor;
    return ListTile(
      dense: true,
      selected: selected,
      onTap: onTap,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: color.withValues(alpha: 0.16),
        foregroundColor: color,
        child: Icon(iconForKey(acc.iconKey), size: 16),
      ),
      title: Text(
        acc.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        avail != null
            ? '${acc.currencyCode} · Avail ${wideFormatMinor(avail, spec)}'
            : acc.currencyCode,
        style: theme.textTheme.labelSmall,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            wideFormatMinor(bal.balanceMinor, spec),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: acc.nature == AccountNature.liability && bal.balanceMinor > 0
                  ? const Color(0xFFEF4444)
                  : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (onReconcile != null) ...[
            const SizedBox(width: 4),
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              tooltip: 'Reconcile Balance',
              icon: const Icon(Icons.fact_check_outlined),
              onPressed: onReconcile,
            ),
          ],
        ],
      ),
    );
  }
}

class _WideSpendingStat extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color? valueColor;

  const _WideSpendingStat({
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
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: valueColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
