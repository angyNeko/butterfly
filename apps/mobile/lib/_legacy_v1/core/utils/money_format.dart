// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:intl/intl.dart';

final NumberFormat _amountFormat = NumberFormat('#,##0.00');

/// Formats [amount] with thousand separators and clean negative sign placement
/// (e.g. `₱1,425.60` or `-₱50.00` instead of `₱-50.00`).
String formatMoney(double amount, String currency) {
  final normalized = amount.abs() < 0.005 ? 0.0 : amount;
  final formatted = _amountFormat.format(normalized.abs());
  return normalized < 0 ? '-$currency$formatted' : '$currency$formatted';
}
