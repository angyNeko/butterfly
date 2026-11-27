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

  /// Optional currency symbol recorded when settled (null on older records).
  final String? currency;

  /// Optional wallet/account where this payback was received.
  final String? accountId;

  Settlement({
    required this.settlementId,
    required this.personId,
    required this.amount,
    required this.date,
    required this.itemIds,
    this.currency,
    this.accountId,
  });

  Map<String, dynamic> toMap() => {
        'settlementId': settlementId,
        'personId': personId,
        'amount': amount,
        'date': date.toIso8601String(),
        'itemIds': itemIds,
        if (currency != null) 'currency': currency,
        if (accountId != null) 'accountId': accountId,
      };

  factory Settlement.fromMap(Map<String, dynamic> map) => Settlement(
        settlementId: map['settlementId'] as String,
        personId: map['personId'] as String,
        amount: (map['amount'] as num).toDouble(),
        date: DateTime.parse(map['date'] as String),
        itemIds: List<String>.from(map['itemIds'] as List? ?? const []),
        currency: map['currency'] as String?,
        accountId: map['accountId'] as String?,
      );
}
