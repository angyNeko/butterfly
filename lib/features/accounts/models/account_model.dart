// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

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

  /// Optional timestamp anchor for this account's opening balance.
  /// Any receipt, settlement, or transaction dated strictly before this anchor
  /// is excluded from this account's live balance calculation (while remaining
  /// intact for Person Balances and historical Finance reporting).
  DateTime? openingBalanceAt;

  /// Optional credit limit for [AccountType.creditCard] accounts.
  /// Available credit is computed in real time as `creditLimit + currentBalance`
  /// (where spending reduces `currentBalance` below 0 and CC payments raise it back).
  double? creditLimit;

  /// Optional last 4 card/account digits used for notification auto-matching.
  String? lastFourDigits;

  /// Optional notification keywords (e.g. `["BDO", "GCash", "Visa"]`).
  List<String> matchKeywords;

  int colorValue;
  bool archived;
  final bool isDefault;

  /// Optional provider / institution grouping (e.g. `"Maya"`, `"BPI"`, `"BDO"`,
  /// `"GCash"`, `"Atome"`) so multiple wallets, savings, and credit cards from
  /// the same provider can be managed together.
  String? sourceName;

  /// Whether this wallet/card is shown in the Home screen's Wallets & Cards strip.
  /// Always shown in Finance and Manage Wallets & Cards.
  bool showOnHome;

  /// Optional custom display order set by dragging in Manage Wallets & Cards.
  /// `null` falls back to default ordering (`Cash` first, then alphabetical).
  int? sortOrder;

  Account({
    required this.accountId,
    required this.name,
    this.type = AccountType.cash,
    this.currency = CurrencyCatalog.defaultSymbol,
    this.openingBalance = 0.0,
    this.openingBalanceAt,
    this.creditLimit,
    this.lastFourDigits,
    List<String>? matchKeywords,
    this.colorValue = 0xFF00796B,
    this.archived = false,
    this.isDefault = false,
    this.sourceName,
    this.showOnHome = true,
    this.sortOrder,
  }) : matchKeywords = matchKeywords ?? [];

  bool get isCreditCard => type == AccountType.creditCard;

  Color get color => Color(colorValue);

  IconData get icon => type.icon;

  /// Resolved provider/source name used to group accounts under one source
  /// (e.g. `"Maya"` for Maya Wallet, Maya Savings, Landers CC, Maya Black CC).
  String get effectiveSourceName {
    final explicit = sourceName?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (isDefault) return 'Cash';
    return inferSourceName(name) ?? name.trim();
  }

  String get subtitle {
    final digits = lastFourDigits?.trim();
    if (digits != null && digits.isNotEmpty) {
      return '${type.label} •••• $digits';
    }
    return type.label;
  }

  /// Includes the provider/source prefix when the account name doesn't already
  /// mention it (e.g. `"Maya · Credit Card •••• 1234"` for `"Landers CC"`).
  String get subtitleWithSource {
    final src = effectiveSourceName;
    if (src.isEmpty) return subtitle;
    final lowerName = name.toLowerCase();
    final lowerSrc = src.toLowerCase();
    if (lowerName == lowerSrc || lowerName.contains(lowerSrc)) {
      return subtitle;
    }
    return '$src · $subtitle';
  }

  Map<String, dynamic> toMap() => {
    'accountId': accountId,
    'name': name,
    'type': type.name,
    'currency': currency,
    'openingBalance': openingBalance,
    if (openingBalanceAt != null)
      'openingBalanceAt': openingBalanceAt!.toIso8601String(),
    if (creditLimit != null && creditLimit! > 0) 'creditLimit': creditLimit,
    if (lastFourDigits != null && lastFourDigits!.isNotEmpty)
      'lastFourDigits': lastFourDigits,
    if (matchKeywords.isNotEmpty) 'matchKeywords': matchKeywords,
    'colorValue': colorValue,
    'archived': archived,
    'isDefault': isDefault,
    if (sourceName != null && sourceName!.trim().isNotEmpty)
      'sourceName': sourceName!.trim(),
    'showOnHome': showOnHome,
    if (sortOrder != null) 'sortOrder': sortOrder,
  };

  factory Account.fromMap(Map<String, dynamic> map) => Account(
    accountId: map['accountId'] as String,
    name: map['name'] as String,
    type: AccountType.fromString(map['type'] as String?),
    currency: (map['currency'] as String?) ?? CurrencyCatalog.defaultSymbol,
    openingBalance: (map['openingBalance'] as num?)?.toDouble() ?? 0.0,
    openingBalanceAt: map['openingBalanceAt'] != null
        ? DateTime.tryParse(map['openingBalanceAt'].toString())
        : null,
    creditLimit: (map['creditLimit'] as num?)?.toDouble(),
    lastFourDigits: map['lastFourDigits'] as String?,
    matchKeywords: List<String>.from(map['matchKeywords'] as List? ?? const []),
    colorValue: (map['colorValue'] as num?)?.toInt() ?? 0xFF00796B,
    archived: map['archived'] as bool? ?? false,
    isDefault: map['isDefault'] as bool? ?? false,
    sourceName: (map['sourceName'] as String?)?.trim(),
    showOnHome: map['showOnHome'] as bool? ?? true,
    sortOrder: (map['sortOrder'] as num?)?.toInt(),
  );

  static Account defaultCash({
    String currency = CurrencyCatalog.defaultSymbol,
  }) {
    return Account(
      accountId: defaultCashId,
      name: 'Cash',
      type: AccountType.cash,
      currency: currency,
      openingBalance: 0.0,
      colorValue: 0xFF2E7D32,
      isDefault: true,
      sourceName: 'Cash',
    );
  }

  /// Popular Philippine wallet, bank & BNPL sources shown as quick-pick chips.
  static const List<String> knownSources = [
    'Maya',
    'GCash',
    'BPI',
    'BDO',
    'Security Bank',
    'UnionBank',
    'SeaBank',
    'GoTyme',
    'Metrobank',
    'RCBC',
    'EastWest',
    'Atome',
    'BillEase',
    'Luvit',
    'Lazada',
    'ShopeePay',
    'GrabPay',
    'Home Credit',
    'Cash',
  ];

  static const Map<String, List<String>> _sourceInferHints = {
    'Maya': ['maya', 'paymaya', 'landers'],
    'GCash': ['gcash'],
    'BPI': ['bpi'],
    'BDO': ['bdo'],
    'Security Bank': ['security bank', 'secbank'],
    'UnionBank': ['unionbank', 'union bank', 'ubp'],
    'SeaBank': ['seabank', 'maribank'],
    'GoTyme': ['gotyme'],
    'Metrobank': ['metrobank'],
    'RCBC': ['rcbc'],
    'EastWest': ['eastwest', 'east west'],
    'Chinabank': ['chinabank', 'china bank'],
    'PNB': ['pnb'],
    'Landbank': ['landbank'],
    'CIMB': ['cimb'],
    'HSBC': ['hsbc'],
    'Tonik': ['tonik'],
    'Atome': ['atome'],
    'BillEase': ['billease', 'bill ease'],
    'Luvit': ['luvit', 'wefund'],
    'Lazada': ['lazada', 'lazpay', 'lazpaylater'],
    'ShopeePay': ['shopee', 'shopeepay', 'spaylater'],
    'GrabPay': ['grab', 'grabpay'],
    'Home Credit': ['home credit'],
    'Cash': ['cash'],
  };

  /// Infers a Philippine financial source/provider from an account name
  /// (e.g. `"Maya Landers CC"` -> `"Maya"`, `"BPI Visa"` -> `"BPI"`).
  static String? inferSourceName(String accountName) {
    final lower = accountName.trim().toLowerCase();
    if (lower.isEmpty) return null;
    String? bestSource;
    var bestLen = 0;
    for (final entry in _sourceInferHints.entries) {
      for (final hint in entry.value) {
        if (lower.contains(hint) && hint.length > bestLen) {
          bestSource = entry.key;
          bestLen = hint.length;
        }
      }
    }
    return bestSource;
  }

  /// Curated color presets featuring Philippine e-wallets, digital banks,
  /// traditional banks, BNPL/credit card brands, and classic neutrals.
  static const List<AccountColorPreset> colorPresets = [
    // E-Wallets & Digital Banks (PH)
    AccountColorPreset(
      name: 'GCash Blue',
      colorValue: 0xFF007DFE,
      matchHints: ['gcash'],
    ),
    AccountColorPreset(
      name: 'Maya Green',
      colorValue: 0xFF28B463,
      matchHints: ['maya', 'paymaya'],
    ),
    AccountColorPreset(
      name: 'Maya Black',
      colorValue: 0xFF1F2937,
      matchHints: ['maya black', 'black card'],
    ),
    AccountColorPreset(
      name: 'SeaBank / MariBank',
      colorValue: 0xFFEA5F00,
      matchHints: ['seabank', 'maribank'],
    ),
    AccountColorPreset(
      name: 'GoTyme Cyan',
      colorValue: 0xFF00B8C4,
      matchHints: ['gotyme'],
    ),
    AccountColorPreset(
      name: 'ShopeePay Orange',
      colorValue: 0xFFEE4D2D,
      matchHints: ['shopee', 'shopeepay', 'spaylater'],
    ),
    AccountColorPreset(
      name: 'GrabPay Emerald',
      colorValue: 0xFF00B14F,
      matchHints: ['grab', 'grabpay'],
    ),
    AccountColorPreset(
      name: 'Tonik Purple',
      colorValue: 0xFF6C2BD9,
      matchHints: ['tonik'],
    ),

    // Philippine Banks & Credit Cards
    AccountColorPreset(
      name: 'BPI Red',
      colorValue: 0xFFB11116,
      matchHints: ['bpi'],
    ),
    AccountColorPreset(
      name: 'BDO Navy',
      colorValue: 0xFF043673,
      matchHints: ['bdo'],
    ),
    AccountColorPreset(
      name: 'BDO Gold',
      colorValue: 0xFFF5A623,
      matchHints: ['bdo gold', 'gold'],
    ),
    AccountColorPreset(
      name: 'UnionBank Orange',
      colorValue: 0xFFFF8000,
      matchHints: ['unionbank', 'union bank', 'ubp'],
    ),
    AccountColorPreset(
      name: 'Security Bank Blue',
      colorValue: 0xFF0168B3,
      matchHints: ['security bank', 'secbank'],
    ),
    AccountColorPreset(
      name: 'Metrobank Blue',
      colorValue: 0xFF00539F,
      matchHints: ['metrobank'],
    ),
    AccountColorPreset(
      name: 'RCBC Teal',
      colorValue: 0xFF00838F,
      matchHints: ['rcbc'],
    ),
    AccountColorPreset(
      name: 'EastWest Magenta',
      colorValue: 0xFFB5006C,
      matchHints: ['eastwest', 'east west'],
    ),
    AccountColorPreset(
      name: 'Chinabank Crimson',
      colorValue: 0xFFA6192E,
      matchHints: ['chinabank', 'china bank'],
    ),
    AccountColorPreset(
      name: 'PNB Indigo',
      colorValue: 0xFF1A3A7A,
      matchHints: ['pnb'],
    ),
    AccountColorPreset(
      name: 'Landbank Green',
      colorValue: 0xFF1B7A3E,
      matchHints: ['landbank'],
    ),
    AccountColorPreset(
      name: 'CIMB / HSBC Red',
      colorValue: 0xFFDB0011,
      matchHints: ['cimb', 'hsbc', 'ownbank'],
    ),

    // BNPL & PayLater (PH)
    AccountColorPreset(
      name: 'Atome Volt',
      colorValue: 0xFFC4D600,
      matchHints: ['atome'],
    ),
    AccountColorPreset(
      name: 'BillEase Blue',
      colorValue: 0xFF1565C0,
      matchHints: ['billease', 'bill ease'],
    ),
    AccountColorPreset(
      name: 'Lazada Indigo',
      colorValue: 0xFF2E3192,
      matchHints: ['lazada', 'lazpay', 'lazpaylater'],
    ),
    AccountColorPreset(
      name: 'Lazada Pink',
      colorValue: 0xFFF93782,
      matchHints: ['lazada pink'],
    ),
    AccountColorPreset(
      name: 'Luvit Rose',
      colorValue: 0xFFC2185B,
      matchHints: ['luvit', 'wefund'],
    ),
    AccountColorPreset(
      name: 'Home Credit Red',
      colorValue: 0xFFE53935,
      matchHints: ['home credit'],
    ),

    // Classic & Cash
    AccountColorPreset(
      name: 'Cash Green',
      colorValue: 0xFF2E7D32,
      matchHints: ['cash'],
    ),
    AccountColorPreset(name: 'Deep Teal', colorValue: 0xFF00796B),
    AccountColorPreset(name: 'Royal Purple', colorValue: 0xFF6A1B9A),
    AccountColorPreset(name: 'Slate', colorValue: 0xFF37474F),
  ];

  static List<int> get selectableColors =>
      colorPresets.map((p) => p.colorValue).toList(growable: false);

  static String? colorNameFor(int colorValue) {
    for (final preset in colorPresets) {
      if (preset.colorValue == colorValue) return preset.name;
    }
    return null;
  }

  /// Suggests a matching PH brand color for an account name (e.g. `"GCash"` ->
  /// GCash Blue, `"Maya Black"` -> Maya Black, `"BPI Visa"` -> BPI Red).
  static int? suggestColorForName(String name) {
    final lower = name.trim().toLowerCase();
    if (lower.isEmpty) return null;
    AccountColorPreset? best;
    var bestLen = 0;
    for (final preset in colorPresets) {
      for (final hint in preset.matchHints) {
        if (lower.contains(hint) && hint.length > bestLen) {
          best = preset;
          bestLen = hint.length;
        }
      }
    }
    return best?.colorValue;
  }
}

