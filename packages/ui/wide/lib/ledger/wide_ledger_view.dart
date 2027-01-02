// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../forecast/wide_forecast_view.dart';
import '../forecast/wide_granular_forecast_view.dart';
import '../manage/wide_editors.dart';
import '../payslips/wide_payslips_view.dart';
import '../reports/wide_daily_report_view.dart';
import '../reports/wide_monthly_report_view.dart';
import '../reports/wide_weekly_report_view.dart';
import '../schedules/wide_schedules_view.dart';
import '../shared/wide_helpers.dart';
import 'wide_convert_to_installment_dialog.dart';
import 'wide_entry_dialogs.dart';

enum _WideFinanceSection {
  overview,
  forecast,
  granularForecast,
  bills,
  payslips,
  activities,
  dailyReport,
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
                width: 410,
                child: HyperSegmentedControl<_WideFinanceSection>(
                  selected: _section == _WideFinanceSection.bills
                      ? _WideFinanceSection.bills
                      : (_section == _WideFinanceSection.payslips
                          ? _WideFinanceSection.payslips
                          : (_section == _WideFinanceSection.forecast ||
                                  _section ==
                                      _WideFinanceSection.granularForecast
                              ? _WideFinanceSection.forecast
                              : _WideFinanceSection.overview)),
                  onChanged: (v) => setState(() => _section = v),
                  segments: const [
                    HyperSegment(
                      value: _WideFinanceSection.overview,
                      label: 'Overview',
                    ),
                    HyperSegment(
                      value: _WideFinanceSection.forecast,
                      label: 'Forecast',
                    ),
                    HyperSegment(
                      value: _WideFinanceSection.bills,
                      label: 'Bills',
                    ),
                    HyperSegment(
                      value: _WideFinanceSection.payslips,
                      label: 'Payslips',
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
              _WideFinanceSection.forecast => WideForecastView(
                  onOpenGranularForecast: () => setState(
                    () => _section = _WideFinanceSection.granularForecast,
                  ),
                ),
              _WideFinanceSection.granularForecast => WideGranularForecastView(
                  onBack: () => setState(
                    () => _section = _WideFinanceSection.forecast,
                  ),
                  onOpenMonthlyForecast: () => setState(
                    () => _section = _WideFinanceSection.forecast,
                  ),
                ),
              _WideFinanceSection.bills => const WideSchedulesView(),
              _WideFinanceSection.payslips => const WidePayslipsView(),
              _WideFinanceSection.activities => _buildActivities(context, theme),
              _WideFinanceSection.dailyReport => WideDailyReportView(
                  onBack: () => setState(
                    () => _section = _WideFinanceSection.overview,
                  ),
                  onSelectCategory: (accUuid) => setState(() {
                    _selectedAccountUuid = accUuid;
                    _section = _WideFinanceSection.activities;
                  }),
                ),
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
              const HyperSectionLabel('ACTIVITY & TRENDS'),
              HyperGlassCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor:
                            const Color(0xFF10B981).withValues(alpha: 0.16),
                        foregroundColor: const Color(0xFF10B981),
                        child: const Icon(Icons.today_rounded, size: 18),
                      ),
                      title: const Text(
                        'Daily Activity',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text('Day pace, dues & transactions'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => setState(
                        () => _section = _WideFinanceSection.dailyReport,
                      ),
                    ),
                    const Divider(height: 1),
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
                        'Weekly Activity',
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
                        'Monthly Trends',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text('3M–12M trends & projections'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => setState(
                        () => _section = _WideFinanceSection.monthlyReport,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor:
                            const Color(0xFF2563EB).withValues(alpha: 0.16),
                        foregroundColor: const Color(0xFF2563EB),
                        child: const Icon(Icons.show_chart_rounded, size: 18),
                      ),
                      title: const Text(
                        'Weekly & Daily Cash Forecast',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Intra-month dips & safe limit adjustments',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => setState(
                        () => _section = _WideFinanceSection.granularForecast,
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

    final isLiabilityCard =
        selectedBalance?.account.nature == AccountNature.liability;
    final cardFullFeed = isLiabilityCard
        ? (ref
                .watch(
                  activityFeedProvider(
                    ActivityFilter(accountUuid: selectedBalance!.account.uuid),
                  ),
                )
                .asData
                ?.value ??
            const <EntryWithDetails>[])
        : const <EntryWithDetails>[];
    final allSchedules = isLiabilityCard
        ? (ref.watch(schedulesProvider).asData?.value ??
            const <LedgerSchedule>[])
        : const <LedgerSchedule>[];
    final allOccurrences = isLiabilityCard
        ? (ref.watch(allScheduleOccurrencesProvider).asData?.value ??
            const <ScheduleOccurrence>[])
        : const <ScheduleOccurrence>[];
    final cardSummary = isLiabilityCard
        ? CreditCardCycleCalculator.compute(
            account: selectedBalance!.account,
            currentBalanceMinor: selectedBalance.balanceMinor,
            entries: cardFullFeed,
            schedules: allSchedules,
            occurrences: allOccurrences,
          )
        : null;
    final cardSpec = isLiabilityCard
        ? wideResolveCurrency(currencies, selectedBalance!.account.currencyCode)
        : null;
    final facilitySummary = isLiabilityCard && selectedBalance != null
        ? ref.watch(creditFacilitySummaryProvider(selectedBalance.account.uuid))
        : null;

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
              if (isLiabilityCard && selectedBalance != null) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => showWidePayCreditCardDialog(
                    context,
                    ref,
                    selectedBalance,
                    statementSummary: cardSummary,
                  ),
                  icon: const Icon(Icons.payments_rounded, size: 16),
                  label: Text(creditPrimaryPayLabel(selectedBalance.account)),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => showWideDrawCreditLineDialog(
                    context,
                    ref,
                    selectedBalance,
                  ),
                  icon: const Icon(Icons.call_received_rounded, size: 16),
                  label: const Text('Draw'),
                ),
                if (selectedBalance.balanceMinor > 0 &&
                    isRevolvingCreditCardAccount(
                      selectedBalance.account,
                      {
                        for (final g in ref.watch(accountGroupsProvider).asData?.value ??
                            const <AccountGroup>[])
                          g.uuid: g,
                      },
                    )) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => showWideConvertToInstallmentDialog(
                      context,
                      liabilityAccount: selectedBalance.account,
                      principalMinor: cardSummary != null &&
                              cardSummary.remainingStatementDueMinor > 0
                          ? cardSummary.remainingStatementDueMinor
                          : selectedBalance.balanceMinor,
                      anchorDate: cardSummary?.lastStatementDate ??
                          formatIsoDate(DateTime.now()),
                    ),
                    icon: const Icon(Icons.calendar_month_rounded, size: 16),
                    label: const Text('Convert Balance'),
                  ),
                ],
                if (selectedBalance.account.accountSubtype ==
                        AccountSubtype.creditCard ||
                    selectedBalance.account.accountSubtype ==
                        AccountSubtype.creditLine) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _showWideAdjustCreditLimitDialog(
                      context,
                      selectedBalance,
                      cardSpec ??
                          wideResolveCurrency(
                            currencies,
                            selectedBalance.account.currencyCode,
                          ),
                    ),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: const Text('Adjust Limit'),
                  ),
                ],
              ],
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
          if (cardSummary != null && cardSpec != null) ...[
            const SizedBox(height: 10),
            _WideCreditCardCycleStrip(
              summary: cardSummary,
              spec: cardSpec,
              cappedUnbilledMinor: facilitySummary?.currentUsageMinor,
            ),
            if (facilitySummary != null) ...[
              const SizedBox(height: 10),
              CreditFacilitySummaryCard(
                summary: facilitySummary,
                formatAmount: (m) => wideFormatMinor(m, cardSpec),
              ),
            ],
          ],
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
            acc.nature == AccountNature.liability && bal.balanceMinor < 0
                ? '+${wideFormatMinor(-bal.balanceMinor, spec)} credit'
                : wideFormatMinor(bal.balanceMinor, spec),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: acc.nature == AccountNature.liability
                  ? (bal.balanceMinor > 0
                      ? const Color(0xFFEF4444)
                      : bal.balanceMinor < 0
                          ? const Color(0xFF10B981)
                          : null)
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

