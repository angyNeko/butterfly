// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'item_model.dart';
import 'receipt_model.dart';

class ReceiptSummary {
  final Receipt receipt;
  final double total;
  final int itemCount;
  final int untaggedCount;

  const ReceiptSummary({
    required this.receipt,
    required this.total,
    required this.itemCount,
    required this.untaggedCount,
  });

  int get taggedCount => itemCount - untaggedCount;

  bool get isFullyTagged => itemCount > 0 && untaggedCount == 0;
}

enum ReceiptDuplicateReason { sameImage, sameReceiptNumber, sameStoreDateTotal }

class PendingScannedReceipt {
  final String sourceImagePath;
  final String imageHash;
  final String store;
  final DateTime date;
  final String? currency;
  final String? categoryId;
  final String? receiptNumber;
  final List<Item> items;

  const PendingScannedReceipt({
    required this.sourceImagePath,
    required this.imageHash,
    required this.store,
    required this.date,
    this.currency,
    this.categoryId,
    this.receiptNumber,
    required this.items,
  });

  double get total =>
      items.fold<double>(0.0, (sum, i) => sum + i.itemPrice * i.itemQty);
}

class ReceiptScanOutcome {
  final Receipt receipt;
  final String? parseNote;
  final Receipt? duplicateOf;
  final ReceiptDuplicateReason? duplicateReason;
  final double? existingDuplicateTotal;
  final PendingScannedReceipt? pendingScan;

  const ReceiptScanOutcome({
    required this.receipt,
    this.parseNote,
    this.duplicateOf,
    this.duplicateReason,
    this.existingDuplicateTotal,
    this.pendingScan,
  });

  bool get isDuplicate => duplicateOf != null && duplicateReason != null;
}
