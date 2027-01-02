// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/entry_detail_sheet.dart';
import '../reports/compact_monthly_report_screen.dart';
import '../shared/ui_helpers.dart';

enum _SchedulesTab { dues, active }

enum _ScheduleStatusFilter { active, inactive, all }

class _ScheduleProgress {
  final int totalCount;
  final int paidCount;
  final int unpaidCount;
  final int? remainingMinor;
  final String nextDueDate;

  const _ScheduleProgress({
    required this.totalCount,
    required this.paidCount,
    required this.unpaidCount,
    required this.remainingMinor,
    required this.nextDueDate,
  });

  double get progressFraction =>
      totalCount > 0 ? (paidCount / totalCount).clamp(0.0, 1.0) : 0.0;
}

_ScheduleProgress _computeScheduleProgress(
  LedgerSchedule schedule,
  List<ScheduleOccurrence> occurrences,
  ScheduleTemplate tpl,
) {
  if (occurrences.isNotEmpty) {
    final paidCount = occurrences
        .where((o) => o.status == ScheduleOccurrenceStatus.paid)
        .length;
    final unpaid = occurrences
        .where((o) => o.status == ScheduleOccurrenceStatus.unpaid)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final remainingMinor = unpaid.fold<int>(0, (s, o) => s + o.amountMinor);
    return _ScheduleProgress(
      totalCount: occurrences.length,
      paidCount: paidCount,
      unpaidCount: unpaid.length,
      remainingMinor: remainingMinor,
      nextDueDate: unpaid.firstOrNull?.dueDate ?? schedule.nextRunDate,
    );
  }
  final remCycles = schedule.remainingCycles;
  return _ScheduleProgress(
    totalCount: 0,
    paidCount: 0,
    unpaidCount: remCycles ?? 0,
    remainingMinor:
        remCycles != null ? remCycles * tpl.amountMinor : null,
    nextDueDate: schedule.nextRunDate,
  );
}

/// Full-screen Compact Bills & Recurring route.
class CompactSchedulesScreen extends StatelessWidget {
  final bool initialShowActiveBills;
  const CompactSchedulesScreen({
    super.key,
    this.initialShowActiveBills = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HyperAmbientCanvas(
        child: CompactSchedulesBody(
          showBackButton: true,
          initialShowActiveBills: initialShowActiveBills,
        ),
      ),
    );
  }
}

/// Interactive Monthly Bills + Active Bills & Plans body (Static & Custom Dates).
class CompactSchedulesBody extends ConsumerStatefulWidget {
  final bool showBackButton;
  final bool initialShowActiveBills;
  const CompactSchedulesBody({
    super.key,
    this.showBackButton = false,
    this.initialShowActiveBills = false,
  });

  @override
  ConsumerState<CompactSchedulesBody> createState() =>
      _CompactSchedulesBodyState();
}

