// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:typed_data';

import '../models/receipt_model.dart';
import '../models/receipt_summary.dart';

class ReceiptDuplicateMatch {
  final Receipt existingReceipt;
  final ReceiptDuplicateReason reason;
  final double existingTotal;

  const ReceiptDuplicateMatch({
    required this.existingReceipt,
    required this.reason,
    required this.existingTotal,
  });
}

/// Utilities for detecting duplicate receipts by image fingerprint, receipt
/// number, or store + date + total amount.
class ReceiptDedupe {
  /// Computes a deterministic 128-bit fingerprint + byte length from [bytes].
  /// Two identical image files always produce the exact same string.
  static String fingerprintBytes(Uint8List bytes) {
    const mask = 0xFFFFFFFF;
    var h1 = 0x811C9DC5;
    var h2 = 0x9E3779B9;
    var h3 = 0x517CC1B7;
    var h4 = 0x27220A95;

    for (var i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      h1 = ((h1 ^ b) * 0x01000193) & mask;
      h2 = (((h2 << 5) | (h2 >>> 27)) ^ (b + i)) & mask;
      h3 = ((h3 + b + 1) * 0x45D9F3B) & mask;
      h4 = ((h4 ^ ((b << 8) | (i & 0xFF))) * 0x119DE1F3) & mask;
    }

    String hex8(int v) => v.toRadixString(16).padLeft(8, '0');
    return '${bytes.length}:${hex8(h1)}${hex8(h2)}${hex8(h3)}${hex8(h4)}';
  }

  /// Normalizes store names for comparison (case-insensitive, punctuation-free).
  static String normalizeStore(String store) {
    return store
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Normalizes printed receipt / OR / invoice numbers.
  static String? normalizeReceiptNumber(String? raw) {
    if (raw == null) return null;
    final cleaned = raw
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '')
        .trim();
    if (cleaned.length < 3) return null;
    return cleaned;
  }

  static bool isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool _storesMatch(String a, String b) {
    final na = normalizeStore(a);
    final nb = normalizeStore(b);
    if (na.isEmpty || nb.isEmpty) return false;
    return na == nb;
  }

  static bool _currenciesCompatible(String? a, String? b) {
    final ca = a?.trim() ?? '';
    final cb = b?.trim() ?? '';
    if (ca.isEmpty || cb.isEmpty) return true;
    return ca == cb;
  }

  /// Checks whether a newly parsed receipt matches an existing receipt either
  /// by printed receipt number or by (store + calendar day + total).
  static ReceiptDuplicateMatch? findContentDuplicate({
    required List<Receipt> existingReceipts,
    required Map<String, double> existingTotals,
    required String store,
    required DateTime date,
    required double total,
    String? currency,
    String? receiptNumber,
  }) {
    final normNumber = normalizeReceiptNumber(receiptNumber);

    for (final existing in existingReceipts) {
      final existingTotal = existingTotals[existing.receiptId] ?? 0.0;

      // 1. Exact receipt/invoice/OR number match (same store or within 1 day).
      final existingNumber = normalizeReceiptNumber(existing.receiptNumber);
      if (normNumber != null &&
          existingNumber != null &&
          normNumber == existingNumber) {
        final dayDiff = existing.date.difference(date).inDays.abs();
        if (_storesMatch(existing.store, store) || dayDiff <= 1) {
          return ReceiptDuplicateMatch(
            existingReceipt: existing,
            reason: ReceiptDuplicateReason.sameReceiptNumber,
            existingTotal: existingTotal,
          );
        }
      }

      // 2. Same store + same calendar day + same non-zero total.
      if (total > 0 &&
          existingTotal > 0 &&
          _storesMatch(existing.store, store) &&
          isSameCalendarDay(existing.date, date) &&
          _currenciesCompatible(existing.currency, currency) &&
          (existingTotal - total).abs() <= 0.01) {
        return ReceiptDuplicateMatch(
          existingReceipt: existing,
          reason: ReceiptDuplicateReason.sameStoreDateTotal,
          existingTotal: existingTotal,
        );
      }
    }

    return null;
  }

  /// Checks whether a manual receipt matches an existing receipt on the same
  /// store and calendar date.
  static Receipt? findManualDuplicate({
    required List<Receipt> existingReceipts,
    required String store,
    required DateTime date,
  }) {
    for (final existing in existingReceipts) {
      if (_storesMatch(existing.store, store) &&
          isSameCalendarDay(existing.date, date)) {
        return existing;
      }
    }
    return null;
  }
}
