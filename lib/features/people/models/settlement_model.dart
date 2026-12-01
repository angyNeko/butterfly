// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

/// A record that a person paid back their share of some items.
///
/// Settling never removes the person's tag from an item; it adds them to
/// `Item.settledPersonIds` and stores one of these as history. That keeps every
/// share (including "Me"'s) correct after money changes hands.
/// See docs/self-tagging-and-finance-tracker.md.
class Settlement {
  final String settlementId;
  final String personId;
  final double amount;
  final DateTime date;

  /// Items whose share was settled by this payment.
  final List<String> itemIds;

  /// Subset of [itemIds] where `Person.selfId` was marked settled (i.e. items on
  /// receipts paid by [personId] that you paid back). Empty for receipts you paid.
  final List<String> selfSettledItemIds;

  /// Optional currency symbol recorded when settled (null on older records).
  final String? currency;

  /// Optional wallet/account where this payback was received (if amount > 0)
  /// or sent from (if amount < 0).
  final String? accountId;

  /// Optional user note (e.g. "Nov 30 Payday" or "GCash ref 1234").
  final String? note;

  /// Optional batch identifier linking settlements collected together in one
  /// multi-person batch collection.
  final String? batchId;

  Settlement({
    required this.settlementId,
    required this.personId,
    required this.amount,
    required this.date,
    required this.itemIds,
    this.selfSettledItemIds = const [],
    this.currency,
    this.accountId,
    this.note,
    this.batchId,
  });

  /// True when you paid [personId] back (negative signed amount).
  bool get isYouPaidThem => amount < -0.005;

  /// True when both sides' debts cancelled out cleanly to zero.
  bool get isMutualOffset => amount.abs() < 0.005;

  Map<String, dynamic> toMap() => {
    'settlementId': settlementId,
    'personId': personId,
    'amount': amount,
    'date': date.toIso8601String(),
    'itemIds': itemIds,
    if (selfSettledItemIds.isNotEmpty) 'selfSettledItemIds': selfSettledItemIds,
    if (currency != null) 'currency': currency,
    if (accountId != null) 'accountId': accountId,
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
    if (batchId != null && batchId!.isNotEmpty) 'batchId': batchId,
  };

  factory Settlement.fromMap(Map<String, dynamic> map) => Settlement(
    settlementId: map['settlementId'] as String,
    personId: map['personId'] as String,
    amount: (map['amount'] as num).toDouble(),
    date: DateTime.tryParse(map['date']?.toString() ?? '') ?? DateTime.now(),
    itemIds: List<String>.from(map['itemIds'] as List? ?? const []),
    selfSettledItemIds: List<String>.from(
      map['selfSettledItemIds'] as List? ?? const [],
    ),
    currency: map['currency'] as String?,
    accountId: map['accountId'] as String?,
    note: map['note'] as String?,
    batchId: map['batchId'] as String?,
  );
}
