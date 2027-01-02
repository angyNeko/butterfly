// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../forecast/compact_forecast_screen.dart';
import '../forecast/compact_granular_forecast_screen.dart';
import '../manage/manage_editors.dart';
import '../manage/manage_sections.dart';
import '../payslips/compact_payslips_screen.dart';
import '../payslips/payslip_sheets.dart';
import '../receipts/compact_receipts_view.dart';
import '../reports/compact_budget_adherence_screen.dart';
import '../reports/compact_credit_activity_screen.dart';
import '../reports/compact_daily_report_screen.dart';
import '../reports/compact_monthly_report_screen.dart';
import '../reports/compact_weekly_report_screen.dart';
import '../schedules/compact_schedules_view.dart';
import '../shared/ui_helpers.dart';
import 'convert_to_installment_sheet.dart';
import 'entry_composer_sheet.dart';
import 'entry_detail_sheet.dart';
import 'pay_credit_card_sheet.dart';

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
/// - **Bills & Dues** navigation shortcut ([CompactSchedulesScreen]) + unpaid
///   bills due within the next 5 days.
/// - **Spending by Category** interactive donut graph.
class CompactFinanceView extends ConsumerStatefulWidget {
  const CompactFinanceView({super.key});

  @override
  ConsumerState<CompactFinanceView> createState() => _CompactFinanceViewState();
}

class _CompactFinanceViewState extends ConsumerState<CompactFinanceView> {
  late DateTime _selectedMonth =
      DateTime(DateTime.now().year, DateTime.now().month);
  bool _showAllCategories = false;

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

