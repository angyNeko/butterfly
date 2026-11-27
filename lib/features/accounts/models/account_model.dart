import 'package:flutter/material.dart';

import '../../../core/utils/currency_catalog.dart';

enum AccountType {
  cash,
  ewallet,
  bank,
  creditCard;

  String get label {
    switch (this) {
      case AccountType.cash:
        return 'Cash';
      case AccountType.ewallet:
        return 'E-Wallet';
      case AccountType.bank:
        return 'Bank';
      case AccountType.creditCard:
        return 'Credit Card';
    }
  }

  IconData get icon {
    switch (this) {
      case AccountType.cash:
        return Icons.payments_outlined;
      case AccountType.ewallet:
        return Icons.account_balance_wallet_outlined;
      case AccountType.bank:
        return Icons.account_balance_outlined;
      case AccountType.creditCard:
        return Icons.credit_card_outlined;
    }
  }

  static AccountType fromString(String? raw) {
    switch (raw) {
      case 'ewallet':
        return AccountType.ewallet;
      case 'bank':
        return AccountType.bank;
      case 'creditCard':
        return AccountType.creditCard;
      default:
        return AccountType.cash;
    }
  }
}

/// A wallet, bank account, e-wallet, or card that holds or spends money.
class Account {
  static const String defaultCashId = 'cash';

  final String accountId;
  String name;
  AccountType type;
  String currency;
  double openingBalance;

  /// Optional last 4 card/account digits used for notification auto-matching.
  String? lastFourDigits;

  /// Optional notification keywords (e.g. `["BDO", "GCash", "Visa"]`).
  List<String> matchKeywords;

  int colorValue;
  bool archived;
  final bool isDefault;

  Account({
    required this.accountId,
    required this.name,
    this.type = AccountType.cash,
    this.currency = CurrencyCatalog.defaultSymbol,
    this.openingBalance = 0.0,
    this.lastFourDigits,
    List<String>? matchKeywords,
    this.colorValue = 0xFF00796B,
    this.archived = false,
    this.isDefault = false,
  }) : matchKeywords = matchKeywords ?? [];

  Color get color => Color(colorValue);

  IconData get icon => type.icon;

  String get subtitle {
    final digits = lastFourDigits?.trim();
    if (digits != null && digits.isNotEmpty) {
      return '${type.label} •••• $digits';
    }
    return type.label;
  }

  Map<String, dynamic> toMap() => {
        'accountId': accountId,
        'name': name,
        'type': type.name,
        'currency': currency,
        'openingBalance': openingBalance,
        if (lastFourDigits != null && lastFourDigits!.isNotEmpty)
          'lastFourDigits': lastFourDigits,
        if (matchKeywords.isNotEmpty) 'matchKeywords': matchKeywords,
        'colorValue': colorValue,
        'archived': archived,
        'isDefault': isDefault,
      };

  factory Account.fromMap(Map<String, dynamic> map) => Account(
        accountId: map['accountId'] as String,
        name: map['name'] as String,
        type: AccountType.fromString(map['type'] as String?),
        currency:
            (map['currency'] as String?) ?? CurrencyCatalog.defaultSymbol,
        openingBalance: (map['openingBalance'] as num?)?.toDouble() ?? 0.0,
        lastFourDigits: map['lastFourDigits'] as String?,
        matchKeywords: List<String>.from(
          map['matchKeywords'] as List? ?? const [],
        ),
        colorValue: (map['colorValue'] as num?)?.toInt() ?? 0xFF00796B,
        archived: map['archived'] as bool? ?? false,
        isDefault: map['isDefault'] as bool? ?? false,
      );

  static Account defaultCash({String currency = CurrencyCatalog.defaultSymbol}) {
    return Account(
      accountId: defaultCashId,
      name: 'Cash',
      type: AccountType.cash,
      currency: currency,
      openingBalance: 0.0,
      colorValue: 0xFF2E7D32,
      isDefault: true,
    );
  }

  static const List<int> selectableColors = [
    0xFF00796B,
    0xFF2E7D32,
    0xFF1565C0,
    0xFF6A1B9A,
    0xFFE65100,
    0xFFC2185B,
    0xFF37474F,
    0xFF00838F,
  ];
}

/// View model pairing an [Account] with its computed live balance.
class AccountBalance {
  final Account account;
  final double currentBalance;

  const AccountBalance({
    required this.account,
    required this.currentBalance,
  });
}
