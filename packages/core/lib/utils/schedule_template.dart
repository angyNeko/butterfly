// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';

/// Structured payload stored inside `schedules.template_json`.
///
/// Kept backward-compatible with `_parseScheduleTemplate` in `DriftLedgerQueries`
/// (`amountMinor` / `currencyCode`) while carrying optional posting defaults
/// for one-tap "Post / Pay Due".
class ScheduleTemplate {
  final int amountMinor;
  final String currencyCode;
  final String? expenseOrIncomeAccountUuid;
  final String? paymentOrDepositAccountUuid;

  /// Optional linked Loan / BNPL / Credit Card liability account UUID for
  /// `ScheduleKind.installment` schedules.
  final String? liabilityAccountUuid;

  /// Optional default Interest / Finance Charges expense account UUID for
  /// installment settlements with interest or fees.
  final String? interestExpenseAccountUuid;

  /// Optional original posted entry UUID when converted from an existing
  /// credit-card or BNPL purchase.
  final String? sourceEntryUuid;

  /// Optional ISO `YYYY-MM-DD` date of [sourceEntryUuid] so statement cycle
  /// calculations know whether the converted purchase closed on an earlier
  /// statement or posted in the current cycle.
  final String? sourceEntryDate;

  final List<String> tagUuids;
  final String? memo;

  /// When `true`, the bill amount varies per occurrence (e.g. weekly laundry,
  /// utilities) and [amountMinor] is treated as an optional estimate (may be 0).
  final bool isVariableAmount;

  /// When `true` alongside [isVariableAmount], future projected occurrences
  /// automatically estimate their amount from the rolling average of recent
  /// paid occurrences (falling back to [amountMinor] when no history exists).
  final bool useRollingAverage;

  const ScheduleTemplate({
    required this.amountMinor,
    this.currencyCode = 'PHP',
    this.expenseOrIncomeAccountUuid,
    this.paymentOrDepositAccountUuid,
    this.liabilityAccountUuid,
    this.interestExpenseAccountUuid,
    this.sourceEntryUuid,
    this.sourceEntryDate,
    this.tagUuids = const [],
    this.memo,
    this.isVariableAmount = false,
    this.useRollingAverage = false,
  });

  factory ScheduleTemplate.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final rawAmt = decoded['amountMinor'] ?? decoded['amount_minor'] ?? 0;
        final amount = rawAmt is num ? rawAmt.round() : 0;
        final ccy =
            (decoded['currencyCode'] ?? decoded['currency_code'] ?? 'PHP')
                .toString()
                .toUpperCase();
        final rawTags = decoded['tagUuids'] ?? decoded['tag_uuids'];
        final tags = rawTags is List
            ? rawTags.map((e) => e.toString()).toList(growable: false)
            : const <String>[];
        final isVar = (decoded['isVariableAmount'] ??
                decoded['is_variable_amount']) ==
            true;
        final useAvg = (decoded['useRollingAverage'] ??
                decoded['use_rolling_average']) ==
            true;
        return ScheduleTemplate(
          amountMinor: amount,
          currencyCode: ccy,
          expenseOrIncomeAccountUuid:
              (decoded['expenseOrIncomeAccountUuid'] ??
                      decoded['targetAccountUuid'])
                  ?.toString(),
          paymentOrDepositAccountUuid:
              (decoded['paymentOrDepositAccountUuid'] ??
                      decoded['paymentAccountUuid'])
                  ?.toString(),
          liabilityAccountUuid: (decoded['liabilityAccountUuid'] ??
                  decoded['liability_account_uuid'])
              ?.toString(),
          interestExpenseAccountUuid: (decoded['interestExpenseAccountUuid'] ??
                  decoded['interest_expense_account_uuid'])
              ?.toString(),
          sourceEntryUuid: (decoded['sourceEntryUuid'] ??
                  decoded['source_entry_uuid'])
              ?.toString(),
          sourceEntryDate: (decoded['sourceEntryDate'] ??
                  decoded['source_entry_date'])
              ?.toString(),
          tagUuids: tags,
          memo: decoded['memo']?.toString(),
          isVariableAmount: isVar,
          useRollingAverage: useAvg,
        );
      }
    } catch (_) {}
    return const ScheduleTemplate(amountMinor: 0);
  }

  String toJsonString() => jsonEncode({
        'amountMinor': amountMinor,
        'currencyCode': currencyCode.toUpperCase(),
        if (expenseOrIncomeAccountUuid != null)
          'expenseOrIncomeAccountUuid': expenseOrIncomeAccountUuid,
        if (paymentOrDepositAccountUuid != null)
          'paymentOrDepositAccountUuid': paymentOrDepositAccountUuid,
        if (liabilityAccountUuid != null)
          'liabilityAccountUuid': liabilityAccountUuid,
        if (interestExpenseAccountUuid != null)
          'interestExpenseAccountUuid': interestExpenseAccountUuid,
        if (sourceEntryUuid != null) 'sourceEntryUuid': sourceEntryUuid,
        if (sourceEntryDate != null) 'sourceEntryDate': sourceEntryDate,
        if (tagUuids.isNotEmpty) 'tagUuids': tagUuids,
        if (memo != null && memo!.trim().isNotEmpty) 'memo': memo!.trim(),
        if (isVariableAmount) 'isVariableAmount': true,
        if (isVariableAmount && useRollingAverage) 'useRollingAverage': true,
      });
}

