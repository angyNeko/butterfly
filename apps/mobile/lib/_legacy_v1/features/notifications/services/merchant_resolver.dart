// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

import '../../categories/models/category_model.dart';
import '../../finance/models/transaction_model.dart';
import '../models/merchant_rule_model.dart';
import 'notification_parser.dart';

class MerchantResolution {
  final String displayName;
  final String? categoryId;
  final String? accountId;
  final bool matchedRule;
  final bool matchedBrandAlias;

  const MerchantResolution({
    required this.displayName,
    this.categoryId,
    this.accountId,
    this.matchedRule = false,
    this.matchedBrandAlias = false,
  });
}

class _BrandAlias {
  final String displayName;
  final String categoryId;

  const _BrandAlias(this.displayName, this.categoryId);
}

/// Resolves a notification merchant to a clean display name, category, and
/// optional preferred wallet using:
/// - Tier A: Learned `MerchantRule` memory
/// - Tier B: Offline PH/global legal-name → brand-name alias map + smart POS sanitizer
/// - Tier C: Optional Gemini assist for unrecognized cryptic POS legal names
class MerchantResolver {
  /// Maps normalized POS / corporate legal names to clean consumer brand names
  /// and categories (longest matching key wins).
  static const Map<String, _BrandAlias> _brandAliases = {
    // Food & Dining (incl. PH corporate legal entities)
    'ppi holdings': _BrandAlias('Pizza Hut', 'food_dining'),
    'pizza hut': _BrandAlias('Pizza Hut', 'food_dining'),
    'golden arches': _BrandAlias("McDonald's", 'food_dining'),
    'mcdonald': _BrandAlias("McDonald's", 'food_dining'),
    'jollibee foods': _BrandAlias('Jollibee', 'food_dining'),
    'jollibee': _BrandAlias('Jollibee', 'food_dining'),
    'fresh n famous': _BrandAlias('Chowking', 'food_dining'),
    'chowking': _BrandAlias('Chowking', 'food_dining'),
    'mang inasal': _BrandAlias('Mang Inasal', 'food_dining'),
    'greenwich': _BrandAlias('Greenwich', 'food_dining'),
    'kfc': _BrandAlias('KFC', 'food_dining'),
    'burger king': _BrandAlias('Burger King', 'food_dining'),
    'wendy': _BrandAlias("Wendy's", 'food_dining'),
    'shakey': _BrandAlias("Shakey's", 'food_dining'),
    'yellow cab': _BrandAlias('Yellow Cab', 'food_dining'),
    'army navy': _BrandAlias('ArmyNavy', 'food_dining'),
    'kenny rogers': _BrandAlias('Kenny Rogers', 'food_dining'),
    'max s': _BrandAlias("Max's Restaurant", 'food_dining'),
    'bonchon': _BrandAlias('Bonchon', 'food_dining'),
    'popeyes': _BrandAlias('Popeyes', 'food_dining'),
    'panda express': _BrandAlias('Panda Express', 'food_dining'),
    'grabfood': _BrandAlias('GrabFood', 'food_dining'),
    'grab food': _BrandAlias('GrabFood', 'food_dining'),
    'foodpanda': _BrandAlias('foodpanda', 'food_dining'),
    'tokyo tokyo': _BrandAlias('Tokyo Tokyo', 'food_dining'),
    'yoshinoya': _BrandAlias('Yoshinoya', 'food_dining'),
    'marugame': _BrandAlias('Marugame Udon', 'food_dining'),
    'din tai fung': _BrandAlias('Din Tai Fung', 'food_dining'),
    'bistro group': _BrandAlias('The Bistro Group', 'food_dining'),
    'tgi fridays': _BrandAlias("TGI Friday's", 'food_dining'),
    'italiannis': _BrandAlias("Italianni's", 'food_dining'),

    // Coffee & Snacks
    'rustan coffee': _BrandAlias('Starbucks', 'coffee_snacks'),
    'starbucks': _BrandAlias('Starbucks', 'coffee_snacks'),
    'tim hortons': _BrandAlias('Tim Hortons', 'coffee_snacks'),
    'dunkin': _BrandAlias("Dunkin'", 'coffee_snacks'),
    'golden donuts': _BrandAlias("Dunkin'", 'coffee_snacks'),
    'krispy kreme': _BrandAlias('Krispy Kreme', 'coffee_snacks'),
    'zus coffee': _BrandAlias('ZUS Coffee', 'coffee_snacks'),
    'pickup coffee': _BrandAlias('PICKUP COFFEE', 'coffee_snacks'),
    'coffee bean': _BrandAlias('CBTL', 'coffee_snacks'),
    'bo s coffee': _BrandAlias("Bo's Coffee", 'coffee_snacks'),
    'coco fresh': _BrandAlias('CoCo Fresh Tea', 'coffee_snacks'),
    'gong cha': _BrandAlias('Gong Cha', 'coffee_snacks'),
    'chatime': _BrandAlias('Chatime', 'coffee_snacks'),
    'mary grace': _BrandAlias('Mary Grace', 'coffee_snacks'),
    'j co': _BrandAlias('J.CO Donuts', 'coffee_snacks'),
    'red ribbon': _BrandAlias('Red Ribbon', 'coffee_snacks'),
    'goldilocks': _BrandAlias('Goldilocks', 'coffee_snacks'),

    // Groceries & Convenience
    'sm supermarket': _BrandAlias('SM Supermarket', 'groceries'),
    'sm hypermarket': _BrandAlias('SM Hypermarket', 'groceries'),
    'savemore': _BrandAlias('Savemore', 'groceries'),
    'robinsons supermarket': _BrandAlias('Robinsons Supermarket', 'groceries'),
    'puregold': _BrandAlias('Puregold', 'groceries'),
    'kareila': _BrandAlias('S&R', 'groceries'),
    's r membership': _BrandAlias('S&R', 'groceries'),
    'landers': _BrandAlias('Landers', 'groceries'),
    'alfamart': _BrandAlias('Alfamart', 'groceries'),
    'philippine seven': _BrandAlias('7-Eleven', 'groceries'),
    '7 eleven': _BrandAlias('7-Eleven', 'groceries'),
    '7eleven': _BrandAlias('7-Eleven', 'groceries'),
    'uncle john': _BrandAlias("Uncle John's", 'groceries'),
    'lawson': _BrandAlias('Lawson', 'groceries'),
    'familymart': _BrandAlias('FamilyMart', 'groceries'),
    'the marketplace': _BrandAlias('The Marketplace', 'groceries'),
    'rustan supermarket': _BrandAlias('The Marketplace', 'groceries'),

    // Transport & Fuel
    'grab': _BrandAlias('Grab', 'transport'),
    'angkas': _BrandAlias('Angkas', 'transport'),
    'joyride': _BrandAlias('JoyRide', 'transport'),
    'move it': _BrandAlias('Move It', 'transport'),
    'uber': _BrandAlias('Uber', 'transport'),
    'pilipinas shell': _BrandAlias('Shell', 'transport'),
    'shell': _BrandAlias('Shell', 'transport'),
    'petron': _BrandAlias('Petron', 'transport'),
    'caltex': _BrandAlias('Caltex', 'transport'),
    'seaoil': _BrandAlias('Seaoil', 'transport'),
    'unioil': _BrandAlias('Unioil', 'transport'),
    'easytrip': _BrandAlias('Easytrip', 'transport'),
    'autosweep': _BrandAlias('Autosweep', 'transport'),
    'beep': _BrandAlias('beep™', 'transport'),
    'cebupacific': _BrandAlias('Cebu Pacific', 'transport'),
    'cebu pacific': _BrandAlias('Cebu Pacific', 'transport'),
    'philippine airlines': _BrandAlias('Philippine Airlines', 'transport'),

    // Shopping
    'shopee': _BrandAlias('Shopee', 'shopping'),
    'lazada': _BrandAlias('Lazada', 'shopping'),
    'tiktok shop': _BrandAlias('TikTok Shop', 'shopping'),
    'fast retailing': _BrandAlias('UNIQLO', 'shopping'),
    'uniqlo': _BrandAlias('UNIQLO', 'shopping'),
    'sm store': _BrandAlias('The SM Store', 'shopping'),
    'national book store': _BrandAlias('National Book Store', 'shopping'),
    'ikea': _BrandAlias('IKEA', 'shopping'),
    'decathlon': _BrandAlias('Decathlon', 'shopping'),
    'miniso': _BrandAlias('MINISO', 'shopping'),
    'power mac': _BrandAlias('Power Mac Center', 'shopping'),
    'beyond the box': _BrandAlias('Beyond the Box', 'shopping'),
    'apple com': _BrandAlias('Apple', 'shopping'),
    'amazon': _BrandAlias('Amazon', 'shopping'),
    'datablitz': _BrandAlias('DataBlitz', 'shopping'),

    // Bills, Debt & Utilities
    'manila electric': _BrandAlias('Meralco', 'bills_utilities'),
    'meralco': _BrandAlias('Meralco', 'bills_utilities'),
    'maynilad': _BrandAlias('Maynilad', 'bills_utilities'),
    'manila water': _BrandAlias('Manila Water', 'bills_utilities'),
    'pldt': _BrandAlias('PLDT', 'bills_utilities'),
    'globe telecom': _BrandAlias('Globe', 'bills_utilities'),
    'smart comm': _BrandAlias('Smart', 'bills_utilities'),
    'converge': _BrandAlias('Converge', 'bills_utilities'),
    'dito': _BrandAlias('DITO', 'bills_utilities'),
    'cignal': _BrandAlias('Cignal', 'bills_utilities'),
    'sb salad': _BrandAlias('SB SALAD Debt', 'bills_utilities'),
    'security bank salad': _BrandAlias('SB SALAD Debt', 'bills_utilities'),
    'salary advance loan': _BrandAlias('SB SALAD Debt', 'bills_utilities'),
    'lazpaylater': _BrandAlias('LazPayLater', 'bills_utilities'),
    'lazpay': _BrandAlias('LazPayLater', 'bills_utilities'),
    'lazada paylater': _BrandAlias('LazPayLater', 'bills_utilities'),

    // Entertainment
    'netflix': _BrandAlias('Netflix', 'entertainment'),
    'spotify': _BrandAlias('Spotify', 'entertainment'),
    'youtube': _BrandAlias('YouTube', 'entertainment'),
    'disney': _BrandAlias('Disney+', 'entertainment'),
    'steam': _BrandAlias('Steam', 'entertainment'),
    'playstation': _BrandAlias('PlayStation', 'entertainment'),
    'nintendo': _BrandAlias('Nintendo', 'entertainment'),
    'sm cinema': _BrandAlias('SM Cinema', 'entertainment'),
    'ayala malls cinema': _BrandAlias('Ayala Malls Cinema', 'entertainment'),
    'google play': _BrandAlias('Google Play', 'entertainment'),

    // Health
    'mercury drug': _BrandAlias('Mercury Drug', 'health'),
    'watsons': _BrandAlias('Watsons', 'health'),
    'southstar drug': _BrandAlias('Southstar Drug', 'health'),
    'rose pharmacy': _BrandAlias('Rose Pharmacy', 'health'),
    'tgp': _BrandAlias('TGP', 'health'),
    'st luke': _BrandAlias("St. Luke's", 'health'),
    'medical city': _BrandAlias('The Medical City', 'health'),
    'makati med': _BrandAlias('MakatiMed', 'health'),
    'hi precision': _BrandAlias('Hi-Precision', 'health'),
  };

