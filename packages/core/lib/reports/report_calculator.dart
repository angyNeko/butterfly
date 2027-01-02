// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../models/daily_budget_models.dart';
import '../models/derived_models.dart';
import '../models/entity_models.dart';
import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../models/report_models.dart';
import '../utils/schedule_template.dart';

/// Pure-Dart analytics and forecasting calculator for Weekly and Monthly
/// Reports. Zero Flutter or Drift dependencies so it works identically on
/// mobile, web, and unit tests.
///
/// Uses `9007199254740991` (IEEE-754 `MAX_SAFE_INTEGER`) as a JS-safe positive
/// clamp ceiling (`1 << 60` overflows 32-bit JS bit-shifts to `0` on Web).
const int _kMaxSafeMinor = 9007199254740991;

abstract final class ReportCalculator {
  static const List<int> supportedMonthlyWindows = [3, 6, 9, 12];

  /// Returns local midnight `DateTime(y, m, d)` with time stripped.
  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  /// Returns the start of the week containing [date] when the week begins on
  /// [weekStartDay] (ISO weekday `1..7`, default `DateTime.monday`).
  static DateTime startOfWeek(
    DateTime date, {
    int weekStartDay = DateTime.monday,
  }) {
    final d = dateOnly(date);
    final safeStart = weekStartDay.clamp(DateTime.monday, DateTime.sunday);
    final diff = (d.weekday - safeStart + 7) % 7;
    return addCalendarDays(d, -diff);
  }

  /// Returns Monday of the ISO week containing [date].
  static DateTime startOfIsoWeek(DateTime date) =>
      startOfWeek(date, weekStartDay: DateTime.monday);

  /// Returns Sunday of the ISO week containing [date].
  static DateTime endOfIsoWeek(DateTime date) =>
      addCalendarDays(startOfIsoWeek(date), 6);

  /// First day of month shifted by [deltaMonths].
  static DateTime shiftMonth(DateTime monthStart, int deltaMonths) =>
      DateTime(monthStart.year, monthStart.month + deltaMonths, 1);

  /// Last day of the calendar month `(year, month)`.
  static DateTime endOfMonth(int year, int month) => DateTime(year, month + 1, 0);

  static bool _isLiabilityPayment(
    DailyRollupBucket b,
    Map<String, LedgerAccount> accById,
  ) {
    final payId = b.paymentAccountUuid;
    if (payId == null || payId.isEmpty) return false;
    return accById[payId]?.nature == AccountNature.liability;
  }

  /// Computes a rolling historical daily discretionary spend average over the
  /// trailing [lookbackDays] ending at [today] (inclusive).
  ///
  /// When the user's ledger has fewer active days than [lookbackDays] (e.g.,
  /// first week of using the app), divides by the number of days elapsed since
  /// the earliest recorded day in the window so the projection isn't artificially
  /// diluted toward zero.
  static int computeRollingDailyBaseline({
    required List<DailyRollupBucket> buckets,
    required DateTime today,
    required String currencyCode,
    int lookbackDays = 30,
    ReportLedgerLens lens = ReportLedgerLens.combined,
    Map<String, LedgerAccount> accountsById = const {},
  }) {
    final upperCcy = currencyCode.toUpperCase();
    final todayDate = dateOnly(today);
    final windowStart = addCalendarDays(todayDate, -(lookbackDays - 1));
    final startIso = formatIsoDate(windowStart);
    final endIso = formatIsoDate(todayDate);
    final cashFlowOnly = lens == ReportLedgerLens.cashFlow;

    var totalDiscretionary = 0;
    String? earliestIso;

    for (final b in buckets) {
      if (b.currencyCode.toUpperCase() != upperCcy) continue;
      if (b.date.compareTo(startIso) < 0 || b.date.compareTo(endIso) > 0) {
        continue;
      }
      final skipAsCredit =
          cashFlowOnly && _isLiabilityPayment(b, accountsById);
      if (!b.excludedFromDaily && b.expenseMinor != 0 && !skipAsCredit) {
        totalDiscretionary += b.expenseMinor;
      }
      if (b.expenseMinor != 0 || b.incomeMinor != 0 || b.debtPaymentMinor != 0) {
        if (earliestIso == null || b.date.compareTo(earliestIso) < 0) {
          earliestIso = b.date;
        }
      }
    }

    if (totalDiscretionary <= 0) return 0;

    final earliestDate =
        earliestIso == null ? windowStart : (parseIsoDate(earliestIso) ?? windowStart);
    final effectiveStart =
        earliestDate.isAfter(windowStart) ? earliestDate : windowStart;
    final denominator =
        (todayDate.difference(effectiveStart).inDays + 1).clamp(1, lookbackDays);
    return (totalDiscretionary / denominator).round();
  }