/// Rolling-average estimate derived from recent paid occurrences of a variable
/// recurring schedule.
class RollingAverageEstimate {
  final int averageMinor;
  final int sampleCount;

  const RollingAverageEstimate({
    required this.averageMinor,
    required this.sampleCount,
  });
}

/// Computes the rounded mean of up to [maxSamples] most recent paid
/// occurrences with a positive amount, or returns `null` if none exist.
RollingAverageEstimate? computeRollingAverageMinor(
  Iterable<ScheduleOccurrence> occurrences, {
  int maxSamples = 6,
}) {
  final paid = occurrences
      .where((o) => o.isPaid && o.amountMinor > 0)
      .toList(growable: false);
  if (paid.isEmpty) return null;
  paid.sort((a, b) {
    final dateA = a.paidDate ?? a.dueDate;
    final dateB = b.paidDate ?? b.dueDate;
    return dateB.compareTo(dateA);
  });
  final takeCount = paid.length < maxSamples ? paid.length : maxSamples;
  var sum = 0;
  for (var i = 0; i < takeCount; i++) {
    sum += paid[i].amountMinor;
  }
  return RollingAverageEstimate(
    averageMinor: (sum / takeCount).round(),
    sampleCount: takeCount,
  );
}

/// Resolves the projected minor-unit amount for a static recurring schedule,
/// using the rolling average of recent paid occurrences when
/// `template.isVariableAmount && template.useRollingAverage` is enabled.
({int amountMinor, int? rollingAverageSampleCount})
    resolveProjectedScheduleAmount({
  required ScheduleTemplate template,
  Iterable<ScheduleOccurrence> occurrences = const [],
  int maxSamples = 6,
}) {
  if (template.isVariableAmount && template.useRollingAverage) {
    final avg = computeRollingAverageMinor(
      occurrences,
      maxSamples: maxSamples,
    );
    if (avg != null) {
      return (
        amountMinor: avg.averageMinor,
        rollingAverageSampleCount: avg.sampleCount,
      );
    }
  }
  return (
    amountMinor: template.amountMinor,
    rollingAverageSampleCount: null,
  );
}

/// Formats a [DateTime] as calendar ISO `YYYY-MM-DD`.
String formatIsoDate(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Parses calendar ISO `YYYY-MM-DD` into a local [DateTime], or `null`.
DateTime? parseIsoDate(String iso) {
  final parts = iso.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// Returns today's calendar date as `YYYY-MM-DD`.
String todayIsoDate() => formatIsoDate(DateTime.now());

/// Clamps [day] to the last valid calendar day of `(year, month)`.
DateTime clampCalendarDate(int year, int month, int day) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day.clamp(1, lastDay));
}

/// Advances [currentIsoDate] by one occurrence according to [cadence].
String advanceScheduleNextRunDate(
  String currentIsoDate,
  ScheduleCadence cadence,
) {
  final current = parseIsoDate(currentIsoDate) ?? DateTime.now();
  final step = cadence.intervalCount < 1 ? 1 : cadence.intervalCount;

  if (cadence.intervalUnit == CadenceIntervalUnit.month &&
      cadence.dayOfMonthSpec != null &&
      cadence.dayOfMonthSpec!.trim().isNotEmpty) {
    final days = cadence.dayOfMonthSpec!
        .split(',')
        .map((s) => int.tryParse(s.trim()))
        .whereType<int>()
        .where((d) => d >= 1 && d <= 31)
        .toSet()
        .toList()
      ..sort();
    if (days.isNotEmpty) {
      for (final d in days) {
        final candidate = clampCalendarDate(current.year, current.month, d);
        if (candidate.isAfter(current)) {
          return formatIsoDate(candidate);
        }
      }
      final nextMonth = DateTime(current.year, current.month + step, 1);
      return formatIsoDate(
        clampCalendarDate(nextMonth.year, nextMonth.month, days.first),
      );
    }
  }

  final next = switch (cadence.intervalUnit) {
    CadenceIntervalUnit.day => addCalendarDays(current, step),
    CadenceIntervalUnit.week => addCalendarDays(current, 7 * step),
    CadenceIntervalUnit.month =>
      clampCalendarDate(current.year, current.month + step, current.day),
    CadenceIntervalUnit.year =>
      clampCalendarDate(current.year + step, current.month, current.day),
  };
  return formatIsoDate(next);
}