  /// Generic fallback category keywords (when we don't rename the merchant).
  static const Map<String, String> _genericCategoryKeywords = {
    'samgyup': 'food_dining',
    'ramen': 'food_dining',
    'restaurant': 'food_dining',
    'grill': 'food_dining',
    'bistro': 'food_dining',
    'kitchen': 'food_dining',
    'eatery': 'food_dining',
    'cafe': 'coffee_snacks',
    'coffee': 'coffee_snacks',
    'bakery': 'coffee_snacks',
    'milk tea': 'coffee_snacks',
    'donut': 'coffee_snacks',
    'supermarket': 'groceries',
    'grocery': 'groceries',
    'mart': 'groceries',
    'parking': 'transport',
    'toll': 'transport',
    'gas station': 'transport',
    'pharmacy': 'health',
    'drugstore': 'health',
    'clinic': 'health',
    'hospital': 'health',
    'dental': 'health',
    'cinema': 'entertainment',
    'movie': 'entertainment',
  };

  static const Set<String> _preservedAcronyms = {
    'SM',
    'BGC',
    'KFC',
    'BPI',
    'BDO',
    'UB',
    'PLDT',
    'DITO',
    'S&R',
    'CBTL',
    'IKEA',
    'JCO',
    'TGP',
    'ATM',
    'GCash',
    'QR',
    'PH',
  };

