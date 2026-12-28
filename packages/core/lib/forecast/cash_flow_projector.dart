// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import '../models/ledger_models.dart';
import '../models/enums.dart';
import '../models/forecast_models.dart';
import '../models/masterdata_models.dart';
import '../models/payslip_models.dart';
import '../payslips/payslip_calculator.dart';
import '../utils/schedule_template.dart';

/// Pure, side-effect-free Dart cash-flow projection & break-even engine.
///
/// Recalculates synchronously in integer minor units whenever scenario sliders,
/// weekday toggles, What-If items, or ledger snapshots change.
abstract final class CashFlowProjector {
  static const List<String> _shortMonths = [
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

  /// Computes a full multi-month cash-flow forecast from [input].
  static ForecastResult project(ForecastInputSnapshot input) {
    final scenario = input.scenario;
    final today = DateTime(
      input.asOfDate.year,
      input.asOfDate.month,
      input.asOfDate.day,
    );
    final horizonCount = ForecastHorizon.fromMonths(scenario.horizonMonths).months;
    final horizonEnd = DateTime(today.year, today.month + horizonCount, 0);

    final openingCashMinor =
        scenario.openingCashOverrideMinor ?? input.ledgerLiquidCashMinor;
    final isOpeningOverridden = scenario.openingCashOverrideMinor != null;

    final profile = input.payrollProfile;
    final fallbackProfileNet =
        profile != null ? _estimateProfileNetMinor(profile) : 0;
    final effectiveNetPayPerCutoff = scenario.netPayPerCutoffOverrideMinor ??
        input.latestCompletedPayslipNetMinor ??
        fallbackProfileNet;
    final isNetPayOverridden = scenario.netPayPerCutoffOverrideMinor != null;

    final effectiveBaseSalaryMonthly = scenario.baseSalaryMonthlyMinor ??
        (profile != null
            ? profile.basicPayPerCutoffMinor * 2
            : effectiveNetPayPerCutoff * 2);

    final firstPaydayDay =
        (scenario.firstPaydayDay ?? profile?.firstPaydayDay ?? 10).clamp(1, 31);
    final secondPaydayDay =
        (scenario.secondPaydayDay ?? profile?.secondPaydayDay ?? 25)
            .clamp(1, 31);
    final receivedPaydays = <DateTime>[
      for (final iso in input.receivedPaydayDates)
        if (parseIsoDate(iso) case final dt?)
          DateTime(dt.year, dt.month, dt.day),
    ];

    final cadenceByUuid = <String, ScheduleCadence>{
      for (final c in input.cadences) c.uuid: c,
    };

    // Index unpaid occurrences by scheduleUuid for loans & manual/one-time bills,
    // and paid occurrences for variable-amount rolling-average estimation.
    final unpaidBySchedule = <String, List<ScheduleOccurrence>>{};
    final paidBySchedule = <String, List<ScheduleOccurrence>>{};
    for (final occ in input.occurrences) {
      if (occ.status == ScheduleOccurrenceStatus.unpaid &&
          occ.linkedEntryUuid == null) {
        unpaidBySchedule.putIfAbsent(occ.scheduleUuid, () => []).add(occ);
      } else if (occ.isPaid && occ.amountMinor > 0) {
        paidBySchedule.putIfAbsent(occ.scheduleUuid, () => []).add(occ);
      }
    }

    // Identify the final unpaid occurrence UUID per active installment schedule
    // across ALL unpaid occurrences (so loans ending past the horizon are not
    // falsely flagged inside the horizon).
    final finalInstallmentOccUuid = <String, String>{};
    for (final sched in input.activeSchedules) {
      if (!sched.active || sched.kind != ScheduleKind.installment) continue;
      final list = unpaidBySchedule[sched.uuid];
      if (list == null || list.isEmpty) continue;
      list.sort((a, b) {
        final cmp = a.dueDate.compareTo(b.dueDate);
        return cmp != 0 ? cmp : a.sequence.compareTo(b.sequence);
      });
      finalInstallmentOccUuid[sched.uuid] = list.last.uuid;
    }

    // Track remaining cycles per static bill schedule across the horizon.
    final staticBillCursor = <String, ({DateTime anchor, int? remainingCycles})>{};
    for (final sched in input.activeSchedules) {
      if (!sched.active || sched.kind != ScheduleKind.bill) continue;
      if (sched.timingMode != ScheduleTimingMode.staticTiming) continue;
      final anchor = parseIsoDate(sched.nextRunDate);
      if (anchor == null) continue;
      staticBillCursor[sched.uuid] = (
        anchor: anchor,
        remainingCycles: sched.remainingCycles,
      );
    }

    // Group active What-If adjustments by YYYY-MM strictly after today through horizonEnd.
    final whatIfByMonth = <String, List<ProjectionAdjustment>>{};
    for (final adj in input.adjustments) {
      if (!adj.enabled) continue;
      final dt = parseIsoDate(adj.targetDate);
      if (dt == null) continue;
      if (!dt.isAfter(today) || dt.isAfter(horizonEnd)) continue;
      final key = _monthKey(dt.year, dt.month);
      whatIfByMonth.putIfAbsent(key, () => []).add(adj);
    }

    final dailyRunRateMinor = input.runRate.dailyRunRateMinor;
    final historicalWeekdayAveragesMinor = Map<int, int>.unmodifiable({
      for (var d = DateTime.monday; d <= DateTime.sunday; d++)
        d: math.max(0, input.runRate.weekdayAverageMinor[d] ?? 0),
    });
    final effectiveWeekdayRatesMinor = Map<int, int>.unmodifiable({
      for (var d = DateTime.monday; d <= DateTime.sunday; d++)
        d: scenario.weekdayCapsMinor != null
            ? math.max(0, scenario.weekdayCapsMinor![d] ?? 0)
            : historicalWeekdayAveragesMinor[d]!,
    });
    final weekdaySampleCounts = Map<int, int>.unmodifiable({
      for (var d = DateTime.monday; d <= DateTime.sunday; d++)
        d: math.max(0, input.runRate.sampleCountsByWeekday[d] ?? 0),
    });

    // Sanitize explicit per-day future overrides (strictly > today and within
    // horizon) so `today` is never double-counted and values are non-negative.
    final appliedOverrides = <String, int>{};
    for (final entry in input.dailyBudgetOverridesMinor.entries) {
      final dt = parseIsoDate(entry.key);
      if (dt == null || !dt.isAfter(today) || dt.isAfter(horizonEnd)) continue;
      appliedOverrides[formatIsoDate(dt)] = math.max(0, entry.value);
    }
    final unmodifiableOverrides = Map<String, int>.unmodifiable(appliedOverrides);

    var runningActiveCash = openingCashMinor;
    var runningFixedOnlyCash = openingCashMinor;

    final rawBuckets = <MonthlyForecastBucket>[];
    final cumDays = <int>[];
    final cumHighDays = <int>[];
    final cumLowDays = <int>[];
    final cumWeekdayCounts = <Map<int, int>>[];
    final cumUnlockedDays = <int>[];
    final cumUnlockedHighDays = <int>[];
    final cumUnlockedLowDays = <int>[];
    final cumUnlockedWeekdayCounts = <Map<int, int>>[];
    final cumLockedVariableSpend = <int>[];
    var totalCumDays = 0;
    var totalCumHighDays = 0;
    var totalCumLowDays = 0;
    var totalCumUnlockedDays = 0;
    var totalCumUnlockedHighDays = 0;
    var totalCumUnlockedLowDays = 0;
    var totalCumLockedVariableSpend = 0;
    final runningCumWeekdays = <int, int>{
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
    };
    final runningCumUnlockedWeekdays = <int, int>{
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
    };

    for (var idx = 0; idx < horizonCount; idx++) {
      final monthDate = DateTime(today.year, today.month + idx, 1);
      final year = monthDate.year;
      final month = monthDate.month;
      final key = _monthKey(year, month);
      final shortMonth = _shortMonths[month - 1];
      final label = '$shortMonth $year';
      final isFirst = idx == 0;
      final monthLastDay = DateTime(year, month + 1, 0);
      final daysInCalendarMonth = monthLastDay.day;

      final windowStart =
          isFirst ? addCalendarDays(today, 1) : monthDate;
      final windowEnd = monthLastDay;

      var totalDays = 0;
      var highDays = 0;
      var unlockedDays = 0;
      var unlockedHighDays = 0;
      var lockedVariableSpendMinor = 0;
      final weekdayCounts = <int, int>{
        for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
      };
      final unlockedWeekdayCounts = <int, int>{
        for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) wd: 0,
      };
      if (!windowStart.isAfter(windowEnd)) {
        var d = windowStart;
        while (!d.isAfter(windowEnd)) {
          totalDays++;
          weekdayCounts[d.weekday] = (weekdayCounts[d.weekday] ?? 0) + 1;
          final isHigh = scenario.highSpendWeekdays.contains(d.weekday);
          if (isHigh) {
            highDays++;
          }
          final iso = formatIsoDate(d);
          final overrideMinor = unmodifiableOverrides[iso];
          if (overrideMinor != null) {
            lockedVariableSpendMinor += overrideMinor;
          } else {
            unlockedDays++;
            unlockedWeekdayCounts[d.weekday] =
                (unlockedWeekdayCounts[d.weekday] ?? 0) + 1;
            if (isHigh) {
              unlockedHighDays++;
            }
          }
          d = addCalendarDays(d, 1);
        }
      }
      final lowDays = totalDays - highDays;
      final unlockedLowDays = unlockedDays - unlockedHighDays;
      totalCumDays += totalDays;
      totalCumHighDays += highDays;
      totalCumLowDays += lowDays;
      totalCumUnlockedDays += unlockedDays;
      totalCumUnlockedHighDays += unlockedHighDays;
      totalCumUnlockedLowDays += unlockedLowDays;
      totalCumLockedVariableSpend += lockedVariableSpendMinor;
      for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
        runningCumWeekdays[wd] =
            (runningCumWeekdays[wd] ?? 0) + (weekdayCounts[wd] ?? 0);
        runningCumUnlockedWeekdays[wd] =
            (runningCumUnlockedWeekdays[wd] ?? 0) +
                (unlockedWeekdayCounts[wd] ?? 0);
      }
      cumDays.add(totalCumDays);
      cumHighDays.add(totalCumHighDays);
      cumLowDays.add(totalCumLowDays);
      cumWeekdayCounts.add(Map<int, int>.unmodifiable(runningCumWeekdays));
      cumUnlockedDays.add(totalCumUnlockedDays);
      cumUnlockedHighDays.add(totalCumUnlockedHighDays);
      cumUnlockedLowDays.add(totalCumUnlockedLowDays);
      cumUnlockedWeekdayCounts
          .add(Map<int, int>.unmodifiable(runningCumUnlockedWeekdays));
      cumLockedVariableSpend.add(totalCumLockedVariableSpend);

      final items = <ForecastLineItem>[];

      // 1. Regular semi-monthly paydays strictly after today.
      var regularIncomeMinor = 0;
      if (effectiveNetPayPerCutoff > 0) {
        final paydayDates = <DateTime>{
          clampCalendarDate(year, month, firstPaydayDay),
          clampCalendarDate(year, month, secondPaydayDay),
        }.toList()
          ..sort();

        for (final pd in paydayDates) {
          final alreadyReceivedEarly = isFirst &&
              receivedPaydays.any((r) {
                final daysEarly = pd.difference(r).inDays;
                return daysEarly >= 0 && daysEarly <= 5;
              });
          if (pd.isAfter(today) &&
              !pd.isAfter(windowEnd) &&
              !alreadyReceivedEarly) {
            regularIncomeMinor += effectiveNetPayPerCutoff;
            items.add(
              ForecastLineItem(
                date: formatIsoDate(pd),
                title: profile?.employerName.isNotEmpty == true
                    ? '${profile!.employerName} Payday'
                    : 'Expected Payday',
                amountMinor: effectiveNetPayPerCutoff,
                kind: ForecastLineItemKind.income,
                sourceCurrencyCode: input.currencySpec.code,
                originalAmountMinor: effectiveNetPayPerCutoff,
              ),
            );
          }
        }
      }

      // 2. Fixed Recurring Bills (kind == 'bill', active == true).
      var fixedBillsMinor = 0;
      for (final sched in input.activeSchedules) {
        if (!sched.active || sched.kind != ScheduleKind.bill) continue;
        final tmpl = ScheduleTemplate.fromJsonString(sched.templateJson);
        if (sched.timingMode == ScheduleTimingMode.staticTiming) {
          final cadence = sched.cadenceUuid != null
              ? cadenceByUuid[sched.cadenceUuid!]
              : null;
          final state = staticBillCursor[sched.uuid];
          if (cadence == null || state == null) continue;
          if (state.remainingCycles != null && state.remainingCycles! <= 0) {
            continue;
          }

          final dates = projectScheduleOccurrencesInMonth(
            anchor: state.anchor,
            targetYear: year,
            targetMonth: month,
            cadence: cadence,
            remainingCycles: state.remainingCycles,
          );
          if (dates.isNotEmpty) {
            // Advance anchor past the last emitted date in this month for next iteration.
            final lastDt = dates.last;
            final nextIso =
                advanceScheduleNextRunDate(formatIsoDate(lastDt), cadence);
            final nextAnchor = parseIsoDate(nextIso);
            final usedCycles = dates.length;
            final nextRemaining = state.remainingCycles != null
                ? math.max(0, state.remainingCycles! - usedCycles)
                : null;
            if (nextAnchor != null) {
              staticBillCursor[sched.uuid] = (
                anchor: nextAnchor,
                remainingCycles: nextRemaining,
              );
            }
          }

          final resolved = resolveProjectedScheduleAmount(
            template: tmpl,
            occurrences: paidBySchedule[sched.uuid] ?? const [],
          );
          if (resolved.amountMinor <= 0) continue;

          for (final dt in dates) {
            if (!dt.isAfter(today) || dt.isAfter(windowEnd)) continue;
            final converted = ForecastResult.convertToTargetMinor(
              sourceMinor: resolved.amountMinor,
              sourceCurrencyCode: tmpl.currencyCode,
              targetSpec: input.currencySpec,
              currencies: input.currencies,
              fxRates: input.fxRates,
            );
            fixedBillsMinor += converted;
            items.add(
              ForecastLineItem(
                date: formatIsoDate(dt),
                title: sched.name,
                amountMinor: converted,
                kind: ForecastLineItemKind.fixedBill,
                sourceCurrencyCode: tmpl.currencyCode,
                originalAmountMinor: tmpl.amountMinor,
                scheduleUuid: sched.uuid,
              ),
            );
          }
        } else {
          // Manual or one-time bill occurrences.
          final occs = unpaidBySchedule[sched.uuid] ?? const [];
          for (final occ in occs) {
            final dt = parseIsoDate(occ.dueDate);
            if (dt == null) continue;
            if (dt.year != year || dt.month != month) continue;
            if (!dt.isAfter(today) || dt.isAfter(windowEnd)) continue;
            final converted = ForecastResult.convertToTargetMinor(
              sourceMinor: occ.amountMinor,
              sourceCurrencyCode: occ.currencyCode,
              targetSpec: input.currencySpec,
              currencies: input.currencies,
              fxRates: input.fxRates,
            );
            fixedBillsMinor += converted;
            items.add(
              ForecastLineItem(
                date: occ.dueDate,
                title: sched.name,
                amountMinor: converted,
                kind: ForecastLineItemKind.fixedBill,
                sourceCurrencyCode: occ.currencyCode,
                originalAmountMinor: occ.amountMinor,
                scheduleUuid: sched.uuid,
                occurrenceUuid: occ.uuid,
                subtitle: occ.memo,
              ),
            );
          }
        }
      }

      // 3. Loans & Installments (kind == 'installment', active == true).
      // Recurring `ScheduleKind.cardPayment` schedules are intentionally
      // excluded here: future credit-card discretionary swipes are already
      // captured by `variableSpendMinor`, while existing posted card balances
      // as of `today` are projected once below via `existingCardBalancesDue`.
      var loansInstallmentsMinor = 0;
      for (final sched in input.activeSchedules) {
        if (!sched.active || sched.kind != ScheduleKind.installment) continue;
        final occs = unpaidBySchedule[sched.uuid] ?? const [];
        for (final occ in occs) {
          final dt = parseIsoDate(occ.dueDate);
          if (dt == null) continue;
          if (dt.year != year || dt.month != month) continue;
          if (!dt.isAfter(today) || dt.isAfter(windowEnd)) continue;
          final converted = ForecastResult.convertToTargetMinor(
            sourceMinor: occ.amountMinor,
            sourceCurrencyCode: occ.currencyCode,
            targetSpec: input.currencySpec,
            currencies: input.currencies,
            fxRates: input.fxRates,
          );
          loansInstallmentsMinor += converted;
          items.add(
            ForecastLineItem(
              date: occ.dueDate,
              title: sched.name,
              amountMinor: converted,
              kind: ForecastLineItemKind.loanInstallment,
              sourceCurrencyCode: occ.currencyCode,
              originalAmountMinor: occ.amountMinor,
              isFinalLoanPayment: finalInstallmentOccUuid[sched.uuid] == occ.uuid,
              scheduleUuid: sched.uuid,
              occurrenceUuid: occ.uuid,
              subtitle: occ.memo ?? 'Installment #${occ.sequence}',
            ),
          );
        }
      }

      // 3b. Existing Unpaid Revolving Credit Card Balances (one-off as of today).
      // Due dates on or before `today` are placed in Month 0 so unpaid
      // statement balances due today/overdue are still reflected in cash flow.
      var cardBalancesDueMinor = 0;
      for (final due in input.existingCardBalancesDue) {
        if (due.amountMinor <= 0) continue;
        final dt = parseIsoDate(due.dueDate);
        if (dt == null || dt.isAfter(horizonEnd)) continue;
        final fallsInThisMonth = isFirst
            ? (!dt.isAfter(windowEnd))
            : (dt.year == year && dt.month == month && dt.isAfter(today));
        if (!fallsInThisMonth) continue;
        final converted = ForecastResult.convertToTargetMinor(
          sourceMinor: due.amountMinor,
          sourceCurrencyCode: due.currencyCode,
          targetSpec: input.currencySpec,
          currencies: input.currencies,
          fxRates: input.fxRates,
        );
        cardBalancesDueMinor += converted;
        items.add(
          ForecastLineItem(
            date: due.dueDate,
            title: due.accountName,
            amountMinor: converted,
            kind: ForecastLineItemKind.cardBalanceDue,
            sourceCurrencyCode: due.currencyCode,
            originalAmountMinor: due.amountMinor,
            accountUuid: due.accountUuid,
            subtitle: due.subtitle ?? 'Card balance due',
          ),
        );
      }

      // 4. What-If Adjustments.
      var whatIfInflowsMinor = 0;
      var whatIfOutflowsMinor = 0;
      for (final adj in (whatIfByMonth[key] ?? const <ProjectionAdjustment>[])) {
        final resolved = adj.resolvedAmountMinor(effectiveBaseSalaryMonthly);
        if (adj.direction == AdjustmentDirection.inflow) {
          whatIfInflowsMinor += resolved;
          items.add(
            ForecastLineItem(
              date: adj.targetDate,
              title: adj.title,
              amountMinor: resolved,
              kind: ForecastLineItemKind.whatIfInflow,
              sourceCurrencyCode: input.currencySpec.code,
              originalAmountMinor: resolved,
              adjustmentUuid: adj.uuid,
              subtitle: adj.notes,
            ),
          );
        } else {
          whatIfOutflowsMinor += resolved;
          items.add(
            ForecastLineItem(
              date: adj.targetDate,
              title: adj.title,
              amountMinor: resolved,
              kind: ForecastLineItemKind.whatIfOutflow,
              sourceCurrencyCode: input.currencySpec.code,
              originalAmountMinor: resolved,
              adjustmentUuid: adj.uuid,
              subtitle: adj.notes,
            ),
          );
        }
      }

      // 5. Variable Spend for this month: locked per-day overrides + unlocked
      //    days priced by the selected scenario mode.
      final int unlockedVariableSpendMinor = switch (scenario.variableMode) {
        VariableSpendMode.historicalPace => dailyRunRateMinor * unlockedDays,
        VariableSpendMode.flatDaily => scenario.flatDailyCapMinor * unlockedDays,
        VariableSpendMode.weekdaySplit =>
          (unlockedHighDays * scenario.highDayCapMinor) +
              (unlockedLowDays * scenario.lowDayCapMinor),
        VariableSpendMode.flatMonthly => unlockedDays == 0
            ? 0
            : (isFirst
                ? (daysInCalendarMonth > 0
                    ? (scenario.flatMonthlyCapMinor *
                            unlockedDays /
                            daysInCalendarMonth)
                        .round()
                    : 0)
                : (totalDays > 0
                    ? (scenario.flatMonthlyCapMinor * unlockedDays / totalDays)
                        .round()
                    : 0)),
        VariableSpendMode.dayByDay => _sumWeekdaySpend(
            unlockedWeekdayCounts,
            effectiveWeekdayRatesMinor,
          ),
      };
      final variableSpendMinor =
          lockedVariableSpendMinor + unlockedVariableSpendMinor;

      final totalInflows = regularIncomeMinor + whatIfInflowsMinor;
      final fixedOutflows = fixedBillsMinor +
          loansInstallmentsMinor +
          cardBalancesDueMinor +
          whatIfOutflowsMinor;

      final monthStartingCash = runningActiveCash;
      runningFixedOnlyCash += totalInflows - fixedOutflows;
      runningActiveCash += totalInflows - fixedOutflows - variableSpendMinor;

      items.sort((a, b) => a.date.compareTo(b.date));

      rawBuckets.add(
        MonthlyForecastBucket(
          year: year,
          month: month,
          monthKey: key,
          label: label,
          shortLabel: shortMonth,
          isPartialFirstMonth: isFirst,
          totalDays: totalDays,
          highDays: highDays,
          lowDays: lowDays,
          unlockedDays: unlockedDays,
          unlockedHighDays: unlockedHighDays,
          unlockedLowDays: unlockedLowDays,
          weekdayCounts: Map<int, int>.unmodifiable(weekdayCounts),
          unlockedWeekdayCounts:
              Map<int, int>.unmodifiable(unlockedWeekdayCounts),
          lockedVariableSpendMinor: lockedVariableSpendMinor,
          regularIncomeMinor: regularIncomeMinor,
          whatIfInflowsMinor: whatIfInflowsMinor,
          fixedBillsMinor: fixedBillsMinor,
          loansInstallmentsMinor: loansInstallmentsMinor,
          cardBalancesDueMinor: cardBalancesDueMinor,
          whatIfOutflowsMinor: whatIfOutflowsMinor,
          variableSpendMinor: variableSpendMinor,
          startingCashMinor: monthStartingCash,
          endingCashMinor: runningActiveCash,
          fixedOnlyEndingCashMinor: runningFixedOnlyCash,
          breakEvenEndingCashMinor: runningFixedOnlyCash,
          lineItems: items,
        ),
      );
    }