/// Adds [deltaDays] calendar days at local midnight without DST 23h/25h drift.
DateTime addCalendarDays(DateTime dt, int deltaDays) =>
    DateTime(dt.year, dt.month, dt.day + deltaDays);

/// Projects all schedule occurrences falling in `(targetYear, targetMonth)`.
List<DateTime> projectScheduleOccurrencesInMonth({
  required DateTime anchor,
  required int targetYear,
  required int targetMonth,
  required ScheduleCadence cadence,
  int? remainingCycles,
}) {
  final monthStart = DateTime(targetYear, targetMonth, 1);
  final monthEnd = DateTime(targetYear, targetMonth + 1, 0);
  if (anchor.isAfter(monthEnd)) return const [];

  final results = <DateTime>[];
  var cursor = anchor;
  var cyclesLeft = remainingCycles;
  var guard = 0;

  while (!cursor.isAfter(monthEnd) && guard < 120) {
    guard++;
    if (cyclesLeft != null && cyclesLeft <= 0) break;
    if (!cursor.isBefore(monthStart) && !cursor.isAfter(monthEnd)) {
      results.add(cursor);
    }
    if (cyclesLeft != null) cyclesLeft--;
    final nextIso = advanceScheduleNextRunDate(formatIsoDate(cursor), cadence);
    final next = parseIsoDate(nextIso);
    if (next == null || !next.isAfter(cursor)) break;
    cursor = next;
  }
  return results;
}

/// Quick-generate frequency presets for manual child due lines (e.g. BillEase).
enum ManualSchedulePattern {
  onceMonthly('1x a month'),
  twiceMonthly('2x a month'),
  biweekly('Every 2 weeks'),
  weekly('Every week');

  final String label;
  const ManualSchedulePattern(this.label);
}

/// Returns `true` if [isoDate] (`YYYY-MM-DD`) falls on Saturday or Sunday.
bool isWeekendIso(String isoDate) {
  final dt = parseIsoDate(isoDate);
  if (dt == null) return false;
  return dt.weekday == DateTime.saturday || dt.weekday == DateTime.sunday;
}

/// If [isoDate] falls on Saturday or Sunday, returns the following Monday;
/// otherwise returns [isoDate] unchanged.
String shiftWeekendToMonday(String isoDate) {
  final dt = parseIsoDate(isoDate);
  if (dt == null) return isoDate;
  if (dt.weekday == DateTime.saturday) {
    return formatIsoDate(addCalendarDays(dt, 2));
  }
  if (dt.weekday == DateTime.sunday) {
    return formatIsoDate(addCalendarDays(dt, 1));
  }
  return isoDate;
}

/// Generates [count] due dates starting from [startDate] (`YYYY-MM-DD`) using
/// [pattern], optionally shifting weekend due dates to the next Monday without
/// drifting subsequent anchor dates.
List<String> generateManualDueDates({
  required String startDate,
  required ManualSchedulePattern pattern,
  required int count,
  bool dodgeWeekends = false,
  int secondDayOfMonth = 30,
}) {
  if (count <= 0) return const [];
  final start = parseIsoDate(startDate) ?? DateTime.now();
  final safeCount = count.clamp(1, 120);
  final rawDates = <DateTime>[];

  switch (pattern) {
    case ManualSchedulePattern.onceMonthly:
      for (var i = 0; i < safeCount; i++) {
        rawDates.add(
          clampCalendarDate(start.year, start.month + i, start.day),
        );
      }
    case ManualSchedulePattern.twiceMonthly:
      final d1 = start.day.clamp(1, 31);
      final d2 = secondDayOfMonth.clamp(1, 31);
      final days = {d1, d2}.toList()..sort();
      var monthOffset = 0;
      while (rawDates.length < safeCount && monthOffset < 120) {
        final targetMonth = DateTime(start.year, start.month + monthOffset, 1);
        for (final day in days) {
          if (rawDates.length >= safeCount) break;
          final candidate =
              clampCalendarDate(targetMonth.year, targetMonth.month, day);
          if (!candidate.isBefore(start)) {
            rawDates.add(candidate);
          }
        }
        monthOffset++;
      }
    case ManualSchedulePattern.biweekly:
      for (var i = 0; i < safeCount; i++) {
        rawDates.add(addCalendarDays(start, 14 * i));
      }
    case ManualSchedulePattern.weekly:
      for (var i = 0; i < safeCount; i++) {
        rawDates.add(addCalendarDays(start, 7 * i));
      }
  }

  return rawDates.map((dt) {
    final iso = formatIsoDate(dt);
    return dodgeWeekends ? shiftWeekendToMonday(iso) : iso;
  }).toList(growable: false);
}