class _WideCreditCardCycleStrip extends StatelessWidget {
  final CreditCardStatementSummary summary;
  final CurrencySpec spec;
  final int? cappedUnbilledMinor;

  const _WideCreditCardCycleStrip({
    required this.summary,
    required this.spec,
    this.cappedUnbilledMinor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dueDays = summary.daysUntilDue;
    final dueTag = !summary.hasDueDate
        ? null
        : summary.isStatementPaid
            ? 'Statement Paid'
            : summary.isOverdue
                ? 'Overdue ${-dueDays!}d'
                : dueDays == 0
                    ? 'Due today'
                    : 'Due in ${dueDays}d';
    final dueColor = summary.isStatementPaid
        ? const Color(0xFF10B981)
        : summary.isOverdue
            ? const Color(0xFFEF4444)
            : (dueDays != null && dueDays <= 5)
                ? const Color(0xFFF59E0B)
                : theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Wrap(
        spacing: 20,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _WideSpendingStat(
            icon: Icons.credit_card_rounded,
            iconColor: summary.isOverpaid
                ? const Color(0xFF10B981)
                : const Color(0xFFF59E0B),
            label: summary.isOverpaid ? 'Overpaid Credit' : 'Balance Owed',
            value: summary.isOverpaid
                ? '+${wideFormatMinor(summary.overpaidCreditMinor, spec)}'
                : wideFormatMinor(summary.currentBalanceMinor, spec),
            valueColor: summary.isOverpaid ? const Color(0xFF10B981) : null,
          ),
          if (summary.availableCreditMinor != null)
            _WideSpendingStat(
              icon: Icons.check_circle_outline_rounded,
              iconColor: const Color(0xFF10B981),
              label: 'Remaining Credit (${summary.utilizationPercent}% used)',
              value: wideFormatMinor(summary.availableCreditMinor!, spec),
              valueColor: const Color(0xFF10B981),
            ),
          if (summary.hasInterestRate && summary.currentBalanceMinor > 0) ...[
            _WideSpendingStat(
              icon: Icons.percent_rounded,
              iconColor: const Color(0xFFF59E0B),
              label:
                  'Est. Fee (${CreditCardCycleCalculator.formatInterestRatePercent(summary.interestRateBps!)}%)',
              value: wideFormatMinor(summary.estimatedInterestMinor, spec),
              valueColor: const Color(0xFFF59E0B),
            ),
            _WideSpendingStat(
              icon: Icons.payments_outlined,
              iconColor: const Color(0xFFF59E0B),
              label: 'Est. Total to Pay',
              value: wideFormatMinor(summary.estimatedTotalPayoffMinor, spec),
              valueColor: const Color(0xFFF59E0B),
            ),
          ],
          if (summary.hasStatementCycle) ...[
            _WideSpendingStat(
              icon: Icons.receipt_long_rounded,
              iconColor: dueColor,
              label: summary.isStatementPaid
                  ? 'Statement Due (Paid)'
                  : 'Statement Due',
              value: wideFormatMinor(summary.remainingStatementDueMinor, spec),
              valueColor: summary.remainingStatementDueMinor > 0
                  ? dueColor
                  : const Color(0xFF10B981),
            ),
            _WideSpendingStat(
              icon: Icons.schedule_rounded,
              iconColor: theme.colorScheme.secondary,
              label: 'Unbilled (closes ${summary.nextStatementDate})',
              value: wideFormatMinor(
                cappedUnbilledMinor ?? summary.unbilledChargesMinor,
                spec,
              ),
            ),
          ],
          if (summary.dueDate != null && dueTag != null)
            Chip(
              avatar: Icon(Icons.event_rounded, size: 15, color: dueColor),
              label: Text('${summary.dueDate} · $dueTag'),
              labelStyle: theme.textTheme.labelSmall?.copyWith(
                color: dueColor,
                fontWeight: FontWeight.w800,
              ),
              backgroundColor: dueColor.withValues(alpha: 0.14),
              side: BorderSide.none,
            ),
        ],
      ),
    );
  }
}

