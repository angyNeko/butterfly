// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';

/// Shared currency, date, and visual formatting helpers for Compact UI views.
CurrencySpec resolveCurrencySpec(
  List<CurrencyRecord> currencies,
  String? code,
) =>
    CurrencyConverter.specForCode(code, currencies);

String formatMinor(
  int minor,
  CurrencySpec spec, {
  bool showSign = false,
}) =>
    Money(minor, spec.code).format(spec, showSign: showSign);

int? parseMinorInput(String raw, CurrencySpec spec) {
  final cleaned = raw.trim().replaceAll(',', '').replaceAll(spec.symbol, '');
  if (cleaned.isEmpty) return null;
  try {
    return Money.parse(cleaned, spec).minor;
  } catch (_) {
    return null;
  }
}

String editableMajor(int minor, CurrencySpec spec) {
  final scale = spec.minorUnitFactor;
  if (spec.decimalDigits == 0) return minor.toString();
  final major = minor / scale;
  return major.toStringAsFixed(spec.decimalDigits);
}

const List<String> monthNames = [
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

const List<String> shortMonthNames = [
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

String formatHumanDate(String iso) {
  final dt = parseIsoDate(iso);
  if (dt == null) return iso;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(target).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff == -1) return 'Tomorrow';
  return '${shortMonthNames[dt.month - 1]} ${dt.day}, ${dt.year}';
}

Future<String?> pickIsoDate(BuildContext context, String initialIso) async {
  final initial = parseIsoDate(initialIso) ?? DateTime.now();
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2020),
    lastDate: DateTime(2040),
  );
  if (picked == null) return null;
  return formatIsoDate(picked);
}

IconData entryKindIcon(EntryKind kind) => switch (kind) {
      EntryKind.expense => Icons.shopping_bag_rounded,
      EntryKind.receipt => Icons.receipt_long_rounded,
      EntryKind.income => Icons.payments_rounded,
      EntryKind.transfer => Icons.swap_horiz_rounded,
      EntryKind.bill => Icons.event_repeat_rounded,
      EntryKind.payment => Icons.handshake_rounded,
      EntryKind.refund => Icons.replay_rounded,
      EntryKind.opening => Icons.flag_rounded,
      EntryKind.adjustment => Icons.balance_rounded,
    };

Color entryKindColor(EntryKind kind) => switch (kind) {
      EntryKind.expense => const Color(0xFFEF4444),
      EntryKind.receipt => const Color(0xFFF97316),
      EntryKind.income => const Color(0xFF10B981),
      EntryKind.transfer => const Color(0xFF3B82F6),
      EntryKind.bill => const Color(0xFF6366F1),
      EntryKind.payment => const Color(0xFF8B5CF6),
      EntryKind.refund => const Color(0xFF06B6D4),
      EntryKind.opening => const Color(0xFF64748B),
      EntryKind.adjustment => const Color(0xFFF59E0B),
    };

String entryKindLabel(EntryKind kind) => switch (kind) {
      EntryKind.expense => 'Expense',
      EntryKind.receipt => 'Receipt',
      EntryKind.income => 'Income',
      EntryKind.transfer => 'Transfer',
      EntryKind.bill => 'Bill',
      EntryKind.payment => 'Payment',
      EntryKind.refund => 'Refund',
      EntryKind.opening => 'Starting',
      EntryKind.adjustment => 'Reconcile',
    };

IconData entryDisplayIcon(
  EntryWithDetails details,
  Map<String, LedgerAccount> accountsById,
) =>
    details.isDebtPayment(accountsById)
        ? Icons.credit_score_rounded
        : entryKindIcon(details.entry.kind);

Color entryDisplayColor(
  EntryWithDetails details,
  Map<String, LedgerAccount> accountsById,
) =>
    details.isDebtPayment(accountsById)
        ? ReportLensColors.cardAndLoanPayments
        : entryKindColor(details.entry.kind);

String entryDisplayLabel(
  EntryWithDetails details,
  Map<String, LedgerAccount> accountsById,
) =>
    details.isDebtPayment(accountsById)
        ? 'Debt Payment'
        : entryKindLabel(details.entry.kind);

String scheduleKindLabel(ScheduleKind kind) => switch (kind) {
      ScheduleKind.bill => 'Bill',
      ScheduleKind.installment => 'Installment / Loan',
      ScheduleKind.cardPayment => 'Card Payment',
      ScheduleKind.income => 'Income',
    };

Color scheduleKindColor(ScheduleKind kind) => switch (kind) {
      ScheduleKind.bill => const Color(0xFF6366F1),
      ScheduleKind.installment => const Color(0xFFF59E0B),
      ScheduleKind.cardPayment => const Color(0xFF0EA5E9),
      ScheduleKind.income => const Color(0xFF10B981),
    };