    // 6. Auto Break-Even Solver (solves unlocked days after deducting locked
    //    per-day override commitments).
    final breakEven = _solveBreakEven(
      scenario: scenario,
      buckets: rawBuckets,
      cumDays: cumUnlockedDays,
      cumHighDays: cumUnlockedHighDays,
      cumLowDays: cumUnlockedLowDays,
      cumWeekdayCounts: cumUnlockedWeekdayCounts,
      cumLockedVariableSpend: cumLockedVariableSpend,
      effectiveWeekdayRatesMinor: effectiveWeekdayRatesMinor,
    );

    final finalBuckets = <MonthlyForecastBucket>[];
    for (var i = 0; i < rawBuckets.length; i++) {
      final b = rawBuckets[i];
      final int breakEvenUnlockedCum;
      if (!breakEven.isFeasible) {
        breakEvenUnlockedCum = 0;
      } else if (breakEven.isWeekdaySplitHighCap) {
        breakEvenUnlockedCum = (breakEven.dailyCapMinor * cumUnlockedHighDays[i]) +
            ((breakEven.lowDayCapMinor ?? 0) * cumUnlockedLowDays[i]);
      } else if (breakEven.isDayByDayScaled &&
          breakEven.scaledWeekdayCapsMinor != null) {
        breakEvenUnlockedCum = _sumWeekdaySpend(
          cumUnlockedWeekdayCounts[i],
          breakEven.scaledWeekdayCapsMinor!,
        );
      } else {
        breakEvenUnlockedCum = breakEven.dailyCapMinor * cumUnlockedDays[i];
      }
      finalBuckets.add(
        b.copyWith(
          breakEvenEndingCashMinor: b.fixedOnlyEndingCashMinor -
              cumLockedVariableSpend[i] -
              breakEvenUnlockedCum,
        ),
      );
    }

