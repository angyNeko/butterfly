// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../people/models/person_model.dart';

class Receipt {
  String receiptId;
  String name;
  String store;
  DateTime date;
  String? rawOcrText;
  String? receiptImg;
  String? currency;

  /// Optional default category for items on this receipt.
  String? categoryId;

  /// Optional wallet/account used to pay this receipt (applies when paid by self).
  String? accountId;

  /// Person who fronted the payment for this receipt (defaults to [Person.selfId]).
  String paidByPersonId;

  /// SHA-256 hex digest of the receipt image bytes for exact duplicate detection.
  String? imageHash;

  /// Optional printed receipt/invoice/OR/order number for duplicate detection.
  String? receiptNumber;

  Receipt({
    required this.receiptId,
    required this.name,
    required this.store,
    required this.date,
    this.rawOcrText,
    this.receiptImg,
    this.currency,
    this.categoryId,
    this.accountId,
    String? paidByPersonId,
    this.imageHash,
    this.receiptNumber,
  }) : paidByPersonId =
           (paidByPersonId != null && paidByPersonId.trim().isNotEmpty)
           ? paidByPersonId.trim()
           : Person.selfId;

  bool get isPaidBySelf => paidByPersonId == Person.selfId;

  Map<String, dynamic> toMap() {
    return {
      'receiptId': receiptId,
      'name': name,
      'store': store,
      'date': date.toIso8601String(),
      'rawOcrText': rawOcrText,
      'receiptImg': receiptImg,
      'currency': currency,
      if (categoryId != null) 'categoryId': categoryId,
      if (accountId != null) 'accountId': accountId,
      if (!isPaidBySelf) 'paidByPersonId': paidByPersonId,
      if (imageHash != null) 'imageHash': imageHash,
      if (receiptNumber != null) 'receiptNumber': receiptNumber,
    };
  }

  factory Receipt.fromMap(Map<String, dynamic> map) {
    return Receipt(
      receiptId: map['receiptId'] as String,
      name: map['name'] as String,
      store: map['store'] as String,
      date: DateTime.parse(map['date'] as String),
      rawOcrText: map['rawOcrText'] as String?,
      receiptImg: map['receiptImg'] as String?,
      currency: map['currency'] as String?,
      categoryId: map['categoryId'] as String?,
      accountId: map['accountId'] as String?,
      paidByPersonId: map['paidByPersonId'] as String?,
      imageHash: map['imageHash'] as String?,
      receiptNumber: map['receiptNumber'] as String?,
    );
  }
}