  static const Set<String> _stripSuffixWords = {
    'inc',
    'incorporated',
    'corp',
    'corporation',
    'opc',
    'co',
    'company',
    'ltd',
    'limited',
    'llc',
    'holdings',
    'enterprises',
    'philippines',
    'ph',
    'phils',
    'branch',
    'pos',
  };

  static const Set<String> _invalidRuleStopwords = {
    'pay',
    'paid',
    'php',
    'maya',
    'gcash',
    'gotyme',
    'atome',
    'luvit',
    'billease',
    'bpi',
    'bdo',
    'seabank',
    'lazada',
    'payment',
    'transfer',
    'purchase',
    'transaction',
    'credit',
    'debit',
    'wallet',
    'bank',
    'card',
    'send',
    'sent',
    'received',
    'refund',
    'complete',
    'successful',
    'success',
    'yours',
    'bill',
    'promo',
  };

  /// Returns `true` if [normalizedKey] is clean and specific enough to store
  /// as a learned `MerchantRule` (rejects empty/short strings, pure numbers,
  /// promo/noise phrases, and generic single-word stopwords like `"pay"`,
  /// `"php"`, `"maya"`).
  static bool isValidMerchantRuleKey(String normalizedKey) {
    final key = NotificationParser.normalizeMerchant(normalizedKey);
    if (key.length < 3) return false;
    if (RegExp(r'^\d+$').hasMatch(key)) return false;
    if (_invalidRuleStopwords.contains(key)) return false;
    if (NotificationParser.isNoiseNotification(key)) return false;
    final tokens = key.split(' ').where((t) => t.isNotEmpty).toList();
    if (tokens.length == 1 && _invalidRuleStopwords.contains(tokens.first)) {
      return false;
    }
    return true;
  }