    var trough = finalBuckets.first;
    for (final b in finalBuckets) {
      if (b.endingCashMinor < trough.endingCashMinor) {
        trough = b;
      }
    }

    return ForecastResult(
      openingCashMinor: openingCashMinor,
      isOpeningCashOverridden: isOpeningOverridden,
      effectiveNetPayPerCutoffMinor: effectiveNetPayPerCutoff,
      isNetPayOverridden: isNetPayOverridden,
      effectiveBaseSalaryMonthlyMinor: effectiveBaseSalaryMonthly,
      dailyRunRateMinor: dailyRunRateMinor,
      runRateElapsedDays: input.runRate.elapsedDays,
      effectiveWeekdayRatesMinor: effectiveWeekdayRatesMinor,
      historicalWeekdayAveragesMinor: historicalWeekdayAveragesMinor,
      weekdaySampleCounts: weekdaySampleCounts,
      dailyBudgetOverridesMinor: unmodifiableOverrides,
      buckets: finalBuckets,
      troughBucket: trough,
      horizonEndingCashMinor: finalBuckets.last.endingCashMinor,
      breakEven: breakEven,
      currencySpec: input.currencySpec,
      asOfDate: today,
    );
  }

  static BreakEvenSolution _solveBreakEven({
    required ProjectionScenario scenario,
    required List<MonthlyForecastBucket> buckets,
    required List<int> cumDays,
    required List<int> cumHighDays,
    required List<int> cumLowDays,
    required List<Map<int, int>> cumWeekdayCounts,
    required List<int> cumLockedVariableSpend,
    required Map<int, int> effectiveWeekdayRatesMinor,
  }) {
    if (scenario.variableMode == VariableSpendMode.dayByDay) {
      return _solveDayByDayBreakEven(
        buckets: buckets,
        cumDays: cumDays,
        cumWeekdayCounts: cumWeekdayCounts,
        cumLockedVariableSpend: cumLockedVariableSpend,
        effectiveWeekdayRatesMinor: effectiveWeekdayRatesMinor,
      );
    }

    if (scenario.variableMode == VariableSpendMode.weekdaySplit) {
      final lowCap = scenario.lowDayCapMinor;
      int? minHighCap;
      String? bottleneckKey;
      for (var i = 0; i < buckets.length; i++) {
        final fixedAfterLocked =
            buckets[i].fixedOnlyEndingCashMinor - cumLockedVariableSpend[i];
        final avail = fixedAfterLocked - (lowCap * cumLowDays[i]);
        if (avail < 0) {
          return BreakEvenSolution(
            isFeasible: false,
            dailyCapMinor: 0,
            isWeekdaySplitHighCap: true,
            lowDayCapMinor: lowCap,
            bottleneckMonthKey: buckets[i].monthKey,
          );
        }
        if (cumHighDays[i] > 0) {
          final cap = avail ~/ cumHighDays[i];
          if (minHighCap == null || cap < minHighCap) {
            minHighCap = cap;
            bottleneckKey = buckets[i].monthKey;
          }
        }
      }
      return BreakEvenSolution(
        isFeasible: true,
        dailyCapMinor: minHighCap ?? 0,
        isWeekdaySplitHighCap: true,
        lowDayCapMinor: lowCap,
        bottleneckMonthKey: bottleneckKey,
      );
    }

    int? minDailyCap;
    String? bottleneckKey;
    for (var i = 0; i < buckets.length; i++) {
      final fixedEnd =
          buckets[i].fixedOnlyEndingCashMinor - cumLockedVariableSpend[i];
      if (fixedEnd < 0) {
        return BreakEvenSolution(
          isFeasible: false,
          dailyCapMinor: 0,
          isWeekdaySplitHighCap: false,
          bottleneckMonthKey: buckets[i].monthKey,
        );
      }
      if (cumDays[i] > 0) {
        final cap = fixedEnd ~/ cumDays[i];
        if (minDailyCap == null || cap < minDailyCap) {
          minDailyCap = cap;
          bottleneckKey = buckets[i].monthKey;
        }
      }
    }
    return BreakEvenSolution(
      isFeasible: true,
      dailyCapMinor: minDailyCap ?? 0,
      isWeekdaySplitHighCap: false,
      bottleneckMonthKey: bottleneckKey,
    );
  }

  static BreakEvenSolution _solveDayByDayBreakEven({
    required List<MonthlyForecastBucket> buckets,
    required List<int> cumDays,
    required List<Map<int, int>> cumWeekdayCounts,
    required List<int> cumLockedVariableSpend,
    required Map<int, int> effectiveWeekdayRatesMinor,
  }) {
    const zeroCaps = <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0, 7: 0};

    double? minK;
    String? bottleneckKey;
    int? fallbackFlatCap;
    String? fallbackBottleneckKey;
    var hasAnyUnlockedDay = false;

    for (var i = 0; i < buckets.length; i++) {
      final fixedEnd =
          buckets[i].fixedOnlyEndingCashMinor - cumLockedVariableSpend[i];
      if (fixedEnd < 0) {
        return BreakEvenSolution(
          isFeasible: false,
          dailyCapMinor: 0,
          isDayByDayScaled: true,
          dayByDayScaleFactor: 0.0,
          scaledWeekdayCapsMinor: zeroCaps,
          bottleneckMonthKey: buckets[i].monthKey,
        );
      }
      if (cumDays[i] > 0) {
        hasAnyUnlockedDay = true;
        final flatCap = fixedEnd ~/ cumDays[i];
        if (fallbackFlatCap == null || flatCap < fallbackFlatCap) {
          fallbackFlatCap = flatCap;
          fallbackBottleneckKey = buckets[i].monthKey;
        }
      }
      final baseCumSpend = _sumWeekdaySpend(
        cumWeekdayCounts[i],
        effectiveWeekdayRatesMinor,
      );
      if (baseCumSpend > 0) {
        final k = fixedEnd / baseCumSpend;
        if (minK == null || k < minK) {
          minK = k;
          bottleneckKey = buckets[i].monthKey;
        }
      }
    }

    // Guard when every future day in the horizon is explicitly locked (0
    // unlocked days left to scale) and all checkpoints remain >= 0.
    if (!hasAnyUnlockedDay) {
      return const BreakEvenSolution(
        isFeasible: true,
        dailyCapMinor: 0,
        isDayByDayScaled: true,
        dayByDayScaleFactor: 0.0,
        scaledWeekdayCapsMinor: zeroCaps,
      );
    }

    // Degenerate case: all 7 weekday rates (or all occurring weekdays) are 0.
    // Fall back to a uniform daily cap so the KPI card still reports safe headroom.
    if (minK == null) {
      final cap = fallbackFlatCap ?? 0;
      return BreakEvenSolution(
        isFeasible: true,
        dailyCapMinor: cap,
        isDayByDayScaled: true,
        dayByDayScaleFactor: null,
        scaledWeekdayCapsMinor: Map<int, int>.unmodifiable({
          for (var d = DateTime.monday; d <= DateTime.sunday; d++) d: cap,
        }),
        bottleneckMonthKey: fallbackBottleneckKey,
      );
    }

    bool fits(double k) {
      final scaled = _scaleWeekdayRates(effectiveWeekdayRatesMinor, k);
      for (var i = 0; i < buckets.length; i++) {
        final fixedEnd =
            buckets[i].fixedOnlyEndingCashMinor - cumLockedVariableSpend[i];
        if (_sumWeekdaySpend(cumWeekdayCounts[i], scaled) > fixedEnd) {
          return false;
        }
      }
      return true;
    }

    var resolvedK = minK;
    if (!fits(resolvedK)) {
      var lo = 0.0;
      var hi = resolvedK;
      for (var iter = 0; iter < 48; iter++) {
        final mid = (lo + hi) * 0.5;
        if (fits(mid)) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      resolvedK = lo;
    }

    final scaledCaps = _scaleWeekdayRates(effectiveWeekdayRatesMinor, resolvedK);
    var weeklyTotal = 0;
    for (var d = DateTime.monday; d <= DateTime.sunday; d++) {
      weeklyTotal += scaledCaps[d] ?? 0;
    }

    return BreakEvenSolution(
      isFeasible: true,
      dailyCapMinor: (weeklyTotal / 7).round(),
      isDayByDayScaled: true,
      dayByDayScaleFactor: resolvedK,
      scaledWeekdayCapsMinor: Map<int, int>.unmodifiable(scaledCaps),
      bottleneckMonthKey: bottleneckKey,
    );
  }

  static Map<int, int> _scaleWeekdayRates(
    Map<int, int> rates,
    double scaleFactor,
  ) {
    final k = scaleFactor < 0 ? 0.0 : scaleFactor;
    return <int, int>{
      for (var d = DateTime.monday; d <= DateTime.sunday; d++)
        d: ((rates[d] ?? 0) * k).round(),
    };
  }

  static int _sumWeekdaySpend(
    Map<int, int> weekdayCounts,
    Map<int, int> weekdayRates,
  ) {
    var total = 0;
    for (var d = DateTime.monday; d <= DateTime.sunday; d++) {
      total += (weekdayCounts[d] ?? 0) * (weekdayRates[d] ?? 0);
    }
    return total;
  }

  static int _estimateProfileNetMinor(PayrollProfile profile) {
    var earningsPerCutoff = profile.basicPayPerCutoffMinor;
    for (final allowance in profile.allowances) {
      if (allowance.schedule == PayrollCutoffSchedule.everyCutoff) {
        earningsPerCutoff += allowance.amountMinor;
      } else if (allowance.schedule == PayrollCutoffSchedule.firstCutoffOnly ||
          allowance.schedule == PayrollCutoffSchedule.secondCutoffOnly) {
        earningsPerCutoff += (allowance.amountMinor / 2).round();
      }
    }
    var deductionsPerCutoff = profile.standardWithholdingTaxMinor;
    final monthlyStatutory = profile.autoCalcPhStatutory
        ? PhStatutoryCalculator.calculateMonthly(profile.monthlyBasicPayMinor)
            .totalMinor
        : (profile.customStatutoryMinor ?? 0);
    deductionsPerCutoff += (monthlyStatutory / 2).round();
    final net = earningsPerCutoff - deductionsPerCutoff;
    return net < 0 ? 0 : net;
  }

  static String _monthKey(int year, int month) =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
}