/// Named color swatch for wallets, banks, and credit cards.
class AccountColorPreset {
  final String name;
  final int colorValue;
  final List<String> matchHints;

  const AccountColorPreset({
    required this.name,
    required this.colorValue,
    this.matchHints = const [],
  });

  Color get color => Color(colorValue);
}

/// View model pairing an [Account] with its computed live balance.
class AccountBalance {
  final Account account;
  final double currentBalance;

  /// Portion of [amountOwed] that represents future installment interest/fees
  /// NOT counted against the card's [creditLimit] (e.g. BNPL apps where Used
  /// Credit tracks principal only while Total Payable includes fees).
  final double interestExcludedFromLimit;

  const AccountBalance({
    required this.account,
    required this.currentBalance,
    this.interestExcludedFromLimit = 0.0,
  });

  bool get isCreditCard => account.isCreditCard;

  double? get creditLimit =>
      account.isCreditCard && (account.creditLimit ?? 0) > 0
      ? account.creditLimit
      : null;

  /// For credit cards, total cash currently owed (positive number).
  /// Spending makes `currentBalance` negative; paying the card raises it back toward 0.
  double get amountOwed =>
      account.isCreditCard && currentBalance < 0 ? -currentBalance : 0.0;

  /// Portion of [creditLimit] currently consumed (excludes installment
  /// interest/fees that the provider does not deduct from the credit limit).
  double get creditUsed {
    if (!account.isCreditCard) return 0.0;
    final used = amountOwed - interestExcludedFromLimit;
    return used < 0 ? 0.0 : used;
  }

  /// Remaining available credit limit in real time (null for non-CC or unlimited CC).
  double? get availableCredit {
    final limit = creditLimit;
    if (limit == null) return null;
    final avail = currentBalance >= 0
        ? limit + currentBalance
        : limit - creditUsed;
    return avail < 0 ? 0.0 : avail;
  }

  /// Fraction of credit limit currently utilized (0.0 to 1.0).
  double get utilizationFraction {
    final limit = creditLimit;
    if (limit == null || limit <= 0) return 0.0;
    return (creditUsed / limit).clamp(0.0, 1.0);
  }
}