    // Upcoming unpaid bills strictly within today .. today + 5 days (handles month rollover)
    final todayDate = DateTime(now.year, now.month, now.day);
    final fiveDaysOutDate = todayDate.add(const Duration(days: 5));
    final fiveDaysOutIso = formatIsoDate(fiveDaysOutDate);
    final thisMonthDues = ref
            .watch(monthlyDuesProvider((year: todayDate.year, month: todayDate.month)))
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
    var overdueCount = 0;
    for (final d in [...thisMonthDues, ...nextMonthDues]) {
      if (d.isPaid || d.isSkipped) continue;
      final isOverdue =
          d.dueDate.compareTo(todayIso) < 0 &&
          thisMonthDues.any((m) => m.id == d.id);
      final isUpcoming =
          d.dueDate.compareTo(todayIso) >= 0 &&
          d.dueDate.compareTo(fiveDaysOutIso) <= 0;
      if (!isOverdue && !isUpcoming) continue;
      if (seenDueIds.add(d.id)) {
        upcomingUnpaidDues.add(d);
        if (isOverdue) overdueCount++;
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
    final pendingPayslips = ref.watch(pendingPayslipsProvider);
    final allPayslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final yearPayslipCount = allPayslips
        .where((p) => p.isCompleted && p.paydayYear == now.year)
        .length;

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
        }
      }
    }

    final totalCategorySpend =
        spendByCatUuid.values.fold<int>(0, (s, v) => s + v);
    final elapsedDays =
        isCurrentMonth ? now.day.clamp(1, monthEnd.day) : monthEnd.day;
    final dailyAvgMinor = (totalCategorySpend / elapsedDays).round();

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

    void openPayslips() {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const CompactPayslipsScreen(),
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

    final isDark = theme.brightness == Brightness.dark;
    final visual = HyperVisualTheme.of(context);
    final useOledHero = visual.isOled;

    final spendingHeroContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'My Spending • $shortMonthLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: useOledHero
                      ? const Color(0xFF0A0D12)
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: useOledHero
                    ? Colors.white
                    : theme.colorScheme.primary.withValues(
                        alpha: isDark ? 0.20 : 0.12,
                      ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                isCurrentMonth
                    ? 'Today ${formatMinor(todaySpendMinor, spec)}'
                    : '$postedActivityCount txn${postedActivityCount == 1 ? '' : 's'}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: useOledHero
                      ? const Color(0xFF0A0D12)
                      : theme.colorScheme.primary,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatMinor(totalCategorySpend, spec),
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: useOledHero ? const Color(0xFF0A0D12) : null,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1.1,
                        height: 1.05,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 14,
                        color: useOledHero
                            ? const Color(0xFF0A0D12)
                            : theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Daily Avg · ${formatMinor(dailyAvgMinor, spec)}/day',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: useOledHero
                                ? const Color(0xFF0A0D12).withValues(alpha: 0.78)
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (donutItems.isNotEmpty) ...[
              const SizedBox(width: 12),
              Builder(
                builder: (context) {
                  final chart = CategoryDonutChart(
                    categories: [
                      for (final d in donutItems) d.item,
                    ],
                    centerAmountLabel:
                        '${(donutItems.first.item.shareFraction * 100).round()}%',
                    centerSubtitle: 'Top',
                    size: 108,
                  );
                  if (!useOledHero) return chart;
                  return Theme(
                    data: theme.copyWith(
                      colorScheme: theme.colorScheme.copyWith(
                        onSurface: const Color(0xFF0A0D12),
                        onSurfaceVariant:
                            const Color(0xFF0A0D12).withValues(alpha: 0.72),
                        surfaceContainerHighest:
                            Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                    child: chart,
                  );
                },
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        Divider(
          height: 1,
          color: useOledHero
              ? const Color(0xFF0A0D12).withValues(alpha: 0.12)
              : null,
        ),
        const SizedBox(height: 10),
        if (donutItems.isEmpty)
          Text(
            'No category spending in $monthLabel yet.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: useOledHero
                  ? const Color(0xFF0A0D12).withValues(alpha: 0.72)
                  : theme.colorScheme.onSurfaceVariant,
            ),
          )
        else ...[
          for (var i = 0;
              i <
                  (_showAllCategories
                      ? donutItems.length
                      : donutItems.length.clamp(0, 4));
              i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                color: useOledHero
                    ? const Color(0xFF0A0D12).withValues(alpha: 0.10)
                    : null,
              ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => openActivities(accountUuid: donutItems[i].uuid),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: donutItems[i].item.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        donutItems[i].item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: useOledHero ? const Color(0xFF0A0D12) : null,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(donutItems[i].item.shareFraction * 100).round()}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: useOledHero
                            ? const Color(0xFF0A0D12).withValues(alpha: 0.72)
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatMinor(donutItems[i].item.amountMinor, spec),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: useOledHero ? const Color(0xFF0A0D12) : null,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (donutItems.length > 4)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(
                  () => _showAllCategories = !_showAllCategories,
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  foregroundColor: useOledHero
                      ? const Color(0xFF0A0D12)
                      : theme.colorScheme.primary,
                ),
                child: Text(
                  _showAllCategories
                      ? 'Show less'
                      : 'Show all ${donutItems.length} categories',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ],
    );

    return HyperAmbientCanvas(
      child: CustomScrollView(
        slivers: [
          HyperSliverAppBar(
            title: 'Finance',
            automaticallyImplyLeading: false,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.payments_rounded, size: 20),
                  tooltip: 'Payslips',
                  onPressed: openPayslips,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.event_repeat_rounded, size: 20),
                  tooltip: 'Bills & Dues',
                  onPressed: () => openBills(showActiveBills: false),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.tune_rounded, size: 20),
                  tooltip: 'Manage Wallets & Cards',
                  onPressed: openManageWallets,
                ),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              16,
              2,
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
                const SizedBox(height: 14),

                // 2. Hero Spending Card (PayPal sky-blue block in True OLED;
                //    Soft Light Glass card in Light & Standard Dark)
                if (useOledHero)
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF88D0FF),
                          Color(0xFF6BC0FF),
                        ],
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    child: spendingHeroContent,
                  )
                else
                  HyperGlassCard(
                    borderRadius: 28,
                    tintColor: theme.colorScheme.primary,
                    elevated: true,
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    child: spendingHeroContent,
                  ),
                const SizedBox(height: 22),

                // 3. Wallets & Cards (~30% more compact cards)
                Row(
                  children: [
                    const Expanded(
                      child: HyperSectionLabel('WALLETS & CARDS'),
                    ),
                    TextButton(
                      onPressed: openManageWallets,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Manage'),
                    ),
                    const SizedBox(width: 4),
                    HyperGlassIconButton(
                      icon: const Icon(Icons.add_rounded, size: 20),
                      size: 36,
                      tooltip: 'Add Wallet or Card',
                      onPressed: () => showAccountEditorSheet(
                        context,
                        ref,
                        allowedNatures: const {
                          AccountNature.asset,
                          AccountNature.liability,
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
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
                    height: 116,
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
                                    ? 'Credit'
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
                const SizedBox(height: 22),

                // 4. Activity & Trends (Daily, Weekly & Monthly dedicated pages)
                const HyperSectionLabel('ACTIVITY & TRENDS'),
                Row(
                  children: [
                    Expanded(
                      child: _FinanceReportShortcutCard(
                        icon: Icons.today_rounded,
                        color: const Color(0xFF10B981),
                        title: 'Daily',
                        subtitle: '30-day & today',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CompactDailyReportScreen(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FinanceReportShortcutCard(
                        icon: Icons.calendar_view_week_rounded,
                        color: const Color(0xFF0EA5E9),
                        title: 'Weekly',
                        subtitle: '7-day pace',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CompactWeeklyReportScreen(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FinanceReportShortcutCard(
                        icon: Icons.bar_chart_rounded,
                        color: const Color(0xFF8B5CF6),
                        title: 'Monthly',
                        subtitle: 'By week & 3M–12M',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CompactMonthlyReportScreen(
                              initialAnchorMonth: _selectedMonth,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _FinanceReportShortcutCard(
                  icon: Icons.track_changes_rounded,
                  color: const Color(0xFFF59E0B),
                  title: 'Daily Limit & Overspend History',
                  subtitle: 'Past days vs. historical daily limit & overspend',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactBudgetAdherenceScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _FinanceReportShortcutCard(
                  icon: Icons.credit_card_rounded,
                  color: ReportLensColors.creditAndBnpl,
                  title: 'Credit & BNPL Activity',
                  subtitle: 'Charges, repayments, interest & net debt trend',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactCreditActivityScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                // 5. Bills & Dues navigation + unpaid bills due within next 5 days
                Row(
                  children: [
                    const Expanded(child: HyperSectionLabel('BILLS & DUES')),
                    HyperGlassIconButton(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      size: 34,
                      tooltip: 'Add Bill',
                      onPressed: () => showScheduleEditorSheet(context, ref),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _FinanceBillsNavCard(
                  subtitle: upcomingUnpaidDues.isNotEmpty
                      ? [
                          if (overdueCount > 0) '$overdueCount overdue',
                          if (upcomingUnpaidDues.length - overdueCount > 0)
                            '${upcomingUnpaidDues.length - overdueCount} due in next 5 days',
                          if (upcomingSameCurrency)
                            formatMinor(upcomingTotalMinor, spec),
                        ].join(' · ')
                      : (activeSchedulesCount > 0
                          ? '$activeSchedulesCount active · Nothing due in next 5 days'
                          : 'Recurring bills, installments & monthly dues'),
                  onTap: () => openBills(showActiveBills: false),
                ),
                if (upcomingUnpaidDues.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  HyperGlassCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < upcomingUnpaidDues.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _UpcomingDueTile(
                            item: upcomingUnpaidDues[i],
                            todayDate: todayDate,
                            spec: resolveCurrencySpec(
                              currencies,
                              upcomingUnpaidDues[i].currencyCode,
                            ),
                            onPay: () => showPayDueSheet(
                              context,
                              ref,
                              due: upcomingUnpaidDues[i],
                              schedule: upcomingUnpaidDues[i].scheduleUuid ==
                                      null
                                  ? null
                                  : scheduleById[
                                      upcomingUnpaidDues[i].scheduleUuid!],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 22),

                // 5a. Cash Forecast
                const HyperSectionLabel('CASH FORECAST'),
                _FinanceReportShortcutCard(
                  icon: Icons.show_chart_rounded,
                  color: const Color(0xFF2563EB),
                  title: 'Cash Forecast',
                  subtitle: '3–12 month balance outlook & spending planner',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactForecastScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _FinanceReportShortcutCard(
                  icon: Icons.calendar_view_week_rounded,
                  color: const Color(0xFF0EA5E9),
                  title: 'Weekly & Daily Cash Forecast',
                  subtitle:
                      'Intra-month cash dips & weekly/daily limit adjustments',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactGranularForecastScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                // 5b. Payslips & Salary (dedicated page with pending badge)
                Row(
                  children: [
                    const Expanded(child: HyperSectionLabel('PAYSLIPS')),
                    HyperGlassIconButton(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      size: 34,
                      tooltip: 'Log Salary (No Payslip Yet)',
                      onPressed: () =>
                          showQuickSalaryDepositSheet(context, ref),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                HyperGlassCard(
                  tintColor: pendingPayslips.isNotEmpty
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF10B981),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onTap: openPayslips,
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: (pendingPayslips.isNotEmpty
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFF10B981))
                            .withValues(alpha: 0.16),
                        foregroundColor: pendingPayslips.isNotEmpty
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF10B981),
                        child: Icon(
                          pendingPayslips.isNotEmpty
                              ? Icons.hourglass_top_rounded
                              : Icons.payments_rounded,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Payslips & Salary',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              pendingPayslips.isNotEmpty
                                  ? '${pendingPayslips.length} salary deposit${pendingPayslips.length == 1 ? '' : 's'} waiting for payslip · Tap to itemize'
                                  : (yearPayslipCount > 0
                                      ? '$yearPayslipCount itemized in ${now.year} · YTD & breakdown'
                                      : 'Log salary first, attach itemized payslip later'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: pendingPayslips.isNotEmpty
                                    ? const Color(0xFFF59E0B)
                                    : theme.colorScheme.onSurfaceVariant,
                                fontWeight: pendingPayslips.isNotEmpty
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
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

class _FinanceBillsNavCard extends StatelessWidget {
  final String subtitle;
  final VoidCallback onTap;

  const _FinanceBillsNavCard({
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return HyperGlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: visual.isOled
                ? Colors.white.withValues(alpha: 0.10)
                : theme.colorScheme.primary.withValues(
                    alpha: isDark ? 0.16 : 0.12,
                  ),
            foregroundColor:
                visual.isOled ? Colors.white : theme.colorScheme.primary,
            child: const Icon(Icons.event_repeat_rounded, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bills & Dues',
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
                    fontFeatures: const [FontFeature.tabularFigures()],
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

class _UpcomingDueTile extends StatelessWidget {
  final MonthlyDueItem item;
  final DateTime todayDate;
  final CurrencySpec spec;
  final VoidCallback onPay;

  const _UpcomingDueTile({
    required this.item,
    required this.todayDate,
    required this.spec,
    required this.onPay,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parsedDue = parseIsoDate(item.dueDate);
    final daysUntil = parsedDue == null
        ? 0
        : DateTime(parsedDue.year, parsedDue.month, parsedDue.day)
            .difference(todayDate)
            .inDays;
    final urgencyColor = daysUntil <= 0
        ? const Color(0xFFEF4444)
        : (daysUntil <= 2 ? const Color(0xFFF59E0B) : const Color(0xFF6366F1));
    final timingLabel = switch (daysUntil) {
      < 0 => 'Overdue',
      0 => 'Due today',
      1 => 'Due tomorrow',
      _ => 'Due in $daysUntil days',
    };

    return ListTile(
      dense: true,
      onTap: onPay,
      leading: CircleAvatar(
        radius: 17,
        backgroundColor: urgencyColor.withValues(alpha: 0.16),
        foregroundColor: urgencyColor,
        child: const Icon(Icons.event_available_rounded, size: 18),
      ),
      title: Text(
        item.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        '$timingLabel · ${formatHumanDate(item.dueDate)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: daysUntil <= 1
              ? urgencyColor
              : theme.colorScheme.onSurfaceVariant,
          fontWeight: daysUntil <= 1 ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatMinor(item.amountMinor, spec),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: onPay,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 30),
            ),
            child: const Text('Pay'),
          ),
        ],
      ),
    );
  }
}

/// Reusable horizontal wallet/card tile styled after PayPal's compact dark
/// matte card rows (~30% smaller footprint: 144×116dp) with miniature card
/// artwork, masked last-4 subtitle (`Credit ••5018`), tabular balance, and
/// slim credit utilization indicator.
class CompactWalletCarouselCard extends StatelessWidget {
  final AccountBalance bal;
  final CurrencySpec spec;
  final String groupLabel;
  final VoidCallback onTap;

  const CompactWalletCarouselCard({
    super.key,
    required this.bal,
    required this.spec,
    required this.groupLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final acc = bal.account;
    final color =
        colorFromHex(acc.colorHex, fallback: theme.colorScheme.primary);
    final avail = bal.availableCreditMinor;
    final limit = acc.creditLimitMinor;
    final isLiability = acc.nature == AccountNature.liability;
    final isOverpaidCard = isLiability && bal.balanceMinor < 0;
    final isNegativeOrOwed = (isLiability && bal.balanceMinor > 0) ||
        (!isLiability && bal.balanceMinor < 0);
    final balanceColor = isOverpaidCard
        ? const Color(0xFF10B981)
        : (isNegativeOrOwed ? const Color(0xFFF59E0B) : null);
    final hasLimit = limit != null && limit > 0;
    final utilization =
        hasLimit ? (bal.balanceMinor / limit).clamp(0.0, 1.0) : 0.0;
    final utilizationPct =
        hasLimit ? ((bal.balanceMinor / limit) * 100).clamp(0, 999).round() : 0;
    final subtitleText =
        acc.lastFourDigits != null && acc.lastFourDigits!.isNotEmpty
            ? '${isLiability ? 'Credit' : groupLabel} ••${acc.lastFourDigits}'
            : '$groupLabel · ${acc.currencyCode}';

    return SizedBox(
      width: 144,
      child: HyperGlassCard(
        borderRadius: 20,
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 9),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Mini card artwork thumbnail (PayPal-inspired)
                Container(
                  width: 30,
                  height: 20,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.alphaBlend(
                          Colors.white.withValues(alpha: 0.14),
                          color,
                        ),
                        Color.alphaBlend(
                          Colors.black.withValues(alpha: 0.36),
                          color,
                        ),
                      ],
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      iconForKey(acc.iconKey),
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      hasLimit ? '$utilizationPct%' : acc.currencyCode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: hasLimit && utilization >= 0.8
                            ? const Color(0xFFEF4444)
                            : theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              acc.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                height: 1.15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              subtitleText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                height: 1.15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                isOverpaidCard
                    ? '+${formatMinor(-bal.balanceMinor, spec)} credit'
                    : formatMinor(bal.balanceMinor, spec),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 14.5,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                  color: balanceColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (hasLimit) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: utilization,
                  minHeight: 3,
                  backgroundColor: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.black.withValues(alpha: 0.08),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    utilization >= 0.8 ? const Color(0xFFEF4444) : color,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${formatMinor(avail ?? (limit - bal.balanceMinor), spec)} left',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: (avail ?? (limit - bal.balanceMinor)) < 0
                      ? const Color(0xFFEF4444)
                      : const Color(0xFFF59E0B),
                  fontWeight: FontWeight.w700,
                  fontSize: 9.5,
                  height: 1.1,
                  fontFeatures: const [FontFeature.tabularFigures()],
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
    final schedules =
        ref.watch(schedulesProvider).asData?.value ?? const <LedgerSchedule>[];
    final occurrences = ref
            .watch(allScheduleOccurrencesProvider)
            .asData
            ?.value ??
        const <ScheduleOccurrence>[];

    if (bal == null) {
      return const SizedBox(
        height: 220,
        child: Center(child: Text('Wallet not found.')),
      );
    }

    final acc = bal.account;
    final spec = resolveCurrencySpec(currencies, acc.currencyCode);
    final avail = bal.availableCreditMinor;
    final isLiability = acc.nature == AccountNature.liability;
    final cardSummary = isLiability
        ? CreditCardCycleCalculator.compute(
            account: acc,
            currentBalanceMinor: bal.balanceMinor,
            entries: feed,
            schedules: schedules,
            occurrences: occurrences,
          )
        : null;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (ctx, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
        children: [
          const HyperSheetHandle(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                acc.name,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (!isLiability)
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
              if (cardSummary != null) ...[
                () {
                  final facilitySummary =
                      ref.watch(creditFacilitySummaryProvider(acc.uuid));
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 10),
                      _CreditCardCyclePanel(
                        summary: cardSummary,
                        spec: spec,
                        cappedUnbilledMinor: facilitySummary?.currentUsageMinor,
                      ),
                      if (facilitySummary != null) ...[
                        const SizedBox(height: 10),
                        CreditFacilitySummaryCard(
                          summary: facilitySummary,
                          formatAmount: (m) => formatMinor(m, spec),
                        ),
                      ],
                    ],
                  );
                }(),
              ],
              const SizedBox(height: 12),
              if (isLiability) ...[
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: FilledButton.icon(
                        onPressed: () => showPayCreditCardSheet(
                          context,
                          ref,
                          bal,
                          statementSummary: cardSummary,
                        ),
                        icon: const Icon(Icons.payments_rounded, size: 17),
                        label: Text(
                          cardSummary != null &&
                                  cardSummary.remainingStatementDueMinor > 0
                              ? 'Pay (${formatMinor(cardSummary.remainingStatementDueMinor, spec)})'
                              : creditPrimaryPayLabel(acc),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.tonalIcon(
                        onPressed: () => showDrawCreditLineSheet(
                          context,
                          ref,
                          bal,
                        ),
                        icon: const Icon(Icons.call_received_rounded, size: 16),
                        label: const Text(
                          'Draw',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                if (bal.balanceMinor > 0 &&
                    isRevolvingCreditCardAccount(
                      acc,
                      {
                        for (final g in ref.watch(accountGroupsProvider).asData?.value ??
                            const <AccountGroup>[])
                          g.uuid: g,
                      },
                    )) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => showConvertToInstallmentSheet(
                      context,
                      liabilityAccount: acc,
                      principalMinor: cardSummary != null &&
                              cardSummary.remainingStatementDueMinor > 0
                          ? cardSummary.remainingStatementDueMinor
                          : bal.balanceMinor,
                      anchorDate: cardSummary?.lastStatementDate ??
                          formatIsoDate(DateTime.now()),
                    ),
                    icon: const Icon(Icons.calendar_month_rounded, size: 16),
                    label: const Text('Convert Balance to Installment'),
                  ),
                ],
                if (acc.accountSubtype == AccountSubtype.creditCard ||
                    acc.accountSubtype == AccountSubtype.creditLine) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _showAdjustCreditLimitSheet(context, bal, spec),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: const Text('Adjust Limit'),
                  ),
                ],
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () =>
                          showReconcileBalanceSheet(context, ref, bal),
                      icon: const Icon(Icons.balance_rounded, size: 16),
                      label: const Text('Reconcile'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showEntryComposerSheet(
                        context,
                        ref,
                        initialMode: ManualEntryMode.opening,
                        preselectedAccountUuid: acc.uuid,
                      ),
                      icon: const Icon(Icons.flag_rounded, size: 16),
                      label: const Text('Starting Bal.'),
                    ),
                  ),
                ],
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
class CompactActivityTile extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final entry = details.entry;
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final accById = {for (final a in accounts) a.uuid: a};
    final color = entryDisplayColor(details, accById);
    final displayLabel = entryDisplayLabel(details, accById);
    final isVoid = entry.status == EntryStatus.voided;
    final ccy = details.postings.firstOrNull?.currencyCode ?? 'PHP';
    final spec = resolveCurrencySpec(currencies, ccy);

    int displayMinor = details.totalDebitMinor;
    bool showSign = false;
    if (focusAccountUuid != null && focusAccountNature != null) {
      var delta = 0;
      for (final p in details.postings) {
        if (p.accountUuid != focusAccountUuid) continue;
        // Show cash/credit-limit impact consistently for both wallets and
        // credit cards: debits (inflows, refunds, card payments) are positive
        // (green), and credits (charges/outflows) are negative (red).
        delta += (p.debitMinor - p.creditMinor);
      }
      displayMinor = delta;
      showSign = true;
    }

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: isVoid ? 0.08 : 0.16),
        foregroundColor: isVoid ? theme.colorScheme.outline : color,
        child: Icon(entryDisplayIcon(details, accById), size: 20),
      ),
      title: Text(
        entry.memo ?? details.merchantName ?? displayLabel,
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
          displayLabel,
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

class _FinanceReportShortcutCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _FinanceReportShortcutCard({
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
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: color.withValues(alpha: 0.16),
                foregroundColor: color,
                child: Icon(icon, size: 17),
              ),
              const Spacer(),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              maxLines: 1,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CreditCardCyclePanel extends StatelessWidget {
  final CreditCardStatementSummary summary;
  final CurrencySpec spec;
  final int? cappedUnbilledMinor;

  const _CreditCardCyclePanel({
    required this.summary,
    required this.spec,
    this.cappedUnbilledMinor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = colorFromHex(
      summary.account.colorHex,
      fallback: theme.colorScheme.primary,
    );
    final dueDays = summary.daysUntilDue;
    final dueStatusText = !summary.hasDueDate
        ? null
        : summary.isStatementPaid
            ? 'Statement Paid'
            : summary.isOverdue
                ? 'Overdue ${-dueDays!}d'
                : dueDays == 0
                    ? 'Due today'
                    : 'Due in ${dueDays}d';
    final dueStatusColor = summary.isStatementPaid
        ? const Color(0xFF10B981)
        : summary.isOverdue
            ? const Color(0xFFEF4444)
            : (dueDays != null && dueDays <= 5)
                ? const Color(0xFFF59E0B)
                : theme.colorScheme.primary;

    return HyperGlassCard(
      tintColor: summary.isOverpaid ? const Color(0xFF10B981) : cardColor,
      borderRadius: 18,
      padding: const EdgeInsets.all(14),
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
                      summary.isOverpaid ? 'OVERPAID CREDIT' : 'BALANCE OWED',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: summary.isOverpaid
                            ? const Color(0xFF10B981)
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summary.isOverpaid
                          ? '+${formatMinor(summary.overpaidCreditMinor, spec)}'
                          : formatMinor(summary.currentBalanceMinor, spec),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: summary.isOverpaid
                            ? const Color(0xFF10B981)
                            : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (summary.hasCreditLimit)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'REMAINING CREDIT',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatMinor(summary.availableCreditMinor!, spec),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: (summary.availableCreditMinor! < 0)
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF10B981),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (summary.hasCreditLimit) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: summary.utilizationRatio,
                minHeight: 6,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.black.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation<Color>(
                  summary.utilizationRatio >= 0.8
                      ? const Color(0xFFEF4444)
                      : cardColor,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '${summary.utilizationPercent}% of ${formatMinor(summary.creditLimitMinor!, spec)} limit',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                if (summary.dueDate != null && dueStatusText != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: dueStatusColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      dueStatusText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: dueStatusColor,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (summary.hasInterestRate && summary.currentBalanceMinor > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _CardCycleMetric(
                      label:
                          'Est. Fee (${CreditCardCycleCalculator.formatInterestRatePercent(summary.interestRateBps!)}%)',
                      value: formatMinor(summary.estimatedInterestMinor, spec),
                      valueColor: const Color(0xFFF59E0B),
                    ),
                  ),
                  Expanded(
                    child: _CardCycleMetric(
                      label: 'Est. Total to Pay',
                      value:
                          formatMinor(summary.estimatedTotalPayoffMinor, spec),
                      valueColor: const Color(0xFFF59E0B),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (summary.hasStatementCycle || summary.hasDueDate) ...[
            const SizedBox(height: 12),
            Divider(
              height: 1,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.black.withValues(alpha: 0.08),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (summary.hasStatementCycle) ...[
                  Expanded(
                    child: _CardCycleMetric(
                      label: summary.isStatementPaid
                          ? 'Statement (Paid)'
                          : 'Statement Due',
                      value: formatMinor(
                        summary.remainingStatementDueMinor,
                        spec,
                      ),
                      valueColor: summary.remainingStatementDueMinor > 0
                          ? dueStatusColor
                          : const Color(0xFF10B981),
                    ),
                  ),
                  Expanded(
                    child: _CardCycleMetric(
                      label: 'Unbilled Spend',
                      value: formatMinor(
                        cappedUnbilledMinor ?? summary.unbilledChargesMinor,
                        spec,
                      ),
                    ),
                  ),
                ],
                if (summary.dueDate != null)
                  Expanded(
                    child: _CardCycleMetric(
                      label: 'Due Date',
                      value: formatHumanDate(summary.dueDate!),
                      valueColor: summary.isOverdue
                          ? const Color(0xFFEF4444)
                          : null,
                    ),
                  ),
              ],
            ),
            if (summary.nextStatementDate != null) ...[
              const SizedBox(height: 6),
              Text(
                'Last statement ${formatHumanDate(summary.lastStatementDate!)} · Next closes ${formatHumanDate(summary.nextStatementDate!)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 10.5,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CardCycleMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _CardCycleMetric({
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
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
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

Future<void> _showAdjustCreditLimitSheet(
  BuildContext context,
  AccountBalance balance,
  CurrencySpec spec,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Consumer(
      builder: (context, ref, _) {
        final history = ref
                .watch(creditLimitHistoryProvider(balance.account.uuid))
                .asData
                ?.value ??
            const <CreditLimitHistoryEntry>[];
        final profiles = ref.watch(creditProfilesProvider).asData?.value ??
            const <CreditProfile>[];
        final profile = profiles
            .where((p) => p.accountUuid == balance.account.uuid)
            .firstOrNull;
        final currentLimitMinor =
            profile?.creditLimitMinor ?? balance.account.creditLimitMinor;
        final todayIso = ref.watch(currentLocalDateProvider);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: AdjustCreditLimitSheet(
            accountName: balance.account.name,
            currencySpec: spec,
            currentLimitMinor: currentLimitMinor,
            currentBalanceMinor: balance.balanceMinor,
            initialEffectiveDate: todayIso,
            history: history,
            formatAmount: (m) => formatMinor(m, spec),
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
          ),
        );
      },
    ),
  );
}




