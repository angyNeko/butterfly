// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Shared currency metadata used by Settings and Receipt currency overrides.
class CurrencyCatalog {
  static const String defaultSymbol = '₱';

  static const Map<String, String> presets = {
    '₱': '₱ (PHP - Philippine Peso)',
    '\$': '\$ (USD - US Dollar)',
    '€': '€ (EUR - Euro)',
    '£': '£ (GBP - British Pound)',
    '¥': '¥ (JPY/CNY - Yen/Yuan)',
    '₩': '₩ (KRW - Won)',
    '₹': '₹ (INR - Indian Rupee)',
    'C\$': 'C\$ (CAD - Canadian Dollar)',
    'A\$': 'A\$ (AUD - Australian Dollar)',
    'S\$': 'S\$ (SGD - Singapore Dollar)',
  };

  static const List<String> quickSymbols = ['₱', '\$', '€', '£', '¥', '₩', '₹'];

  static bool isPreset(String symbol) => presets.containsKey(symbol);

  static String shortLabel(String symbol) {
    final full = presets[symbol];
    if (full == null) return symbol;
    final code = full.split(' - ').first.replaceAll(RegExp(r'[^A-Z]'), '');
    return '$symbol - $code';
  }

  static String nameLabel(String symbol) {
    switch (symbol) {
      case '₱':
        return 'Philippine Peso (PHP)';
      case '\$':
        return 'US Dollar (USD)';
      case '€':
        return 'Euro (EUR)';
      case '£':
        return 'British Pound (GBP)';
      case '¥':
        return 'Yen / Yuan (JPY/CNY)';
      case '₩':
        return 'Korean Won (KRW)';
      case '₹':
        return 'Indian Rupee (INR)';
      default:
        return symbol;
    }
  }
}