  /// Cleans noisy POS merchant strings (e.g. `"COFFEE PROJECT BGC BRANCH #042"`
  /// → `"Coffee Project BGC"`, `"GRAB*A-849123"` → `"Grab"`).
  static String prettifyMerchantName(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return raw;

    // Strip asterisk reference suffixes like "GRAB*A-849123" or "NETFLIX*1234"
    cleaned = cleaned.replaceAll(RegExp(r'\*[A-Za-z0-9\-]+'), '');
    // Strip trailing store/reference numbers like "#042", "- 0123", "STORE 12"
    cleaned = cleaned.replaceAll(
      RegExp(r'(?:\s*[-#]\s*\d{2,}|\s+\d{3,})$'),
      '',
    );
    // Remove commas & trailing punctuation
    cleaned = cleaned.replaceAll(RegExp(r'[,]+'), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    final rawTokens = cleaned.split(' ').where((t) => t.isNotEmpty).toList();
    // Drop trailing corporate suffixes (only if at least 1 meaningful word remains)
    while (rawTokens.length > 1) {
      final lastClean = rawTokens.last.toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9]'),
        '',
      );
      if (_stripSuffixWords.contains(lastClean)) {
        rawTokens.removeLast();
      } else {
        break;
      }
    }

    final result = rawTokens.join(' ').trim();
    if (result.isEmpty) return raw.trim();

    // Only apply Title Case if the string is ALL CAPS or all lowercase.
    final isAllUpper =
        result == result.toUpperCase() && result != result.toLowerCase();
    final isAllLower =
        result == result.toLowerCase() && result != result.toUpperCase();
    if (!isAllUpper && !isAllLower) return result;

