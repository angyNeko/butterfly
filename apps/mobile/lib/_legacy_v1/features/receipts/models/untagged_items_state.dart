// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../core/utils/currency_totals.dart';
import 'item_model.dart';
import 'receipt_model.dart';

class UntaggedReceiptGroup {
  final String receiptId;
  final Receipt? receipt;
  final List<Item> items;

  const UntaggedReceiptGroup({
    required this.receiptId,
    required this.receipt,
    required this.items,
  });

  String get title => receipt?.store ?? 'Other Items';

  double get subtotal =>
      items.fold<double>(0.0, (sum, i) => sum + (i.itemPrice * i.itemQty));
}

class UntaggedItemsState {
  final List<UntaggedReceiptGroup> groups;
  final int totalCount;
  final CurrencyTotals totalAmount;

  const UntaggedItemsState({
    required this.groups,
    required this.totalCount,
    required this.totalAmount,
  });

  bool get isEmpty => totalCount == 0;
}