class _CompactSchedulesBodyState extends ConsumerState<CompactSchedulesBody> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late _SchedulesTab _tab =
      widget.initialShowActiveBills ? _SchedulesTab.active : _SchedulesTab.dues;
  _ScheduleStatusFilter _statusFilter = _ScheduleStatusFilter.active;
  ScheduleKind? _kindFilter;
  int _cutoffChartMonths = 6;

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duesAsync = ref.watch(
      monthlyDuesProvider((year: _month.year, month: _month.month)),
    );
    final allSchedules =
        ref.watch(allSchedulesProvider).asData?.value ?? const [];
    final allOccurrences =
        ref.watch(allScheduleOccurrencesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    final cadenceById = {for (final c in cadences) c.uuid: c};
    final providerById = {for (final p in providers) p.uuid: p};
    final defaultSpec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);

    final occsBySchedule = <String, List<ScheduleOccurrence>>{};
    for (final o in allOccurrences) {
      occsBySchedule.putIfAbsent(o.scheduleUuid, () => []).add(o);
    }

    final activeSchedules = allSchedules.where((s) => s.active).toList();
    final inactiveSchedules = allSchedules.where((s) => !s.active).toList();

    var totalActiveRemainingMinor = 0;
    var activeRecurringCount = 0;
    for (final s in activeSchedules) {
      final tpl = ScheduleTemplate.fromJsonString(s.templateJson);
      final prog = _computeScheduleProgress(
        s,
        occsBySchedule[s.uuid] ?? const [],
        tpl,
      );
      if (prog.remainingMinor != null &&
          tpl.currencyCode.toUpperCase() == defaultSpec.code.toUpperCase()) {
        totalActiveRemainingMinor += prog.remainingMinor!;
      } else if (s.kind == ScheduleKind.bill) {
        activeRecurringCount++;
      }
    }

    final statusFiltered = switch (_statusFilter) {
      _ScheduleStatusFilter.active => activeSchedules,
      _ScheduleStatusFilter.inactive => inactiveSchedules,
      _ScheduleStatusFilter.all => allSchedules,
    };

    final filteredSchedules = statusFiltered
        .where((s) => _kindFilter == null || s.kind == _kindFilter)
        .toList()
      ..sort((a, b) {
        if (a.active != b.active) return a.active ? -1 : 1;
        return a.nextRunDate.compareTo(b.nextRunDate);
      });

    final dues = duesAsync.asData?.value ?? const [];
    final openDues = dues.where((d) => !d.isPaid && !d.isSkipped);
    final totalDueMinor = openDues.fold<int>(0, (s, d) => s + d.amountMinor);

    final now = DateTime.now();
    final nowMonthStart = DateTime(now.year, now.month, 1);
    final windowEndMonth = DateTime(
      now.year,
      now.month + _cutoffChartMonths - 1,
      1,
    );
    final chartAnchor = (!_month.isBefore(nowMonthStart) &&
            !_month.isAfter(windowEndMonth))
        ? nowMonthStart
        : DateTime(_month.year, _month.month, 1);
    final cutoffSeries = ReportGlance.buildCutoffDuesSeries(
      startYear: chartAnchor.year,
      startMonth: chartAnchor.month,
      monthCount: _cutoffChartMonths,
      schedules: allSchedules,
      occurrences: allOccurrences,
      cadences: cadences,
      currencyCode: defaultSpec.code,
      includeCardPayments: true,
    );

    return CustomScrollView(
      slivers: [
        if (widget.showBackButton)
          HyperSliverAppBar(
            title: 'Bills & Dues',
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.bar_chart_rounded, size: 20),
                  tooltip: '12M Dues Graph',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CompactMonthlyReportScreen(
                        initialShowNext12MDues: true,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.add_rounded, size: 22),
                  tooltip: 'Add Bill / Recurring',
                  onPressed: () => showScheduleEditorSheet(context, ref),
                ),
              ),
            ],
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            widget.showBackButton ? 8 : 4,
            16,
            HyperTokens.floatingNavClearance,
          ),
          sliver: SliverList.list(
            children: [
              () {
                final driftItems = ref.watch(creditScheduleDriftProvider);
                if (driftItems.isEmpty) return const SizedBox.shrink();
                final allAccs =
                    ref.watch(accountsProvider).asData?.value ?? const [];
                final liabilityAccounts = allAccs
                    .where(
                      (a) =>
                          !a.isSystem &&
                          !a.archived &&
                          a.nature == AccountNature.liability,
                    )
                    .toList(growable: false);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: CreditScheduleDriftBanner(
                    items: driftItems,
                    spec: defaultSpec,
                    onReconcile: (item) =>
                        showCreditScheduleDriftReconcileDialog(
                      context,
                      item: item,
                      spec: defaultSpec,
                      liabilityAccounts: liabilityAccounts,
                      onLinkScheduleToLiability: ({
                        required String scheduleUuid,
                        required String liabilityAccountUuid,
                      }) =>
                          ref
                              .read(scheduleActionsProvider)
                              .linkScheduleToLiability(
                                scheduleUuid: scheduleUuid,
                                liabilityAccountUuid: liabilityAccountUuid,
                              ),
                      onLinkUnlinkedPayment: (payment, occ) => ref
                          .read(scheduleActionsProvider)
                          .linkExistingPaymentToDue(
                            entryUuid: payment.entryUuid,
                            paidAmountMinor: payment.totalOutflowMinor,
                            paidDate: payment.date,
                            currencyCode: payment.currencyCode,
                            selection: CreditDueSettlementSelection(
                              scheduleUuid: occ.scheduleUuid,
                              occurrenceUuid: occ.uuid,
                              dueDate: occ.dueDate,
                            ),
                          ),
                      onMarkPastOccurrencesPaid: (occUuids) => ref
                          .read(scheduleActionsProvider)
                          .markPastOccurrencesPaidForReconciliation(
                            occurrenceUuids: occUuids,
                            paidDate: todayIsoDate(),
                          ),
                      onBookMissingOpeningPrincipal: ({
                        required String liabilityAccountUuid,
                        required int unpaidPrincipalMinor,
                        String? linkUnlinkedScheduleUuid,
                      }) =>
                          ref
                              .read(scheduleActionsProvider)
                              .bookMissingLoanOpeningBalance(
                                date: todayIsoDate(),
                                liabilityAccountUuid: liabilityAccountUuid,
                                unpaidPrincipalMinor: unpaidPrincipalMinor,
                                currencyCode: item.currencyCode,
                                linkUnlinkedScheduleUuid:
                                    linkUnlinkedScheduleUuid,
                                memo:
                                    'Opening principal reconciliation · ${item.liabilityAccountName}',
                              ),
                    ),
                  ),
                );
              }(),
              // Top Segmented Switcher: Monthly Dues vs Active Bills
              HyperGlassCard(
                borderRadius: 99,
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    Expanded(
                      child: _SchedulesSegmentButton(
                        label: 'Monthly Dues',
                        badge: openDues.isNotEmpty
                            ? '${openDues.length} left'
                            : null,
                        selected: _tab == _SchedulesTab.dues,
                        onTap: () => setState(() => _tab = _SchedulesTab.dues),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _SchedulesSegmentButton(
                        label: 'Active Bills',
                        badge: '${activeSchedules.length}',
                        selected: _tab == _SchedulesTab.active,
                        onTap: () =>
                            setState(() => _tab = _SchedulesTab.active),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (_tab == _SchedulesTab.dues) ...[
                HyperGlassCard(
                  tintColor: const Color(0xFF6366F1),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => _shiftMonth(-1),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              '${monthNames[_month.month - 1]} ${_month.year}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${openDues.length} left to pay · ${formatMinor(totalDueMinor, defaultSpec)}',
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
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: () => _shiftMonth(1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                HyperGlassCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: HyperSectionLabel(
                              '15TH & MONTH-END DUES',
                              padding: EdgeInsets.zero,
                            ),
                          ),
                          SegmentedButton<int>(
                            showSelectedIcon: false,
                            style: SegmentedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            segments: const [
                              ButtonSegment<int>(value: 6, label: Text('6M')),
                              ButtonSegment<int>(value: 12, label: Text('12M')),
                            ],
                            selected: {_cutoffChartMonths},
                            onSelectionChanged: (sel) => setState(
                              () => _cutoffChartMonths = sel.first,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      CutoffDuesBarChart(
                        months: cutoffSeries,
                        currency: defaultSpec,
                        focusedYear: _month.year,
                        focusedMonth: _month.month,
                        onSelectMonth: (y, m) => setState(
                          () => _month = DateTime(y, m),
                        ),
                      ),
                    ],
                  ),
                ),
                if (activeSchedules.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  HyperGlassCard(
                    borderRadius: HyperTokens.compactRadius,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    onTap: () => setState(() => _tab = _SchedulesTab.active),
                    child: Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            totalActiveRemainingMinor > 0
                                ? '${activeSchedules.length} active bills · ${formatMinor(totalActiveRemainingMinor, defaultSpec)} left'
                                : '${activeSchedules.length} active bills',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        Text(
                          'View all',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: HyperSectionLabel("THIS MONTH'S BILLS"),
                    ),
                    if (!widget.showBackButton)
                      TextButton.icon(
                        onPressed: () => showScheduleEditorSheet(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Add Bill'),
                      ),
                  ],
                ),
                if (dues.isEmpty)
                  HyperGlassCard(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'No bills due in ${monthNames[_month.month - 1]} ${_month.year}. Tap + to add a fixed bill, BillEase-style installment, or payday.',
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
                        for (var i = 0; i < dues.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _DueTile(
                            item: dues[i],
                            spec: resolveCurrencySpec(
                              currencies,
                              dues[i].currencyCode,
                            ),
                            providerName: dues[i].providerUuid == null
                                ? null
                                : providerById[dues[i].providerUuid]?.name,
                            onTapPaid: dues[i].linkedEntryUuid == null
                                ? null
                                : () => showEntryDetailSheet(
                                      context,
                                      ref,
                                      dues[i].linkedEntryUuid!,
                                    ),
                            onPostDue: (dues[i].isPaid || dues[i].isSkipped)
                                ? null
                                : () {
                                    final sched = dues[i].scheduleUuid == null
                                        ? null
                                        : allSchedules
                                            .where(
                                              (s) =>
                                                  s.uuid ==
                                                  dues[i].scheduleUuid,
                                            )
                                            .firstOrNull;
                                    showPayDueSheet(
                                      context,
                                      ref,
                                      due: dues[i],
                                      schedule: sched,
                                    );
                                  },
                          ),
                        ],
                      ],
                    ),
                  ),
              ] else ...[
                // Active Bills & Plans Tab
                HyperGlassCard(
                  tintColor: const Color(0xFF10B981),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 20,
                        backgroundColor: Color(0x2410B981),
                        foregroundColor: Color(0xFF10B981),
                        child: Icon(Icons.event_repeat_rounded, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${activeSchedules.length} Active Bill${activeSchedules.length == 1 ? '' : 's'} & Plan${activeSchedules.length == 1 ? '' : 's'}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (totalActiveRemainingMinor > 0)
                                  '${formatMinor(totalActiveRemainingMinor, defaultSpec)} total remaining',
                                if (activeRecurringCount > 0)
                                  '$activeRecurringCount ongoing recurring',
                                if (inactiveSchedules.isNotEmpty)
                                  '${inactiveSchedules.length} finished/paused',
                              ].join(' · '),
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
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text('Active (${activeSchedules.length})'),
                        selected: _statusFilter == _ScheduleStatusFilter.active,
                        onSelected: (_) => setState(
                          () => _statusFilter = _ScheduleStatusFilter.active,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(
                          'Finished / Paused (${inactiveSchedules.length})',
                        ),
                        selected:
                            _statusFilter == _ScheduleStatusFilter.inactive,
                        onSelected: (_) => setState(
                          () => _statusFilter = _ScheduleStatusFilter.inactive,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text('All (${allSchedules.length})'),
                        selected: _statusFilter == _ScheduleStatusFilter.all,
                        onSelected: (_) => setState(
                          () => _statusFilter = _ScheduleStatusFilter.all,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All Types'),
                        selected: _kindFilter == null,
                        onSelected: (_) => setState(() => _kindFilter = null),
                      ),
                      const SizedBox(width: 8),
                      for (final k in ScheduleKind.values) ...[
                        ChoiceChip(
                          label: Text(scheduleKindLabel(k)),
                          selected: _kindFilter == k,
                          onSelected: (_) => setState(() => _kindFilter = k),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (filteredSchedules.isEmpty)
                  HyperGlassCard(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      _statusFilter == _ScheduleStatusFilter.inactive
                          ? 'No finished or paused bills yet.'
                          : 'No bills or plans match this filter.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < filteredSchedules.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    Builder(
                      builder: (context) {
                        final s = filteredSchedules[i];
                        final tpl =
                            ScheduleTemplate.fromJsonString(s.templateJson);
                        final spec =
                            resolveCurrencySpec(currencies, tpl.currencyCode);
                        final timingLabel = switch (s.timingMode) {
                          ScheduleTimingMode.oneTime => 'One-time',
                          ScheduleTimingMode.manual => 'Custom dates',
                          ScheduleTimingMode.staticTiming =>
                            s.cadenceUuid == null
                                ? 'Fixed'
                                : (cadenceById[s.cadenceUuid]?.name ?? 'Fixed'),
                        };
                        final provName = s.providerUuid == null
                            ? null
                            : providerById[s.providerUuid]?.name;
                        final progress = _computeScheduleProgress(
                          s,
                          occsBySchedule[s.uuid] ?? const [],
                          tpl,
                        );
                        return _ActiveScheduleCard(
                          schedule: s,
                          template: tpl,
                          spec: spec,
                          timingLabel: timingLabel,
                          providerName: provName,
                          progress: progress,
                          onTap: () => showScheduleEditorSheet(
                            context,
                            ref,
                            existing: s,
                          ),
                        );
                      },
                    ),
                  ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SchedulesSegmentButton extends StatelessWidget {
  final String label;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  const _SchedulesSegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primary
              : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: selected
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? theme.colorScheme.onPrimary.withValues(alpha: 0.2)
                      : theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  badge!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActiveScheduleCard extends StatelessWidget {
  final LedgerSchedule schedule;
  final ScheduleTemplate template;
  final CurrencySpec spec;
  final String timingLabel;
  final String? providerName;
  final _ScheduleProgress progress;
  final VoidCallback onTap;

  const _ActiveScheduleCard({
    required this.schedule,
    required this.template,
    required this.spec,
    required this.timingLabel,
    required this.progress,
    required this.onTap,
    this.providerName,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = scheduleKindColor(schedule.kind);
    final isPaidOff = !schedule.active &&
        ((progress.totalCount > 0 && progress.unpaidCount == 0) ||
            schedule.remainingCycles == 0);
    final statusLabel = schedule.active
        ? 'Active'
        : (isPaidOff ? 'Paid Off' : 'Paused');
    final statusColor = schedule.active
        ? const Color(0xFF10B981)
        : (isPaidOff ? const Color(0xFF3B82F6) : theme.colorScheme.outline);

    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: color.withValues(alpha: 0.16),
                foregroundColor: color,
                child: Icon(
                  schedule.kind == ScheduleKind.installment
                      ? Icons.credit_score_rounded
                      : schedule.kind == ScheduleKind.cardPayment
                          ? Icons.credit_card_rounded
                          : schedule.kind == ScheduleKind.income
                              ? Icons.payments_rounded
                              : Icons.event_repeat_rounded,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            schedule.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            statusLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        timingLabel,
                        ?providerName,
                        if (schedule.active)
                          'Next ${formatHumanDate(progress.nextDueDate)}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      schedule.kind == ScheduleKind.installment
                          ? 'Per payment'
                          : template.isVariableAmount
                              ? 'Estimated amount'
                              : 'Amount',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      template.isVariableAmount
                          ? (template.amountMinor > 0
                              ? '~${formatMinor(template.amountMinor, spec)}'
                              : 'Variable (TBD)')
                          : formatMinor(template.amountMinor, spec),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (progress.remainingMinor != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Remaining',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      formatMinor(progress.remainingMinor!, spec),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: progress.remainingMinor! > 0
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF10B981),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (progress.totalCount > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress.progressFraction,
                minHeight: 6,
                backgroundColor: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.7),
                valueColor: AlwaysStoppedAnimation<Color>(
                  progress.unpaidCount == 0
                      ? const Color(0xFF10B981)
                      : color,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '${progress.paidCount} of ${progress.totalCount} paid',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  progress.unpaidCount == 0
                      ? 'Completed'
                      : '${progress.unpaidCount} left',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: progress.unpaidCount == 0
                        ? const Color(0xFF10B981)
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DueTile extends StatelessWidget {
  final MonthlyDueItem item;
  final CurrencySpec spec;
  final String? providerName;
  final VoidCallback? onPostDue;
  final VoidCallback? onTapPaid;

  const _DueTile({
    required this.item,
    required this.spec,
    this.providerName,
    this.onPostDue,
    this.onTapPaid,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dt = parseIsoDate(item.dueDate);
    final dayLabel = dt == null ? '—' : dt.day.toString().padLeft(2, '0');
    final accent = item.isPaid
        ? const Color(0xFF10B981)
        : item.isSkipped
            ? theme.colorScheme.outline
            : (item.remainingCycles != null
                ? const Color(0xFFF59E0B)
                : const Color(0xFF6366F1));

    return ListTile(
      onTap: item.isPaid ? onTapPaid : null,
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Text(
          dayLabel,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: accent,
            fontSize: 15,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      title: Text(
        item.title,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          decoration: item.isSkipped ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text(
        [
          item.dueDate,
          if (item.sequence != null) '#${item.sequence}',
          if (item.remainingCycles != null && !item.isPaid)
            '${item.remainingCycles} left',
          if (item.isVariableAmount && !item.isPaid && !item.isSkipped)
            item.rollingAverageSampleCount != null
                ? 'Est. · avg of ${item.rollingAverageSampleCount}'
                : 'Variable',
          ?providerName,
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            !item.isPaid && item.isVariableAmount
                ? (item.amountMinor > 0
                    ? '~${formatMinor(item.amountMinor, spec)}'
                    : 'TBD')
                : formatMinor(item.amountMinor, spec),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          if (item.isPaid)
            const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981))
          else if (item.isSkipped)
            Text(
              'Skipped',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
                fontWeight: FontWeight.w700,
              ),
            )
          else
            FilledButton.tonal(
              onPressed: onPostDue,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Pay'),
            ),
        ],
      ),
    );
  }
}

/// One-tap "Mark Paid" confirmation sheet that creates a balanced entry ONLY
/// when the user pays, then links it to the child occurrence line.
Future<void> showPayDueSheet(
  BuildContext context,
  WidgetRef ref, {
  required MonthlyDueItem due,
  LedgerSchedule? schedule,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PayDueSheet(due: due, schedule: schedule),
  );
}

class _PayDueSheet extends ConsumerStatefulWidget {
  final MonthlyDueItem due;
  final LedgerSchedule? schedule;

  const _PayDueSheet({required this.due, this.schedule});

  @override
  ConsumerState<_PayDueSheet> createState() => _PayDueSheetState();
}

class _PayDueSheetState extends ConsumerState<_PayDueSheet> {
  late String _date = todayIsoDate();
  late final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _ratePctCtrl = TextEditingController();
  final TextEditingController _feeCtrl = TextEditingController();
  String? _paymentAccountUuid;
  String? _categoryAccountUuid;
  String? _interestExpenseUuid;
  bool _init = false;
  bool _rateOrFeeEdited = false;
  bool _updateCardDefaultRate = true;
  late bool _keepRemainingUnpaid =
      widget.schedule?.kind == ScheduleKind.installment;
  late String _remainingDueDate = widget.due.dueDate;
  bool _submitted = false;
  bool _saving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _ratePctCtrl.dispose();
    _feeCtrl.dispose();
    super.dispose();
  }

  void _recalcFeeFromRate(CurrencySpec spec) {
    final principal = parseMinorInput(_amountCtrl.text, spec) ?? 0;
    final bps = CreditCardCycleCalculator.parseInterestRateBps(
      _ratePctCtrl.text,
    );
    if (principal > 0 && bps != null && bps > 0) {
      final fee = CreditCardCycleCalculator.computeInterestMinor(
        principal,
        bps,
      );
      _feeCtrl.text = fee > 0 ? editableMajor(fee, spec) : '';
    } else {
      _feeCtrl.text = '';
    }
  }

  void _recalcRateFromFee(CurrencySpec spec) {
    final principal = parseMinorInput(_amountCtrl.text, spec) ?? 0;
    final fee = parseMinorInput(_feeCtrl.text, spec) ?? 0;
    if (principal > 0 && fee > 0) {
      final bps = CreditCardCycleCalculator.impliedInterestRateBps(
        principalMinor: principal,
        feeMinor: fee,
      );
      _ratePctCtrl.text = bps != null && bps > 0
          ? CreditCardCycleCalculator.formatInterestRatePercent(bps)
          : '';
    } else if (_feeCtrl.text.trim().isEmpty || fee == 0) {
      _ratePctCtrl.text = '';
    }
  }

  static String? _defaultInterestExpenseUuid(List<LedgerAccount> expenses) {
    if (expenses.isEmpty) return null;
    const keywords = ['interest', 'finance', 'bank', 'fees', 'charge'];
    for (final kw in keywords) {
      final hit = expenses
          .where((a) => a.name.toLowerCase().contains(kw))
          .firstOrNull;
      if (hit != null) return hit.uuid;
    }
    return expenses.first.uuid;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final balances =
        ref.watch(accountBalancesProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(currencies, widget.due.currencyCode);
    final tpl = widget.schedule != null
        ? ScheduleTemplate.fromJsonString(widget.schedule!.templateJson)
        : null;
    final isIncome = widget.schedule?.kind == ScheduleKind.income;
    final accById = {for (final a in accounts) a.uuid: a};
    final isCardPayment = widget.schedule?.kind == ScheduleKind.cardPayment ||
        (tpl?.expenseOrIncomeAccountUuid != null &&
            accById[tpl!.expenseOrIncomeAccountUuid!]?.nature ==
                AccountNature.liability);
    final isLiabilityLinkedInstallment =
        widget.schedule?.kind == ScheduleKind.installment &&
            tpl?.liabilityAccountUuid != null &&
            accById.containsKey(tpl!.liabilityAccountUuid);
    final mustPayFromAsset = isCardPayment || isLiabilityLinkedInstallment;

    final userAccounts =
        accounts.where((a) => !a.isSystem && !a.archived).toList();
    final assetAccounts =
        userAccounts.where((a) => a.nature == AccountNature.asset).toList();
    final liabilityAccounts =
        userAccounts.where((a) => a.nature == AccountNature.liability).toList();
    final expenseAccounts = userAccounts
        .where(
          (a) =>
              a.nature == AccountNature.expense &&
              a.taxTag == TaxTag.none &&
              a.code != SystemAccountCodes.roundingVariance,
        )
        .toList();
    final liquid = mustPayFromAsset
        ? assetAccounts
        : userAccounts
            .where(
              (a) =>
                  a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability,
            )
            .toList();
    final targetCats = isCardPayment
        ? liabilityAccounts
        : userAccounts
            .where(
              (a) => isIncome
                  ? a.nature == AccountNature.income
                  : a.nature == AccountNature.expense,
            )
            .toList();

    final occList = widget.schedule != null
        ? ref
                .watch(scheduleOccurrencesProvider(widget.schedule!.uuid))
                .asData
                ?.value ??
            const <ScheduleOccurrence>[]
        : const <ScheduleOccurrence>[];
    final currentOcc = widget.due.occurrenceUuid != null
        ? occList
            .where((o) => o.uuid == widget.due.occurrenceUuid)
            .firstOrNull
        : null;

    if (!_init && accounts.isNotEmpty) {
      _init = true;
      final splitInterest = currentOcc?.effectiveFinanceChargeMinor ?? 0;
      if (splitInterest > 0 && currentOcc != null) {
        _amountCtrl.text = editableMajor(
          currentOcc.effectivePrincipalMinor,
          spec,
        );
        _feeCtrl.text = editableMajor(splitInterest, spec);
      } else {
        _amountCtrl.text =
            (widget.due.isVariableAmount && widget.due.amountMinor <= 0)
                ? ''
                : editableMajor(widget.due.amountMinor, spec);
      }
      _paymentAccountUuid = liquid
              .any((a) => a.uuid == tpl?.paymentOrDepositAccountUuid)
          ? tpl?.paymentOrDepositAccountUuid
          : (liquid.any((a) => a.uuid == widget.due.accountUuid)
              ? widget.due.accountUuid
              : liquid.firstOrNull?.uuid);
      _categoryAccountUuid = targetCats
              .any((a) => a.uuid == tpl?.expenseOrIncomeAccountUuid)
          ? tpl?.expenseOrIncomeAccountUuid
          : targetCats.firstOrNull?.uuid;
      _interestExpenseUuid = expenseAccounts
              .any((a) => a.uuid == tpl?.interestExpenseAccountUuid)
          ? tpl?.interestExpenseAccountUuid
          : _defaultInterestExpenseUuid(expenseAccounts);
      if (isCardPayment && _categoryAccountUuid != null) {
        final card = accById[_categoryAccountUuid!];
        if (card?.interestRateBps != null && card!.interestRateBps! > 0) {
          _ratePctCtrl.text =
              CreditCardCycleCalculator.formatInterestRatePercent(
            card.interestRateBps!,
          );
          _recalcFeeFromRate(spec);
        }
      }
    }

    if (!expenseAccounts.any((e) => e.uuid == _interestExpenseUuid)) {
      _interestExpenseUuid = _defaultInterestExpenseUuid(expenseAccounts);
    }

    final selectedCardBalance = isCardPayment && _categoryAccountUuid != null
        ? balances
            .where((b) => b.account.uuid == _categoryAccountUuid)
            .firstOrNull
        : null;
    final selectedCard = selectedCardBalance?.account;
    final feeMinor = !isIncome
        ? (parseMinorInput(_feeCtrl.text, spec) ?? 0)
        : 0;
    final amountMinor = parseMinorInput(_amountCtrl.text, spec) ?? 0;
    final parsedRateBps = CreditCardCycleCalculator.parseInterestRateBps(
      _ratePctCtrl.text,
    );
    final normalizedNewBps =
        (parsedRateBps != null && parsedRateBps > 0) ? parsedRateBps : null;
    final rateChangedFromCard = isCardPayment &&
        selectedCard != null &&
        _rateOrFeeEdited &&
        normalizedNewBps != selectedCard.interestRateBps;

    final amountHasError = _submitted && amountMinor <= 0;
    final payFromHasError = _submitted && _paymentAccountUuid == null;
    final categoryHasError = _submitted && _categoryAccountUuid == null;
    final feeCategoryHasError =
        _submitted && !isIncome && feeMinor > 0 && _interestExpenseUuid == null;
    final canSkipStatic = widget.due.occurrenceUuid == null &&
        widget.schedule != null &&
        widget.due.timingMode == ScheduleTimingMode.staticTiming;
    final variableAmountHelper = widget.due.isVariableAmount
        ? (widget.due.rollingAverageSampleCount != null
            ? 'Estimated from last ${widget.due.rollingAverageSampleCount} payments — adjust to actual'
            : 'Variable bill — enter actual amount paid')
        : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        4,
        18,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              isIncome
                  ? 'Record Payday / Income'
                  : isCardPayment
                      ? 'Record Card Payment'
                      : 'Mark Bill as Paid',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                widget.due.title,
                if (widget.due.sequence != null &&
                    widget.due.timingMode != ScheduleTimingMode.oneTime)
                  'Payment #${widget.due.sequence}',
                'Due ${widget.due.dueDate}',
              ].join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            const Align(
              alignment: Alignment.centerLeft,
              child: HyperRequiredLegend(),
            ),
            if (!isIncome && widget.schedule != null)
              () {
                final targetLiabilityUuid = isCardPayment
                    ? _categoryAccountUuid
                    : (isLiabilityLinkedInstallment
                        ? tpl.liabilityAccountUuid
                        : null);
                if (targetLiabilityUuid == null) {
                  return const SizedBox.shrink();
                }
                final unlinked = ref.watch(
                  unlinkedDebtPaymentsForLiabilityProvider((
                    liabilityAccountUuid: targetLiabilityUuid,
                    currencyCode: spec.code,
                    targetAmountMinor: widget.due.amountMinor,
                    referenceDateIso: widget.due.dueDate,
                  )),
                );
                if (unlinked.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ExistingDebtPaymentLinkBanner(
                    unlinkedPayments: unlinked,
                    dueAmountMinor: widget.due.amountMinor,
                    spec: spec,
                    busy: _saving,
                    onLinkPayment: (payment) async {
                      setState(() => _saving = true);
                      try {
                        await ref
                            .read(scheduleActionsProvider)
                            .linkExistingPaymentToDue(
                              entryUuid: payment.entryUuid,
                              paidAmountMinor: payment.totalOutflowMinor,
                              paidDate: payment.date,
                              currencyCode: payment.currencyCode,
                              selection: CreditDueSettlementSelection(
                                scheduleUuid: widget.schedule!.uuid,
                                occurrenceUuid: widget.due.occurrenceUuid,
                                dueDate: widget.due.dueDate,
                                splitRemaining: _keepRemainingUnpaid,
                                remainingDueDate: _remainingDueDate,
                              ),
                            );
                        if (context.mounted) Navigator.pop(context);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Could not link payment: $e'),
                            ),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
                  ),
                );
              }(),
            if (isCardPayment) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  'Principal lowers owed balance & restores remaining credit; optional interest/fee is logged separately as an expense.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF10B981),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {
                      if (isCardPayment) _recalcFeeFromRate(spec);
                    }),
                    decoration: hyperInputDecoration(
                      context,
                      label: isCardPayment
                          ? 'Principal (${spec.code})'
                          : 'Amount (${spec.code})',
                      required: true,
                      hasError: amountHasError,
                      errorText: 'Enter an amount greater than 0',
                      helperText: variableAmountHelper,
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await pickIsoDate(context, _date);
                    if (picked != null) setState(() => _date = picked);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(_date),
                ),
              ],
            ),
            if (!isIncome &&
                widget.due.occurrenceUuid != null &&
                widget.due.amountMinor > 0 &&
                (amountMinor + feeMinor) > 0 &&
                (amountMinor + feeMinor) < widget.due.amountMinor) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
                decoration: BoxDecoration(
                  color: ReportLensColors.cardAndLoanPayments
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: ReportLensColors.cardAndLoanPayments
                        .withValues(alpha: 0.30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile.adaptive(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _keepRemainingUnpaid,
                      onChanged: (v) =>
                          setState(() => _keepRemainingUnpaid = v),
                      title: Text(
                        'Partial payment · keep ${formatMinor(widget.due.amountMinor - (amountMinor + feeMinor), spec)} unpaid',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        _keepRemainingUnpaid
                            ? 'Splits this installment so projections only include the remaining balance.'
                            : 'Marks this entire installment as settled with the lower amount.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (_keepRemainingUnpaid) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ActionChip(
                          avatar: const Icon(
                            Icons.event_rounded,
                            size: 15,
                          ),
                          label: Text('Remaining due: $_remainingDueDate'),
                          onPressed: () async {
                            final picked = await pickIsoDate(
                              context,
                              _remainingDueDate,
                            );
                            if (picked != null) {
                              setState(() => _remainingDueDate = picked);
                            }
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (selectedCardBalance != null &&
                selectedCardBalance.balanceMinor > 0) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: const Icon(Icons.credit_card_rounded, size: 15),
                  label: Text(
                    'Use full principal (${formatMinor(selectedCardBalance.balanceMinor, spec)})',
                  ),
                  onPressed: () => setState(() {
                    _amountCtrl.text =
                        editableMajor(selectedCardBalance.balanceMinor, spec);
                    _recalcFeeFromRate(spec);
                  }),
                ),
              ),
            ],
            if (isCardPayment) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ratePctCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {
                        _rateOrFeeEdited = true;
                        _recalcFeeFromRate(spec);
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
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {
                        _rateOrFeeEdited = true;
                        _recalcRateFromFee(spec);
                      }),
                      decoration: InputDecoration(
                        labelText: 'Interest / Fee (${spec.code})',
                        prefixText: '${spec.symbol} ',
                      ),
                    ),
                  ),
                ],
              ),
              if (rateChangedFromCard) ...[
                const SizedBox(height: 6),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _updateCardDefaultRate,
                  onChanged: (v) => setState(() => _updateCardDefaultRate = v),
                  title: Text(
                    normalizedNewBps != null
                        ? 'Update default rate on ${selectedCard.name} to ${CreditCardCycleCalculator.formatInterestRatePercent(normalizedNewBps)}%'
                        : 'Clear default rate on ${selectedCard.name}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
              if (feeMinor > 0 && expenseAccounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue:
                      expenseAccounts.any((e) => e.uuid == _interestExpenseUuid)
                          ? _interestExpenseUuid
                          : null,
                  decoration: hyperInputDecoration(
                    context,
                    label: 'Interest / Fee Expense Category',
                    required: true,
                    hasError: feeCategoryHasError,
                    errorText: 'Select a category',
                  ),
                  items: [
                    for (final e in expenseAccounts)
                      DropdownMenuItem(value: e.uuid, child: Text(e.name)),
                  ],
                  onChanged: (v) => setState(() => _interestExpenseUuid = v),
                ),
              ],
            ] else if (!isIncome) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _feeCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Transaction Fee (optional)',
                  prefixText: '${spec.symbol} ',
                  hintText: '0.00',
                ),
              ),
              if (feeMinor > 0 && expenseAccounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue:
                      expenseAccounts.any((e) => e.uuid == _interestExpenseUuid)
                          ? _interestExpenseUuid
                          : null,
                  decoration: hyperInputDecoration(
                    context,
                    label: 'Fee Category',
                    required: true,
                    hasError: feeCategoryHasError,
                    errorText: 'Select a category',
                  ),
                  items: [
                    for (final e in expenseAccounts)
                      DropdownMenuItem(value: e.uuid, child: Text(e.name)),
                  ],
                  onChanged: (v) => setState(() => _interestExpenseUuid = v),
                ),
                if (amountMinor > 0) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer
                          .withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Paid',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          formatMinor(amountMinor + feeMinor, spec),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: liquid.any((a) => a.uuid == _paymentAccountUuid)
                  ? _paymentAccountUuid
                  : null,
              decoration: hyperInputDecoration(
                context,
                label: isIncome ? 'Deposit To' : 'Pay From',
                required: true,
                hasError: payFromHasError,
                errorText: 'Select an account',
              ),
              items: [
                for (final a in liquid)
                  DropdownMenuItem(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _paymentAccountUuid = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue:
                  targetCats.any((a) => a.uuid == _categoryAccountUuid)
                      ? _categoryAccountUuid
                      : null,
              decoration: hyperInputDecoration(
                context,
                label: isIncome
                    ? 'Income Type'
                    : isCardPayment
                        ? 'Credit Card to Pay'
                        : 'Category',
                required: true,
                hasError: categoryHasError,
                errorText: 'Select a category',
              ),
              items: [
                for (final a in targetCats)
                  DropdownMenuItem(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() {
                _categoryAccountUuid = v;
                if (isCardPayment && v != null) {
                  final card = accById[v];
                  _rateOrFeeEdited = false;
                  if (card?.interestRateBps != null &&
                      card!.interestRateBps! > 0) {
                    _ratePctCtrl.text =
                        CreditCardCycleCalculator.formatInterestRatePercent(
                      card.interestRateBps!,
                    );
                    _recalcFeeFromRate(spec);
                  } else {
                    _ratePctCtrl.text = '';
                    _feeCtrl.text = '';
                  }
                }
              }),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                if (widget.due.occurrenceUuid != null || canSkipStatic) ...[
                  OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () async {
                            setState(() => _saving = true);
                            try {
                              final schedRepo =
                                  ref.read(scheduleRepositoryProvider);
                              if (widget.due.occurrenceUuid != null) {
                                await schedRepo
                                    .skipOccurrence(widget.due.occurrenceUuid!);
                              } else if (widget.schedule != null) {
                                final sched = widget.schedule!;
                                final cadence = cadences
                                    .where((c) => c.uuid == sched.cadenceUuid)
                                    .firstOrNull;
                                final nextDate = cadence != null
                                    ? advanceScheduleNextRunDate(
                                        widget.due.dueDate,
                                        cadence,
                                      )
                                    : sched.nextRunDate;
                                final nextRem = sched.remainingCycles == null
                                    ? null
                                    : (sched.remainingCycles! - 1)
                                        .clamp(0, 9999);
                                await schedRepo.skipStaticOccurrence(
                                  scheduleUuid: sched.uuid,
                                  dueDate: widget.due.dueDate,
                                  amountMinor: widget.due.amountMinor,
                                  currencyCode: spec.code,
                                  nextRunDate: nextDate,
                                  remainingCycles: nextRem,
                                  memo: widget.due.title,
                                );
                              }
                              if (context.mounted) Navigator.pop(context);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Could not skip: $e')),
                                );
                              }
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          },
                    child: const Text('Skip'),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            final minor =
                                parseMinorInput(_amountCtrl.text, spec);
                            final fee = !isIncome
                                ? (parseMinorInput(_feeCtrl.text, spec) ?? 0)
                                : 0;
                            if (minor == null ||
                                minor <= 0 ||
                                fee < 0 ||
                                _paymentAccountUuid == null ||
                                _categoryAccountUuid == null ||
                                (!isIncome &&
                                    fee > 0 &&
                                    _interestExpenseUuid == null)) {
                              setState(() => _submitted = true);
                              return;
                            }
                            setState(() => _saving = true);
                            String? postedEntryUuid;
                            final ledger = ref.read(ledgerRepositoryProvider);
                            try {
                            final memo = (widget.due.sequence != null &&
                                    widget.due.timingMode !=
                                        ScheduleTimingMode.oneTime)
                                ? '${widget.due.title} (#${widget.due.sequence})'
                                : widget.due.title;
                            final entryUuid = isIncome
                                ? await ledger.postPayslip(
                                    date: _date,
                                    depositAccountUuid: _paymentAccountUuid!,
                                    netDepositMinor: minor,
                                    currencyCode: spec.code,
                                    incomeByAccountUuid: {
                                      _categoryAccountUuid!: minor,
                                    },
                                    deductionsByAccountUuid: const {},
                                    merchantUuid: widget.due.merchantUuid,
                                    memo: memo,
                                  )
                                : isCardPayment
                                    ? await ledger.postCardPayment(
                                        date: _date,
                                        fromAccountUuid: _paymentAccountUuid!,
                                        cardAccountUuid: _categoryAccountUuid!,
                                        principalMinor: minor,
                                        interestFeeMinor: fee,
                                        interestExpenseAccountUuid: fee > 0
                                            ? _interestExpenseUuid
                                            : null,
                                        currencyCode: spec.code,
                                        memo: memo,
                                      )
                                    : (widget.schedule?.kind ==
                                                ScheduleKind.installment &&
                                            tpl?.liabilityAccountUuid != null &&
                                            accById.containsKey(
                                              tpl!.liabilityAccountUuid,
                                            ))
                                        ? await () {
                                            final groups = ref
                                                    .read(accountGroupsProvider)
                                                    .asData
                                                    ?.value ??
                                                const <AccountGroup>[];
                                            final groupById = {
                                              for (final g in groups) g.uuid: g,
                                            };
                                            final liabAcc = accById[
                                                tpl.liabilityAccountUuid!]!;
                                            final isCcInstallment =
                                                isRevolvingCreditCardAccount(
                                              liabAcc,
                                              groupById,
                                            );
                                            return ledger
                                                .postInstallmentSettlement(
                                              date: _date,
                                              paymentAccountUuid:
                                                  _paymentAccountUuid!,
                                              principalMinor: minor,
                                              interestMinor: 0,
                                              feeMinor: fee,
                                              currencyCode: spec.code,
                                              isCreditCardInstallment:
                                                  isCcInstallment,
                                              loanLiabilityAccountUuid:
                                                  liabAcc.uuid,
                                              expenseAccountUuid: null,
                                              interestExpenseAccountUuid:
                                                  fee > 0
                                                      ? _interestExpenseUuid
                                                      : null,
                                              merchantUuid:
                                                  widget.due.merchantUuid,
                                              memo: memo,
                                              tagUuids: tpl.tagUuids,
                                            );
                                          }()
                                        : await ledger.postExpense(
                                            date: _date,
                                            expenseAccountUuid:
                                                _categoryAccountUuid!,
                                            paymentAccountUuid:
                                                _paymentAccountUuid!,
                                            amountMinor: minor,
                                            feeMinor: fee,
                                            feeExpenseAccountUuid: fee > 0
                                                ? _interestExpenseUuid
                                                : null,
                                            currencyCode: spec.code,
                                            merchantUuid:
                                                widget.due.merchantUuid,
                                            memo: memo,
                                            tagUuids: tpl?.tagUuids ?? const [],
                                          );
                            postedEntryUuid = entryUuid;

                            if (rateChangedFromCard && _updateCardDefaultRate) {
                              await ref.read(accountRepositoryProvider).upsert(
                                    selectedCard.copyWith(
                                      interestRateBps: normalizedNewBps,
                                      clearInterestRateBps:
                                          normalizedNewBps == null,
                                    ),
                                  );
                            }

                            final paidTotalMinor = minor + fee;
                            final schedRepo =
                                ref.read(scheduleRepositoryProvider);
                            if (widget.due.occurrenceUuid != null) {
                              final isPartialSplit = !isIncome &&
                                  _keepRemainingUnpaid &&
                                  widget.due.amountMinor > 0 &&
                                  paidTotalMinor < widget.due.amountMinor;
                              if (isPartialSplit) {
                                await schedRepo.recordPartialOccurrencePayment(
                                  widget.due.occurrenceUuid!,
                                  paidDate: _date,
                                  linkedEntryUuid: entryUuid,
                                  paidAmountMinor: paidTotalMinor,
                                  remainingAmountMinor:
                                      widget.due.amountMinor - paidTotalMinor,
                                  remainingDueDate: _remainingDueDate,
                                );
                              } else {
                                await schedRepo.markOccurrencePaid(
                                  widget.due.occurrenceUuid!,
                                  paidDate: _date,
                                  linkedEntryUuid: entryUuid,
                                  paidAmountMinor: paidTotalMinor,
                                );
                              }
                            } else if (widget.schedule != null) {
                              final sched = widget.schedule!;
                              final cadence = cadences
                                  .where((c) => c.uuid == sched.cadenceUuid)
                                  .firstOrNull;
                              final nextDate = cadence != null
                                  ? advanceScheduleNextRunDate(
                                      widget.due.dueDate,
                                      cadence,
                                    )
                                  : sched.nextRunDate;
                              final nextRem = sched.remainingCycles == null
                                  ? null
                                  : (sched.remainingCycles! - 1).clamp(0, 9999);
                              await schedRepo.markStaticOccurrencePaid(
                                scheduleUuid: sched.uuid,
                                dueDate: widget.due.dueDate,
                                amountMinor: paidTotalMinor,
                                currencyCode: spec.code,
                                paidDate: _date,
                                linkedEntryUuid: entryUuid,
                                nextRunDate: nextDate,
                                remainingCycles: nextRem,
                                memo: widget.due.title,
                              );
                            }
                            if (context.mounted) Navigator.pop(context);
                            } catch (e) {
                              if (postedEntryUuid != null) {
                                try {
                                  await ledger.voidAndRepost(postedEntryUuid);
                                } catch (_) {}
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Could not save payment: $e')),
                                );
                              }
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          },
                    icon: const Icon(Icons.check_circle_rounded),
                    label: Text(
                      isIncome
                          ? 'Save Income'
                          : isCardPayment && feeMinor > 0
                              ? 'Save (${formatMinor((parseMinorInput(_amountCtrl.text, spec) ?? 0) + feeMinor, spec)})'
                              : 'Save Payment',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Add / Edit Bill Sheet supporting:
/// - **Fixed schedule** (1x/month, 2x/month, weekly, biweekly, annual)
/// - **Custom dates** (explicit child lines like BillEase, with optional quick-fill
///   and weekend-dodging to Monday).
///
/// Zero ledger entries are created when saving a bill or its child lines.
Future<void> showScheduleEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  LedgerSchedule? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ScheduleEditorSheet(existing: existing),
  );
}

class _EditableLine {
  final String? uuid;
  String dueDate;
  final TextEditingController amountCtrl;
  final ScheduleOccurrenceStatus status;
  final String? paidDate;
  final String? linkedEntryUuid;
  final String? memo;

  _EditableLine({
    this.uuid,
    required this.dueDate,
    required String initialAmountText,
    this.status = ScheduleOccurrenceStatus.unpaid,
    this.paidDate,
    this.linkedEntryUuid,
    this.memo,
  }) : amountCtrl = TextEditingController(text: initialAmountText);

  bool get isPaid => status == ScheduleOccurrenceStatus.paid;

  void dispose() => amountCtrl.dispose();
}

class _ScheduleEditorSheet extends ConsumerStatefulWidget {
  final LedgerSchedule? existing;
  const _ScheduleEditorSheet({this.existing});

  @override
  ConsumerState<_ScheduleEditorSheet> createState() =>
      _ScheduleEditorSheetState();
}

class _ScheduleEditorSheetState extends ConsumerState<_ScheduleEditorSheet> {
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _amountCtrl = TextEditingController();
  late final TextEditingController _cyclesCtrl = TextEditingController(
    text: widget.existing?.remainingCycles?.toString() ?? '',
  );
  late final TextEditingController _genCountCtrl =
      TextEditingController(text: '4');
  late final TextEditingController _secondDayCtrl =
      TextEditingController(text: '30');

  late ScheduleKind _kind = widget.existing?.kind ?? ScheduleKind.bill;
  late ScheduleTimingMode _timingMode =
      widget.existing?.timingMode ?? ScheduleTimingMode.staticTiming;
  late String _nextRunDate = widget.existing?.nextRunDate ?? todayIsoDate();
  ManualSchedulePattern _genPattern = ManualSchedulePattern.twiceMonthly;
  bool _dodgeWeekends = true;
  final List<_EditableLine> _lines = [];
  bool _loadedExistingOccurrences = false;

  String? _cadenceUuid;
  String? _providerUuid;
  String? _merchantUuid;
  String? _paymentAccountUuid;
  String? _categoryAccountUuid;
  String? _liabilityAccountUuid;
  String? _interestExpenseAccountUuid;
  InstallmentOriginationMode _originationMode =
      InstallmentOriginationMode.newPurchaseAccrual;
  final Set<String> _tagUuids = {};
  bool _isVariableAmount = false;
  bool _useRollingAverage = true;
  bool _submitted = false;
  bool _init = false;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _cyclesCtrl.dispose();
    _genCountCtrl.dispose();
    _secondDayCtrl.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  void _addBlankLine(CurrencySpec spec) {
    final lastDate = _lines.isNotEmpty ? _lines.last.dueDate : _nextRunDate;
    final parsedLast = parseIsoDate(lastDate) ?? DateTime.now();
    final suggested = formatIsoDate(
      clampCalendarDate(parsedLast.year, parsedLast.month + 1, parsedLast.day),
    );
    final fallbackAmt = _amountCtrl.text.trim().isNotEmpty
        ? _amountCtrl.text.trim()
        : editableMajor(100000, spec);
    setState(() {
      _lines.add(
        _EditableLine(
          dueDate: _lines.isEmpty ? _nextRunDate : suggested,
          initialAmountText: fallbackAmt,
        ),
      );
    });
  }

  void _generateLines(CurrencySpec spec) {
    final count = (int.tryParse(_genCountCtrl.text.trim()) ?? 4).clamp(1, 60);
    final secondDay =
        (int.tryParse(_secondDayCtrl.text.trim()) ?? 30).clamp(1, 31);
    final amtText = _amountCtrl.text.trim().isNotEmpty
        ? _amountCtrl.text.trim()
        : editableMajor(100000, spec);

    final dates = generateManualDueDates(
      startDate: _nextRunDate,
      pattern: _genPattern,
      count: count,
      dodgeWeekends: _dodgeWeekends,
      secondDayOfMonth: secondDay,
    );

    setState(() {
      final paidLines = _lines.where((l) => l.isPaid).toList();
      for (final line in _lines) {
        if (!line.isPaid) line.dispose();
      }
      _lines
        ..clear()
        ..addAll(paidLines);
      for (final iso in dates) {
        _lines.add(
          _EditableLine(
            dueDate: iso,
            initialAmountText: amtText,
          ),
        );
      }
      _lines.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);
    final userAccounts =
        accounts.where((a) => !a.isSystem && !a.archived).toList();
    final accById = {for (final a in userAccounts) a.uuid: a};
    final liabilityAccounts =
        userAccounts.where((a) => a.nature == AccountNature.liability).toList();
    final isCardPayment = _kind == ScheduleKind.cardPayment;
    final isInstallment = _kind == ScheduleKind.installment;
    final linkedLiability =
        isInstallment && _liabilityAccountUuid != null
            ? accById[_liabilityAccountUuid!]
            : null;
    final mustPayFromAsset = isCardPayment || linkedLiability != null;
    final liquid = mustPayFromAsset
        ? userAccounts.where((a) => a.nature == AccountNature.asset).toList()
        : userAccounts
            .where(
              (a) =>
                  a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability,
            )
            .toList();
    final cats = userAccounts
        .where(
          (a) => isCardPayment
              ? a.nature == AccountNature.liability
              : (_kind == ScheduleKind.income
                  ? a.nature == AccountNature.income
                  : a.nature == AccountNature.expense),
        )
        .toList();

    if (!_init && cadences.isNotEmpty) {
      _init = true;
      final existing = widget.existing;
      if (existing != null) {
        final tpl = ScheduleTemplate.fromJsonString(existing.templateJson);
        _isVariableAmount = tpl.isVariableAmount;
        _useRollingAverage =
            tpl.isVariableAmount ? tpl.useRollingAverage : true;
        _amountCtrl.text = (tpl.isVariableAmount && tpl.amountMinor <= 0)
            ? ''
            : editableMajor(tpl.amountMinor, spec);
        _cadenceUuid = existing.cadenceUuid ?? cadences.first.uuid;
        _providerUuid = existing.providerUuid;
        _merchantUuid = existing.merchantUuid;
        _paymentAccountUuid =
            tpl.paymentOrDepositAccountUuid ?? existing.accountUuid;
        _categoryAccountUuid = tpl.expenseOrIncomeAccountUuid;
        _liabilityAccountUuid = tpl.liabilityAccountUuid;
        _interestExpenseAccountUuid = tpl.interestExpenseAccountUuid;
        _tagUuids.addAll(tpl.tagUuids);
      } else {
        _cadenceUuid = cadences.first.uuid;
        _paymentAccountUuid = liquid.firstOrNull?.uuid;
        _categoryAccountUuid = cats.firstOrNull?.uuid;
        final billTag = tags
            .where((t) => t.name.toLowerCase().contains('bill'))
            .firstOrNull;
        if (billTag != null) _tagUuids.add(billTag.uuid);
      }
    }

    if (widget.existing != null && !_loadedExistingOccurrences) {
      final occAsync = ref.watch(
        scheduleOccurrencesProvider(widget.existing!.uuid),
      );
      final existingOccs = occAsync.asData?.value;
      if (existingOccs != null) {
        _loadedExistingOccurrences = true;
        for (final occ in existingOccs) {
          _lines.add(
            _EditableLine(
              uuid: occ.uuid,
              dueDate: occ.dueDate,
              initialAmountText: editableMajor(occ.amountMinor, spec),
              status: occ.status,
              paidDate: occ.paidDate,
              linkedEntryUuid: occ.linkedEntryUuid,
              memo: occ.memo,
            ),
          );
        }
      }
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        maxChildSize: 0.96,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
          children: [
            const HyperSheetHandle(),
            Text(
              widget.existing == null ? 'Add Bill' : 'Edit Bill',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Bills stay separate from your wallet balances until you tap Pay.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            const Align(
              alignment: Alignment.centerLeft,
              child: HyperRequiredLegend(),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final k in ScheduleKind.values)
                  ChoiceChip(
                    label: Text(scheduleKindLabel(k)),
                    selected: _kind == k,
                    onSelected: (_) => setState(() {
                      _kind = k;
                      _categoryAccountUuid = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              onChanged: (_) {
                if (_submitted) setState(() {});
              },
              decoration: hyperInputDecoration(
                context,
                label: 'Bill Name',
                required: true,
                hasError: _submitted && _nameCtrl.text.trim().isEmpty,
                errorText: 'Enter a bill name',
                hintText: 'e.g. Laundry, Converge Fiber, Payroll',
              ),
            ),
            const SizedBox(height: 12),
            const HyperSectionLabel('DUE DATE SCHEDULE'),
            SegmentedButton<ScheduleTimingMode>(
              segments: const [
                ButtonSegment(
                  value: ScheduleTimingMode.staticTiming,
                  icon: Icon(Icons.event_repeat_rounded, size: 17),
                  label: Text('Fixed'),
                ),
                ButtonSegment(
                  value: ScheduleTimingMode.oneTime,
                  icon: Icon(Icons.event_rounded, size: 17),
                  label: Text('One-time'),
                ),
                ButtonSegment(
                  value: ScheduleTimingMode.manual,
                  icon: Icon(Icons.edit_calendar_rounded, size: 17),
                  label: Text('Custom'),
                ),
              ],
              selected: {_timingMode},
              onSelectionChanged: (sel) =>
                  setState(() => _timingMode = sel.first),
            ),
            const SizedBox(height: 12),
            if (_timingMode == ScheduleTimingMode.staticTiming) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) {
                        if (_submitted) setState(() {});
                      },
                      decoration: hyperInputDecoration(
                        context,
                        label: _isVariableAmount
                            ? 'Estimate (${spec.code}, optional)'
                            : 'Amount (${spec.code})',
                        required: !_isVariableAmount,
                        hasError: _submitted &&
                            !_isVariableAmount &&
                            ((parseMinorInput(_amountCtrl.text, spec) ?? 0) <=
                                0),
                        errorText: 'Enter an amount > 0',
                        hintText: _isVariableAmount ? 'Leave blank for TBD' : null,
                        prefixText: '${spec.symbol} ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await pickIsoDate(context, _nextRunDate);
                      if (picked != null) setState(() => _nextRunDate = picked);
                    },
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(_nextRunDate),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _isVariableAmount,
                onChanged: (v) => setState(() => _isVariableAmount = v),
                title: const Text(
                  'Variable / Estimated amount',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                subtitle: Text(
                  'Price varies each time (e.g. laundry, utilities). Enter actual amount when paying.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (_isVariableAmount)
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _useRollingAverage,
                  onChanged: (v) => setState(() => _useRollingAverage = v),
                  title: const Text(
                    'Auto-estimate from past payments',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    'Uses rolling average of your last 6 paid bills for forecasts & reports.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: cadences.any((c) => c.uuid == _cadenceUuid)
                    ? _cadenceUuid
                    : null,
                decoration: hyperInputDecoration(
                  context,
                  label: 'How often',
                  required: true,
                  hasError: _submitted && _cadenceUuid == null,
                  errorText: 'Select a frequency',
                ),
                items: [
                  for (final c in cadences)
                    DropdownMenuItem(value: c.uuid, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _cadenceUuid = v),
              ),
              if (_kind == ScheduleKind.installment) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _cyclesCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Payments Left',
                    hintText: 'e.g. 6',
                  ),
                ),
              ],
            ] else if (_timingMode == ScheduleTimingMode.oneTime) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) {
                        if (_submitted) setState(() {});
                      },
                      decoration: hyperInputDecoration(
                        context,
                        label: 'Amount (${spec.code})',
                        required: true,
                        hasError: _submitted &&
                            ((parseMinorInput(_amountCtrl.text, spec) ?? 0) <=
                                0),
                        errorText: 'Enter an amount > 0',
                        prefixText: '${spec.symbol} ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await pickIsoDate(context, _nextRunDate);
                      if (picked != null) setState(() => _nextRunDate = picked);
                    },
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(_nextRunDate),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Planned for a single due date — included in reports & dues until paid or skipped.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ] else ...[
              HyperGlassCard(
                tintColor: const Color(0xFF0EA5E9),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Quick-fill dates (optional)',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in ManualSchedulePattern.values)
                          ChoiceChip(
                            label: Text(p.label),
                            selected: _genPattern == p,
                            onSelected: (_) => setState(() => _genPattern = p),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _amountCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Per payment (${spec.code})',
                              prefixText: '${spec.symbol} ',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 92,
                          child: TextField(
                            controller: _genCountCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Payments',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked =
                                  await pickIsoDate(context, _nextRunDate);
                              if (picked != null) {
                                setState(() => _nextRunDate = picked);
                              }
                            },
                            icon: const Icon(
                              Icons.calendar_today_rounded,
                              size: 15,
                            ),
                            label: Text('Start $_nextRunDate'),
                          ),
                        ),
                        if (_genPattern ==
                            ManualSchedulePattern.twiceMonthly) ...[
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              controller: _secondDayCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: '2nd day',
                                hintText: '30',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Move weekend dates to Monday'),
                      value: _dodgeWeekends,
                      onChanged: (v) => setState(() => _dodgeWeekends = v),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => _generateLines(spec),
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                      label: const Text('Fill payment dates'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: HyperSectionLabel(
                      'PAYMENT LINES (${_lines.length})',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _addBlankLine(spec),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add date'),
                  ),
                ],
              ),
              if (_lines.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No payment dates yet. Use "Fill payment dates" above or tap "Add date" to enter exact dates.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (var i = 0; i < _lines.length; i++) ...[
                  _OccurrenceDraftRow(
                    index: i + 1,
                    line: _lines[i],
                    spec: spec,
                    onPickDate: () async {
                      final picked =
                          await pickIsoDate(context, _lines[i].dueDate);
                      if (picked != null) {
                        setState(() => _lines[i].dueDate = picked);
                      }
                    },
                    onMoveToMonday: () {
                      setState(() {
                        _lines[i].dueDate =
                            shiftWeekendToMonday(_lines[i].dueDate);
                      });
                    },
                    onRemove: _lines[i].isPaid
                        ? null
                        : () {
                            setState(() {
                              final removed = _lines.removeAt(i);
                              removed.dispose();
                            });
                          },
                  ),
                  const SizedBox(height: 6),
                ],
            ],
            if (_kind == ScheduleKind.installment) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _providerUuid,
                decoration: const InputDecoration(
                  labelText: 'Loan / BNPL App (e.g. BillEase, Atome)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None'),
                  ),
                  for (final p in providers)
                    DropdownMenuItem<String?>(
                      value: p.uuid,
                      child: Text(p.name),
                    ),
                ],
                onChanged: (v) => setState(() => _providerUuid = v),
              ),
            ],
            if (isCardPayment) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  'Card payments transfer from your wallet to your credit card — reducing balance owed and raising remaining limit without double-counting expenses.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF0EA5E9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (isInstallment) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue:
                    liabilityAccounts.any((a) => a.uuid == _liabilityAccountUuid)
                        ? _liabilityAccountUuid
                        : null,
                decoration: const InputDecoration(
                  labelText: 'Linked Loan / BNPL / Card (optional)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None (direct expense)'),
                  ),
                  for (final a in liabilityAccounts)
                    DropdownMenuItem<String?>(
                      value: a.uuid,
                      child: Text(a.name),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _liabilityAccountUuid = v;
                  if (v != null &&
                      _paymentAccountUuid != null &&
                      accById[_paymentAccountUuid!]?.nature !=
                          AccountNature.asset) {
                    _paymentAccountUuid = null;
                  }
                }),
              ),
              if (linkedLiability != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Paying each installment reduces ${linkedLiability.name} owed from your chosen wallet without double-counting expenses.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (widget.existing == null) ...[
                  const SizedBox(height: 10),
                  InstallmentOriginationModeSelector(
                    value: _originationMode,
                    onChanged: (m) => setState(() => _originationMode = m),
                  ),
                ],
              ],
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: cats.any((a) => a.uuid == _categoryAccountUuid)
                  ? _categoryAccountUuid
                  : null,
              decoration: InputDecoration(
                labelText: isCardPayment
                    ? 'Credit Card to Pay'
                    : (_kind == ScheduleKind.income ? 'Income Type' : 'Category'),
              ),
              items: [
                for (final a in cats)
                  DropdownMenuItem<String?>(
                    value: a.uuid,
                    child: Text(
                      a.name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _categoryAccountUuid = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: liquid.any((a) => a.uuid == _paymentAccountUuid)
                  ? _paymentAccountUuid
                  : null,
              decoration: InputDecoration(
                labelText: _kind == ScheduleKind.income
                    ? 'Deposit To (default)'
                    : mustPayFromAsset
                        ? 'Pay From Wallet (default)'
                        : 'Default Pay-From Account (optional)',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    'Choose when paying',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                for (final a in liquid)
                  DropdownMenuItem<String?>(
                    value: a.uuid,
                    child: Text(
                      a.name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _paymentAccountUuid = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _merchantUuid,
              decoration:
                  const InputDecoration(labelText: 'Biller / Store (optional)'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    'None',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                for (final m in merchants)
                  DropdownMenuItem<String?>(
                    value: m.uuid,
                    child: Text(
                      m.name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _merchantUuid = v),
            ),
            const SizedBox(height: 12),
            const HyperSectionLabel('TAGS'),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final t in tags)
                  FilterChip(
                    label: Text(t.name),
                    selected: _tagUuids.contains(t.uuid),
                    onSelected: (sel) => setState(() {
                      if (sel) {
                        _tagUuids.add(t.uuid);
                      } else {
                        _tagUuids.remove(t.uuid);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (widget.existing != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: _saving
                          ? null
                          : () async {
                              await ref
                                  .read(scheduleRepositoryProvider)
                                  .softDelete(widget.existing!.uuid);
                              if (context.mounted) Navigator.pop(context);
                            },
                      child: const Text('Remove'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _saving
                        ? null
                        : () async {
                            final name = _nameCtrl.text.trim();
                            if (name.isEmpty) {
                              setState(() => _submitted = true);
                              return;
                            }

                            final schedRepo =
                                ref.read(scheduleRepositoryProvider);
                            final scheduleUuid =
                                widget.existing?.uuid ?? newUuidV7();

                            try {
                            if (_timingMode == ScheduleTimingMode.manual) {
                              if (_lines.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Add at least one payment date.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              final drafts = <ScheduleOccurrenceDraft>[];
                              for (var i = 0; i < _lines.length; i++) {
                                final line = _lines[i];
                                final minor = parseMinorInput(
                                  line.amountCtrl.text,
                                  spec,
                                );
                                if (minor == null || minor <= 0) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Enter a valid amount for payment #${i + 1}.',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                drafts.add(
                                  ScheduleOccurrenceDraft(
                                    uuid: line.uuid,
                                    sequence: i + 1,
                                    dueDate: line.dueDate,
                                    amountMinor: minor,
                                    currencyCode: spec.code,
                                    status: line.status,
                                    paidDate: line.paidDate,
                                    linkedEntryUuid: line.linkedEntryUuid,
                                    memo: line.memo,
                                  ),
                                );
                              }
                              final firstUnpaid = drafts
                                  .where(
                                    (d) =>
                                        d.status ==
                                        ScheduleOccurrenceStatus.unpaid,
                                  )
                                  .firstOrNull;
                              final headerMinor = firstUnpaid?.amountMinor ??
                                  drafts.first.amountMinor;

                              setState(() => _saving = true);
                              if (widget.existing == null &&
                                  isInstallment &&
                                  _liabilityAccountUuid != null &&
                                  _originationMode !=
                                      InstallmentOriginationMode.scheduleOnly) {
                                final totalPrincipal = drafts.fold<int>(
                                  0,
                                  (s, d) => s + d.amountMinor,
                                );
                                await ref
                                    .read(scheduleActionsProvider)
                                    .originateInstallmentPlan(
                                      name: name,
                                      liabilityAccountUuid:
                                          _liabilityAccountUuid!,
                                      totalPrincipalMinor: totalPrincipal,
                                      months: drafts.length,
                                      monthlyAmountMinor: headerMinor,
                                      purchaseDate: todayIsoDate(),
                                      firstDueDate: firstUnpaid?.dueDate ??
                                          drafts.first.dueDate,
                                      currencyCode: spec.code,
                                      isPreExisting: _originationMode ==
                                          InstallmentOriginationMode
                                              .preExistingLoan,
                                      expenseCategoryAccountUuid:
                                          _categoryAccountUuid,
                                      paymentAccountUuid: _paymentAccountUuid,
                                      interestExpenseAccountUuid:
                                          _interestExpenseAccountUuid,
                                      merchantUuid: _merchantUuid,
                                      providerUuid: _providerUuid,
                                      tagUuids: _tagUuids.toList(),
                                    );
                              } else {
                                final tpl = ScheduleTemplate(
                                  amountMinor: headerMinor,
                                  currencyCode: spec.code,
                                  expenseOrIncomeAccountUuid:
                                      _categoryAccountUuid,
                                  paymentOrDepositAccountUuid:
                                      _paymentAccountUuid,
                                  liabilityAccountUuid: isInstallment
                                      ? _liabilityAccountUuid
                                      : null,
                                  interestExpenseAccountUuid: isInstallment
                                      ? _interestExpenseAccountUuid
                                      : null,
                                  tagUuids: _tagUuids.toList(),
                                  memo: name,
                                );
                                await schedRepo.upsertWithOccurrences(
                                  LedgerSchedule(
                                    uuid: scheduleUuid,
                                    name: name,
                                    kind: _kind,
                                    timingMode: ScheduleTimingMode.manual,
                                    cadenceUuid: null,
                                    providerUuid: _providerUuid,
                                    merchantUuid: _merchantUuid,
                                    accountUuid: _paymentAccountUuid,
                                    nextRunDate: firstUnpaid?.dueDate ??
                                        drafts.last.dueDate,
                                    remainingCycles: drafts
                                        .where(
                                          (d) =>
                                              d.status ==
                                              ScheduleOccurrenceStatus.unpaid,
                                        )
                                        .length,
                                    templateJson: tpl.toJsonString(),
                                  ),
                                  drafts,
                                );
                              }
                            } else if (_timingMode ==
                                ScheduleTimingMode.oneTime) {
                              final minor =
                                  parseMinorInput(_amountCtrl.text, spec);
                              if (minor == null || minor <= 0) {
                                setState(() => _submitted = true);
                                return;
                              }
                              setState(() => _saving = true);
                              if (widget.existing == null &&
                                  isInstallment &&
                                  _liabilityAccountUuid != null &&
                                  _originationMode !=
                                      InstallmentOriginationMode.scheduleOnly) {
                                await ref
                                    .read(scheduleActionsProvider)
                                    .originateInstallmentPlan(
                                      name: name,
                                      liabilityAccountUuid:
                                          _liabilityAccountUuid!,
                                      totalPrincipalMinor: minor,
                                      months: 1,
                                      monthlyAmountMinor: minor,
                                      purchaseDate: todayIsoDate(),
                                      firstDueDate: _nextRunDate,
                                      currencyCode: spec.code,
                                      isPreExisting: _originationMode ==
                                          InstallmentOriginationMode
                                              .preExistingLoan,
                                      expenseCategoryAccountUuid:
                                          _categoryAccountUuid,
                                      paymentAccountUuid: _paymentAccountUuid,
                                      interestExpenseAccountUuid:
                                          _interestExpenseAccountUuid,
                                      merchantUuid: _merchantUuid,
                                      providerUuid: _providerUuid,
                                      tagUuids: _tagUuids.toList(),
                                    );
                              } else {
                                final existingLine = _lines.firstOrNull;
                                final draft = ScheduleOccurrenceDraft(
                                  uuid: existingLine?.uuid,
                                  sequence: 1,
                                  dueDate: _nextRunDate,
                                  amountMinor: minor,
                                  currencyCode: spec.code,
                                  status: existingLine?.status ??
                                      ScheduleOccurrenceStatus.unpaid,
                                  paidDate: existingLine?.paidDate,
                                  linkedEntryUuid:
                                      existingLine?.linkedEntryUuid,
                                  memo: existingLine?.memo,
                                );
                                final tpl = ScheduleTemplate(
                                  amountMinor: minor,
                                  currencyCode: spec.code,
                                  expenseOrIncomeAccountUuid:
                                      _categoryAccountUuid,
                                  paymentOrDepositAccountUuid:
                                      _paymentAccountUuid,
                                  liabilityAccountUuid: isInstallment
                                      ? _liabilityAccountUuid
                                      : null,
                                  interestExpenseAccountUuid: isInstallment
                                      ? _interestExpenseAccountUuid
                                      : null,
                                  tagUuids: _tagUuids.toList(),
                                  memo: name,
                                );
                                await schedRepo.upsertWithOccurrences(
                                  LedgerSchedule(
                                    uuid: scheduleUuid,
                                    name: name,
                                    kind: _kind,
                                    timingMode: ScheduleTimingMode.oneTime,
                                    cadenceUuid: null,
                                    providerUuid: _providerUuid,
                                    merchantUuid: _merchantUuid,
                                    accountUuid: _paymentAccountUuid,
                                    nextRunDate: _nextRunDate,
                                    remainingCycles:
                                        existingLine?.isPaid == true ? 0 : 1,
                                    templateJson: tpl.toJsonString(),
                                  ),
                                  [draft],
                                );
                              }
                            } else {
                              final parsedMinor =
                                  parseMinorInput(_amountCtrl.text, spec);
                              final minor = _isVariableAmount
                                  ? (parsedMinor != null && parsedMinor > 0
                                      ? parsedMinor
                                      : 0)
                                  : parsedMinor;
                              if ((!_isVariableAmount &&
                                      (minor == null || minor <= 0)) ||
                                  _cadenceUuid == null) {
                                setState(() => _submitted = true);
                                return;
                              }
                              setState(() => _saving = true);
                              final cycles = _kind == ScheduleKind.installment
                                  ? int.tryParse(_cyclesCtrl.text.trim())
                                  : null;
                              if (widget.existing == null &&
                                  isInstallment &&
                                  _liabilityAccountUuid != null &&
                                  _originationMode !=
                                      InstallmentOriginationMode.scheduleOnly &&
                                  (minor ?? 0) > 0) {
                                final months =
                                    (cycles != null && cycles > 0) ? cycles : 1;
                                await ref
                                    .read(scheduleActionsProvider)
                                    .originateInstallmentPlan(
                                      name: name,
                                      liabilityAccountUuid:
                                          _liabilityAccountUuid!,
                                      totalPrincipalMinor: minor! * months,
                                      months: months,
                                      monthlyAmountMinor: minor,
                                      purchaseDate: todayIsoDate(),
                                      firstDueDate: _nextRunDate,
                                      currencyCode: spec.code,
                                      isPreExisting: _originationMode ==
                                          InstallmentOriginationMode
                                              .preExistingLoan,
                                      expenseCategoryAccountUuid:
                                          _categoryAccountUuid,
                                      paymentAccountUuid: _paymentAccountUuid,
                                      interestExpenseAccountUuid:
                                          _interestExpenseAccountUuid,
                                      merchantUuid: _merchantUuid,
                                      providerUuid: _providerUuid,
                                      tagUuids: _tagUuids.toList(),
                                    );
                              } else {
                                final tpl = ScheduleTemplate(
                                  amountMinor: minor ?? 0,
                                  currencyCode: spec.code,
                                  expenseOrIncomeAccountUuid:
                                      _categoryAccountUuid,
                                  paymentOrDepositAccountUuid:
                                      _paymentAccountUuid,
                                  liabilityAccountUuid: isInstallment
                                      ? _liabilityAccountUuid
                                      : null,
                                  interestExpenseAccountUuid: isInstallment
                                      ? _interestExpenseAccountUuid
                                      : null,
                                  tagUuids: _tagUuids.toList(),
                                  memo: name,
                                  isVariableAmount: _isVariableAmount,
                                  useRollingAverage:
                                      _isVariableAmount && _useRollingAverage,
                                );
                                await schedRepo.upsertWithOccurrences(
                                  LedgerSchedule(
                                    uuid: scheduleUuid,
                                    name: name,
                                    kind: _kind,
                                    timingMode: ScheduleTimingMode.staticTiming,
                                    cadenceUuid: _cadenceUuid,
                                    providerUuid: _providerUuid,
                                    merchantUuid: _merchantUuid,
                                    accountUuid: _paymentAccountUuid,
                                    nextRunDate: _nextRunDate,
                                    remainingCycles: cycles,
                                    templateJson: tpl.toJsonString(),
                                  ),
                                  const [],
                                );
                              }
                            }
                            if (context.mounted) Navigator.pop(context);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Could not save schedule: $e')),
                                );
                              }
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          },
                    child: const Text('Save Bill'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OccurrenceDraftRow extends StatelessWidget {
  final int index;
  final _EditableLine line;
  final CurrencySpec spec;
  final VoidCallback onPickDate;
  final VoidCallback onMoveToMonday;
  final VoidCallback? onRemove;

  const _OccurrenceDraftRow({
    required this.index,
    required this.line,
    required this.spec,
    required this.onPickDate,
    required this.onMoveToMonday,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWeekend = isWeekendIso(line.dueDate);
    final dt = parseIsoDate(line.dueDate);
    final weekendLabel = dt?.weekday == DateTime.saturday
        ? 'Sat'
        : (dt?.weekday == DateTime.sunday ? 'Sun' : '');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '#$index',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: line.isPaid ? null : onPickDate,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(line.dueDate),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: line.amountCtrl,
                  enabled: !line.isPaid,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixText: '${spec.symbol} ',
                  ),
                ),
              ),
              if (line.isPaid)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF10B981),
                    size: 20,
                  ),
                )
              else if (onRemove != null)
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  tooltip: 'Remove line',
                  onPressed: onRemove,
                ),
            ],
          ),
          if (!line.isPaid && isWeekend)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  const SizedBox(width: 28),
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: theme.colorScheme.tertiary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Falls on $weekendLabel',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.tertiary,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: onMoveToMonday,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Move to Mon'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