  /// Projects all scheduled bills, installments, and recurring income falling
  /// inside [range] (inclusive) using explicit child [occurrences] and active
  /// static [schedules] + [cadences].
  static List<ProjectedScheduleItem> projectScheduledItemsInRange({
    required DateRange range,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    required List<ScheduleCadence> cadences,
    required String currencyCode,
    bool includeCardPayments = false,
  }) {
    final upperCcy = currencyCode.toUpperCase();
    final startDate = parseIsoDate(range.startDate);
    final endDate = parseIsoDate(range.endDate);
    if (startDate == null || endDate == null || endDate.isBefore(startDate)) {
      return const [];
    }

    final schedById = {for (final s in schedules) s.uuid: s};
    final cadenceById = {for (final c in cadences) c.uuid: c};
    final items = <ProjectedScheduleItem>[];
    final materializedBySchedule = <String, Set<String>>{};

    // 1. Explicit child occurrences (both manual schedules and materialized static runs).
    for (final occ in occurrences) {
      if (occ.currencyCode.toUpperCase() != upperCcy) continue;
      if (occ.dueDate.compareTo(range.startDate) < 0 ||
          occ.dueDate.compareTo(range.endDate) > 0) {
        continue;
      }
      final sched = schedById[occ.scheduleUuid];
      if (sched == null) continue;
      // Credit card payment schedules transfer from wallet -> liability and
      // must NOT be projected as new expenses (swipes are already expenses).
      if (!includeCardPayments && sched.kind == ScheduleKind.cardPayment) {
        continue;
      }
      if (!sched.active && occ.status != ScheduleOccurrenceStatus.paid) {
        continue;
      }
      materializedBySchedule
          .putIfAbsent(occ.scheduleUuid, () => <String>{})
          .add(occ.dueDate);
      final title =
          (occ.memo != null && occ.memo!.trim().isNotEmpty)
              ? occ.memo!.trim()
              : sched.name;
      items.add(
        ProjectedScheduleItem(
          id: 'occ:${occ.uuid}',
          title: title,
          date: occ.dueDate,
          amountMinor: occ.amountMinor,
          currencyCode: occ.currencyCode,
          kind: sched.kind,
          isPaid: occ.status == ScheduleOccurrenceStatus.paid,
          isSkipped: occ.status == ScheduleOccurrenceStatus.skipped,
          scheduleUuid: sched.uuid,
          accountUuid: sched.accountUuid,
          merchantUuid: sched.merchantUuid,
        ),
      );
    }

    // Pre-index paid occurrences per schedule for variable rolling-average estimates.
    final paidBySchedule = <String, List<ScheduleOccurrence>>{};
    for (final occ in occurrences) {
      if (occ.isPaid && occ.amountMinor > 0) {
        paidBySchedule.putIfAbsent(occ.scheduleUuid, () => []).add(occ);
      }
    }

    // 2. Active static schedules projected forward from nextRunDate.
    for (final sched in schedules) {
      if (!sched.active || sched.timingMode != ScheduleTimingMode.staticTiming) {
        continue;
      }
      if (!includeCardPayments && sched.kind == ScheduleKind.cardPayment) {
        continue;
      }
      final cadence =
          sched.cadenceUuid == null ? null : cadenceById[sched.cadenceUuid!];
      if (cadence == null) continue;

      final template = ScheduleTemplate.fromJsonString(sched.templateJson);
      final resolved = resolveProjectedScheduleAmount(
        template: template,
        occurrences: paidBySchedule[sched.uuid] ?? const [],
      );
      if (resolved.amountMinor <= 0 && !template.isVariableAmount) continue;
      if (template.currencyCode.toUpperCase() != upperCcy) continue;

      final anchor = parseIsoDate(sched.nextRunDate);
      if (anchor == null || anchor.isAfter(endDate)) continue;

      final existingDates =
          materializedBySchedule[sched.uuid] ?? const <String>{};
      var cursor = anchor;
      var cyclesLeft = sched.remainingCycles;
      var guard = 0;

      while (!cursor.isAfter(endDate) && guard < 1500) {
        guard++;
        if (cyclesLeft != null && cyclesLeft <= 0) break;

        final iso = formatIsoDate(cursor);
        if (!cursor.isBefore(startDate) &&
            !cursor.isAfter(endDate) &&
            !existingDates.contains(iso)) {
          items.add(
            ProjectedScheduleItem(
              id: 'sched:${sched.uuid}:$iso',
              title: sched.name,
              date: iso,
              amountMinor: resolved.amountMinor,
              currencyCode: template.currencyCode,
              kind: sched.kind,
              isPaid: false,
              isSkipped: false,
              scheduleUuid: sched.uuid,
              accountUuid: sched.accountUuid,
              merchantUuid: sched.merchantUuid,
              isVariableAmount: template.isVariableAmount,
            ),
          );
        }

        if (cyclesLeft != null) cyclesLeft--;
        final nextIso = advanceScheduleNextRunDate(iso, cadence);
        final next = parseIsoDate(nextIso);
        if (next == null || !next.isAfter(cursor)) break;
        cursor = next;
      }
    }

    items.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.title.compareTo(b.title);
    });
    return List.unmodifiable(items);
  }

  /// Builds the full Weekly Report analytics & forecast model for the ISO week
  /// starting at [weekStart] (Monday..Sunday).
  ///
  /// Supports past weeks (100% actuals), the current week (actuals + projected
  /// remaining days), and future weeks (full projection from daily average/limit
  /// + scheduled bills, installments, and recurring income).
  static WeeklyReportData buildWeeklyReport({
    required DateTime weekStart,
    required DateTime today,
    required String currencyCode,
    required int dailyLimitMinor,
    Map<String, int> dailyLimitHistory = const {},
    Map<int, int> weekdayBudgetCapsMinor = const {},
    Map<String, int> approvedDailyLimitsByDate = const {},
    Map<String, DailyBudgetDay> dailyBudgetDays = const {},
    required List<DailyRollupBucket> rollups,
    required List<DailyRollupBucket> baselineRollups,
    required List<LedgerAccount> accounts,
    List<AccountGroup> accountGroups = const [],
    required List<Merchant> merchants,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    required List<ScheduleCadence> cadences,
    ReportSpendMode spendMode = ReportSpendMode.actual,
    ReportLedgerLens lens = ReportLedgerLens.combined,
    ReportProjectionBasis projectionBasis =
        ReportProjectionBasis.historicalDailyAvg,
    int weekStartDay = DateTime.monday,
  }) {
    final start = startOfWeek(weekStart, weekStartDay: weekStartDay);
    final end = addCalendarDays(start, 6);
    final prevStart = addCalendarDays(start, -7);
    final prevEnd = addCalendarDays(start, -1);
    final todayDate = dateOnly(today);
    final upperCcy = currencyCode.toUpperCase();
    final isCashFlow = lens == ReportLedgerLens.cashFlow;

    final startIso = formatIsoDate(start);
    final endIso = formatIsoDate(end);
    final prevStartIso = formatIsoDate(prevStart);
    final prevEndIso = formatIsoDate(prevEnd);
    final todayIso = formatIsoDate(todayDate);

    final periodState = end.isBefore(todayDate)
        ? ReportPeriodState.past
        : (start.isAfter(todayDate)
            ? ReportPeriodState.future
            : ReportPeriodState.current);

    final accById = {for (final a in accounts) a.uuid: a};
    final groupById = {for (final g in accountGroups) g.uuid: g};
    final merchantById = {for (final m in merchants) m.uuid: m};

    final historicalDailyAvg = computeRollingDailyBaseline(
      buckets: baselineRollups,
      today: todayDate,
      currencyCode: upperCcy,
      lens: lens,
      accountsById: accById,
    );
    final projectionRate = projectionBasis == ReportProjectionBasis.dailyLimit
        ? dailyLimitMinor
        : (historicalDailyAvg > 0 ? historicalDailyAvg : dailyLimitMinor);

    final scheduledItems = projectScheduledItemsInRange(
      range: DateRange(startDate: startIso, endDate: endIso),
      schedules: schedules,
      occurrences: occurrences,
      cadences: cadences,
      currencyCode: upperCcy,
      includeCardPayments: isCashFlow,
    );

    // Index daily actuals + breakdowns for current & prior week.
    final actualDiscByDay = <String, int>{};
    final actualExclByDay = <String, int>{};
    final actualDebtByDay = <String, int>{};
    final actualIncByDay = <String, int>{};

    final catCurr = <String, int>{};
    final catCurrCount = <String, int>{};
    final catPrev = <String, int>{};
    final paySourceCurr = <String, int>{};
    final paySourceCount = <String, int>{};
    final debtByAcc = <String, int>{};
    final debtCountByAcc = <String, int>{};
    final merchantCurr = <String, int>{};
    final merchantCount = <String, int>{};

    var prevWeekSpend = 0;
    var prevWeekIncome = 0;

    for (final b in rollups) {
      if (b.currencyCode.toUpperCase() != upperCcy) continue;

      final inCurrent =
          b.date.compareTo(startIso) >= 0 && b.date.compareTo(endIso) <= 0;
      final inPrev = b.date.compareTo(prevStartIso) >= 0 &&
          b.date.compareTo(prevEndIso) <= 0;
      if (!inCurrent && !inPrev) continue;

      final skipAsCredit = isCashFlow && _isLiabilityPayment(b, accById);
      final includeExpenseInMode =
          spendMode == ReportSpendMode.actual || !b.excludedFromDaily;

      if (inCurrent) {
        if (b.expenseMinor != 0 && !skipAsCredit) {
          if (b.excludedFromDaily) {
            actualExclByDay[b.date] =
                (actualExclByDay[b.date] ?? 0) + b.expenseMinor;
          } else {
            actualDiscByDay[b.date] =
                (actualDiscByDay[b.date] ?? 0) + b.expenseMinor;
          }
          if (includeExpenseInMode) {
            catCurr[b.accountUuid] =
                (catCurr[b.accountUuid] ?? 0) + b.expenseMinor;
            catCurrCount[b.accountUuid] =
                (catCurrCount[b.accountUuid] ?? 0) + b.entryCount;

            if (b.paymentAccountUuid != null &&
                b.paymentAccountUuid!.isNotEmpty) {
              paySourceCurr[b.paymentAccountUuid!] =
                  (paySourceCurr[b.paymentAccountUuid!] ?? 0) + b.expenseMinor;
              paySourceCount[b.paymentAccountUuid!] =
                  (paySourceCount[b.paymentAccountUuid!] ?? 0) + b.entryCount;
            }
            if (b.merchantUuid != null && b.merchantUuid!.isNotEmpty) {
              merchantCurr[b.merchantUuid!] =
                  (merchantCurr[b.merchantUuid!] ?? 0) + b.expenseMinor;
              merchantCount[b.merchantUuid!] =
                  (merchantCount[b.merchantUuid!] ?? 0) + b.entryCount;
            }
          }
        }
        if (isCashFlow && b.debtPaymentMinor > 0) {
          actualDebtByDay[b.date] =
              (actualDebtByDay[b.date] ?? 0) + b.debtPaymentMinor;
          if (spendMode == ReportSpendMode.actual) {
            final debtCatUuid = _debtPaymentCategoryUuidFor(
              b.accountUuid,
              accById,
              groupById,
            );
            catCurr[debtCatUuid] =
                (catCurr[debtCatUuid] ?? 0) + b.debtPaymentMinor;
            catCurrCount[debtCatUuid] =
                (catCurrCount[debtCatUuid] ?? 0) + b.entryCount;
            debtByAcc[b.accountUuid] =
                (debtByAcc[b.accountUuid] ?? 0) + b.debtPaymentMinor;
            debtCountByAcc[b.accountUuid] =
                (debtCountByAcc[b.accountUuid] ?? 0) + b.entryCount;
            if (b.paymentAccountUuid != null &&
                b.paymentAccountUuid!.isNotEmpty) {
              paySourceCurr[b.paymentAccountUuid!] =
                  (paySourceCurr[b.paymentAccountUuid!] ?? 0) +
                      b.debtPaymentMinor;
              paySourceCount[b.paymentAccountUuid!] =
                  (paySourceCount[b.paymentAccountUuid!] ?? 0) + b.entryCount;
            }
          }
        }
        final incDelta = isCashFlow
            ? (b.incomeMinor - b.taxWithholdingMinor - b.statutoryMinor)
            : b.incomeMinor;
        if (incDelta != 0) {
          actualIncByDay[b.date] = (actualIncByDay[b.date] ?? 0) + incDelta;
        }
      } else if (inPrev) {
        if (b.expenseMinor != 0 && !skipAsCredit && includeExpenseInMode) {
          prevWeekSpend += b.expenseMinor;
          catPrev[b.accountUuid] =
              (catPrev[b.accountUuid] ?? 0) + b.expenseMinor;
        }
        if (isCashFlow &&
            b.debtPaymentMinor > 0 &&
            spendMode == ReportSpendMode.actual) {
          final debtCatUuid = _debtPaymentCategoryUuidFor(
            b.accountUuid,
            accById,
            groupById,
          );
          prevWeekSpend += b.debtPaymentMinor;
          catPrev[debtCatUuid] =
              (catPrev[debtCatUuid] ?? 0) + b.debtPaymentMinor;
        }
        final prevIncDelta = isCashFlow
            ? (b.incomeMinor - b.taxWithholdingMinor - b.statutoryMinor)
            : b.incomeMinor;
        if (prevIncDelta != 0) {
          prevWeekIncome += prevIncDelta;
        }
      }
    }

    // Index pending scheduled items by date (only for today & future days).
    final schedBillsByDay = <String, int>{};
    final schedIncByDay = <String, int>{};
    for (final s in scheduledItems) {
      if (!s.isPending) continue;
      if (s.date.compareTo(todayIso) < 0) continue;
      if (s.isOutflow || (isCashFlow && s.kind == ScheduleKind.cardPayment)) {
        schedBillsByDay[s.date] = (schedBillsByDay[s.date] ?? 0) + s.amountMinor;
      } else if (s.isInflow) {
        schedIncByDay[s.date] = (schedIncByDay[s.date] ?? 0) + s.amountMinor;
      }
    }

    final days = <ReportDayPoint>[];
    var actualDiscTotal = 0;
    var actualBillsTotal = 0;
    var actualDebtTotal = 0;
    var actualIncTotal = 0;
    var projDiscTotal = 0;
    var projBillsTotal = 0;
    var projIncTotal = 0;
    var elapsedDays = 0;
    var futureDays = 0;
    var daysOnTrack = 0;
    var daysOverLimit = 0;
    var noSpendDays = 0;

    for (var i = 0; i < 7; i++) {
      final d = addCalendarDays(start, i);
      final iso = formatIsoDate(d);
      final isToday = iso == todayIso;
      final isFuture = d.isAfter(todayDate);

      final aDisc = (actualDiscByDay[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aExcl = (actualExclByDay[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aDebt = (actualDebtByDay[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aInc = (actualIncByDay[iso] ?? 0).clamp(0, _kMaxSafeMinor);

      // For future days: project full daily discretionary rate + pending scheduled bills/income.
      // For today: project any remaining scheduled unpaid bills/income due today,
      // and if actual discretionary spend today is still below the projection rate,
      // keep today's projection strictly to unpaid bills so we don't double-count
      // partial-day spending awkwardly on the bar chart.
      final pDisc = isFuture ? projectionRate : 0;
      final pBills = (isFuture || isToday) ? (schedBillsByDay[iso] ?? 0) : 0;
      final pInc = (isFuture || isToday) ? (schedIncByDay[iso] ?? 0) : 0;

      actualDiscTotal += aDisc;
      actualBillsTotal += aExcl;
      actualDebtTotal += aDebt;
      actualIncTotal += aInc;
      projDiscTotal += pDisc;
      projBillsTotal += pBills;
      projIncTotal += pInc;

      if (isFuture) {
        futureDays++;
      } else {
        elapsedDays++;
        if (aDisc == 0 && aExcl == 0 && aDebt == 0) {
          noSpendDays++;
        }
        final dayRecord = dailyBudgetDays[iso];
        final dayLimit = dayRecord?.budgetMinor ??
            resolveDailyLimitForDate(
              isoDate: iso,
              currentLimitMinor: dailyLimitMinor,
              history: dailyLimitHistory,
              weekdayBudgetCapsMinor: weekdayBudgetCapsMinor,
              approvedDailyLimitsByDate: approvedDailyLimitsByDate,
            );
        if (dayLimit >= 0) {
          if (aDisc <= dayLimit) {
            daysOnTrack++;
          } else {
            daysOverLimit++;
          }
        }
      }

      final snap = dailyBudgetDays[iso];
      days.add(
        ReportDayPoint(
          date: d,
          isoDate: iso,
          actualDiscretionaryMinor: aDisc,
          actualExcludedMinor: aExcl,
          actualDebtPaymentsMinor: aDebt,
          actualIncomeMinor: aInc,
          projectedDiscretionaryMinor: pDisc,
          projectedBillsMinor: pBills,
          projectedIncomeMinor: pInc,
          snapshottedProjectedSpendMinor: snap?.projectedSpendMinor,
          snapshottedProjectedEndingCashMinor: snap?.projectedEndingCashMinor,
          isToday: isToday,
          isFuture: isFuture,
        ),
      );
    }

    final categories = _buildCategorySlices(
      currentByAcc: catCurr,
      currentCountByAcc: catCurrCount,
      prevByAcc: catPrev,
      accById: accById,
    );
    final paymentSources = _buildPaymentSourceStats(
      amountByAcc: paySourceCurr,
      countByAcc: paySourceCount,
      accById: accById,
    );
    final debtPaymentsByAccount = _buildPaymentSourceStats(
      amountByAcc: debtByAcc,
      countByAcc: debtCountByAcc,
      accById: accById,
    );
    final topMerchants = _buildMerchantStats(
      amountByMerchant: merchantCurr,
      countByMerchant: merchantCount,
      merchantById: merchantById,
    );

    final insights = _buildWeeklyInsights(
      periodState: periodState,
      days: days,
      spendMode: spendMode,
      categories: categories,
      noSpendDays: noSpendDays,
      daysOverLimit: daysOverLimit,
      scheduledItems: scheduledItems,
      projDiscTotal: projDiscTotal,
      projBillsTotal: projBillsTotal,
      projIncTotal: projIncTotal,
    );

    return WeeklyReportData(
      weekStart: start,
      weekEnd: end,
      currencyCode: upperCcy,
      periodState: periodState,
      spendMode: spendMode,
      lens: lens,
      projectionBasis: projectionBasis,
      historicalDailyAvgMinor: historicalDailyAvg,
      projectionDailyRateMinor: projectionRate,
      dailyLimitMinor: dailyLimitMinor,
      actualDiscretionaryMinor: actualDiscTotal,
      actualBillsMinor: actualBillsTotal,
      actualDebtPaymentsMinor: actualDebtTotal,
      actualIncomeMinor: actualIncTotal,
      projectedDiscretionaryMinor: projDiscTotal,
      projectedBillsMinor: projBillsTotal,
      projectedIncomeMinor: projIncTotal,
      previousWeekSpendMinor: prevWeekSpend,
      previousWeekIncomeMinor: prevWeekIncome,
      elapsedDays: elapsedDays,
      futureDays: futureDays,
      daysOnTrack: daysOnTrack,
      daysOverLimit: daysOverLimit,
      noSpendDays: noSpendDays,
      days: List.unmodifiable(days),
      categories: categories,
      paymentSources: paymentSources,
      debtPaymentsByAccount: debtPaymentsByAccount,
      topMerchants: topMerchants,
      scheduledItems: scheduledItems,
      insights: insights,
    );
  }

  /// Builds the Monthly Report analytics & forecast model across a `3`, `6`,
  /// `9`, or `12` month window ending at [windowEndMonth], with a deep-dive
  /// [focusedMonth] (defaults to [windowEndMonth]).
  static MonthlyReportData buildMonthlyReport({
    required DateTime windowEndMonth,
    required int windowMonths,
    DateTime? focusedMonth,
    required DateTime today,
    required String currencyCode,
    required int dailyLimitMinor,
    Map<String, int> dailyLimitHistory = const {},
    Map<int, int> weekdayBudgetCapsMinor = const {},
    Map<String, int> approvedDailyLimitsByDate = const {},
    Map<String, DailyBudgetDay> dailyBudgetDays = const {},
    required List<DailyRollupBucket> rollups,
    required List<DailyRollupBucket> baselineRollups,
    required List<LedgerAccount> accounts,
    List<AccountGroup> accountGroups = const [],
    required List<Merchant> merchants,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    required List<ScheduleCadence> cadences,
    ReportSpendMode spendMode = ReportSpendMode.actual,
    ReportLedgerLens lens = ReportLedgerLens.combined,
    ReportProjectionBasis projectionBasis =
        ReportProjectionBasis.historicalDailyAvg,
  }) {
    final safeWindow =
        supportedMonthlyWindows.contains(windowMonths) ? windowMonths : 6;
    final endMonth = DateTime(windowEndMonth.year, windowEndMonth.month, 1);
    final startMonth = shiftMonth(endMonth, -(safeWindow - 1));
    final prevWindowEnd = shiftMonth(startMonth, -1);
    final prevWindowStart = shiftMonth(prevWindowEnd, -(safeWindow - 1));

    var focus = focusedMonth == null
        ? endMonth
        : DateTime(focusedMonth.year, focusedMonth.month, 1);
    if (focus.isBefore(startMonth) || focus.isAfter(endMonth)) {
      focus = endMonth;
    }

    final todayDate = dateOnly(today);
    final todayIso = formatIsoDate(todayDate);
    final upperCcy = currencyCode.toUpperCase();
    final isCashFlow = lens == ReportLedgerLens.cashFlow;

    final windowStartIso = formatIsoDate(startMonth);
    final windowEndIso = formatIsoDate(endOfMonth(endMonth.year, endMonth.month));
    final prevStartIso = formatIsoDate(prevWindowStart);
    final prevEndIso =
        formatIsoDate(endOfMonth(prevWindowEnd.year, prevWindowEnd.month));

    final accById = {for (final a in accounts) a.uuid: a};
    final groupById = {for (final g in accountGroups) g.uuid: g};
    final merchantById = {for (final m in merchants) m.uuid: m};

    final historicalDailyAvg = computeRollingDailyBaseline(
      buckets: baselineRollups,
      today: todayDate,
      currencyCode: upperCcy,
      lens: lens,
      accountsById: accById,
    );
    final projectionRate = projectionBasis == ReportProjectionBasis.dailyLimit
        ? dailyLimitMinor
        : (historicalDailyAvg > 0 ? historicalDailyAvg : dailyLimitMinor);

    // Project all scheduled items across the window.
    final allWindowSchedules = projectScheduledItemsInRange(
      range: DateRange(startDate: windowStartIso, endDate: windowEndIso),
      schedules: schedules,
      occurrences: occurrences,
      cadences: cadences,
      currencyCode: upperCcy,
      includeCardPayments: isCashFlow,
    );

    // Aggregate actuals by month key `YYYY-MM`, by day `YYYY-MM-DD`, and breakdowns.
    final monthActualDisc = <String, int>{};
    final monthActualBills = <String, int>{};
    final monthActualDebt = <String, int>{};
    final monthActualInc = <String, int>{};

    final dayActualDisc = <String, int>{};
    final dayActualExcl = <String, int>{};
    final dayActualDebt = <String, int>{};
    final dayActualInc = <String, int>{};

    final catCurr = <String, int>{};
    final catCurrCount = <String, int>{};
    final catPrev = <String, int>{};
    final paySourceCurr = <String, int>{};
    final paySourceCount = <String, int>{};
    final debtByAcc = <String, int>{};
    final debtCountByAcc = <String, int>{};
    final merchantCurr = <String, int>{};
    final merchantCount = <String, int>{};

    var prevWindowSpend = 0;
    var taxWithholding = 0;
    var statutory = 0;

    for (final b in rollups) {
      if (b.currencyCode.toUpperCase() != upperCcy) continue;

      final inWindow = b.date.compareTo(windowStartIso) >= 0 &&
          b.date.compareTo(windowEndIso) <= 0;
      final inPrev = b.date.compareTo(prevStartIso) >= 0 &&
          b.date.compareTo(prevEndIso) <= 0;
      if (!inWindow && !inPrev) continue;

      final skipAsCredit = isCashFlow && _isLiabilityPayment(b, accById);
      final includeExpenseInMode =
          spendMode == ReportSpendMode.actual || !b.excludedFromDaily;

      if (inWindow) {
        final ymKey = b.date.length >= 7 ? b.date.substring(0, 7) : b.date;
        if (b.expenseMinor != 0 && !skipAsCredit) {
          if (b.excludedFromDaily) {
            monthActualBills[ymKey] =
                (monthActualBills[ymKey] ?? 0) + b.expenseMinor;
            dayActualExcl[b.date] =
                (dayActualExcl[b.date] ?? 0) + b.expenseMinor;
          } else {
            monthActualDisc[ymKey] =
                (monthActualDisc[ymKey] ?? 0) + b.expenseMinor;
            dayActualDisc[b.date] =
                (dayActualDisc[b.date] ?? 0) + b.expenseMinor;
          }

          if (includeExpenseInMode) {
            catCurr[b.accountUuid] =
                (catCurr[b.accountUuid] ?? 0) + b.expenseMinor;
            catCurrCount[b.accountUuid] =
                (catCurrCount[b.accountUuid] ?? 0) + b.entryCount;

            if (b.paymentAccountUuid != null &&
                b.paymentAccountUuid!.isNotEmpty) {
              paySourceCurr[b.paymentAccountUuid!] =
                  (paySourceCurr[b.paymentAccountUuid!] ?? 0) + b.expenseMinor;
              paySourceCount[b.paymentAccountUuid!] =
                  (paySourceCount[b.paymentAccountUuid!] ?? 0) + b.entryCount;
            }
            if (b.merchantUuid != null && b.merchantUuid!.isNotEmpty) {
              merchantCurr[b.merchantUuid!] =
                  (merchantCurr[b.merchantUuid!] ?? 0) + b.expenseMinor;
              merchantCount[b.merchantUuid!] =
                  (merchantCount[b.merchantUuid!] ?? 0) + b.entryCount;
            }
          }
        }
        if (isCashFlow && b.debtPaymentMinor > 0) {
          monthActualDebt[ymKey] =
              (monthActualDebt[ymKey] ?? 0) + b.debtPaymentMinor;
          dayActualDebt[b.date] =
              (dayActualDebt[b.date] ?? 0) + b.debtPaymentMinor;
          if (spendMode == ReportSpendMode.actual) {
            final debtCatUuid = _debtPaymentCategoryUuidFor(
              b.accountUuid,
              accById,
              groupById,
            );
            catCurr[debtCatUuid] =
                (catCurr[debtCatUuid] ?? 0) + b.debtPaymentMinor;
            catCurrCount[debtCatUuid] =
                (catCurrCount[debtCatUuid] ?? 0) + b.entryCount;
            debtByAcc[b.accountUuid] =
                (debtByAcc[b.accountUuid] ?? 0) + b.debtPaymentMinor;
            debtCountByAcc[b.accountUuid] =
                (debtCountByAcc[b.accountUuid] ?? 0) + b.entryCount;
            if (b.paymentAccountUuid != null &&
                b.paymentAccountUuid!.isNotEmpty) {
              paySourceCurr[b.paymentAccountUuid!] =
                  (paySourceCurr[b.paymentAccountUuid!] ?? 0) +
                      b.debtPaymentMinor;
              paySourceCount[b.paymentAccountUuid!] =
                  (paySourceCount[b.paymentAccountUuid!] ?? 0) + b.entryCount;
            }
          }
        }
        final incDelta = isCashFlow
            ? (b.incomeMinor - b.taxWithholdingMinor - b.statutoryMinor)
            : b.incomeMinor;
        if (incDelta != 0) {
          monthActualInc[ymKey] = (monthActualInc[ymKey] ?? 0) + incDelta;
          dayActualInc[b.date] = (dayActualInc[b.date] ?? 0) + incDelta;
        }
        taxWithholding += b.taxWithholdingMinor;
        statutory += b.statutoryMinor;
      } else if (inPrev) {
        if (b.expenseMinor != 0 && !skipAsCredit && includeExpenseInMode) {
          prevWindowSpend += b.expenseMinor;
          catPrev[b.accountUuid] =
              (catPrev[b.accountUuid] ?? 0) + b.expenseMinor;
        }
        if (isCashFlow &&
            b.debtPaymentMinor > 0 &&
            spendMode == ReportSpendMode.actual) {
          final debtCatUuid = _debtPaymentCategoryUuidFor(
            b.accountUuid,
            accById,
            groupById,
          );
          prevWindowSpend += b.debtPaymentMinor;
          catPrev[debtCatUuid] =
              (catPrev[debtCatUuid] ?? 0) + b.debtPaymentMinor;
        }
      }
    }

    // Index pending scheduled items by month & date (today and future only).
    final schedBillsByMonth = <String, int>{};
    final schedIncByMonth = <String, int>{};
    final schedBillsByDay = <String, int>{};
    final schedIncByDay = <String, int>{};

    for (final s in allWindowSchedules) {
      if (!s.isPending) continue;
      if (s.date.compareTo(todayIso) < 0) continue;
      final ymKey = s.date.length >= 7 ? s.date.substring(0, 7) : s.date;
      if (s.isOutflow || (isCashFlow && s.kind == ScheduleKind.cardPayment)) {
        schedBillsByMonth[ymKey] =
            (schedBillsByMonth[ymKey] ?? 0) + s.amountMinor;
        schedBillsByDay[s.date] = (schedBillsByDay[s.date] ?? 0) + s.amountMinor;
      } else if (s.isInflow) {
        schedIncByMonth[ymKey] = (schedIncByMonth[ymKey] ?? 0) + s.amountMinor;
        schedIncByDay[s.date] = (schedIncByDay[s.date] ?? 0) + s.amountMinor;
      }
    }

    // Build month-by-month series.
    final months = <MonthlyBucketPoint>[];
    var winActualDisc = 0;
    var winActualBills = 0;
    var winActualDebt = 0;
    var winActualInc = 0;
    var winProjDisc = 0;
    var winProjBills = 0;
    var winProjInc = 0;

    for (var i = 0; i < safeWindow; i++) {
      final m = shiftMonth(startMonth, i);
      final daysInM = endOfMonth(m.year, m.month).day;
      final ymKey =
          '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}';

      final isCurrent = m.year == todayDate.year && m.month == todayDate.month;
      final isFuture = m.year > todayDate.year ||
          (m.year == todayDate.year && m.month > todayDate.month);

      final aDisc = (monthActualDisc[ymKey] ?? 0).clamp(0, _kMaxSafeMinor);
      final aBills = (monthActualBills[ymKey] ?? 0).clamp(0, _kMaxSafeMinor);
      final aDebt = (monthActualDebt[ymKey] ?? 0).clamp(0, _kMaxSafeMinor);
      final aInc = (monthActualInc[ymKey] ?? 0).clamp(0, _kMaxSafeMinor);

      final remainingFutureDays = isFuture
          ? daysInM
          : (isCurrent ? (daysInM - todayDate.day).clamp(0, daysInM) : 0);
      final pDisc = remainingFutureDays * projectionRate;
      final pBills =
          (isFuture || isCurrent) ? (schedBillsByMonth[ymKey] ?? 0) : 0;
      final pInc = (isFuture || isCurrent) ? (schedIncByMonth[ymKey] ?? 0) : 0;

      winActualDisc += aDisc;
      winActualBills += aBills;
      winActualDebt += aDebt;
      winActualInc += aInc;
      winProjDisc += pDisc;
      winProjBills += pBills;
      winProjInc += pInc;

      months.add(
        MonthlyBucketPoint(
          year: m.year,
          month: m.month,
          actualDiscretionaryMinor: aDisc,
          actualBillsMinor: aBills,
          actualDebtPaymentsMinor: aDebt,
          actualIncomeMinor: aInc,
          projectedDiscretionaryMinor: pDisc,
          projectedBillsMinor: pBills,
          projectedIncomeMinor: pInc,
          remainingFutureDays: remainingFutureDays,
          isCurrentMonth: isCurrent,
          isFutureMonth: isFuture,
        ),
      );
    }

    // Build focused month daily detail (calendar heatmap + cumulative burn-up).
    final focusedDaysInMonth = endOfMonth(focus.year, focus.month).day;
    final focusedMonthDays = <ReportDayPoint>[];
    var focusedNoSpend = 0;
    var focusedOnTrack = 0;
    var focusedOverLimit = 0;

    for (var day = 1; day <= focusedDaysInMonth; day++) {
      final d = DateTime(focus.year, focus.month, day);
      final iso = formatIsoDate(d);
      final isToday = iso == todayIso;
      final isFuture = d.isAfter(todayDate);

      final aDisc = (dayActualDisc[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aExcl = (dayActualExcl[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aDebt = (dayActualDebt[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aInc = (dayActualInc[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final pDisc = isFuture ? projectionRate : 0;
      final pBills = (isFuture || isToday) ? (schedBillsByDay[iso] ?? 0) : 0;
      final pInc = (isFuture || isToday) ? (schedIncByDay[iso] ?? 0) : 0;

      final snap = dailyBudgetDays[iso];
      if (!isFuture) {
        if (aDisc == 0 && aExcl == 0 && aDebt == 0) focusedNoSpend++;
        final dayLimit = snap?.budgetMinor ??
            resolveDailyLimitForDate(
              isoDate: iso,
              currentLimitMinor: dailyLimitMinor,
              history: dailyLimitHistory,
              weekdayBudgetCapsMinor: weekdayBudgetCapsMinor,
              approvedDailyLimitsByDate: approvedDailyLimitsByDate,
            );
        if (dayLimit >= 0) {
          if (aDisc <= dayLimit) {
            focusedOnTrack++;
          } else {
            focusedOverLimit++;
          }
        }
      }

      focusedMonthDays.add(
        ReportDayPoint(
          date: d,
          isoDate: iso,
          actualDiscretionaryMinor: aDisc,
          actualExcludedMinor: aExcl,
          actualDebtPaymentsMinor: aDebt,
          actualIncomeMinor: aInc,
          projectedDiscretionaryMinor: pDisc,
          projectedBillsMinor: pBills,
          projectedIncomeMinor: pInc,
          snapshottedProjectedSpendMinor: snap?.projectedSpendMinor,
          snapshottedProjectedEndingCashMinor: snap?.projectedEndingCashMinor,
          isToday: isToday,
          isFuture: isFuture,
        ),
      );
    }

    final focusYm =
        '${focus.year.toString().padLeft(4, '0')}-${focus.month.toString().padLeft(2, '0')}';
    final focusedMonthPoint = months.firstWhere(
      (m) => m.year == focus.year && m.month == focus.month,
      orElse: () => months.last,
    );
    final focusedMonthScheduled = allWindowSchedules
        .where((s) => s.date.startsWith(focusYm))
        .toList(growable: false);
    final upcomingWindowScheduled = allWindowSchedules
        .where((s) => s.isPending && s.date.compareTo(todayIso) >= 0)
        .toList(growable: false);

    // Day-of-week spending pattern across active elapsed days in the window.
    // Clamp the start to the earliest recorded ledger date inside the window so
    // sparse history (e.g. 2 months of data in a 12M window) is not diluted by
    // months prior to when tracking began.
    final weekdayTotals = List<int>.filled(7, 0);
    final weekdayCounts = List<int>.filled(7, 0);
    final effectivePatternEnd =
        endOfMonth(endMonth.year, endMonth.month).isBefore(todayDate)
            ? endOfMonth(endMonth.year, endMonth.month)
            : todayDate;
    final effectivePatternEndIso = formatIsoDate(effectivePatternEnd);
    String? earliestActiveIso;
    for (final iso in {
      ...dayActualDisc.keys,
      ...dayActualExcl.keys,
      ...dayActualInc.keys,
    }) {
      if (iso.compareTo(windowStartIso) < 0 ||
          iso.compareTo(effectivePatternEndIso) > 0) {
        continue;
      }
      if (earliestActiveIso == null || iso.compareTo(earliestActiveIso) < 0) {
        earliestActiveIso = iso;
      }
    }
    final patternStart = earliestActiveIso != null
        ? (parseIsoDate(earliestActiveIso) ?? startMonth)
        : null;
    if (patternStart != null && !effectivePatternEnd.isBefore(patternStart)) {
      var cursor = patternStart;
      while (!cursor.isAfter(effectivePatternEnd)) {
        final iso = formatIsoDate(cursor);
        final idx = cursor.weekday - 1;
        final disc = (dayActualDisc[iso] ?? 0).clamp(0, _kMaxSafeMinor);
        final excl = (dayActualExcl[iso] ?? 0).clamp(0, _kMaxSafeMinor);
        final spend =
            spendMode == ReportSpendMode.discretionary ? disc : (disc + excl);
        weekdayTotals[idx] += spend;
        weekdayCounts[idx]++;
        cursor = addCalendarDays(cursor, 1);
      }
    }
    final weekdayPattern = List<WeekdayAvgPoint>.generate(7, (i) {
      final count = weekdayCounts[i];
      final total = weekdayTotals[i];
      return WeekdayAvgPoint(
        weekday: i + 1,
        averageSpendMinor: count > 0 ? (total / count).round() : 0,
        totalSpendMinor: total,
        dayCount: count,
      );
    }, growable: false);

    final categories = _buildCategorySlices(
      currentByAcc: catCurr,
      currentCountByAcc: catCurrCount,
      prevByAcc: catPrev,
      accById: accById,
    );
    final paymentSources = _buildPaymentSourceStats(
      amountByAcc: paySourceCurr,
      countByAcc: paySourceCount,
      accById: accById,
    );
    final debtPaymentsByAccount = _buildPaymentSourceStats(
      amountByAcc: debtByAcc,
      countByAcc: debtCountByAcc,
      accById: accById,
    );
    final topMerchants = _buildMerchantStats(
      amountByMerchant: merchantCurr,
      countByMerchant: merchantCount,
      merchantById: merchantById,
    );

    final insights = _buildMonthlyInsights(
      windowMonths: safeWindow,
      months: months,
      spendMode: spendMode,
      categories: categories,
      weekdayPattern: weekdayPattern,
      upcomingScheduled: upcomingWindowScheduled,
      winProjDisc: winProjDisc,
      winProjBills: winProjBills,
      winForecastIncome: winActualInc + winProjInc,
      winForecastSpend: winActualDisc +
          winActualBills +
          winActualDebt +
          winProjDisc +
          winProjBills,
    );

    return MonthlyReportData(
      windowMonths: safeWindow,
      windowStartMonth: startMonth,
      windowEndMonth: endMonth,
      focusedMonth: focus,
      currencyCode: upperCcy,
      spendMode: spendMode,
      lens: lens,
      projectionBasis: projectionBasis,
      historicalDailyAvgMinor: historicalDailyAvg,
      projectionDailyRateMinor: projectionRate,
      dailyLimitMinor: dailyLimitMinor,
      windowActualDiscretionaryMinor: winActualDisc,
      windowActualBillsMinor: winActualBills,
      windowActualDebtPaymentsMinor: winActualDebt,
      windowActualIncomeMinor: winActualInc,
      windowProjectedDiscretionaryMinor: winProjDisc,
      windowProjectedBillsMinor: winProjBills,
      windowProjectedIncomeMinor: winProjInc,
      previousWindowSpendMinor: prevWindowSpend,
      taxWithholdingMinor: taxWithholding,
      statutoryDeductionsMinor: statutory,
      months: List.unmodifiable(months),
      focusedMonthPoint: focusedMonthPoint,
      focusedMonthDays: List.unmodifiable(focusedMonthDays),
      focusedMonthScheduledItems: List.unmodifiable(focusedMonthScheduled),
      focusedMonthNoSpendDays: focusedNoSpend,
      focusedMonthDaysOnTrack: focusedOnTrack,
      focusedMonthDaysOverLimit: focusedOverLimit,
      categories: categories,
      paymentSources: paymentSources,
      debtPaymentsByAccount: debtPaymentsByAccount,
      topMerchants: topMerchants,
      weekdayPattern: weekdayPattern,
      windowScheduledItems: List.unmodifiable(allWindowSchedules),
      upcomingWindowScheduledItems: List.unmodifiable(upcomingWindowScheduled),
      insights: insights,
    );
  }

  static String _debtPaymentCategoryUuidFor(
    String liabilityAccountUuid,
    Map<String, LedgerAccount> accById,
    Map<String, AccountGroup> groupById,
  ) {
    final acc = accById[liabilityAccountUuid];
    if (acc == null) return loansAndBnplPaymentsCategoryUuid;
    // Prefer explicit account_subtype (decoupled from UI account_groups).
    if (acc.accountSubtype != null) {
      return acc.accountSubtype == AccountSubtype.creditCard
          ? creditCardPaymentsCategoryUuid
          : loansAndBnplPaymentsCategoryUuid;
    }
    if (groupById.isNotEmpty) {
      return isRevolvingCreditCardAccount(acc, groupById)
          ? creditCardPaymentsCategoryUuid
          : loansAndBnplPaymentsCategoryUuid;
    }
    // Fallback when caller omits accountGroups: treat accounts with a credit
    // limit or statement cycle day as revolving credit cards.
    final looksLikeCard = (acc.creditLimitMinor != null &&
            acc.creditLimitMinor! > 0) ||
        acc.statementDay != null;
    return looksLikeCard
        ? creditCardPaymentsCategoryUuid
        : loansAndBnplPaymentsCategoryUuid;
  }

  static List<ReportCategorySlice> _buildCategorySlices({
    required Map<String, int> currentByAcc,
    required Map<String, int> currentCountByAcc,
    required Map<String, int> prevByAcc,
    required Map<String, LedgerAccount> accById,
  }) {
    final cleaned = <String, int>{
      for (final e in currentByAcc.entries)
        if (e.value > 0) e.key: e.value,
    };
    final total = cleaned.values.fold<int>(0, (s, v) => s + v);
    final entries = cleaned.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return List.unmodifiable([
      for (final e in entries)
        ReportCategorySlice(
          accountUuid: e.key,
          name: switch (e.key) {
            creditCardPaymentsCategoryUuid => 'Credit Card Payments',
            loansAndBnplPaymentsCategoryUuid => 'Loans & BNPL',
            cardAndLoanPaymentsCategoryUuid => 'Card & Loan Payments',
            _ => accById[e.key]?.name ?? 'Other',
          },
          colorHex: switch (e.key) {
            creditCardPaymentsCategoryUuid => '#0EA5E9',
            loansAndBnplPaymentsCategoryUuid => '#8B5CF6',
            cardAndLoanPaymentsCategoryUuid => '#0EA5E9',
            _ => accById[e.key]?.colorHex,
          },
          amountMinor: e.value,
          previousAmountMinor: (prevByAcc[e.key] ?? 0).clamp(0, _kMaxSafeMinor),
          shareFraction: total > 0 ? e.value / total : 0.0,
          entryCount: currentCountByAcc[e.key] ?? 0,
        ),
    ]);
  }

  static List<ReportPaymentSourceStat> _buildPaymentSourceStats({
    required Map<String, int> amountByAcc,
    required Map<String, int> countByAcc,
    required Map<String, LedgerAccount> accById,
  }) {
    final cleaned = <String, int>{
      for (final e in amountByAcc.entries)
        if (e.value > 0) e.key: e.value,
    };
    final total = cleaned.values.fold<int>(0, (s, v) => s + v);
    final entries = cleaned.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return List.unmodifiable([
      for (final e in entries)
        ReportPaymentSourceStat(
          accountUuid: e.key,
          name: accById[e.key]?.name ?? 'Wallet',
          nature: accById[e.key]?.nature ?? AccountNature.asset,
          colorHex: accById[e.key]?.colorHex,
          amountMinor: e.value,
          shareFraction: total > 0 ? e.value / total : 0.0,
          entryCount: countByAcc[e.key] ?? 0,
        ),
    ]);
  }

  static List<ReportMerchantStat> _buildMerchantStats({
    required Map<String, int> amountByMerchant,
    required Map<String, int> countByMerchant,
    required Map<String, Merchant> merchantById,
    int limit = 8,
  }) {
    final entries = amountByMerchant.entries
        .where((e) => e.value > 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return List.unmodifiable([
      for (final e in entries.take(limit))
        ReportMerchantStat(
          merchantUuid: e.key,
          name: merchantById[e.key]?.name ?? 'Unknown Store',
          amountMinor: e.value,
          entryCount: countByMerchant[e.key] ?? 0,
        ),
    ]);
  }

  static const List<String> _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static List<String> _buildWeeklyInsights({
    required ReportPeriodState periodState,
    required List<ReportDayPoint> days,
    required ReportSpendMode spendMode,
    required List<ReportCategorySlice> categories,
    required int noSpendDays,
    required int daysOverLimit,
    required List<ProjectedScheduleItem> scheduledItems,
    required int projDiscTotal,
    required int projBillsTotal,
    required int projIncTotal,
  }) {
    final insights = <String>[];

    if (periodState == ReportPeriodState.future) {
      final pendingBills =
          scheduledItems.where((s) => s.isPending && s.isOutflow).length;
      final pendingInc =
          scheduledItems.where((s) => s.isPending && s.isInflow).length;
      if (pendingBills > 0) {
        insights.add(
          '$pendingBills scheduled bill${pendingBills == 1 ? '' : 's'} or installment${pendingBills == 1 ? '' : 's'} due this week.',
        );
      } else {
        insights.add(
          'No scheduled bills due this week — forecast is based purely on your daily spend rate.',
        );
      }
      if (pendingInc > 0) {
        insights.add(
          '$pendingInc recurring income payout${pendingInc == 1 ? '' : 's'} expected this week.',
        );
      }
      return List.unmodifiable(insights);
    }

    // Highest actual spend day.
    ReportDayPoint? peakDay;
    for (final d in days) {
      if (d.isFuture) continue;
      if (d.actualSpendFor(spendMode) > 0 &&
          (peakDay == null ||
              d.actualSpendFor(spendMode) > peakDay.actualSpendFor(spendMode))) {
        peakDay = d;
      }
    }
    if (peakDay != null) {
      insights.add(
        'Highest spend day: ${_weekdayNames[peakDay.date.weekday - 1]}.',
      );
    }

    if (categories.isNotEmpty) {
      final top = categories.first;
      final pct = (top.shareFraction * 100).round();
      insights.add('${top.name} accounts for $pct% of spending this week.');
    }

    if (noSpendDays > 0) {
      insights.add(
        '$noSpendDays no-spend day${noSpendDays == 1 ? '' : 's'} logged so far.',
      );
    }

    if (daysOverLimit > 0) {
      insights.add(
        'Over daily discretionary limit on $daysOverLimit day${daysOverLimit == 1 ? '' : 's'}.',
      );
    }

    if (periodState == ReportPeriodState.current &&
        (projBillsTotal > 0 || projDiscTotal > 0 || projIncTotal > 0)) {
      final pendingBills =
          scheduledItems.where((s) => s.isPending && s.isOutflow).length;
      if (pendingBills > 0) {
        insights.add(
          '$pendingBills upcoming bill${pendingBills == 1 ? '' : 's'} still scheduled before Sunday.',
        );
      }
    }

    return List.unmodifiable(insights);
  }

  static List<String> _buildMonthlyInsights({
    required int windowMonths,
    required List<MonthlyBucketPoint> months,
    required ReportSpendMode spendMode,
    required List<ReportCategorySlice> categories,
    required List<WeekdayAvgPoint> weekdayPattern,
    required List<ProjectedScheduleItem> upcomingScheduled,
    required int winProjDisc,
    required int winProjBills,
    required int winForecastIncome,
    required int winForecastSpend,
  }) {
    final insights = <String>[];

    if (categories.isNotEmpty) {
      final top = categories.first;
      final pct = (top.shareFraction * 100).round();
      insights.add(
        'Top category over ${windowMonths}M: ${top.name} ($pct% of spend).',
      );
    }

    // Peak day of week.
    WeekdayAvgPoint? peakWeekday;
    for (final w in weekdayPattern) {
      if (w.averageSpendMinor > 0 &&
          (peakWeekday == null ||
              w.averageSpendMinor > peakWeekday.averageSpendMinor)) {
        peakWeekday = w;
      }
    }
    if (peakWeekday != null) {
      insights.add(
        'Heaviest spending day of the week is ${_weekdayNames[peakWeekday.weekday - 1]}.',
      );
    }

    // Highest spending month in window.
    MonthlyBucketPoint? peakMonth;
    for (final m in months) {
      if (m.combinedSpendFor(spendMode) > 0 &&
          (peakMonth == null ||
              m.combinedSpendFor(spendMode) >
                  peakMonth.combinedSpendFor(spendMode))) {
        peakMonth = m;
      }
    }
    if (peakMonth != null) {
      const mNames = [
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
      insights.add(
        'Peak month in window: ${mNames[peakMonth.month - 1]} ${peakMonth.year}.',
      );
    }

    if (winProjDisc > 0 || winProjBills > 0) {
      final pendingBills =
          upcomingScheduled.where((s) => s.isPending && s.isOutflow).length;
      if (pendingBills > 0) {
        insights.add(
          '$pendingBills upcoming scheduled bill${pendingBills == 1 ? '' : 's'} factored into your forecast.',
        );
      }
    }

    if (winForecastIncome > 0) {
      final savingsPct =
          (((winForecastIncome - winForecastSpend) / winForecastIncome) * 100)
              .round();
      insights.add(
        savingsPct >= 0
            ? 'Projected net savings rate across ${windowMonths}M is $savingsPct%.'
            : 'Projected spending exceeds income by ${savingsPct.abs()}% over this ${windowMonths}M window.',
      );
    }

    return List.unmodifiable(insights);
  }

  /// Builds the full Daily Report analytics & forecast model for a single
  /// calendar [date], plus a 7-day trailing context window ending on [date].
  ///
  /// Supports past days (100% actuals), today (actuals so far + unpaid bills
  /// due today), and future days (projected daily average/limit + scheduled
  /// bills, installments, and recurring income due on that day).
  static DailyReportData buildDailyReport({
    required DateTime date,
    required DateTime today,
    required String currencyCode,
    required int dailyLimitMinor,
    Map<String, int> dailyLimitHistory = const {},
    Map<int, int> weekdayBudgetCapsMinor = const {},
    Map<String, int> approvedDailyLimitsByDate = const {},
    Map<String, DailyBudgetDay> dailyBudgetDays = const {},
    required List<DailyRollupBucket> rollups,
    required List<DailyRollupBucket> baselineRollups,
    required List<LedgerAccount> accounts,
    List<AccountGroup> accountGroups = const [],
    required List<Merchant> merchants,
    required List<LedgerSchedule> schedules,
    required List<ScheduleOccurrence> occurrences,
    required List<ScheduleCadence> cadences,
    ReportSpendMode spendMode = ReportSpendMode.actual,
    ReportLedgerLens lens = ReportLedgerLens.combined,
    ReportProjectionBasis projectionBasis =
        ReportProjectionBasis.historicalDailyAvg,
  }) {
    final targetDate = dateOnly(date);
    final todayDate = dateOnly(today);
    final upperCcy = currencyCode.toUpperCase();
    final isCashFlow = lens == ReportLedgerLens.cashFlow;

    final targetIso = formatIsoDate(targetDate);
    final prevIso = formatIsoDate(addCalendarDays(targetDate, -1));
    final todayIso = formatIsoDate(todayDate);
    final last30Start = addCalendarDays(targetDate, -29);
    final last30StartIso = formatIsoDate(last30Start);

    final periodState = targetDate.isBefore(todayDate)
        ? ReportPeriodState.past
        : (targetDate.isAfter(todayDate)
            ? ReportPeriodState.future
            : ReportPeriodState.current);

    final accById = {for (final a in accounts) a.uuid: a};
    final groupById = {for (final g in accountGroups) g.uuid: g};
    final merchantById = {for (final m in merchants) m.uuid: m};

    final historicalDailyAvg = computeRollingDailyBaseline(
      buckets: baselineRollups,
      today: todayDate,
      currencyCode: upperCcy,
      lens: lens,
      accountsById: accById,
    );
    final projectionRate = projectionBasis == ReportProjectionBasis.dailyLimit
        ? dailyLimitMinor
        : (historicalDailyAvg > 0 ? historicalDailyAvg : dailyLimitMinor);

    // Compute same-weekday average over the trailing 28 days (excluding targetDate).
    final weekdayWindowStart = addCalendarDays(todayDate, -28);
    final weekdaySpendByDay = <String, int>{};
    for (final b in baselineRollups) {
      if (b.currencyCode.toUpperCase() != upperCcy) continue;
      if (b.date == targetIso) continue;
      final d = parseIsoDate(b.date);
      if (d == null ||
          d.isBefore(weekdayWindowStart) ||
          d.isAfter(todayDate) ||
          d.weekday != targetDate.weekday) {
        continue;
      }
      if (spendMode == ReportSpendMode.discretionary && b.excludedFromDaily) {
        continue;
      }
      final skipAsCredit = isCashFlow && _isLiabilityPayment(b, accById);
      if (b.expenseMinor != 0 && !skipAsCredit) {
        weekdaySpendByDay[b.date] =
            (weekdaySpendByDay[b.date] ?? 0) + b.expenseMinor;
      }
      if (isCashFlow &&
          b.debtPaymentMinor > 0 &&
          spendMode == ReportSpendMode.actual) {
        weekdaySpendByDay[b.date] =
            (weekdaySpendByDay[b.date] ?? 0) + b.debtPaymentMinor;
      }
    }
    var matchingWeekdays = 0;
    for (var cursor = weekdayWindowStart;
        !cursor.isAfter(todayDate);
        cursor = addCalendarDays(cursor, 1)) {
      if (cursor.weekday == targetDate.weekday &&
          formatIsoDate(cursor) != targetIso) {
        matchingWeekdays++;
      }
    }
    final sameWeekdayTotal = weekdaySpendByDay.values
        .fold<int>(0, (s, v) => s + (v > 0 ? v : 0));
    final sameWeekdayAvg = matchingWeekdays > 0 && sameWeekdayTotal > 0
        ? (sameWeekdayTotal / matchingWeekdays).round()
        : 0;

    // Project scheduled items across the 30-day window ending on targetDate.
    final contextScheduled = projectScheduledItemsInRange(
      range: DateRange(startDate: last30StartIso, endDate: targetIso),
      schedules: schedules,
      occurrences: occurrences,
      cadences: cadences,
      currencyCode: upperCcy,
      includeCardPayments: isCashFlow,
    );
    final dayScheduled = contextScheduled
        .where((s) => s.date == targetIso)
        .toList(growable: false);

    final schedBillsByDay = <String, int>{};
    final schedIncByDay = <String, int>{};
    for (final item in contextScheduled) {
      if (!item.isPending) continue;
      if (item.isOutflow ||
          (isCashFlow && item.kind == ScheduleKind.cardPayment)) {
        schedBillsByDay[item.date] =
            (schedBillsByDay[item.date] ?? 0) + item.amountMinor;
      } else if (item.isInflow) {
        schedIncByDay[item.date] =
            (schedIncByDay[item.date] ?? 0) + item.amountMinor;
      }
    }

    final actualDiscByDay = <String, int>{};
    final actualExclByDay = <String, int>{};
    final actualDebtByDay = <String, int>{};
    final actualIncByDay = <String, int>{};

    final catCurr = <String, int>{};
    final catCurrCount = <String, int>{};
    final catPrev = <String, int>{};
    final paySourceCurr = <String, int>{};
    final paySourceCount = <String, int>{};
    final debtByAcc = <String, int>{};
    final debtCountByAcc = <String, int>{};
    final merchantCurr = <String, int>{};
    final merchantCount = <String, int>{};

    var dayEntryCount = 0;
    var prevDaySpend = 0;
    var prevDayIncome = 0;

    for (final b in rollups) {
      if (b.currencyCode.toUpperCase() != upperCcy) continue;

      final skipAsCredit = isCashFlow && _isLiabilityPayment(b, accById);
      final incDelta = isCashFlow
          ? (b.incomeMinor - b.taxWithholdingMinor - b.statutoryMinor)
          : b.incomeMinor;

      if (b.date.compareTo(last30StartIso) >= 0 &&
          b.date.compareTo(targetIso) <= 0) {
        if (b.expenseMinor != 0 && !skipAsCredit) {
          if (b.excludedFromDaily) {
            actualExclByDay[b.date] =
                (actualExclByDay[b.date] ?? 0) + b.expenseMinor;
          } else {
            actualDiscByDay[b.date] =
                (actualDiscByDay[b.date] ?? 0) + b.expenseMinor;
          }
        }
        if (isCashFlow && b.debtPaymentMinor > 0) {
          actualDebtByDay[b.date] =
              (actualDebtByDay[b.date] ?? 0) + b.debtPaymentMinor;
        }
        if (incDelta != 0) {
          actualIncByDay[b.date] = (actualIncByDay[b.date] ?? 0) + incDelta;
        }
      }

      if (b.date == targetIso) {
        final includeInMode =
            spendMode == ReportSpendMode.actual || !b.excludedFromDaily;
        if (b.expenseMinor != 0 && !skipAsCredit && includeInMode) {
          dayEntryCount += b.entryCount;
          catCurr[b.accountUuid] =
              (catCurr[b.accountUuid] ?? 0) + b.expenseMinor;
          catCurrCount[b.accountUuid] =
              (catCurrCount[b.accountUuid] ?? 0) + b.entryCount;
          if (b.paymentAccountUuid != null &&
              b.paymentAccountUuid!.isNotEmpty) {
            paySourceCurr[b.paymentAccountUuid!] =
                (paySourceCurr[b.paymentAccountUuid!] ?? 0) + b.expenseMinor;
            paySourceCount[b.paymentAccountUuid!] =
                (paySourceCount[b.paymentAccountUuid!] ?? 0) + b.entryCount;
          }
          if (b.merchantUuid != null && b.merchantUuid!.isNotEmpty) {
            merchantCurr[b.merchantUuid!] =
                (merchantCurr[b.merchantUuid!] ?? 0) + b.expenseMinor;
            merchantCount[b.merchantUuid!] =
                (merchantCount[b.merchantUuid!] ?? 0) + b.entryCount;
          }
        }
        if (isCashFlow &&
            b.debtPaymentMinor > 0 &&
            spendMode == ReportSpendMode.actual) {
          final debtCatUuid = _debtPaymentCategoryUuidFor(
            b.accountUuid,
            accById,
            groupById,
          );
          dayEntryCount += b.entryCount;
          catCurr[debtCatUuid] =
              (catCurr[debtCatUuid] ?? 0) + b.debtPaymentMinor;
          catCurrCount[debtCatUuid] =
              (catCurrCount[debtCatUuid] ?? 0) + b.entryCount;
          debtByAcc[b.accountUuid] =
              (debtByAcc[b.accountUuid] ?? 0) + b.debtPaymentMinor;
          debtCountByAcc[b.accountUuid] =
              (debtCountByAcc[b.accountUuid] ?? 0) + b.entryCount;
          if (b.paymentAccountUuid != null &&
              b.paymentAccountUuid!.isNotEmpty) {
            paySourceCurr[b.paymentAccountUuid!] =
                (paySourceCurr[b.paymentAccountUuid!] ?? 0) +
                    b.debtPaymentMinor;
            paySourceCount[b.paymentAccountUuid!] =
                (paySourceCount[b.paymentAccountUuid!] ?? 0) + b.entryCount;
          }
        }
      } else if (b.date == prevIso) {
        final includeInMode =
            spendMode == ReportSpendMode.actual || !b.excludedFromDaily;
        if (b.expenseMinor != 0 && !skipAsCredit && includeInMode) {
          prevDaySpend += b.expenseMinor;
          catPrev[b.accountUuid] =
              (catPrev[b.accountUuid] ?? 0) + b.expenseMinor;
        }
        if (isCashFlow &&
            b.debtPaymentMinor > 0 &&
            spendMode == ReportSpendMode.actual) {
          final debtCatUuid = _debtPaymentCategoryUuidFor(
            b.accountUuid,
            accById,
            groupById,
          );
          prevDaySpend += b.debtPaymentMinor;
          catPrev[debtCatUuid] =
              (catPrev[debtCatUuid] ?? 0) + b.debtPaymentMinor;
        }
        if (incDelta != 0) {
          prevDayIncome += incDelta;
        }
      }
    }

    // Build 30-day daily activity series ending on targetDate (and 7-day context slice).
    final last30Days = <ReportDayPoint>[];
    for (var i = 0; i < 30; i++) {
      final d = addCalendarDays(last30Start, i);
      final iso = formatIsoDate(d);
      final isToday = iso == todayIso;
      final isFuture = d.isAfter(todayDate);

      final aDisc = (actualDiscByDay[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aExcl = (actualExclByDay[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aDebt = (actualDebtByDay[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final aInc = (actualIncByDay[iso] ?? 0).clamp(0, _kMaxSafeMinor);
      final pDisc = isFuture ? projectionRate : 0;
      final pBills = (isFuture || isToday) ? (schedBillsByDay[iso] ?? 0) : 0;
      final pInc = (isFuture || isToday) ? (schedIncByDay[iso] ?? 0) : 0;

      final snap = dailyBudgetDays[iso];
      last30Days.add(
        ReportDayPoint(
          date: d,
          isoDate: iso,
          actualDiscretionaryMinor: aDisc,
          actualExcludedMinor: aExcl,
          actualDebtPaymentsMinor: aDebt,
          actualIncomeMinor: aInc,
          projectedDiscretionaryMinor: pDisc,
          projectedBillsMinor: pBills,
          projectedIncomeMinor: pInc,
          snapshottedProjectedSpendMinor: snap?.projectedSpendMinor,
          snapshottedProjectedEndingCashMinor: snap?.projectedEndingCashMinor,
          isToday: isToday,
          isFuture: isFuture,
        ),
      );
    }

    final contextDays = last30Days.sublist(last30Days.length - 7);
    final targetPoint = last30Days.last;
    final categories = _buildCategorySlices(
      currentByAcc: catCurr,
      currentCountByAcc: catCurrCount,
      prevByAcc: catPrev,
      accById: accById,
    );
    final paymentSources = _buildPaymentSourceStats(
      amountByAcc: paySourceCurr,
      countByAcc: paySourceCount,
      accById: accById,
    );
    final debtPaymentsByAccount = _buildPaymentSourceStats(
      amountByAcc: debtByAcc,
      countByAcc: debtCountByAcc,
      accById: accById,
    );
    final topMerchants = _buildMerchantStats(
      amountByMerchant: merchantCurr,
      countByMerchant: merchantCount,
      merchantById: merchantById,
    );

    final targetRecord = dailyBudgetDays[targetIso];
    final effectiveDayLimit = targetRecord?.budgetMinor ??
        resolveDailyLimitForDate(
          isoDate: targetIso,
          currentLimitMinor: dailyLimitMinor,
          history: dailyLimitHistory,
          weekdayBudgetCapsMinor: weekdayBudgetCapsMinor,
          approvedDailyLimitsByDate: approvedDailyLimitsByDate,
        );
    final insights = _buildDailyInsights(
      periodState: periodState,
      targetDate: targetDate,
      spendMode: spendMode,
      dailyLimitMinor: effectiveDayLimit,
      historicalDailyAvg: historicalDailyAvg,
      sameWeekdayAvg: sameWeekdayAvg,
      actualDisc: targetPoint.actualDiscretionaryMinor,
      actualBills: targetPoint.actualExcludedMinor +
          targetPoint.actualDebtPaymentsMinor,
      projDisc: targetPoint.projectedDiscretionaryMinor,
      projBills: targetPoint.projectedBillsMinor,
      categories: categories,
      scheduledItems: dayScheduled,
    );

    return DailyReportData(
      date: targetDate,
      isoDate: targetIso,
      currencyCode: upperCcy,
      periodState: periodState,
      spendMode: spendMode,
      lens: lens,
      projectionBasis: projectionBasis,
      dailyLimitMinor: effectiveDayLimit,
      historicalDailyAvgMinor: historicalDailyAvg,
      projectionDailyRateMinor: projectionRate,
      sameWeekdayAvgMinor: sameWeekdayAvg,
      actualDiscretionaryMinor: targetPoint.actualDiscretionaryMinor,
      actualBillsMinor: targetPoint.actualExcludedMinor,
      actualDebtPaymentsMinor: targetPoint.actualDebtPaymentsMinor,
      actualIncomeMinor: targetPoint.actualIncomeMinor,
      entryCount: dayEntryCount,
      projectedDiscretionaryMinor: targetPoint.projectedDiscretionaryMinor,
      projectedBillsMinor: targetPoint.projectedBillsMinor,
      projectedIncomeMinor: targetPoint.projectedIncomeMinor,
      snapshottedProjectedSpendMinor: targetRecord?.projectedSpendMinor,
      snapshottedProjectedEndingCashMinor:
          targetRecord?.projectedEndingCashMinor,
      previousDaySpendMinor: prevDaySpend < 0 ? 0 : prevDaySpend,
      previousDayIncomeMinor: prevDayIncome < 0 ? 0 : prevDayIncome,
      contextDays: List.unmodifiable(contextDays),
      last30Days: List.unmodifiable(last30Days),
      categories: categories,
      paymentSources: paymentSources,
      debtPaymentsByAccount: debtPaymentsByAccount,
      topMerchants: topMerchants,
      scheduledItems: dayScheduled,
      insights: insights,
    );
  }

  static List<String> _buildDailyInsights({
    required ReportPeriodState periodState,
    required DateTime targetDate,
    required ReportSpendMode spendMode,
    required int dailyLimitMinor,
    required int historicalDailyAvg,
    required int sameWeekdayAvg,
    required int actualDisc,
    required int actualBills,
    required int projDisc,
    required int projBills,
    required List<ReportCategorySlice> categories,
    required List<ProjectedScheduleItem> scheduledItems,
  }) {
    final insights = <String>[];
    final combinedDisc = actualDisc + projDisc;
    final headlineTotal = spendMode == ReportSpendMode.discretionary
        ? combinedDisc
        : (combinedDisc + actualBills + projBills);

    if (periodState == ReportPeriodState.future) {
      final pendingOut = scheduledItems
          .where((s) => s.isPending && s.isOutflow)
          .length;
      if (pendingOut > 0) {
        insights.add(
          '$pendingOut scheduled bill${pendingOut == 1 ? '' : 's'} due on this date factored into the daily forecast.',
        );
      } else {
        insights.add(
          'No scheduled bills due on this date — forecast reflects your daily spending baseline.',
        );
      }
      if (sameWeekdayAvg > 0) {
        final wk = _weekdayNames[targetDate.weekday - 1];
        insights.add(
          'Past 4-week $wk spending pattern is tracked in your hero comparison above.',
        );
      }
      return List.unmodifiable(insights);
    }

    if (actualDisc == 0 && actualBills == 0) {
      insights.add(
        periodState == ReportPeriodState.current
            ? 'No expenses logged yet today — great start toward a no-spend day.'
            : 'No-spend day — zero expenses recorded on this date.',
      );
    } else if (dailyLimitMinor > 0) {
      if (combinedDisc <= dailyLimitMinor) {
        final pct = ((combinedDisc / dailyLimitMinor) * 100).round();
        insights.add(
          'Daily budget spend is on track at $pct% of your daily target.',
        );
      } else {
        final overPct =
            (((combinedDisc - dailyLimitMinor) / dailyLimitMinor) * 100)
                .round();
        insights.add(
          'Daily budget spend exceeded your daily limit by $overPct%.',
        );
      }
    }

    if (categories.isNotEmpty) {
      final top = categories.first;
      final pct = (top.shareFraction * 100).round();
      insights.add('Top category: ${top.name} ($pct% of the day).');
    }

    if (historicalDailyAvg > 0 && headlineTotal > 0) {
      final diffPct =
          (((headlineTotal - historicalDailyAvg) / historicalDailyAvg) * 100)
              .round();
      if (diffPct.abs() >= 10 && diffPct.abs() <= 999) {
        insights.add(
          diffPct > 0
              ? 'Spending is $diffPct% above your 30-day daily average.'
              : 'Spending is ${diffPct.abs()}% below your 30-day daily average.',
        );
      }
    }

    final pendingDue = scheduledItems
        .where((s) => s.isPending && s.isOutflow)
        .length;
    if (pendingDue > 0 && periodState == ReportPeriodState.current) {
      insights.add(
        '$pendingDue scheduled bill${pendingDue == 1 ? '' : 's'} still due today.',
      );
    }

    return List.unmodifiable(insights);
  }

  /// Builds a historical Daily Limit Adherence & Overspend report over
  /// [windowDays] ending on [endDate] (defaults to [today]), evaluating each
  /// day against the daily limit that was effective on that date via
  /// [dailyLimitHistory].
  static DailyLimitAdherenceReportData buildDailyLimitAdherenceReport({
    required DateTime today,
    DateTime? endDate,
    int windowDays = 30,
    required String currencyCode,
    required int currentDailyLimitMinor,
    Map<String, int> dailyLimitHistory = const {},
    Map<int, int> weekdayBudgetCapsMinor = const {},
    Map<String, int> approvedDailyLimitsByDate = const {},
    Map<String, DailyBudgetDay> dailyBudgetDays = const {},
    required List<DailyRollupBucket> rollups,
  }) {
    final safeWindow = windowDays < 1 ? 1 : windowDays;
    final end = dateOnly(endDate ?? today);
    final start = addCalendarDays(end, -(safeWindow - 1));
    final upperCcy = currencyCode.toUpperCase();

    final discByDay = <String, int>{};
    for (final b in rollups) {
      if (b.currencyCode.toUpperCase() != upperCcy) continue;
      if (!b.excludedFromDaily && b.expenseMinor != 0) {
        discByDay[b.date] = (discByDay[b.date] ?? 0) + b.expenseMinor;
      }
    }

    final days = <DailyLimitDayStatus>[];
    var totalSpent = 0;
    var totalBudget = 0;
    var totalOverspend = 0;
    var totalSaved = 0;
    var daysOnTrack = 0;
    var daysOverLimit = 0;
    var noSpendDays = 0;
    var longestStreak = 0;
    var runningStreak = 0;
    DailyLimitDayStatus? worstDay;

    for (var i = 0; i < safeWindow; i++) {
      final d = addCalendarDays(start, i);
      final iso = formatIsoDate(d);
      final rawSpent = discByDay[iso] ?? 0;
      final spent = rawSpent < 0 ? 0 : rawSpent;
      final dayRecord = dailyBudgetDays[iso];
      final limit = dayRecord?.budgetMinor ??
          resolveDailyLimitForDate(
            isoDate: iso,
            currentLimitMinor: currentDailyLimitMinor,
            history: dailyLimitHistory,
            weekdayBudgetCapsMinor: weekdayBudgetCapsMinor,
            approvedDailyLimitsByDate: approvedDailyLimitsByDate,
          );
      final status = DailyLimitDayStatus(
        date: d,
        isoDate: iso,
        spentMinor: spent,
        limitMinor: limit,
      );
      days.add(status);

      totalSpent += spent;
      totalBudget += limit;
      totalOverspend += status.overspendMinor;
      totalSaved += status.savedMinor;
      if (status.isNoSpend) noSpendDays++;

      if (status.isOverLimit) {
        daysOverLimit++;
        runningStreak = 0;
        if (worstDay == null ||
            status.overspendMinor > worstDay.overspendMinor) {
          worstDay = status;
        }
      } else {
        daysOnTrack++;
        runningStreak++;
        if (runningStreak > longestStreak) {
          longestStreak = runningStreak;
        }
      }
    }

    final mergedHistory = <String, int>{
      ...dailyLimitHistory,
      ...approvedDailyLimitsByDate,
      for (final entry in dailyBudgetDays.entries)
        if (entry.value.budgetMinor != null &&
            (entry.value.isExplicitOverride ||
                entry.value.budgetSource == DailyBudgetSource.migrated))
          entry.key: entry.value.budgetMinor!,
    };
    final sortedHistory = mergedHistory.entries.toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    final limitChanges = <DailyLimitChangeEntry>[
      for (final e in sortedHistory)
        DailyLimitChangeEntry(
          effectiveIsoDate: e.key,
          limitMinor: e.value,
          isInitialBaseline: e.key == '1970-01-01',
        ),
    ];

    return DailyLimitAdherenceReportData(
      startDate: start,
      endDate: end,
      windowDays: safeWindow,
      currencyCode: upperCcy,
      days: List.unmodifiable(days),
      limitChanges: List.unmodifiable(limitChanges),
      totalSpentMinor: totalSpent,
      totalBudgetMinor: totalBudget,
      totalOverspendMinor: totalOverspend,
      totalSavedMinor: totalSaved,
      daysOnTrack: daysOnTrack,
      daysOverLimit: daysOverLimit,
      noSpendDays: noSpendDays,
      longestOnTrackStreak: longestStreak,
      currentOnTrackStreak: runningStreak,
      worstOverspendDay: worstDay,
    );
  }

  static bool _isInterestOrFeeAccount(LedgerAccount? acc) {
    if (acc == null) return false;
    final lower = acc.name.toLowerCase();
    return lower.contains('interest') ||
        lower.contains('finance') ||
        lower.contains('bank fee') ||
        lower.contains('late fee') ||
        lower.contains('annual fee') ||
        lower.contains('service fee') ||
        lower.contains('charge');
  }

  /// Builds System 2: **Credit Cards, BNPL & Loans** activity report for
  /// `[startDate, endDate]` (inclusive ISO dates).
  static CreditActivityReportData buildCreditActivityReport({
    required String startDate,
    required String endDate,
    required String currencyCode,
    required List<DailyRollupBucket> rollups,
    required List<LedgerAccount> accounts,
    List<AccountBalance> balances = const [],
    List<Merchant> merchants = const [],
    bool groupByMonth = false,
  }) {
    final upperCcy = currencyCode.toUpperCase();
    final accById = {for (final a in accounts) a.uuid: a};
    final merchantById = {for (final m in merchants) m.uuid: m};
    final balanceById = {for (final b in balances) b.account.uuid: b};

    final chargedByAcc = <String, int>{};
    final repaidByAcc = <String, int>{};
    final feesByAcc = <String, int>{};
    final chargeCountByAcc = <String, int>{};
    final payCountByAcc = <String, int>{};

    final catCurr = <String, int>{};
    final catCount = <String, int>{};
    final merchantCurr = <String, int>{};
    final merchantCount = <String, int>{};

    final seriesCharged = <String, int>{};
    final seriesRepaid = <String, int>{};

    var totalCharged = 0;
    var totalRepaid = 0;
    var totalFees = 0;

    for (final b in rollups) {
      if (b.currencyCode.toUpperCase() != upperCcy) continue;
      if (b.date.compareTo(startDate) < 0 || b.date.compareTo(endDate) > 0) {
        continue;
      }
      final key =
          groupByMonth && b.date.length >= 7 ? b.date.substring(0, 7) : b.date;

      // Credit charges / swipes (expense paid using a liability account).
      if (b.expenseMinor != 0 && _isLiabilityPayment(b, accById)) {
        final liabUuid = b.paymentAccountUuid!;
        final expAcc = accById[b.accountUuid];
        totalCharged += b.expenseMinor;
        chargedByAcc[liabUuid] = (chargedByAcc[liabUuid] ?? 0) + b.expenseMinor;
        chargeCountByAcc[liabUuid] =
            (chargeCountByAcc[liabUuid] ?? 0) + b.entryCount;
        seriesCharged[key] = (seriesCharged[key] ?? 0) + b.expenseMinor;

        if (_isInterestOrFeeAccount(expAcc)) {
          totalFees += b.expenseMinor;
          feesByAcc[liabUuid] = (feesByAcc[liabUuid] ?? 0) + b.expenseMinor;
        }

        catCurr[b.accountUuid] = (catCurr[b.accountUuid] ?? 0) + b.expenseMinor;
        catCount[b.accountUuid] = (catCount[b.accountUuid] ?? 0) + b.entryCount;
        if (b.merchantUuid != null && b.merchantUuid!.isNotEmpty) {
          merchantCurr[b.merchantUuid!] =
              (merchantCurr[b.merchantUuid!] ?? 0) + b.expenseMinor;
          merchantCount[b.merchantUuid!] =
              (merchantCount[b.merchantUuid!] ?? 0) + b.entryCount;
        }
      }

      // Principal repayments from liquid assets toward liabilities.
      if (b.debtPaymentMinor > 0) {
        final liabUuid = b.accountUuid;
        totalRepaid += b.debtPaymentMinor;
        repaidByAcc[liabUuid] =
            (repaidByAcc[liabUuid] ?? 0) + b.debtPaymentMinor;
        payCountByAcc[liabUuid] =
            (payCountByAcc[liabUuid] ?? 0) + b.entryCount;
        seriesRepaid[key] = (seriesRepaid[key] ?? 0) + b.debtPaymentMinor;
      }
    }

    // Build per-account summaries across all active non-system liabilities + any
    // historical liability that had activity in this window.
    final liabilityIds = <String>{
      for (final a in accounts)
        if (!a.isSystem &&
            !a.archived &&
            a.nature == AccountNature.liability &&
            a.currencyCode.toUpperCase() == upperCcy)
          a.uuid,
      ...chargedByAcc.keys,
      ...repaidByAcc.keys,
    };

    var totalOwed = 0;
    var totalLimit = 0;
    var totalAvail = 0;
    final byAccount = <CreditAccountPeriodSummary>[];
    for (final id in liabilityIds) {
      final acc = accById[id];
      if (acc == null || acc.isSystem) continue;
      final bal = balanceById[id];
      final owed = bal?.balanceMinor ?? 0;
      final limit = acc.creditLimitMinor;
      final avail = bal?.availableCreditMinor;
      if (owed > 0) totalOwed += owed;
      if (limit != null && limit > 0) totalLimit += limit;
      if (avail != null && avail > 0) totalAvail += avail;

      byAccount.add(
        CreditAccountPeriodSummary(
          accountUuid: id,
          name: acc.name,
          colorHex: acc.colorHex,
          chargedMinor: chargedByAcc[id] ?? 0,
          repaidMinor: repaidByAcc[id] ?? 0,
          interestFeesMinor: feesByAcc[id] ?? 0,
          currentOwedMinor: owed,
          creditLimitMinor: limit,
          availableCreditMinor: avail,
          chargeCount: chargeCountByAcc[id] ?? 0,
          paymentCount: payCountByAcc[id] ?? 0,
        ),
      );
    }

    byAccount.sort((a, b) {
      final activityA = a.chargedMinor + a.repaidMinor + a.currentOwedMinor;
      final activityB = b.chargedMinor + b.repaidMinor + b.currentOwedMinor;
      return activityB.compareTo(activityA);
    });

    final categories = _buildCategorySlices(
      currentByAcc: catCurr,
      currentCountByAcc: catCount,
      prevByAcc: const {},
      accById: accById,
    );
    final topMerchants = _buildMerchantStats(
      amountByMerchant: merchantCurr,
      countByMerchant: merchantCount,
      merchantById: merchantById,
    );

    final allKeys = {...seriesCharged.keys, ...seriesRepaid.keys}.toList()
      ..sort();
    final series = <CreditPeriodPoint>[
      for (final key in allKeys)
        CreditPeriodPoint(
          label: key.length >= 10
              ? key.substring(5)
              : (key.length >= 7 ? key.substring(2) : key),
          isoKey: key,
          chargedMinor: seriesCharged[key] ?? 0,
          repaidMinor: seriesRepaid[key] ?? 0,
        ),
    ];

    final insights = <String>[];
    final netDelta = totalCharged - totalRepaid;
    if (totalCharged == 0 && totalRepaid == 0) {
      insights.add('No credit card, BNPL, or loan activity in this period.');
    } else if (netDelta < 0) {
      insights.add(
        'Net debt decreased — you paid back more than you charged in this period.',
      );
    } else if (netDelta > 0) {
      insights.add(
        'Net credit balance grew — charges exceeded repayments in this period.',
      );
    } else {
      insights.add('Charges and repayments balanced out exactly in this period.');
    }
    if (categories.isNotEmpty) {
      insights.add(
        'Top credit category: ${categories.first.name} (${(categories.first.shareFraction * 100).round()}% of charges).',
      );
    }
    if (totalFees > 0) {
      insights.add('Interest & finance charges were tracked inside this period.');
    }

    return CreditActivityReportData(
      startDate: startDate,
      endDate: endDate,
      currencyCode: upperCcy,
      totalChargedMinor: totalCharged,
      totalRepaidMinor: totalRepaid,
      totalInterestFeesMinor: totalFees,
      totalCurrentOwedMinor: totalOwed,
      totalCreditLimitMinor: totalLimit,
      totalAvailableCreditMinor: totalAvail,
      byAccount: List.unmodifiable(byAccount),
      categories: categories,
      topMerchants: topMerchants,
      series: List.unmodifiable(series),
      insights: List.unmodifiable(insights),
    );
  }
}