    return rawTokens
        .map((token) {
          final upper = token.toUpperCase();
          if (_preservedAcronyms.contains(upper)) return upper;
          if (token.length <= 1) return upper;
          return token[0].toUpperCase() + token.substring(1).toLowerCase();
        })
        .join(' ');
  }

  static MerchantResolution resolveOffline({
    required String rawMerchant,
    required TransactionType type,
    MerchantRule? existingRule,
  }) {
    if (type == TransactionType.transfer) {
      return MerchantResolution(
        displayName: rawMerchant.trim().isEmpty
            ? 'Transfer'
            : rawMerchant.trim(),
        categoryId: null,
        accountId: existingRule?.accountId,
        matchedRule: existingRule != null,
      );
    }

    if (existingRule != null) {
      final alias = _findBrandAlias(rawMerchant);
      return MerchantResolution(
        displayName: (existingRule.displayName?.trim().isNotEmpty == true)
            ? existingRule.displayName!.trim()
            : (alias?.displayName ?? prettifyMerchantName(rawMerchant)),
        categoryId:
            existingRule.categoryId ??
            alias?.categoryId ??
            inferCategoryFromKeywords(rawMerchant, type),
        accountId: existingRule.accountId,
        matchedRule: true,
        matchedBrandAlias: alias != null,
      );
    }

    final alias = type == TransactionType.expense
        ? _findBrandAlias(rawMerchant)
        : null;
    if (alias != null) {
      return MerchantResolution(
        displayName: alias.displayName,
        categoryId: alias.categoryId,
        matchedRule: false,
        matchedBrandAlias: true,
      );
    }

    return MerchantResolution(
      displayName: prettifyMerchantName(rawMerchant),
      categoryId: inferCategoryFromKeywords(rawMerchant, type),
      matchedRule: false,
      matchedBrandAlias: false,
    );
  }

  static _BrandAlias? _findBrandAlias(String rawMerchant) {
    final norm = NotificationParser.normalizeMerchant(rawMerchant);
    if (norm.isEmpty) return null;

    _BrandAlias? best;
    var bestLen = 0;
    for (final entry in _brandAliases.entries) {
      if (norm.contains(entry.key) && entry.key.length > bestLen) {
        best = entry.value;
        bestLen = entry.key.length;
      }
    }
    return best;
  }

  static String? inferCategoryFromKeywords(
    String rawMerchant,
    TransactionType type,
  ) {
    if (type == TransactionType.transfer) return null;
    if (type == TransactionType.income) {
      final norm = NotificationParser.normalizeMerchant(rawMerchant);
      if (norm.contains('payroll') || norm.contains('salary')) {
        return 'salary';
      }
      return null;
    }

    final alias = _findBrandAlias(rawMerchant);
    if (alias != null) return alias.categoryId;

    final norm = NotificationParser.normalizeMerchant(rawMerchant);
    if (norm.isEmpty) return null;

    String? bestCategory;
    var bestLen = 0;
    for (final entry in _genericCategoryKeywords.entries) {
      if (norm.contains(entry.key) && entry.key.length > bestLen) {
        bestCategory = entry.value;
        bestLen = entry.key.length;
      }
    }
    return bestCategory;
  }

  /// Strips sensitive financial digits (card last-4, account/reference numbers,
  /// and currency amounts) before a merchant string is ever sent to Gemini.
  @visibleForTesting
  static String sanitizeMerchantForAi(String rawMerchant) {
    var cleaned = rawMerchant
        .replaceAll(
          RegExp(
            r'\b(?:ref(?:erence)?\.?\s*(?:no\.?|#)?|txn\s*id|acct\.?\s*(?:no\.?|#)?|ending\s+in)\s*[:#-]?\s*[A-Za-z0-9*•-]{3,}',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(
            r'(?:PHP|USD|EUR|GBP|JPY|SGD|₱|\$|€|£|¥)\s*[0-9,]+(?:\.[0-9]{1,2})?',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[*•xX]{2,}\s*\d{2,}'), ' ')
        .replaceAll(RegExp(r'\b\d{4,}\b'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.length > 80) {
      cleaned = cleaned.substring(0, 80).trim();
    }
    return cleaned;
  }

  /// Optional Tier C: asks Gemini to turn a cryptic POS merchant name (such as
  /// `"PPI HOLDINGS, INC."` or `"GOLDEN ARCHES DEV CORP"`) into a clean display
  /// name and category slug. Only a sanitized merchant label is sent — full
  /// notification bodies, amounts, card digits, and balances stay strictly on
  /// the device. Returns `null` on failure.
  static Future<({String? displayName, String? categoryId})?>
  suggestMerchantWithGemini({
    required String rawMerchant,
    required String apiKey,
  }) async {
    final cleanKey = apiKey.trim();
    final safeMerchant = sanitizeMerchantForAi(rawMerchant);
    if (cleanKey.isEmpty || safeMerchant.isEmpty) return null;

    try {
      final model = GenerativeModel(
        model: 'gemini-3.5-flash-lite',
        apiKey: cleanKey,
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
        ),
      );
      final prompt =
          '''
Identify the consumer-facing brand name and spending category for this payment merchant label.
Merchant: "$safeMerchant"

Allowed category slugs:
["food_dining", "groceries", "coffee_snacks", "transport", "shopping", "bills_utilities", "entertainment", "health", "other"]

Respond ONLY with JSON:
{"displayName": "Clean Brand Name", "category": "food_dining"}
''';
      final response = await model.generateContent([Content.text(prompt)]);
      final text = response.text;
      if (text == null) return null;
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start == -1 || end == -1) return null;
      final decoded =
          jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
      final name = decoded['displayName']?.toString().trim();
      final cat = FinanceCategory.normalizeCategorySlug(
        decoded['category']?.toString(),
      );
      return (
        displayName: (name != null && name.isNotEmpty) ? name : null,
        categoryId: cat,
      );
    } catch (_) {
      return null;
    }
  }
}
