// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Learned merchant memory mapping a normalized POS/notification merchant name
/// (e.g. `"ppi holdings inc"`) to a clean display name, category, and optional
/// preferred wallet so future notifications auto-fill offline.
class MerchantRule {
  final String ruleId;
  final String normalizedMerchant;
  String? displayName;
  String? categoryId;
  String? accountId;
  DateTime updatedAt;

  MerchantRule({
    required this.ruleId,
    required this.normalizedMerchant,
    this.displayName,
    this.categoryId,
    this.accountId,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() => {
    'ruleId': ruleId,
    'normalizedMerchant': normalizedMerchant,
    if (displayName != null && displayName!.isNotEmpty)
      'displayName': displayName,
    if (categoryId != null && categoryId!.isNotEmpty) 'categoryId': categoryId,
    if (accountId != null && accountId!.isNotEmpty) 'accountId': accountId,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory MerchantRule.fromMap(Map<String, dynamic> map) => MerchantRule(
    ruleId: map['ruleId'] as String,
    normalizedMerchant: map['normalizedMerchant'] as String,
    displayName: map['displayName'] as String?,
    categoryId: map['categoryId'] as String?,
    accountId: map['accountId'] as String?,
    updatedAt: map['updatedAt'] != null
        ? DateTime.parse(map['updatedAt'] as String)
        : DateTime.now(),
  );
}
