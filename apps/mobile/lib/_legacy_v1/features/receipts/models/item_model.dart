// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

class Item {
  late String itemId;
  late String receiptId;

  late String itemName;
  late double itemPrice;
  late int itemQty;

  late String splitType;
  late List<String> assignedPersonIds;

  /// People (a subset of [assignedPersonIds]) who have already paid back their
  /// share of this item. They stay assigned so everyone's share is unchanged.
  late List<String> settledPersonIds;

  /// What a bundle / set meal contains, as printed under it on the receipt
  /// (e.g. ["MC PLAIN RICE", "MC PEPSI GL"]). Shown as a smaller second line.
  late List<String> components;

  /// Optional per-item category override (falls back to its Receipt's category).
  String? categoryId;

  Item({
    required this.itemId,
    required this.receiptId,
    required this.itemName,
    required this.itemPrice,
    required this.itemQty,
    required this.splitType,
    this.assignedPersonIds = const [],
    List<String>? settledPersonIds,
    List<String>? components,
    this.categoryId,
  }) : settledPersonIds = settledPersonIds ?? [],
       components = components ?? [];

  /// Components as one line, or null when the item has none.
  String? get componentsLabel =>
      components.isEmpty ? null : components.join(' · ');

  /// One assignee's share of this item.
  double get sharePerPerson => assignedPersonIds.isEmpty
      ? 0.0
      : (itemPrice * itemQty) / assignedPersonIds.length;

  /// Whether [personId] is assigned and has not paid their share yet.
  bool isOutstandingFor(String personId) =>
      assignedPersonIds.contains(personId) &&
      !settledPersonIds.contains(personId);

  Map<String, dynamic> toMap() {
    return {
      'itemId': itemId,
      'receiptId': receiptId,
      'itemName': itemName,
      'itemPrice': itemPrice,
      'itemQty': itemQty,
      'splitType': splitType,
      'assignedPersonIds': assignedPersonIds,
      'settledPersonIds': settledPersonIds,
      'components': components,
      if (categoryId != null) 'categoryId': categoryId,
    };
  }

  factory Item.fromMap(Map<String, dynamic> map) {
    return Item(
      itemId: map['itemId'] as String,
      receiptId: map['receiptId'] as String,
      itemName: map['itemName'] as String,
      itemPrice: (map['itemPrice'] as num).toDouble(),
      itemQty: map['itemQty'] as int,
      splitType: map['splitType'] as String,
      assignedPersonIds: List<String>.from(map['assignedPersonIds']),
      settledPersonIds: List<String>.from(
        map['settledPersonIds'] as List? ?? const [],
      ),
      components: List<String>.from(map['components'] as List? ?? const []),
      categoryId: map['categoryId'] as String?,
    );
  }
}