String? _widePickDefaultInterestExpenseUuid(
  List<LedgerAccount> expenseAccounts,
) {
  if (expenseAccounts.isEmpty) return null;
  const keywords = ['interest', 'fee', 'finance', 'bank', 'charge'];
  for (final kw in keywords) {
    final hit = expenseAccounts
        .where((a) => a.name.toLowerCase().contains(kw))
        .firstOrNull;
    if (hit != null) return hit.uuid;
  }
  return expenseAccounts.first.uuid;
}

/// Wide-layout dialog for drawing principal from a credit line into a wallet
/// (e.g. Maya Easy Credit → Maya Wallet).
Future<String?> showWideDrawCreditLineDialog(
  BuildContext context,
  WidgetRef ref,
  AccountBalance cardBalance,
) {
  return showDialog<String>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: _WideDrawCreditLineDialog(cardBalance: cardBalance),
      ),
    ),
  );
}

class _WideDrawCreditLineDialog extends ConsumerStatefulWidget {
  final AccountBalance cardBalance;

  const _WideDrawCreditLineDialog({required this.cardBalance});

  @override
  ConsumerState<_WideDrawCreditLineDialog> createState() =>
      _WideDrawCreditLineDialogState();
}

class _WideDrawCreditLineDialogState
    extends ConsumerState<_WideDrawCreditLineDialog> {
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _rateCtrl = TextEditingController();
  final TextEditingController _memoCtrl = TextEditingController();
  late String _date = todayIsoDate();
  String? _toWalletUuid;
  bool _init = false;
  bool _rateEdited = false;
  bool _updateCardDefaultRate = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _rateCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final liveBal = balances
            .where((b) => b.account.uuid == widget.cardBalance.account.uuid)
            .firstOrNull ??
        widget.cardBalance;
    final card = liveBal.account;
    final spec = wideResolveCurrency(currencies, card.currencyCode);
    final ccy = card.currencyCode.toUpperCase();

    final matching = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              !b.account.archived &&
              b.account.nature == AccountNature.asset &&
              b.account.currencyCode.toUpperCase() == ccy,
        )
        .toList();
    final wallets = matching.isNotEmpty
        ? matching
        : balances
            .where(
              (b) =>
                  !b.account.isSystem &&
                  !b.account.archived &&
                  b.account.nature == AccountNature.asset,
            )
            .toList();

    if (!_init) {
      _init = true;
      if (card.interestRateBps != null && card.interestRateBps! > 0) {
        _rateCtrl.text = CreditCardCycleCalculator.formatInterestRatePercent(
          card.interestRateBps!,
        );
      }
      _memoCtrl.text = 'Draw from ${card.name}';
      final sameProv = card.providerUuid == null
          ? null
          : wallets
              .where((w) => w.account.providerUuid == card.providerUuid)
              .firstOrNull;
      _toWalletUuid = sameProv?.account.uuid ?? wallets.firstOrNull?.account.uuid;
    }

    final drawMinor = wideParseMinor(_amountCtrl.text, spec) ?? 0;
    final parsedBps = CreditCardCycleCalculator.parseInterestRateBps(
      _rateCtrl.text,
    );
    final normalizedBps =
        (parsedBps != null && parsedBps > 0) ? parsedBps : null;
    final rateChanged = _rateEdited && normalizedBps != card.interestRateBps;
    final estFee = (drawMinor > 0 && normalizedBps != null)
        ? CreditCardCycleCalculator.computeInterestMinor(
            drawMinor,
            normalizedBps,
          )
        : 0;
    final newOwed = liveBal.balanceMinor + drawMinor;
    final newAvail = card.creditLimitMinor != null
        ? card.creditLimitMinor! - newOwed
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Draw from ${card.name}',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Transfers principal to your wallet. Remaining credit reflects principal only — interest is logged when repaid.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _amountCtrl,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: InputDecoration(
                    labelText: 'Draw Principal (${spec.code})',
                    prefixText: '${spec.symbol} ',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _rateCtrl,
                  onChanged: (_) => setState(() {
                    _rateEdited = true;
                    _error = null;
                  }),
                  decoration: const InputDecoration(
                    labelText: 'Interest %',
                    suffixText: '%',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await widePickDate(context, _date);
                  if (picked != null) setState(() => _date = picked);
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 15),
                label: Text(_date),
              ),
            ],
          ),
          if (rateChanged) ...[
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _updateCardDefaultRate,
              onChanged: (v) => setState(() => _updateCardDefaultRate = v),
              title: Text(
                normalizedBps != null
                    ? 'Update default rate on ${card.name} to ${CreditCardCycleCalculator.formatInterestRatePercent(normalizedBps)}%'
                    : 'Clear default rate on ${card.name}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: wallets.any((w) => w.account.uuid == _toWalletUuid)
                ? _toWalletUuid
                : null,
            decoration: const InputDecoration(
              labelText: 'Deposit Into Wallet / Bank',
            ),
            items: [
              for (final w in wallets)
                DropdownMenuItem(
                  value: w.account.uuid,
                  child: Text(
                    '${w.account.name} (${wideFormatMinor(w.balanceMinor, wideResolveCurrency(currencies, w.account.currencyCode))})',
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _toWalletUuid = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _memoCtrl,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          if (drawMinor > 0) ...[
            const SizedBox(height: 12),
            Text(
              'After draw: Principal ${wideFormatMinor(newOwed, spec)}'
              '${newAvail != null ? ' · Remaining Credit ${wideFormatMinor(newAvail, spec)}' : ''}'
              '${estFee > 0 ? ' · Est. Payoff ${wideFormatMinor(drawMinor + estFee, spec)}' : ''}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: const Color(0xFF0EA5E9),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _saving || wallets.isEmpty
                    ? null
                    : () async {
                        setState(() {
                          _saving = true;
                          _error = null;
                        });
                        final result = await ref
                            .read(creditCardActionsProvider)
                            .drawToWallet(
                              card: card,
                              spec: spec,
                              date: _date,
                              toWalletUuid: _toWalletUuid,
                              amountText: _amountCtrl.text,
                              memoText: _memoCtrl.text,
                              updateCardDefaultRate:
                                  rateChanged && _updateCardDefaultRate,
                              newInterestRateBps: normalizedBps,
                            );
                        if (!context.mounted) return;
                        if (result.isSuccess) {
                          Navigator.pop(context, result.entryUuid);
                        } else {
                          setState(() {
                            _error = result.error;
                            _saving = false;
                          });
                        }
                      },
                icon: const Icon(Icons.call_received_rounded, size: 16),
                label: const Text('Draw to Wallet'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Wide-layout dialog for paying a credit card / credit line from an asset
/// wallet/bank with optional Principal + Interest/Fee split.
Future<String?> showWidePayCreditCardDialog(
  BuildContext context,
  WidgetRef ref,
  AccountBalance cardBalance, {
  CreditCardStatementSummary? statementSummary,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: _WidePayCreditCardDialog(
          cardBalance: cardBalance,
          statementSummary: statementSummary,
        ),
      ),
    ),
  );
}

class _WidePayCreditCardDialog extends ConsumerStatefulWidget {
  final AccountBalance cardBalance;
  final CreditCardStatementSummary? statementSummary;

  const _WidePayCreditCardDialog({
    required this.cardBalance,
    this.statementSummary,
  });

  @override
  ConsumerState<_WidePayCreditCardDialog> createState() =>
      _WidePayCreditCardDialogState();
}

class _WidePayCreditCardDialogState
    extends ConsumerState<_WidePayCreditCardDialog> {
  final TextEditingController _principalCtrl = TextEditingController();
  final TextEditingController _rateCtrl = TextEditingController();
  final TextEditingController _feeCtrl = TextEditingController();
  final TextEditingController _memoCtrl = TextEditingController();
  late String _date = todayIsoDate();
  String? _fromWalletUuid;
  String? _interestExpenseUuid;
  CreditDueSettlementCandidate? _selectedDue;
  bool _splitRemainingDue = true;
  String? _remainingDueDate;
  bool _init = false;
  bool _rateOrFeeEdited = false;
  bool _updateCardDefaultRate = true;
  CreditPaymentAllocationMode _allocationMode =
      CreditPaymentAllocationMode.autoWaterfall;
  bool _prepayFutureInstallments = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _principalCtrl.dispose();
    _rateCtrl.dispose();
    _feeCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  void _recalcFeeFromRate(CurrencySpec spec) {
    final principal = wideParseMinor(_principalCtrl.text, spec) ?? 0;
    final bps = CreditCardCycleCalculator.parseInterestRateBps(_rateCtrl.text);
    if (principal > 0 && bps != null && bps > 0) {
      final fee = CreditCardCycleCalculator.computeInterestMinor(
        principal,
        bps,
      );
      _feeCtrl.text = fee > 0 ? wideEditableMajor(fee, spec) : '';
    } else {
      _feeCtrl.text = '';
    }
  }

  void _recalcRateFromFee(CurrencySpec spec) {
    final principal = wideParseMinor(_principalCtrl.text, spec) ?? 0;
    final fee = wideParseMinor(_feeCtrl.text, spec) ?? 0;
    if (principal > 0 && fee > 0) {
      final bps = CreditCardCycleCalculator.impliedInterestRateBps(
        principalMinor: principal,
        feeMinor: fee,
      );
      _rateCtrl.text = bps != null && bps > 0
          ? CreditCardCycleCalculator.formatInterestRatePercent(bps)
          : '';
    } else if (_feeCtrl.text.trim().isEmpty || fee == 0) {
      _rateCtrl.text = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final liveBal = balances
            .where((b) => b.account.uuid == widget.cardBalance.account.uuid)
            .firstOrNull ??
        widget.cardBalance;
    final card = liveBal.account;
    final spec = wideResolveCurrency(currencies, card.currencyCode);
    final ccy = card.currencyCode.toUpperCase();

    final matching = balances
        .where(
          (b) =>
              !b.account.isSystem &&
              !b.account.archived &&
              b.account.nature == AccountNature.asset &&
              b.account.currencyCode.toUpperCase() == ccy,
        )
        .toList();
    final wallets = matching.isNotEmpty
        ? matching
        : balances
            .where(
              (b) =>
                  !b.account.isSystem &&
                  !b.account.archived &&
                  b.account.nature == AccountNature.asset,
            )
            .toList();
    final expenseCategories = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.expense &&
              a.taxTag == TaxTag.none &&
              a.code != SystemAccountCodes.roundingVariance,
        )
        .toList();

    final stmtDue = widget.statementSummary?.remainingStatementDueMinor ?? 0;
    final fullOwed = liveBal.balanceMinor > 0 ? liveBal.balanceMinor : 0;

    if (!_init) {
      _init = true;
      final defaultMinor = stmtDue > 0 ? stmtDue : fullOwed;
      if (defaultMinor > 0) {
        _principalCtrl.text = wideEditableMajor(defaultMinor, spec);
      }
      if (card.interestRateBps != null && card.interestRateBps! > 0) {
        _rateCtrl.text = CreditCardCycleCalculator.formatInterestRatePercent(
          card.interestRateBps!,
        );
        if (defaultMinor > 0) {
          final fee = CreditCardCycleCalculator.computeInterestMinor(
            defaultMinor,
            card.interestRateBps!,
          );
          if (fee > 0) _feeCtrl.text = wideEditableMajor(fee, spec);
        }
      }
      _memoCtrl.text = 'Payment to ${card.name}';
      final sameProv = card.providerUuid == null
          ? null
          : wallets
              .where((w) => w.account.providerUuid == card.providerUuid)
              .firstOrNull;
      _fromWalletUuid =
          sameProv?.account.uuid ?? wallets.firstOrNull?.account.uuid;
      _interestExpenseUuid =
          _widePickDefaultInterestExpenseUuid(expenseCategories);
    }

    if (!expenseCategories.any((c) => c.uuid == _interestExpenseUuid)) {
      _interestExpenseUuid =
          _widePickDefaultInterestExpenseUuid(expenseCategories);
    }

    final principalMinor = wideParseMinor(_principalCtrl.text, spec) ?? 0;
    final feeMinor = wideParseMinor(_feeCtrl.text, spec) ?? 0;
    final totalOutflow = principalMinor + feeMinor;

    final parsedBps = CreditCardCycleCalculator.parseInterestRateBps(
      _rateCtrl.text,
    );
    final normalizedBps =
        (parsedBps != null && parsedBps > 0) ? parsedBps : null;
    final rateChanged =
        _rateOrFeeEdited && normalizedBps != card.interestRateBps;

    final newOwed = liveBal.balanceMinor - principalMinor;
    final newAvail = card.creditLimitMinor != null
        ? card.creditLimitMinor! - newOwed
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Pay ${card.name}',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Principal reduces card debt & restores credit limit; optional interest/fee is logged separately as an expense.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (stmtDue > 0 || fullOwed > 0) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                if (stmtDue > 0)
                  ActionChip(
                    label: Text(
                      'Statement Due (${wideFormatMinor(stmtDue, spec)})',
                    ),
                    onPressed: () => setState(() {
                      _principalCtrl.text = wideEditableMajor(stmtDue, spec);
                      _recalcFeeFromRate(spec);
                    }),
                  ),
                if (fullOwed > 0 && fullOwed != stmtDue)
                  ActionChip(
                    label: Text(
                      'Full Principal (${wideFormatMinor(fullOwed, spec)})',
                    ),
                    onPressed: () => setState(() {
                      _principalCtrl.text = wideEditableMajor(fullOwed, spec);
                      _recalcFeeFromRate(spec);
                    }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _principalCtrl,
                  onChanged: (_) => setState(() {
                    _recalcFeeFromRate(spec);
                    _error = null;
                  }),
                  decoration: InputDecoration(
                    labelText: 'Principal Paid (${spec.code})',
                    prefixText: '${spec.symbol} ',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await widePickDate(context, _date);
                  if (picked != null) setState(() => _date = picked);
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 15),
                label: Text(_date),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _rateCtrl,
                  onChanged: (_) => setState(() {
                    _rateOrFeeEdited = true;
                    _recalcFeeFromRate(spec);
                    _error = null;
                  }),
                  decoration: const InputDecoration(
                    labelText: 'Interest / Fee %',
                    suffixText: '%',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _feeCtrl,
                  onChanged: (_) => setState(() {
                    _rateOrFeeEdited = true;
                    _recalcRateFromFee(spec);
                    _error = null;
                  }),
                  decoration: InputDecoration(
                    labelText: 'Fee (${spec.symbol})',
                    prefixText: '${spec.symbol} ',
                  ),
                ),
              ),
            ],
          ),
          if (rateChanged) ...[
            const SizedBox(height: 6),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _updateCardDefaultRate,
              onChanged: (v) => setState(() => _updateCardDefaultRate = v),
              title: Text(
                normalizedBps != null
                    ? 'Update default rate on ${card.name} to ${CreditCardCycleCalculator.formatInterestRatePercent(normalizedBps)}%'
                    : 'Clear default rate on ${card.name}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
          if (feeMinor > 0 && expenseCategories.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: expenseCategories
                      .any((c) => c.uuid == _interestExpenseUuid)
                  ? _interestExpenseUuid
                  : null,
              decoration: const InputDecoration(
                labelText: 'Interest / Fee Expense Category',
              ),
              items: [
                for (final c in expenseCategories)
                  DropdownMenuItem(value: c.uuid, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _interestExpenseUuid = v),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: wallets.any((w) => w.account.uuid == _fromWalletUuid)
                ? _fromWalletUuid
                : null,
            decoration: const InputDecoration(
              labelText: 'Pay From Wallet / Bank',
            ),
            items: [
              for (final w in wallets)
                DropdownMenuItem(
                  value: w.account.uuid,
                  child: Text(
                    '${w.account.name} (${wideFormatMinor(w.balanceMinor, wideResolveCurrency(currencies, w.account.currencyCode))})',
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _fromWalletUuid = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _memoCtrl,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          () {
            final groups =
                ref.watch(accountGroupsProvider).asData?.value ?? const [];
            final schedules =
                ref.watch(schedulesProvider).asData?.value ?? const [];
            final occurrences =
                ref.watch(allScheduleOccurrencesProvider).asData?.value ??
                    const [];
            final facilitySummary =
                ref.watch(creditFacilitySummaryProvider(card.uuid));
            final allocations =
                ref.watch(occurrenceAllocationsProvider).asData?.value ??
                    const <OccurrenceAllocation>[];
            final waterfallPlan =
                (facilitySummary != null && totalOutflow > 0)
                    ? CreditPaymentAllocator.planWaterfall(
                        paymentMinor: totalOutflow,
                        summary: facilitySummary,
                        schedules: schedules,
                        occurrences: occurrences,
                        existingAllocations: allocations,
                        prepayFutureInstallments: _prepayFutureInstallments,
                        today: parseIsoDate(_date),
                      )
                    : null;
            final groupById = {for (final g in groups) g.uuid: g};
            final duesResult =
                CreditPaymentReconciler.findCandidateDuesForLiability(
              liability: card,
              allAccounts: accounts,
              groupById: groupById,
              schedules: schedules,
              occurrences: occurrences,
              existingAllocations: allocations,
              paymentAmountMinor: totalOutflow,
            );
            final hasScheduledDues = duesResult.candidates.isNotEmpty ||
                (facilitySummary?.installmentPlans.isNotEmpty ?? false);
            if (!hasScheduledDues) return const SizedBox.shrink();
            final effectiveSelected = _selectedDue != null
                ? duesResult.candidates
                    .where(
                      (c) => c.selectionKey == _selectedDue?.selectionKey,
                    )
                    .firstOrNull
                : duesResult.defaultSelected ??
                    duesResult.candidates.firstOrNull;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                CreditPaymentAllocationModeBar(
                  value: _allocationMode,
                  hasScheduledDues: hasScheduledDues,
                  onChanged: (mode) => setState(() {
                    _allocationMode = mode;
                    if (mode == CreditPaymentAllocationMode.pickSpecificDue &&
                        _selectedDue == null) {
                      _selectedDue = effectiveSelected;
                      _remainingDueDate = effectiveSelected?.dueDate;
                    }
                  }),
                ),
                if (_allocationMode ==
                        CreditPaymentAllocationMode.autoWaterfall &&
                    waterfallPlan != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: CreditWaterfallPreviewCard(
                      plan: waterfallPlan,
                      prepayFutureInstallments: _prepayFutureInstallments,
                      onPrepayFutureChanged: (v) => setState(
                        () => _prepayFutureInstallments = v,
                      ),
                      formatAmount: (m) => wideFormatMinor(m, spec),
                    ),
                  ),
                if (_allocationMode ==
                        CreditPaymentAllocationMode.pickSpecificDue &&
                    duesResult.candidates.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: CreditDueSettlementSelector(
                      candidates: duesResult.candidates,
                      selected: effectiveSelected,
                      isRevolvingCreditCard: duesResult.isRevolvingCreditCard,
                      paymentAmountMinor: totalOutflow,
                      spec: spec,
                      splitRemaining: _splitRemainingDue,
                      remainingDueDate: _remainingDueDate,
                      showBalanceOnlyOption: false,
                      onSelected: (cand) => setState(() {
                        _selectedDue = cand;
                        _remainingDueDate = cand?.dueDate;
                      }),
                      onSplitRemainingChanged: (v) =>
                          setState(() => _splitRemainingDue = v),
                      onPickRemainingDueDate: effectiveSelected == null
                          ? null
                          : () async {
                              final base = parseIsoDate(
                                    _remainingDueDate ??
                                        effectiveSelected.dueDate,
                                  ) ??
                                  DateTime.now();
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: base,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2040),
                              );
                              if (picked != null && mounted) {
                                setState(
                                  () =>
                                      _remainingDueDate = formatIsoDate(picked),
                                );
                              }
                            },
                    ),
                  ),
              ],
            );
          }(),
          if (principalMinor > 0) ...[
            const SizedBox(height: 12),
            Text(
              'Total from wallet: ${wideFormatMinor(totalOutflow, spec)} · '
              'Owed ${newOwed < 0 ? 'Credit +${wideFormatMinor(-newOwed, spec)}' : wideFormatMinor(newOwed, spec)}'
              '${newAvail != null ? ' · Remaining Credit ${wideFormatMinor(newAvail, spec)}' : ''}'
              '${feeMinor > 0 ? ' · Interest Expense ${wideFormatMinor(feeMinor, spec)}' : ''}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: const Color(0xFF10B981),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _saving || wallets.isEmpty
                    ? null
                    : () async {
                        setState(() {
                          _saving = true;
                          _error = null;
                        });
                        final groups =
                            ref.read(accountGroupsProvider).asData?.value ??
                                const [];
                        final schedules =
                            ref.read(schedulesProvider).asData?.value ??
                                const [];
                        final occurrences = ref
                                .read(allScheduleOccurrencesProvider)
                                .asData
                                ?.value ??
                            const [];
                        final existingAllocs = ref
                                .read(occurrenceAllocationsProvider)
                                .asData
                                ?.value ??
                            const <OccurrenceAllocation>[];
                        final groupById = {for (final g in groups) g.uuid: g};
                        final duesResult = CreditPaymentReconciler
                            .findCandidateDuesForLiability(
                          liability: card,
                          allAccounts: accounts,
                          groupById: groupById,
                          schedules: schedules,
                          occurrences: occurrences,
                          existingAllocations: existingAllocs,
                          paymentAmountMinor: totalOutflow,
                        );
                        final resolvedDue = _allocationMode ==
                                CreditPaymentAllocationMode.pickSpecificDue
                            ? (_selectedDue != null
                                ? duesResult.candidates
                                    .where(
                                      (c) =>
                                          c.selectionKey ==
                                          _selectedDue?.selectionKey,
                                    )
                                    .firstOrNull
                                : duesResult.defaultSelected ??
                                    duesResult.candidates.firstOrNull)
                            : null;
                        final facilitySummary =
                            ref.read(creditFacilitySummaryProvider(card.uuid));
                        final waterfallPlan = (_allocationMode ==
                                    CreditPaymentAllocationMode.autoWaterfall &&
                                facilitySummary != null &&
                                totalOutflow > 0)
                            ? CreditPaymentAllocator.planWaterfall(
                                paymentMinor: totalOutflow,
                                summary: facilitySummary,
                                schedules: schedules,
                                occurrences: occurrences,
                                existingAllocations: existingAllocs,
                                prepayFutureInstallments:
                                    _prepayFutureInstallments,
                                today: parseIsoDate(_date),
                              )
                            : null;
                        final useWaterfall = waterfallPlan != null &&
                            waterfallPlan.occurrenceAllocations.isNotEmpty;
                        final result = await ref
                            .read(creditCardActionsProvider)
                            .payCard(
                              card: card,
                              spec: spec,
                              date: _date,
                              fromWalletUuid: _fromWalletUuid,
                              principalText: _principalCtrl.text,
                              feeText: _feeCtrl.text,
                              interestExpenseAccountUuid: _interestExpenseUuid,
                              memoText: _memoCtrl.text,
                              updateCardDefaultRate:
                                  rateChanged && _updateCardDefaultRate,
                              newInterestRateBps: normalizedBps,
                              waterfallPlan:
                                  useWaterfall ? waterfallPlan : null,
                              dueSettlement: useWaterfall || resolvedDue == null
                                  ? null
                                  : CreditDueSettlementSelection(
                                      scheduleUuid: resolvedDue.scheduleUuid,
                                      occurrenceUuid:
                                          resolvedDue.occurrenceUuid,
                                      dueDate: resolvedDue.dueDate,
                                      splitRemaining: _splitRemainingDue,
                                      remainingDueDate: _remainingDueDate,
                                    ),
                            );
                        if (!context.mounted) return;
                        if (result.isSuccess) {
                          Navigator.pop(context, result.entryUuid);
                        } else {
                          setState(() {
                            _error = result.error;
                            _saving = false;
                          });
                        }
                      },
                icon: const Icon(Icons.payments_rounded, size: 16),
                label: Text(
                  totalOutflow > 0
                      ? 'Pay ${wideFormatMinor(totalOutflow, spec)}'
                      : 'Record Payment',
                ),
              ),
            ],
          ),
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

Future<void> _showWideAdjustCreditLimitDialog(
  BuildContext context,
  AccountBalance balance,
  CurrencySpec spec,
) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Consumer(
            builder: (context, ref, _) {
              final history = ref
                      .watch(creditLimitHistoryProvider(balance.account.uuid))
                      .asData
                      ?.value ??
                  const <CreditLimitHistoryEntry>[];
              final profiles =
                  ref.watch(creditProfilesProvider).asData?.value ??
                      const <CreditProfile>[];
              final profile = profiles
                  .where((p) => p.accountUuid == balance.account.uuid)
                  .firstOrNull;
              final currentLimitMinor =
                  profile?.creditLimitMinor ?? balance.account.creditLimitMinor;
              final todayIso = ref.watch(currentLocalDateProvider);
              return AdjustCreditLimitSheet(
                accountName: balance.account.name,
                currencySpec: spec,
                currentLimitMinor: currentLimitMinor,
                currentBalanceMinor: balance.balanceMinor,
                initialEffectiveDate: todayIso,
                history: history,
                formatAmount: (m) => wideFormatMinor(m, spec),
                onClose: () => Navigator.of(ctx).pop(),
                onSubmit: ({
                  required int newLimitMinor,
                  required CreditLimitChangeKind kind,
                  required String effectiveDate,
                  String? expiresOn,
                  String? notes,
                }) async {
                  final result = await ref
                      .read(creditCardActionsProvider)
                      .adjustCreditLimit(
                        account: balance.account,
                        newLimitMinor: newLimitMinor,
                        kind: kind,
                        effectiveDate: effectiveDate,
                        expiresOn: expiresOn,
                        notes: notes,
                      );
                  return result.isSuccess ? null : result.error;
                },
              );
            },
          ),
        ),
      ),
    ),
  );
}
